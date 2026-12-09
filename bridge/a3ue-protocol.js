"use strict";

const { randomBytes } = require("node:crypto");
const { toSqfValue, parseIniEntries } = require("./protocol");

const WIRE_VERSION = 1;
const RESPONSE_VERSION = 2;
const OUT_DB = "WA_A3UE_out";
const IN_DB = "WA_A3UE_in";
const OUT_SECTION = OUT_DB;
const IN_SECTION = IN_DB;
const MAX_PAYLOAD_BYTES = 7900;
const SIDES = new Set(["WEST", "EAST", "INDEPENDENT"]);
const TIERS = new Set(["STRATEGIC", "TACTICAL", "REACTIVE"]);
const ACTIONS_BY_TIER = Object.freeze({
  STRATEGIC: new Set(["PRIORITIZE_TARGET", "AVOID_TARGET", "PROPOSE_CRUISE_MISSILE", "PROPOSE_AIR_SORTIE", "PROPOSE_COUNTERATTACK"]),
  TACTICAL: new Set(["PRIORITIZE_TARGET", "AVOID_TARGET", "PROPOSE_ARTILLERY", "PROPOSE_CRUISE_MISSILE", "PROPOSE_SAM_INTERCEPT", "PROPOSE_REINFORCEMENT", "PROPOSE_HOLD"]),
  REACTIVE: new Set(["PROPOSE_ARTILLERY", "PROPOSE_SAM_INTERCEPT", "PROPOSE_REINFORCEMENT", "PROPOSE_HOLD"])
});
const IDENTIFIER = /^[A-Za-z0-9_.:-]{1,96}$/;

class A3UEProtocolError extends Error {
  constructor(code) { super(code); this.name = "A3UEProtocolError"; this.code = code; }
}

function fail(code) { throw new A3UEProtocolError(code); }
function safeIdentifier(value) { return typeof value === "string" && IDENTIFIER.test(value); }
function validEpoch(value) { return Number.isSafeInteger(value) && value >= 0; }
function validTime(value) { return typeof value === "number" && Number.isFinite(value) && value >= 0; }
function byteLength(value) { return Buffer.byteLength(value, "utf8"); }

function validateSnapshot(snapshot) {
  if (!Array.isArray(snapshot) || snapshot.length > 5000) fail("invalid_snapshot");
  // Snapshot is an alternating primitive-array key/value list. This avoids
  // relying on INIDBI2 hashmap/object behavior and gives target evidence one
  // canonical location: ["targets", [[targetId, ...], ...]].
  if (snapshot.length % 2 !== 0) fail("invalid_snapshot_shape");
  const keys = new Set();
  for (let i = 0; i < snapshot.length; i += 2) {
    if (typeof snapshot[i] !== "string" || !/^[A-Za-z][A-Za-z0-9_]{0,47}$/.test(snapshot[i]) || keys.has(snapshot[i])) fail("invalid_snapshot_key");
    keys.add(snapshot[i]);
    if (!isWireValue(snapshot[i + 1], 0)) fail("invalid_snapshot_value");
  }
  const records = snapshotField(snapshot, "targets");
  if (records !== undefined) {
    if (!Array.isArray(records) || records.length > 1024) fail("invalid_targets");
    const ids = new Set();
    for (const record of records) {
      if (!Array.isArray(record) || record.length < 1 || !safeIdentifier(record[0]) || ids.has(record[0])) fail("invalid_target_record");
      ids.add(record[0]);
    }
  }
}

function isWireValue(value, depth) {
  if (depth > 12) return false;
  if (Array.isArray(value)) return value.length <= 5000 && value.every(item => isWireValue(item, depth + 1));
  if (typeof value === "string") return !/[\u0000-\u001f\u007f|]/.test(value) && value.length <= 4096;
  return typeof value === "boolean" || (typeof value === "number" && Number.isFinite(value));
}

function snapshotField(snapshot, key) {
  for (let i = 0; i < snapshot.length; i += 2) if (snapshot[i] === key) return snapshot[i + 1];
  return undefined;
}

function targetIdsFromSnapshot(snapshot) {
  const records = snapshotField(snapshot, "targets");
  if (!Array.isArray(records)) return new Set();
  return new Set(records.map(record => record[0]));
}

function validateEnvelopeFields(fields) {
  if (!Array.isArray(fields) || fields.length !== 11 || fields[0] !== WIRE_VERSION) fail("invalid_wire_fields");
  const [version, sessionId, requestId, missionEpoch, commandEpoch, side, tier, stateRevision, snapshotServerTime, expiresAtServerTime, snapshot] = fields;
  if (version !== WIRE_VERSION || !safeIdentifier(sessionId) || !safeIdentifier(requestId)) fail("invalid_identifiers");
  if (!validEpoch(missionEpoch) || !validEpoch(commandEpoch) || !validEpoch(stateRevision)) fail("invalid_epochs");
  if (!SIDES.has(side) || !TIERS.has(tier)) fail("invalid_side_or_tier");
  if (!validTime(snapshotServerTime) || !validTime(expiresAtServerTime) || expiresAtServerTime <= snapshotServerTime) fail("invalid_expiry");
  const maxLifetimeSeconds = tier === "STRATEGIC" ? 300 : 60;
  if (expiresAtServerTime - snapshotServerTime > maxLifetimeSeconds) fail("request_lifetime_too_long");
  validateSnapshot(snapshot);
  return { version, sessionId, requestId, missionEpoch, commandEpoch, side, tier, stateRevision, snapshotServerTime, expiresAtServerTime, snapshot };
}

