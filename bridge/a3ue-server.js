"use strict";

const fs = require("node:fs");
const path = require("node:path");
const { requestJson } = require("./lm-studio");
const { dbPath } = require("./server");
const {
  IN_DB, IN_SECTION, MAX_PAYLOAD_BYTES, OUT_DB, byteLength, decodeRequest,
  encodeResponse, encodeSqf, parseOutbox
} = require("./a3ue-protocol");

const TRANSIENT_LOCK_CODES = new Set(["EBUSY", "EPERM", "EACCES"]);

function safeLog(log, event, fields = {}) {
  const allowed = {};
  for (const key of ["requestId", "code", "durationMs", "pending", "attempt"]) {
    const value = fields[key];
    if (typeof value === "string" || (typeof value === "number" && Number.isFinite(value))) allowed[key] = value;
  }
  try { log(event, allowed); } catch (_) { /* diagnostics cannot break bridge */ }
}

function readModelContent(response) {
  const content = response && response.choices && response.choices[0] && response.choices[0].message && response.choices[0].message.content;
  if (typeof content !== "string") throw Object.assign(new Error("invalid_model_response"), { code: "invalid_model_response" });
  let parsed;
  try { parsed = JSON.parse(content); } catch (_) { throw Object.assign(new Error("invalid_model_json"), { code: "invalid_model_json" }); }
  return parsed;
}

function buildPrompt(request) {
  return [
    "Return exactly one JSON object with keys actions and summary, no markdown.",
    "Each action must contain exactly type and targetId. Use only action types allowed for this tier and target IDs present in snapshot.targets.",
    "Do not return identifiers, epochs, side, revisions, timestamps, commands, code, or claims of execution.",
    `TIER=${request.tier}`,
    `SNAPSHOT=${JSON.stringify(request.snapshot)}`
  ].join("\n");
}

async function defaultCompletion(request, modelConfig, { timeoutMs }) {
  if (!modelConfig || typeof modelConfig.baseUrl !== "string" || typeof modelConfig.model !== "string") {
    throw Object.assign(new Error("model_config_missing"), { code: "model_config_missing" });
  }
  const url = `${modelConfig.baseUrl.replace(/\/$/, "")}/chat/completions`;
  const headers = { "Content-Type": "application/json" };
  if (typeof modelConfig.apiKey === "string" && modelConfig.apiKey.length) headers.Authorization = `Bearer ${modelConfig.apiKey}`;
  const response = await requestJson(url, headers, {
    model: modelConfig.model,
    temperature: 0,
    max_tokens: modelConfig.maxTokens || 512,
    response_format: { type: "json_object" },
    messages: [{ role: "user", content: buildPrompt(request) }]
  }, timeoutMs);
  return readModelContent(response);
}

function makeDeadline(promise, timeoutMs) {
  let timer;
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => reject(Object.assign(new Error("deadline"), { code: "deadline" })), timeoutMs);
  });
  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer));
}

const writeQueues = new Map();
async function appendExact(filePath, section, key, encodedValue, { deadlineAt, retryMs = 30, now = Date.now } = {}) {
  const target = path.resolve(filePath);
  const previous = writeQueues.get(target) || Promise.resolve();
  const operation = previous.catch(() => {}).then(async () => {
    await fs.promises.mkdir(path.dirname(target), { recursive: true });
    let prefix = "";
    try {
      const contents = await fs.promises.readFile(target, "utf8");
      if (!contents.trim()) prefix = `[${section}]\r\n`;
      else if (!new RegExp(`^\\s*\\[${section}\\]\\s*$`, "m").test(contents)) prefix = `\r\n[${section}]\r\n`;
    } catch (error) {
      if (error.code !== "ENOENT") throw error;
      prefix = `[${section}]\r\n`;
    }
    // Buffer this once. Retries append these exact bytes; no reserialization or model call.
    const line = Buffer.from(`${prefix}${key} = ${encodedValue}\r\n`, "utf8");
    for (let attempt = 1; ; attempt++) {
      try { await fs.promises.appendFile(target, line); return attempt; }
      catch (error) {
        if (!TRANSIENT_LOCK_CODES.has(error.code) || now() + retryMs >= deadlineAt) throw error;
        await new Promise(resolve => setTimeout(resolve, retryMs));
      }
    }
  });
  writeQueues.set(target, operation);
  try { return await operation; }
  finally { if (writeQueues.get(target) === operation) writeQueues.delete(target); }
}

