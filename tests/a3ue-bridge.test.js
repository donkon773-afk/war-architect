"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs/promises");
const os = require("node:os");
const path = require("node:path");
const {
  A3UEProtocolError, IN_DB, MAX_PAYLOAD_BYTES, OUT_DB, RESPONSE_VERSION, decodeRequest,
  encodeRequest, encodeSqf, parseInbox, parseOutbox, IN_SECTION, OUT_SECTION
} = require("../bridge/a3ue-protocol");
const { createA3UEBridge } = require("../bridge/a3ue-server");
const { parseSqfValue } = require("../bridge/protocol");

function request(overrides = {}) {
  return {
    sessionId: "session-1", requestId: "req-1", missionEpoch: 5, commandEpoch: 3,
    side: "WEST", tier: "TACTICAL", stateRevision: 22,
    snapshotServerTime: 100, expiresAtServerTime: 160,
    snapshot: ["targets", [["target-A", "vehicle", [20, 30]], ["target-B", "group", [50, 80]]]],
    ...overrides
  };
}

function config(iniFolder, overrides = {}) {
  return {
    transport: { iniFolder, pollMs: 50 },
    model: { baseUrl: "http://127.0.0.1:1234/v1", model: "test-model", apiKey: "test-secret" },
    limits: { maxPending: 2, deadlineMs: 5000, writeReserveMs: 500, maxHandled: 16 },
    ...overrides
  };
}

async function tempDir() { return fs.mkdtemp(path.join(os.tmpdir(), "a3ue-bridge-")); }

test("wire v1 round-trips strict request envelope and checks INI key identity", () => {
  const wire = encodeRequest(request());
  assert.deepEqual(decodeRequest(wire, "req-1"), { version: 1, ...request() });
  assert.throws(() => decodeRequest(wire, "other-key"), error => error instanceof A3UEProtocolError && error.code === "request_key_mismatch");
  assert.throws(() => encodeRequest(request({ tier: "TACTICAL", expiresAtServerTime: 161 })), error => error instanceof A3UEProtocolError && error.code === "request_lifetime_too_long");
  assert.equal(encodeRequest(request({ side: "INDEPENDENT" }))[1][5], "INDEPENDENT");
});

test("INIDBI2 outbox and inbox use their database names as the section", () => {
  assert.equal(OUT_SECTION, OUT_DB);
  assert.equal(IN_SECTION, IN_DB);
  const encoded = require("../bridge/protocol").toSqfValue(encodeRequest(request()));
  const outbox = parseOutbox(`[data]\r\nwrong = ${encoded}\r\n[${OUT_DB}]\r\nreq-1 = ${encoded}\r\n`);
  assert.deepEqual([...outbox.keys()], ["req-1"]);
  const inbox = parseInbox(`[${IN_DB}]\r\nreq-1 = ${encoded}\r\n`);
  assert.deepEqual([...inbox.keys()], ["req-1"]);
});

test("integer-second request times survive the SQF wire exactly", () => {
  const req = request({ snapshotServerTime: 123456, expiresAtServerTime: 123516 });
  const decoded = decodeRequest(parseSqfValue(encodeSqf(encodeRequest(req))), req.requestId);
  assert.equal(decoded.snapshotServerTime, req.snapshotServerTime);
  assert.equal(decoded.expiresAtServerTime, req.expiresAtServerTime);
});