function decodeRequest(value, key) {
  if (byteLength(toSqfValue(value)) > MAX_PAYLOAD_BYTES) fail("payload_too_large");
  if (!Array.isArray(value) || value.length !== 2 || value[0] !== "request") fail("invalid_request_wrapper");
  const request = validateEnvelopeFields(value[1]);
  if (request.requestId !== key) fail("request_key_mismatch");
  return request;
}

function encodeRequest(request) {
  const normalized = validateEnvelopeFields([
    WIRE_VERSION, request.sessionId, request.requestId, request.missionEpoch, request.commandEpoch,
    request.side, request.tier, request.stateRevision, request.snapshotServerTime,
    request.expiresAtServerTime, request.snapshot
  ]);
  return ["request", [normalized.version, normalized.sessionId, normalized.requestId, normalized.missionEpoch,
    normalized.commandEpoch, normalized.side, normalized.tier, normalized.stateRevision,
    normalized.snapshotServerTime, normalized.expiresAtServerTime, normalized.snapshot]];
}

function cleanSummary(summary) {
  if (typeof summary !== "string" || summary.length > 200 || /[\u0000-\u001f\u007f|]/.test(summary)) fail("invalid_summary");
  return summary;
}

function validateModelResult(result, request) {
  if (!result || typeof result !== "object" || Array.isArray(result) || Object.keys(result).sort().join(",") !== "actions,summary") fail("invalid_model_shape");
  if (!Array.isArray(result.actions) || result.actions.length > 4) fail("invalid_actions");
  const allowed = ACTIONS_BY_TIER[request.tier];
  const targetIds = targetIdsFromSnapshot(request.snapshot);
  const seen = new Set();
  const actions = result.actions.map(action => {
    if (!action || typeof action !== "object" || Array.isArray(action) || Object.keys(action).sort().join(",") !== "targetId,type") fail("invalid_action_shape");
    if (typeof action.type !== "string" || !allowed.has(action.type)) fail("action_not_allowed_for_tier");
    if (!safeIdentifier(action.targetId) || !targetIds.has(action.targetId)) fail("target_not_in_snapshot");
    const dedupeKey = `${action.type}\u0000${action.targetId}`;
    if (seen.has(dedupeKey)) fail("duplicate_action");
    seen.add(dedupeKey);
    return { type: action.type, targetId: action.targetId };
  });
  return { actions, summary: cleanSummary(result.summary) };
}

function encodeResponse(request, result) {
  const safeResult = validateModelResult(result, request);
  if (safeResult.actions.some(action => action.type === "PROPOSE_COUNTERATTACK") &&
      (safeResult.actions.length !== 1 || request.tier !== "STRATEGIC")) fail("counterattack_must_be_sole_strategic_action");
  // A dispatch capability is generated by the bridge, never accepted from model
  // output. Only a counterattack proposal needs one. Keep it out of logs.
  const capability = safeResult.actions.length === 1 && safeResult.actions[0].type === "PROPOSE_COUNTERATTACK"
    ? randomBytes(32).toString("hex")
    : "";
  return ["response", [RESPONSE_VERSION, request.sessionId, request.requestId, request.missionEpoch,
    request.commandEpoch, request.side, request.tier, request.stateRevision,
    request.snapshotServerTime, request.expiresAtServerTime,
    safeResult.actions.map(action => [action.type, action.targetId]), safeResult.summary, capability]];
}

function encodeSqf(value) {
  const encoded = toSqfValue(value);
  if (byteLength(encoded) > MAX_PAYLOAD_BYTES) fail("payload_too_large");
  return encoded;
}

function parseOutbox(contents, onParseError) {
  return parseIniEntries(contents, OUT_SECTION, onParseError);
}

function parseInbox(contents, onParseError) {
  return parseIniEntries(contents, IN_SECTION, onParseError);
}

module.exports = {
  ACTIONS_BY_TIER, A3UEProtocolError, IN_DB, IN_SECTION, IDENTIFIER, MAX_PAYLOAD_BYTES,
  OUT_DB, OUT_SECTION, RESPONSE_VERSION, SIDES, TIERS, WIRE_VERSION, byteLength, decodeRequest,
  encodeRequest, encodeResponse, encodeSqf, parseInbox, parseOutbox, safeIdentifier,
  snapshotField, targetIdsFromSnapshot, validateModelResult, validateSnapshot
};
