"use strict";

/* Antigravity CLI provider for BECTI text-only model calls. The child runs in a
 * temporary empty directory, in plan+sandbox mode, with slash commands off.
 * No Arma tools, mission commands, or project files are passed to the agent. */

const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const cp = require("node:child_process");

function findAntigravityCli(env = process.env, fsImpl = fs) {
  const candidates = [];
  if (env.AGY_CLI) candidates.push(env.AGY_CLI);
  if (env.LOCALAPPDATA) candidates.push(path.join(env.LOCALAPPDATA, "agy", "bin", "agy.exe"));
  if (env.USERPROFILE) candidates.push(path.join(env.USERPROFILE, "AppData", "Local", "agy", "bin", "agy.exe"));
  for (const candidate of candidates) if (fsImpl.existsSync(candidate)) return candidate;
  const pathValue = env.PATH || env.Path || "";
  for (const folder of pathValue.split(path.delimiter).filter(Boolean)) {
    for (const exe of process.platform === "win32" ? ["agy.exe", "agy"] : ["agy"]) {
      const candidate = path.join(folder, exe);
      if (fsImpl.existsSync(candidate)) return candidate;
    }
  }
  return null;
}

function privateEnv(base = process.env) {
  const out = {};
  for (const name of ["PATH", "Path", "SystemRoot", "SYSTEMROOT", "windir", "TEMP", "TMP", "COMSPEC", "PATHEXT", "USERNAME", "PROCESSOR_ARCHITECTURE", "NUMBER_OF_PROCESSORS", "OS", "APPDATA", "LOCALAPPDATA", "USERPROFILE", "HOMEDRIVE", "HOMEPATH"]) {
    if (base[name] !== undefined) out[name] = base[name];
  }
  return out;
}

function killTree(child) {
  if (!child || child.exitCode !== null) return;
  if (process.platform === "win32") {
    try { cp.spawnSync("taskkill", ["/PID", String(child.pid), "/T", "/F"], { windowsHide: true, timeout: 5000 }); } catch (_) {}
  }
  try { child.kill(); } catch (_) {}
}

function runAntigravity({ cli, model, prompt, effort = null, timeoutMs = 60000, spawn = cp.spawn, env = process.env }) {
  return new Promise((resolve, reject) => {
    if (!cli) { reject(new Error("Antigravity CLI not found; set AGY_CLI or add agy to PATH")); return; }
    if (typeof prompt !== "string" || !prompt.trim()) { reject(new Error("Antigravity prompt is empty")); return; }
    if (!/^[a-zA-Z0-9._-]+$/.test(String(model || ""))) { reject(new Error("Invalid Antigravity model id")); return; }
    const work = fs.mkdtempSync(path.join(os.tmpdir(), "wa-nero-agy-"));
    const args = ["--output-format", "text", "--mode", "plan", "--sandbox", "--disable-slash-commands", "--model", model];
    if (effort) args.push("--effort", effort);
    args.push("--print-timeout", `${Math.max(1, Math.ceil(timeoutMs / 1000))}s`, `--print=${prompt}`);
    let child;
    try { child = spawn(cli, args, { cwd: work, env: privateEnv(env), windowsHide: true, stdio: ["ignore", "pipe", "pipe"] }); }
    catch (error) { try { fs.rmSync(work, { recursive: true, force: true }); } catch (_) {} reject(error); return; }
    let stdout = "", stderr = "", settled = false;
    const cleanup = () => { try { fs.rmSync(work, { recursive: true, force: true }); } catch (_) {} };
    const finish = (fn, value) => { if (settled) return; settled = true; clearTimeout(timer); cleanup(); fn(value); };
    const timer = setTimeout(() => { killTree(child); finish(reject, new Error(`Antigravity ${model} timed out after ${Math.ceil(timeoutMs / 1000)} s`)); }, timeoutMs);
    child.stdout.on("data", chunk => {
      stdout += chunk;
      if (stdout.length > 4 * 1024 * 1024) { killTree(child); finish(reject, new Error("Antigravity output exceeded 4 MiB")); }
    });
    child.stderr.on("data", chunk => { stderr = (stderr + chunk).slice(-8192); });
    child.on("error", error => finish(reject, error));
    child.on("close", code => {
      const text = stdout.trim();
      if (code === 0 && text) finish(resolve, text);
      else finish(reject, new Error(`Antigravity ${model}: ${stderr.slice(-1000).trim() || `no answer (exit ${code})`}`));
    });
  });
}

module.exports = { findAntigravityCli, privateEnv, runAntigravity };
