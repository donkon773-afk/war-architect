"use strict";

const crypto = require("node:crypto");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { createA3UEBridge, defaultCompletion } = require("./a3ue-server");
const { loadA3UEConfig, validateA3UEConfig } = require("./a3ue-config");

function safeLog({ enabled = false, maxEventsPerMinute = 60 } = {}, { write = line => process.stdout.write(`${line}\n`), now = Date.now } = {}) {
  let windowStart = now();
  let emitted = 0;
  return (event, fields = {}) => {
    if (!enabled || maxEventsPerMinute === 0) return;
    const current = now();
    if (current - windowStart >= 60000 || current < windowStart) { windowStart = current; emitted = 0; }
    if (emitted >= maxEventsPerMinute) return;
    if (typeof event !== "string" || !/^[a-z0-9_]{1,64}$/i.test(event)) return;
    const clean = { event };
    if (fields && typeof fields === "object") {
      if (typeof fields.requestId === "string" && /^[A-Za-z0-9_.:-]{1,96}$/.test(fields.requestId)) clean.requestId = fields.requestId;
      if (typeof fields.code === "string" && /^[A-Za-z0-9_.:-]{1,64}$/.test(fields.code)) clean.code = fields.code;
      for (const key of ["durationMs", "pending", "attempt"]) {
        if (Number.isFinite(fields[key]) && fields[key] >= 0) clean[key] = Math.min(Math.floor(fields[key]), 120000);
      }
    }
    let line;
    try { line = JSON.stringify(clean); } catch (_) { return; }
    if (line.length > 512) return;
    emitted++;
    try { write(line); } catch (_) { /* bounded diagnostics cannot break the bridge */ }
  };
}

function isPidRunning(pid) {
  try { process.kill(pid, 0); return true; }
  catch (error) { return error && error.code === "EPERM"; }
}

function acquireInstanceLock(configPath, { lockDirectory = path.join(os.tmpdir(), "war-architect-a3ue-locks"), pid = process.pid, isRunning = isPidRunning } = {}) {
  const resolvedConfig = path.resolve(configPath);
  const key = crypto.createHash("sha256").update(resolvedConfig.toLowerCase()).digest("hex");
  fs.mkdirSync(lockDirectory, { recursive: true });
  const lockPath = path.join(lockDirectory, `${key}.lock`);
  const nonce = crypto.randomUUID();
  const payload = JSON.stringify({ pid, nonce, startedAt: new Date().toISOString() });
  for (let attempt = 0; attempt < 2; attempt++) {
    let fd;
    try {
      fd = fs.openSync(lockPath, "wx", 0o600);
      fs.writeFileSync(fd, payload, "utf8");
      fs.closeSync(fd);
      let released = false;
      return {
        path: lockPath,
        release() {
          if (released) return;
          released = true;
          try {
            const current = JSON.parse(fs.readFileSync(lockPath, "utf8"));
            if (current.pid === pid && current.nonce === nonce) fs.unlinkSync(lockPath);
          } catch (_) { /* another owner or an already-removed lock is left alone */ }
        }
      };
    } catch (error) {
      if (fd !== undefined) { try { fs.closeSync(fd); } catch (_) {} }
      if (error.code !== "EEXIST") throw Object.assign(new Error("instance_lock_failed"), { code: "instance_lock_failed" });
      let owner;
      try { owner = JSON.parse(fs.readFileSync(lockPath, "utf8")); } catch (_) { throw Object.assign(new Error("instance_lock_held"), { code: "instance_lock_held" }); }
      if (Number.isSafeInteger(owner.pid) && isRunning(owner.pid)) throw Object.assign(new Error("instance_already_running"), { code: "instance_already_running" });
      try { fs.unlinkSync(lockPath); } catch (_) { throw Object.assign(new Error("instance_lock_held"), { code: "instance_lock_held" }); }
    }
  }
  throw Object.assign(new Error("instance_lock_held"), { code: "instance_lock_held" });
}

function createA3UERuntime({ config, configPath = config && config.sourcePath, completion = defaultCompletion, logWrite, now = Date.now, lockDirectory, readFile, writeResponse } = {}) {
  if (!config || config.enabled !== true) {
    return { enabled: false, async start() { return { status: "disabled" }; }, stop() {} };
  }
  const { sourcePath: _sourcePath, ...configValues } = config;
  const validated = validateA3UEConfig(configValues);
  if (!configPath) throw Object.assign(new Error("config_path_missing"), { code: "config_path_missing" });
  const log = safeLog(validated.logging, { ...(logWrite ? { write: logWrite } : {}), now });
  const bridge = createA3UEBridge({
    configProvider: async () => validated,
    completion,
    log,
    now,
    ...(readFile ? { readFile } : {}),
    ...(writeResponse ? { writeResponse } : {})
  });
  let lock = null;
  let started = false;
  return {
    enabled: true,
    bridge,
    async start() {
      if (started) return { status: "started" };
      lock = acquireInstanceLock(configPath, { ...(lockDirectory ? { lockDirectory } : {}) });
      try {
        await bridge.start();
        started = true;
        log("a3ue_bridge_started");
        return { status: "started" };
      } catch (_) {
        if (lock) lock.release();
        lock = null;
        throw Object.assign(new Error("bridge_start_failed"), { code: "bridge_start_failed" });
      }
    },
    stop() {
      bridge.stop();
      if (lock) lock.release();
      lock = null;
      started = false;
    }
  };
}

async function startFromEnvironment({ env = process.env, completion = defaultCompletion, logWrite } = {}) {
  const config = await loadA3UEConfig({ env });
  if (!config.enabled) return { enabled: false, status: "disabled", runtime: createA3UERuntime({ config }) };
  const runtime = createA3UERuntime({ config, configPath: config.sourcePath, completion, logWrite });
  await runtime.start();
  return { enabled: true, status: "started", runtime };
}

if (require.main === module) {
  startFromEnvironment().then(result => {
    if (!result.enabled) { process.stdout.write("A3UE bridge is disabled.\n"); return; }
    const stop = () => { result.runtime.stop(); process.exitCode = 0; };
    process.once("SIGINT", stop);
    process.once("SIGTERM", stop);
  }).catch(error => {
    const code = error && /^[a-z0-9_]{1,64}$/i.test(error.code || "") ? error.code : "startup_failed";
    process.stderr.write(`A3UE bridge failed (${code}).\n`);
    process.exitCode = 1;
  });
}

module.exports = { acquireInstanceLock, createA3UERuntime, safeLog, startFromEnvironment };
