"use strict";

/* NeroAI BECTI bridge: NeroBECTI_out (written by nero-runtime.sqf) -> model ->
 * NeroBECTI_in. Shares neroai3.config.json (transport.iniFolder, lmStudio) with
 * the Warlords bridge but never reads or writes the NeroWL_* databases.
 * Optional config block:
 *   "becti": { "outboxDb": "NeroBECTI_out", "inboxDb": "NeroBECTI_in",
 *              "lm": { ...lmStudio overrides... }, "sides": { "WEST": {...}, "EAST": {...} },
 *              "settings": { "aggression": "balanced", "support": { "artillery": true, "air": true, "missiles": true },
 *                            "lossAlertShare": 0.25, "lossAlertMinimum": 4, "approachDistance": 2500, "contactAgeLimit": 120,
 *                            "doctrine": { "common": "...", "WEST": "...", "EAST": "..." } } } }
 * "settings" may also be overridden per side under sides.WEST.settings / sides.EAST.settings.
 * Two-tier mode (becti-tiers.js): "tiers": { "strategic": { "lm": {...} }, "tactical": { "lm": {...} }, "everySeconds": 300 }. */

const fs = require("node:fs");
const path = require("node:path");
const { appendEntry, dbPath } = require("./server");
const { parseIniEntries } = require("./protocol");
const { requestJson, isReasoningModel, isOpenAiEndpoint } = require("./lm-studio");
const { buildMessages, buildResponseSchema, validateDirectives, resolveSettings, snapshotFields, deriveAlerts, WIRE_VERSION } = require("./becti-protocol");
const { createMemory } = require("./becti-memory");
const { tiersConfig, chooseTier, chooseProfile, profileChain, otherTier, createTierState } = require("./becti-tiers");
const { findOpencodeCli, flattenMessages, runOpencode, SCHEMA_HINT } = require("./becti-opencode");
const { findAntigravityCli, runAntigravity } = require("./becti-antigravity");

/* The Control Center launcher sets NEROAI_BECTI_INI_FOLDER to the db folder of
 * the INIDBI2 copy that Arma loads, which wins over transport.iniFolder. */
function loadBectiConfig(configPath, env = process.env) {
  const config = JSON.parse(fs.readFileSync(configPath, "utf8").replace(/^﻿/, ""));
  if (!config.lmStudio || !config.lmStudio.model || !config.lmStudio.baseUrl) throw new Error("Configuration lacks lmStudio.baseUrl/model");
  config.transport = { ...(config.transport || {}) };
  if (env.NEROAI_BECTI_INI_FOLDER) config.transport.iniFolder = env.NEROAI_BECTI_INI_FOLDER;
  if (!config.transport.iniFolder || /REPLACE_WITH_YOUR/i.test(config.transport.iniFolder)) throw new Error("Set transport.iniFolder to the INIDBI2 db folder");
  return config;
}

function bectiTransport(config) {
  const b = config.becti || {};
  return { outboxDb: b.outboxDb || "NeroBECTI_out", inboxDb: b.inboxDb || "NeroBECTI_in", maxPending: Number(config.transport.maxPending) || 2 };
}

function sideProfile(config, side) {
  const b = config.becti || {};
  const { settings, ...overrides } = (b.sides && b.sides[side]) || {};
  return { ...config.lmStudio, ...(b.lm || {}), ...overrides };
}

/* Model for one tier: the side profile with the tier's own lm block on top. With fallback=true the other tier's
 * model is used for the same task (the tier decides the task, the profile decides the model). */
function tierProfile(config, side, tier, fallback = false) {
  const base = sideProfile(config, side);
  const tiers = tiersConfig(config);
  if (!tiers || !tier) return base;
  const use = fallback ? otherTier(tier) : tier;
  return { ...base, ...(tiers[use].lm || {}) };
}

/* The ordered model profiles to try for one request, each merged over the side's base profile.
 * profile is "strategic", "urgent" or "tactical" (see becti-tiers.js profileChain). */
function profileAttempts(config, side, profile) {
  const tiers = tiersConfig(config);
  const base = sideProfile(config, side);
  if (!tiers) return [{ label: "single", profile: base }];
  return profileChain(tiers, profile).map(({ tier, lm }) => ({ label: tier + ":" + (lm.model || base.model), profile: { ...base, ...lm } }));
}