function createA3UEBridge({
  configProvider,
  completion = defaultCompletion,
  log = () => {},
  now = Date.now,
  serverTimeNow = null,
  readFile = filePath => fs.promises.readFile(filePath, "utf8"),
  writeResponse = appendExact
}) {
  if (typeof configProvider !== "function") throw new TypeError("A3UE bridge requires an injected configProvider");
  let config;
  let initialized = false;
  let polling = false;
  const priorRequests = new Set();
  const handled = new Set();
  const active = new Set();
  const pendingResponses = new Map();

  function remember(id) {
    handled.add(id);
    while (handled.size > (config.limits.maxHandled || 1024)) handled.delete(handled.values().next().value);
  }

  function validateConfig(value) {
    if (!value || !value.transport || !value.transport.iniFolder || !value.limits || (!value.model && !value.models)) throw new TypeError("Invalid injected A3UE config");
    const limits = value.limits;
    if (!Number.isInteger(limits.maxPending) || limits.maxPending < 1 || limits.maxPending > 8) throw new TypeError("Invalid maxPending");
    if (!Number.isInteger(limits.deadlineMs) || limits.deadlineMs < 500 || limits.deadlineMs > 120000) throw new TypeError("Invalid deadlineMs");
    if (!Number.isInteger(limits.writeReserveMs) || limits.writeReserveMs < 100 || limits.writeReserveMs >= limits.deadlineMs) throw new TypeError("Invalid writeReserveMs");
    if (!Number.isInteger(value.transport.pollMs) || value.transport.pollMs < 50) throw new TypeError("Invalid pollMs");
    return value;
  }

  async function initialize() {
    if (initialized) return;
    config = validateConfig(await configProvider());
    const file = dbPath(config, OUT_DB);
    let contents = "";
    try { contents = await readFile(file); } catch (error) { if (error.code !== "ENOENT") throw error; }
    for (const id of parseOutbox(contents).keys()) priorRequests.add(id);
    initialized = true;
  }

  function requestClockValid(request, receivedAt) {
    const currentServerTime = typeof serverTimeNow === "function" ? serverTimeNow() : request.snapshotServerTime + Math.max(0, (now() - receivedAt) / 1000);
    // Server-time is SQF's monotonic mission clock. Anchor it to the validated
    // request and advance by bridge wall time unless the host supplies an
    // authoritative clock. Never trust model-produced time.
    return Number.isFinite(currentServerTime) && request.expiresAtServerTime > currentServerTime;
  }

  async function processRequest(key, rawValue) {
    let request;
    try { request = decodeRequest(rawValue, key); }
    catch (error) {
      safeLog(log, "a3ue_request_rejected", { requestId: key, code: error.code || "invalid_request" });
      remember(key);
      return { status: "rejected", requestId: key };
    }
    const existingCache = pendingResponses.get(key);
    const receivedAt = existingCache ? existingCache.receivedAt : now();
    if (!requestClockValid(request, receivedAt)) {
      safeLog(log, "a3ue_request_expired", { requestId: request.requestId, code: "expired" });
      pendingResponses.delete(key);
      remember(key);
      return { status: "expired", requestId: key };
    }
    const startedAt = existingCache ? existingCache.startedAt : now();
    const deadlineAt = existingCache ? existingCache.deadlineAt : startedAt + config.limits.deadlineMs;
    const modelDeadline = deadlineAt - config.limits.writeReserveMs;
    let encodedValue = existingCache && existingCache.encodedValue;
    if (!encodedValue) {
      let result;
      try {
        const remainingMs = modelDeadline - now();
        if (remainingMs <= 0) throw Object.assign(new Error("deadline"), { code: "deadline" });
        const model = (config.models && config.models[request.tier]) || config.model;
        if (!model) throw Object.assign(new Error("tier_model_missing"), { code: "tier_model_missing" });
        result = await makeDeadline(Promise.resolve(completion(request, model, { timeoutMs: remainingMs, prompt: buildPrompt(request) })), remainingMs);
        if (typeof result === "string") result = JSON.parse(result);
        if (!requestClockValid(request, receivedAt) || now() >= modelDeadline) throw Object.assign(new Error("deadline_or_expiry"), { code: "deadline_or_expiry" });
        const response = encodeResponse(request, result);
        encodedValue = encodeSqf(response);
        if (byteLength(encodedValue) > MAX_PAYLOAD_BYTES) throw Object.assign(new Error("payload_too_large"), { code: "payload_too_large" });
        pendingResponses.set(key, { encodedValue, response, receivedAt, startedAt, deadlineAt });
      } catch (error) {
        safeLog(log, "a3ue_model_failed", { requestId: request.requestId, code: error.code || "model_failed", durationMs: now() - startedAt });
        pendingResponses.delete(key);
        remember(key);
        return { status: "model_failed", requestId: key };
      }
    }

    // Recheck envelope identifiers and expiry immediately before any write.
    try {
      const cachedResponse = pendingResponses.get(key);
      if (!cachedResponse || now() >= deadlineAt || cachedResponse.response[1][2] !== key || cachedResponse.response[1][1] !== request.sessionId ||
        cachedResponse.response[1][3] !== request.missionEpoch || cachedResponse.response[1][4] !== request.commandEpoch ||
        cachedResponse.response[1][5] !== request.side || cachedResponse.response[1][6] !== request.tier ||
        cachedResponse.response[1][7] !== request.stateRevision || cachedResponse.response[1][8] !== request.snapshotServerTime ||
        cachedResponse.response[1][9] !== request.expiresAtServerTime || cachedResponse.response[1].length !== 13 ||
        typeof cachedResponse.response[1][12] !== "string" ||
        (cachedResponse.response[1][10].some(action => action[0] === "PROPOSE_COUNTERATTACK")
          ? !/^[a-f0-9]{64}$/.test(cachedResponse.response[1][12])
          : cachedResponse.response[1][12] !== "") ||
        !requestClockValid(request, receivedAt) || now() >= deadlineAt) {
        throw Object.assign(new Error("write_refused"), { code: "write_refused" });
      }
      await writeResponse(dbPath(config, IN_DB), IN_SECTION, key, encodedValue, { deadlineAt, now });
      pendingResponses.delete(key);
      remember(key);
      safeLog(log, "a3ue_response_written", { requestId: key, durationMs: now() - startedAt });
      return { status: "written", requestId: key };
    } catch (error) {
      // Retain exact serialized response for a later retry; never call the model again.
      if (now() >= deadlineAt || !requestClockValid(request, receivedAt)) {
        pendingResponses.delete(key);
        remember(key);
        return { status: "expired_or_deadline", requestId: key };
      }
      safeLog(log, "a3ue_write_deferred", { requestId: request.requestId, code: error.code || "write_failed" });
      return { status: "write_deferred", requestId: key };
    }
  }

  async function pollOnce() {
    if (polling) return { status: "already_polling", processed: 0 };
    polling = true;
    try {
      await initialize();
      const file = dbPath(config, OUT_DB);
      let contents = "";
      try { contents = await readFile(file); } catch (error) { if (error.code !== "ENOENT") throw error; }
      const entries = parseOutbox(contents);
      let processed = 0;
      const jobs = [];
      for (const [key, value] of entries) {
        if (priorRequests.has(key) || handled.has(key) || active.has(key)) continue;
        if (active.size >= config.limits.maxPending) break;
        active.add(key);
        const job = processRequest(key, value).finally(() => active.delete(key));
        jobs.push(job);
        processed++;
      }
      const results = await Promise.all(jobs);
      return { status: "ok", processed, results };
    } finally { polling = false; }
  }

  let timer = null;
  async function start() {
    if (timer) return timer;
    await initialize();
    timer = setInterval(() => { pollOnce().catch(() => safeLog(log, "a3ue_poll_failed", { code: "poll_failed" })); }, config.transport.pollMs);
    return timer;
  }
  function stop() { if (timer) clearInterval(timer); timer = null; }

  return { initialize, pollOnce, processRequest, start, stop, getState: () => ({ initialized, polling, active: active.size, handled: handled.size, prior: priorRequests.size, pendingResponses: pendingResponses.size }) };
}

module.exports = { appendExact, buildPrompt, createA3UEBridge, defaultCompletion, readModelContent };