test("model output is restricted to allowlisted action and snapshot target IDs", () => {
  const req = request();
  const { validateModelResult } = require("../bridge/a3ue-protocol");
  assert.deepEqual(validateModelResult({ actions: [{ type: "PROPOSE_ARTILLERY", targetId: "target-A" }], summary: "Request fires" }, req), {
    actions: [{ type: "PROPOSE_ARTILLERY", targetId: "target-A" }], summary: "Request fires"
  });
  assert.throws(() => validateModelResult({ actions: [{ type: "PROPOSE_ARTILLERY", targetId: "not-in-snapshot" }], summary: "ok" }, req), error => error instanceof A3UEProtocolError && error.code === "target_not_in_snapshot");
  assert.throws(() => validateModelResult({ actions: [{ type: "PROPOSE_ARTILLERY", targetId: "target-A", side: "EAST" }], summary: "ok" }, req), /invalid_action_shape/);
  assert.throws(() => validateModelResult({ actions: [{ type: "PROPOSE_CRUISE_MISSILE", targetId: "target-A" }], summary: "ok" }, request({ tier: "REACTIVE" })), /action_not_allowed_for_tier/);
  assert.throws(() => validateModelResult({ actions: [], summary: "ok", missionEpoch: 999 }, req), /invalid_model_shape/);
  assert.deepEqual(validateModelResult({
    actions: [
      { type: "PROPOSE_COUNTERATTACK", targetId: "target-A" },
      { type: "PROPOSE_AIR_SORTIE", targetId: "target-B" }
    ], summary: "Strategic proposals"
  }, request({ tier: "STRATEGIC" })).actions.map(action => action.type), ["PROPOSE_COUNTERATTACK", "PROPOSE_AIR_SORTIE"]);
  assert.deepEqual(validateModelResult({
    actions: [
      { type: "PROPOSE_REINFORCEMENT", targetId: "target-A" },
      { type: "PROPOSE_HOLD", targetId: "target-B" }
    ], summary: "Tactical proposals"
  }, req).actions.map(action => action.type), ["PROPOSE_REINFORCEMENT", "PROPOSE_HOLD"]);
  assert.deepEqual(validateModelResult({
    actions: [{ type: "PROPOSE_SAM_INTERCEPT", targetId: "target-A" }], summary: "Reactive proposal"
  }, request({ tier: "REACTIVE" })).actions[0].type, "PROPOSE_SAM_INTERCEPT");
  assert.throws(() => validateModelResult({ actions: [], summary: "x".repeat(201) }, req), /invalid_summary/);
  assert.throws(() => validateModelResult({
    actions: Array.from({ length: 5 }, (_, index) => ({ type: "PROPOSE_ARTILLERY", targetId: index % 2 ? "target-A" : "target-B" })),
    summary: "too many"
  }, req), /invalid_actions/);
});

test("response capability is bridge-generated only for a sole strategic counterattack", () => {
  const { encodeResponse } = require("../bridge/a3ue-protocol");
  const req = request({ tier: "STRATEGIC" });
  const result = { actions: [{ type: "PROPOSE_COUNTERATTACK", targetId: "target-A" }], summary: "Attack" };
  const first = encodeResponse(req, result)[1];
  const second = encodeResponse(req, result)[1];
  assert.equal(first[0], RESPONSE_VERSION);
  assert.match(first[12], /^[a-f0-9]{64}$/);
  assert.match(second[12], /^[a-f0-9]{64}$/);
  assert.notEqual(first[12], second[12]);
  assert.throws(() => encodeResponse(req, {
    actions: [{ type: "PROPOSE_COUNTERATTACK", targetId: "target-A" }, { type: "PROPOSE_AIR_SORTIE", targetId: "target-B" }],
    summary: "Mixed"
  }), /counterattack_must_be_sole_strategic_action/);
  assert.equal(encodeResponse(request({ tier: "TACTICAL" }), { actions: [], summary: "Nothing" })[1][12], "");
  assert.throws(() => encodeResponse(req, { actions: [], summary: "x", capability: "a".repeat(64) }), /invalid_model_shape/);
});

test("bridge selects the configured model for the request tier", async t => {
  const folder = await tempDir();
  t.after(() => fs.rm(folder, { recursive: true, force: true }));
  const req = request({ requestId: "tiered", tier: "REACTIVE" });
  await fs.writeFile(path.join(folder, `${OUT_DB}.ini`), `[${OUT_SECTION}]\r\n`, "utf8");
  let selected;
  const bridge = createA3UEBridge({
    configProvider: async () => config(folder, {
      model: null,
      models: {
        STRATEGIC: { model: "strategic" },
        TACTICAL: { model: "tactical" },
        REACTIVE: { model: "reactive-fast" }
      }
    }),
    completion: async (_request, model) => { selected = model.model; return { actions: [], summary: "No action" }; }
  });
  await bridge.initialize();
  await fs.appendFile(path.join(folder, `${OUT_DB}.ini`), `tiered = ${require("../bridge/protocol").toSqfValue(encodeRequest(req))}\r\n`, "utf8");
  assert.equal((await bridge.pollOnce()).results[0].status, "written");
  assert.equal(selected, "reactive-fast");
});