/* Operator settings: global block, then the side's own block on top (support flags and doctrine merge). */
function sideSettings(config, side) {
  const b = config.becti || {};
  const own = (b.sides && b.sides[side] && b.sides[side].settings) || {};
  const global = b.settings || {};
  return resolveSettings({ ...global, ...own, support: { ...(global.support || {}), ...(own.support || {}) }, doctrine: { ...(global.doctrine || {}), ...(own.doctrine || {}) } });
}

function buildPayload(profile, side, snapshot, settings = resolveSettings({}), memory = null, tier = null, context = null) {
  const payload = { model: profile.model, messages: buildMessages(snapshot, side, settings, memory, tier, context), stream: false };
  if (isOpenAiEndpoint(profile)) payload.prompt_cache_key = `neroai-becti-${side}${tier ? "-" + tier : ""}`;
  if (isReasoningModel(profile.model)) {
    payload.max_completion_tokens = profile.maxTokens;
    if (Number(profile.temperature) === 1) payload.temperature = 1;
  } else {
    payload.max_tokens = profile.maxTokens;
    payload.temperature = profile.temperature;
  }
  if (typeof profile.reasoningEffort === "string" && profile.reasoningEffort.trim()) payload.reasoning_effort = profile.reasoningEffort.trim();
  if (profile.structuredOutput !== false) payload.response_format = { type: "json_schema", json_schema: buildResponseSchema(tier) };
  /* Server-specific switches, e.g. {"chat_template_kwargs":{"enable_thinking":false}} for a local Qwen whose
   * hidden reasoning would otherwise eat the token budget. The request itself cannot be overridden. */
  if (profile.extraBody && typeof profile.extraBody === "object" && !Array.isArray(profile.extraBody)) {
    for (const [key, value] of Object.entries(profile.extraBody)) if (!["model", "messages", "stream", "response_format"].includes(key)) payload[key] = value;
  }
  return payload;
}

async function complete(config, side, snapshot, log, memory = null, options = {}) {
  const tier = (options && options.tier) || null;
  const profile = { ...((options && options.profile) || tierProfile(config, side, tier, !!(options && options.fallback))) };
  if (options && Number.isFinite(options.timeoutMs)) profile.timeoutMs = Math.min(options.timeoutMs, Number.isFinite(profile.timeoutMs) ? profile.timeoutMs : options.timeoutMs);
  if (profile.provider === "opencode") {
    /* OpenCode free models answer only through the OpenCode client: run it as an isolated child process. */
    const messages = buildMessages(snapshot, side, sideSettings(config, side), memory, tier, options && options.context);
    return runOpencode({ cli: profile.cli || findOpencodeCli(), cliArgs: profile.cliArgs, model: profile.model, prompt: flattenMessages(messages, SCHEMA_HINT), timeoutMs: profile.timeoutMs || 60000, home: profile.home });
  }
  if (profile.provider === "antigravity") {
    const messages = buildMessages(snapshot, side, sideSettings(config, side), memory, tier, options && options.context);
    return runAntigravity({ cli: profile.cli || findAntigravityCli(), model: profile.model, effort: profile.effort, prompt: flattenMessages(messages, SCHEMA_HINT), timeoutMs: profile.timeoutMs || 60000 });
  }
  const endpoint = `${String(profile.baseUrl).replace(/\/+$/, "")}/chat/completions`;
  const response = await requestJson(endpoint, { Authorization: `Bearer ${profile.apiKey || "lm-studio"}` }, buildPayload(profile, side, snapshot, sideSettings(config, side), memory, tier, options && options.context), profile.timeoutMs);
  const content = response && response.choices && response.choices[0] && response.choices[0].message && response.choices[0].message.content;
  if (typeof content !== "string") {
    const choice = response && response.choices && response.choices[0];
    const thinking = choice && choice.message && choice.message.reasoning_content;
    throw new Error(thinking ? "Model spent its whole token budget thinking (finish_reason=" + (choice.finish_reason || "?") + "); disable thinking with becti.lm.extraBody or raise maxTokens" : "Model reply has no message content");
  }
  return content;
}

function validateRequest(id, envelope) {
  if (!Array.isArray(envelope) || envelope[0] !== "request" || !Array.isArray(envelope[1])) return null;
  const [version, requestId, side, snapshot] = envelope[1];
  if (version !== WIRE_VERSION || requestId !== id || !["WEST", "EAST"].includes(side) || !Array.isArray(snapshot)) return null;
  return { id, side, snapshot };
}