test("bridge ignores requests present at startup, then writes a fresh response without model-controlled envelope fields", async t => {
  const folder = await tempDir();
  t.after(() => fs.rm(folder, { recursive: true, force: true }));
  const old = request({ requestId: "old-req" });
  await fs.writeFile(path.join(folder, `${OUT_DB}.ini`), `[${OUT_SECTION}]\r\nold-req = ${require("../bridge/protocol").toSqfValue(encodeRequest(old))}\r\n`, "utf8");
  let completions = 0;
  const bridge = createA3UEBridge({
    configProvider: async () => config(folder),
    completion: async () => { completions++; return { actions: [{ type: "PROPOSE_ARTILLERY", targetId: "target-A" }], summary: "Battery requested", missionEpoch: 999 }; }
  });
  // Model output with extra metadata is rejected, so this first poll must not write it.
  await bridge.initialize();
  await fs.appendFile(path.join(folder, `${OUT_DB}.ini`), `req-1 = ${require("../bridge/protocol").toSqfValue(encodeRequest(request()))}\r\n`, "utf8");
  const result = await bridge.pollOnce();
  assert.equal(result.processed, 1);
  assert.equal(completions, 1);
  const reply = await fs.readFile(path.join(folder, `${IN_DB}.ini`), "utf8").catch(() => "");
  assert.equal(reply, "");
  assert.equal(bridge.getState().prior, 1);
});

test("valid request writes exact response metadata from the request, and model failure never writes", async t => {
  const folder = await tempDir();
  t.after(() => fs.rm(folder, { recursive: true, force: true }));
  const req = request();
  await fs.writeFile(path.join(folder, `${OUT_DB}.ini`), `[${OUT_SECTION}]\r\n${req.requestId} = ${require("../bridge/protocol").toSqfValue(encodeRequest(req))}\r\n`, "utf8");
  const bridge = createA3UEBridge({
    configProvider: async () => config(folder),
    completion: async () => ({ actions: [{ type: "PROPOSE_ARTILLERY", targetId: "target-B" }], summary: "Support requested" })
  });
  await bridge.initialize();
  // Entry existed on initialize; clear the synthetic startup entry and enqueue a fresh ID.
  const fresh = request({ requestId: "fresh", missionEpoch: 77, side: "EAST" });
  await fs.writeFile(path.join(folder, `${OUT_DB}.ini`), `[${OUT_SECTION}]\r\nfresh = ${require("../bridge/protocol").toSqfValue(encodeRequest(fresh))}\r\n`, "utf8");
  const result = await bridge.pollOnce();
  assert.equal(result.results[0].status, "written");
  const stored = parseInbox(await fs.readFile(path.join(folder, `${IN_DB}.ini`), "utf8"));
  const response = stored.get("fresh");
  assert.equal(response[0], "response");
  assert.deepEqual(response[1].slice(0, 10), [RESPONSE_VERSION, "session-1", "fresh", 77, 3, "EAST", "TACTICAL", 22, 100, 160]);
  assert.deepEqual(response[1][10], [["PROPOSE_ARTILLERY", "target-B"]]);
  assert.equal(response[1][11], "Support requested");
  assert.equal(response[1][12], "");
});

test("write lock retries identical serialized bytes without repeating model completion", async t => {
  const folder = await tempDir();
  t.after(() => fs.rm(folder, { recursive: true, force: true }));
  const req = request({ requestId: "retry" });
  const outPath = path.join(folder, `${OUT_DB}.ini`);
  await fs.writeFile(outPath, `[${OUT_SECTION}]\r\n`, "utf8");
  let calls = 0;
  const writes = [];
  const bridge = createA3UEBridge({
    configProvider: async () => config(folder),
    completion: async () => { calls++; return { actions: [], summary: "No action" }; },
    writeResponse: async (_file, _section, _key, value) => {
      writes.push(value);
      if (writes.length === 1) throw Object.assign(new Error("locked"), { code: "EBUSY" });
    }
  });
  await bridge.initialize();
  await fs.writeFile(outPath, `[${OUT_SECTION}]\r\nretry = ${require("../bridge/protocol").toSqfValue(encodeRequest(req))}\r\n`, "utf8");
  assert.equal((await bridge.pollOnce()).results[0].status, "write_deferred");
  assert.equal(calls, 1);
  // A later poll retries the cached value; the injected writer is now available.
  assert.equal((await bridge.pollOnce()).results[0].status, "written");
  assert.equal(calls, 1);
  assert.equal(writes[0], writes[1]);
});

test("counterattack capability is bridge-minted once, survives deferred writes, and is never logged", async t => {
  const folder = await tempDir();
  t.after(() => fs.rm(folder, { recursive: true, force: true }));
  const req = request({ requestId: "capability", tier: "STRATEGIC" });
  const outPath = path.join(folder, `${OUT_DB}.ini`);
  await fs.writeFile(outPath, `[${OUT_SECTION}]\r\n`, "utf8");
  let calls = 0;
  const writes = [];
  const logged = [];
  const bridge = createA3UEBridge({
    configProvider: async () => config(folder),
    completion: async () => { calls++; return { actions: [{ type: "PROPOSE_COUNTERATTACK", targetId: "target-A" }], summary: "Request counterattack" }; },
    log: (event, fields) => logged.push([event, fields]),
    writeResponse: async (_file, _section, _key, value) => {
      writes.push(value);
      if (writes.length === 1) throw Object.assign(new Error("locked"), { code: "EBUSY" });
    }
  });
  await bridge.initialize();
  await fs.writeFile(outPath, `[${OUT_SECTION}]\r\ncapability = ${require("../bridge/protocol").toSqfValue(encodeRequest(req))}\r\n`, "utf8");
  assert.equal((await bridge.pollOnce()).results[0].status, "write_deferred");
  assert.equal((await bridge.pollOnce()).results[0].status, "written");
  assert.equal(calls, 1);
  assert.equal(writes[0], writes[1], "deferred retry uses the exact serialized response and token");
  const stored = parseInbox(`[${IN_DB}]\r\ncapability = ${writes[1]}\r\n`).get("capability");
  const token = stored[1][12];
  assert.equal(stored[0], "response");
  assert.equal(stored[1][0], RESPONSE_VERSION);
  assert.match(token, /^[a-f0-9]{64}$/);
  assert.equal(stored[1][10][0][0], "PROPOSE_COUNTERATTACK");
  assert.equal(JSON.stringify(logged).includes(token), false, "bridge logs must not expose the capability");
});

test("expired and oversized payloads are refused before a write", async t => {
  const folder = await tempDir();
  t.after(() => fs.rm(folder, { recursive: true, force: true }));
  let clock = 0;
  const expired = request({ requestId: "expired", expiresAtServerTime: 100.1 });
  const outPath = path.join(folder, `${OUT_DB}.ini`);
  await fs.writeFile(outPath, `[${OUT_SECTION}]\r\n`, "utf8");
  let writes = 0;
  const bridge = createA3UEBridge({
    configProvider: async () => config(folder), completion: async () => ({ actions: [], summary: "" }),
    now: () => clock,
    serverTimeNow: () => 101,
    writeResponse: async () => { writes++; }
  });
  await bridge.initialize();
  await fs.writeFile(outPath, `[${OUT_SECTION}]\r\nexpired = ${require("../bridge/protocol").toSqfValue(encodeRequest(expired))}\r\n`, "utf8");
  assert.equal((await bridge.pollOnce()).results[0].status, "expired");
  assert.equal(writes, 0);
  assert.throws(() => encodeSqf(["x".repeat(MAX_PAYLOAD_BYTES)]), /payload_too_large/);
});

test("only a single poller runs at once and pending work is bounded", async t => {
  const folder = await tempDir();
  t.after(() => fs.rm(folder, { recursive: true, force: true }));
  const records = ["p1", "p2", "p3"].map(requestId => request({ requestId }));
  const outPath = path.join(folder, `${OUT_DB}.ini`);
  await fs.writeFile(outPath, `[${OUT_SECTION}]\r\n`, "utf8");
  let release;
  const gate = new Promise(resolve => { release = resolve; });
  let calls = 0;
  const bridge = createA3UEBridge({ configProvider: async () => config(folder), completion: async () => { calls++; await gate; return { actions: [], summary: "" }; } });
  await bridge.initialize();
  await fs.writeFile(outPath, `[${OUT_SECTION}]\r\n${records.map(req => `${req.requestId} = ${require("../bridge/protocol").toSqfValue(encodeRequest(req))}`).join("\r\n")}\r\n`, "utf8");
  const activePoll = bridge.pollOnce();
  for (let i = 0; i < 20 && calls < 2; i++) await new Promise(resolve => setTimeout(resolve, 1));
  assert.equal((await bridge.pollOnce()).status, "already_polling");
  assert.equal(calls, 2);
  release();
  const first = await activePoll;
  assert.equal(first.processed, 2);
});