function createBectiBridge({ config, completion = complete, log = () => {}, writeResponse = appendEntry }) {
  const transport = bectiTransport(config);
  const handled = new Set();
  const queued = new Set();
  const pendingResponses = new Map();
  const requestDeadlines = new Map();
  const memories = new Map();
  /* One memory per side, sized by that side's settings (memoryCycles). */
  const memoryFor = side => { const cycles = sideSettings(config, side).memoryCycles; let m = memories.get(side); if (!m || m.cycles !== cycles) { m = { cycles, store: createMemory({ cycles }) }; memories.set(side, m); } return m.store; };
  const tiers = tiersConfig(config);
  const tierState = createTierState();
  /* SQF drops a request after 120 s; leave a little room to serialize/write the response. */
  const DEADLINE_MS = 110000, RESPONSE_WRITE_RESERVE_MS = 2000, MIN_ATTEMPT_MS = 5000;
  let active = 0;

  async function readOutbox() {
    try { return parseIniEntries(await fs.promises.readFile(dbPath(config, transport.outboxDb), "utf8"), transport.outboxDb, (id, error) => log("Unreadable outbox entry", `${id}: ${error.message}`)); } catch (error) { if (error.code !== "ENOENT") throw error; return new Map(); }
  }

  /* Requests already present at start belong to an earlier game or bridge; Arma
   * times them out after 120 s and asks again with a fresh snapshot. */
  async function skipStaleOutbox() {
    let skipped = 0;
    for (const id of (await readOutbox()).keys()) if (!handled.has(id)) { handled.add(id); skipped++; }
    if (skipped) log("Stale outbox skipped", `${skipped} request(s)`);
    return skipped;
  }

  async function processRequest(request) {
    active++;
    try {
      const now = Date.now();
      const deadline = requestDeadlines.get(request.id) || now + DEADLINE_MS;
      requestDeadlines.set(request.id, deadline);
      let pending = pendingResponses.get(request.id);
      if (pending && Date.now() >= pending.deadline) {
        pendingResponses.delete(request.id);
        requestDeadlines.delete(request.id);
        handled.add(request.id);
        log("Response expired", request.id + " was not written before Arma's request deadline");
        return;
      }
      let tier = pending && pending.tier;
      let result = pending && pending.result;
      if (!pending) {
      const began = Date.now();
      const fields = snapshotFields(request.snapshot);
      const reasons = (Array.isArray(fields.trigger) ? fields.trigger : []).filter(x => typeof x === "string");
      const memory = memoryFor(request.side);
      // Snapshot memory epoch/order when this async request starts, so a slower
      // completion cannot repopulate memory after a newer game has begun.
      const memoryRequest = memory.begin(request.side, request.snapshot);
      tier = null;
      let context = null;
      if (tiers) {
        tierState.touch(request.side, Number(fields.time));
        tier = chooseTier({ tiers, reasons, now: began, lastStrategicAt: tierState.lastStrategicAt(request.side), lastStrategicFailureAt: tierState.lastStrategicFailureAt(request.side) });
        context = tier === "tactical" ? { strategicPlan: memory.lastOf(request.side, "strategic", request.snapshot) } : { tactical: memory.tacticalSince(request.side, request.snapshot) };
        if (context.strategicPlan === null) delete context.strategicPlan;
        if (context.tactical && context.tactical.length === 0) delete context.tactical;
      }
      const settings = sideSettings(config, request.side);
      result = { ok: false, summary: "", directives: [] };
      /* The task tier decides the prompt and rules; the profile decides which model answers. */
      const profileName = tier ? chooseProfile({ task: tier, tiers, reasons, alerts: deriveAlerts(request.snapshot, settings) }) : null;
      const chain = tier ? profileAttempts(config, request.side, profileName) : [null];
      for (let index = 0; index < chain.length; index++) {
        const fallback = index > 0, attempt = chain[index];
        const left = DEADLINE_MS - (Date.now() - began);
        if (left < MIN_ATTEMPT_MS) { if (fallback) log("Fallback skipped", request.id + ": less than " + MIN_ATTEMPT_MS + " ms remain before Arma's deadline"); break; }
        const label = attempt ? attempt.label : "";
        try {
          const attemptsLeft = chain.length - index;
          const reserve = RESPONSE_WRITE_RESERVE_MS + Math.max(0, attemptsLeft - 1) * MIN_ATTEMPT_MS;
          const configuredTimeout = attempt && Number.isFinite(attempt.profile.timeoutMs) ? attempt.profile.timeoutMs : left;
          const timeoutMs = Math.min(left, configuredTimeout, Math.max(MIN_ATTEMPT_MS, left - reserve));
          const options = tier ? { tier, fallback, context, profile: attempt.profile, timeoutMs: Math.min(left, timeoutMs) } : undefined;
          const model = tier ? attempt.profile.model : sideProfile(config, request.side).model;
          const raw = await completion(config, request.side, request.snapshot, log, memoryRequest.memory, options);
          const checked = validateDirectives(raw, request.snapshot, settings, tier ? { tier, live: tierState.live(request.side, Date.now()) } : undefined);
          log("Model reply", request.id + (tier ? " [" + tier + (profileName !== tier ? "/" + profileName : "") + (fallback ? " fallback" : "") + " " + model + "]" : "") + ": " + String(raw).slice(0, 4000));
          if (!checked.ok) throw new Error("reply is not a valid directive object");
          result = checked;
          memory.recordFor(request.side, request.snapshot, result, tier || "single", memoryRequest.token);
          if (tier === "strategic") tierState.noteStrategic(request.side, Date.now(), result.directives);
          break;
        } catch (error) {
          log("Bridge/model failure", request.id + (tier ? " [" + tier + (profileName !== tier ? "/" + profileName : "") + (fallback ? " fallback" : "") + " " + label + "]" : "") + ": " + (error.message || String(error)));
        }
      }
      if (tier === "strategic" && !result.ok) tierState.noteStrategicFailure(request.side, Date.now());
      }
      // Cache the single model result before touching the INIDBI2 inbox. If that
      // write fails, a later poll retries these exact bytes without re-asking
      // the LLM or recording a second memory cycle.
      if (Date.now() >= deadline) {
        requestDeadlines.delete(request.id);
        handled.add(request.id);
        log("Response expired", request.id + " exceeded Arma's request deadline");
        return;
      }
      pending = pending || { result, tier, deadline };
      pendingResponses.set(request.id, pending);
      /* ok=false keeps the side on whatever it already has; directives expire on their own. */
      await writeResponse(dbPath(config, transport.inboxDb), transport.inboxDb, request.id, ["directives", [result.ok, request.id, request.side, result.summary, result.directives]]);
      pendingResponses.delete(request.id);
      requestDeadlines.delete(request.id);
      handled.add(request.id);
      log("Wrote directives", request.id + " " + request.side + (tier ? " [" + tier + "]" : "") + ": " + (result.directives.map(d => d.filter(x => x !== "" && x !== 0).join(":")).join(", ") || "none"));
    } finally {
      queued.delete(request.id);
      active--;
    }
  }

  async function pollOnce() {
    let started = 0;
    for (const [id, envelope] of await readOutbox()) {
      if (handled.has(id) || queued.has(id) || active >= transport.maxPending) continue;
      const request = validateRequest(id, envelope);
      if (!request) { log("Dropped malformed outbox entry", id); handled.add(id); continue; }
      if (!requestDeadlines.has(id)) requestDeadlines.set(id, Date.now() + DEADLINE_MS);
      queued.add(id);
      started++;
      void processRequest(request).catch(error => log("Response write failure", error.stack || error.message || String(error)));
    }
    return started;
  }

  return { pollOnce, processRequest, skipStaleOutbox, handled, pendingResponses };
}

async function main() {
  const configPath = process.env.NEROAI3_CONFIG || path.join(__dirname, "neroai3.config.json");
  const config = loadBectiConfig(configPath);
  const transport = bectiTransport(config);
  const log = (title, detail = "") => console.log(`[${new Date().toISOString()}] ${title}${detail ? `\n  ${detail}` : ""}`);
  const bridge = createBectiBridge({ config, log });
  log("NeroAI BECTI bridge started", `outbox=${dbPath(config, transport.outboxDb)} inbox=${dbPath(config, transport.inboxDb)} WEST=${sideProfile(config, "WEST").model} EAST=${sideProfile(config, "EAST").model}`);
  await bridge.skipStaleOutbox();
  let polling = false;
  setInterval(async () => {
    if (polling) return;
    polling = true;
    try { await bridge.pollOnce(); } catch (error) { log("Polling error", error.stack || error.message || String(error)); } finally { polling = false; }
  }, Math.max(250, Number(config.transport.pollMs) || 500));
}

if (require.main === module) main().catch(error => { console.error(error.stack || error.message); process.exitCode = 1; });

module.exports = { createBectiBridge, validateRequest, buildPayload, sideProfile, tierProfile, profileAttempts, sideSettings, bectiTransport, complete, loadBectiConfig };
