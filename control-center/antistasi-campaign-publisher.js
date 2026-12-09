'use strict';

const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { parseSqfValue, parseIniEntries } = require('../bridge/protocol');
const { adaptCampaignPackage } = require('../a3ue-extender/setup-campaign-package-adapter');

const CONFIG_ENV = 'WA_A3UE_SETUP_CONFIG';
const CONFIG_FORMAT = 'war-architect-a3ue-localhost-session-v1';
const IN_SECTION = 'in';
const OUT_SECTION = 'out';
const ACK_REASONS = new Set([
  'OK', 'PACKAGE_TARGET_MISMATCH', 'CONTROL_NOT_READY', 'FACTION_CONTROL_MISSING',
  'FACTION_NOT_IN_NATIVE_LIST', 'PARAM_CONTROL_MISSING', 'PARAM_VALUE_NOT_IN_NATIVE_CONTROL',
  'PARAM_DEPENDENCY_MISMATCH', 'APPLY_ROLLBACK_FAILED', 'IMPORT_DISABLED', 'NEW_GAME_SELECTION_NOT_RETAINED'
]);
const HASH = /^[a-f0-9]{64}$/i;
const SESSION_ID = /^[a-f0-9]{32}$/;
const PACKAGE_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const MAX_ENVELOPE_BYTES = 8192;
const MAX_TTL_SECONDS = 600;
const WORKSPACE_ROOT = path.resolve(__dirname, '..');

function fail(code, statusCode = 400) {
  const error = new Error(code);
  error.code = code;
  error.statusCode = statusCode;
  throw error;
}

function isAbsolute(value) { return typeof value === 'string' && value.trim() !== '' && path.isAbsolute(value); }
function samePath(left, right) {
  const a = path.resolve(left).replace(/[\\/]+$/, '');
  const b = path.resolve(right).replace(/[\\/]+$/, '');
  return process.platform === 'win32' ? a.toLowerCase() === b.toLowerCase() : a === b;
}
function isWithin(root, target) {
  const relative = path.relative(path.resolve(root), path.resolve(target));
  return relative === '' || (!relative.startsWith('..') && !path.isAbsolute(relative));
}
function hashFile(file) { return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex'); }
function timestamp(value) {
  if (typeof value !== 'string' || !Number.isFinite(Date.parse(value))) return false;
  if (value === new Date(value).toISOString()) return true;
  // The PowerShell launcher uses DateTime.UtcNow.ToString('o'), which emits
  // seven fractional digits. Accept that canonical UTC form without accepting
  // offsets, loose dates, or invalid calendar values.
  return /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{4,7}Z$/.test(value)
    && new Date(value).toISOString() === `${value.slice(0, 23)}Z`;
}
function utcArray(date) {
  return [date.getUTCFullYear(), date.getUTCMonth() + 1, date.getUTCDate(), date.getUTCHours(), date.getUTCMinutes(), date.getUTCSeconds()];
}

function rejectLinkedPath(value, label, includeLeaf = true) {
  const absolute = path.resolve(value);
  const stop = includeLeaf ? absolute : path.dirname(absolute);
  let cursor = stop;
  while (cursor) {
    if (fs.existsSync(cursor)) {
      const info = fs.lstatSync(cursor);
      if (info.isSymbolicLink()) fail(`${label}_reparse_path`);
    }
    const parent = path.dirname(cursor);
    if (parent === cursor) break;
    cursor = parent;
  }
  return absolute;
}

function loadSetupConfig(env = process.env) {
  const configPath = env[CONFIG_ENV];
  if (!isAbsolute(configPath)) fail('setup_config_missing');
  rejectLinkedPath(configPath, 'setup_config');
  if (isWithin(WORKSPACE_ROOT, configPath)) fail('setup_config_must_be_external');
  const fileInfo = fs.lstatSync(configPath);
  if (!fileInfo.isFile() || fileInfo.isSymbolicLink()) fail('setup_config_not_regular_file');
  let config;
  try { config = JSON.parse(fs.readFileSync(configPath, 'utf8').replace(/^\uFEFF/, '')); }
  catch { fail('setup_config_invalid_json'); }
  if (!config || typeof config !== 'object' || Array.isArray(config)
      || Object.keys(config).sort().join(',') !== 'enabled,iniFolder,sessionManifestPath'
      || config.enabled !== true || !isAbsolute(config.iniFolder) || !isAbsolute(config.sessionManifestPath)) {
    fail('setup_config_invalid_shape');
  }
  const iniFolder = rejectLinkedPath(config.iniFolder, 'setup_ini_folder');
  const sessionManifestPath = rejectLinkedPath(config.sessionManifestPath, 'session_manifest');
  const folderInfo = fs.lstatSync(iniFolder);
  if (!folderInfo.isDirectory() || folderInfo.isSymbolicLink()) fail('setup_ini_folder_not_directory');
  const manifestInfo = fs.lstatSync(sessionManifestPath);
  if (!manifestInfo.isFile() || manifestInfo.isSymbolicLink()) fail('session_manifest_not_regular_file');
  return { configPath: path.resolve(configPath), iniFolder, sessionManifestPath };
}

function loadSessionManifest(config) {
  let manifest;
  try { manifest = JSON.parse(fs.readFileSync(config.sessionManifestPath, 'utf8').replace(/^\uFEFF/, '')); }
  catch { fail('session_manifest_invalid_json', 409); }
  if (!manifest || typeof manifest !== 'object' || Array.isArray(manifest)
      || manifest.format !== CONFIG_FORMAT || manifest.status !== 'running' || manifest.mode !== 'local-host'
      || !SESSION_ID.test(manifest.sessionId || '') || !timestamp(manifest.startedAtUtc)
      || !Number.isSafeInteger(manifest.clientPid) || manifest.clientPid < 1
      || !isAbsolute(manifest.clientExe) || !isAbsolute(manifest.profileRoot) || !isAbsolute(manifest.candidateDirectory)
      || !HASH.test(manifest.candidateManifestSha256 || '')
      || typeof manifest.worldName !== 'string' || !/^[A-Za-z0-9_]+$/.test(manifest.worldName)
      || typeof manifest.missionClass !== 'string' || !/^[A-Za-z0-9_-]+$/.test(manifest.missionClass)
      || !manifest.transport || typeof manifest.transport !== 'object' || Array.isArray(manifest.transport)
      || Object.keys(manifest.transport).sort().join(',') !== 'iniFolder,setupDbName'
      || !isAbsolute(manifest.transport.iniFolder)
      || !samePath(manifest.transport.iniFolder, config.iniFolder)
      || manifest.transport.setupDbName !== `WA_A3UE_setup_${manifest.sessionId}`) {
    fail('session_manifest_contract_invalid', 409);
  }
  if (!manifest.candidatePboSha256 || typeof manifest.candidatePboSha256 !== 'object' || Array.isArray(manifest.candidatePboSha256)) {
    fail('session_candidate_hashes_missing', 409);
  }
  const pboEntries = Object.entries(manifest.candidatePboSha256);
  if (!pboEntries.length || pboEntries.some(([name, digest]) => !/^[A-Za-z0-9_.-]+\.pbo$/i.test(name) || !HASH.test(digest))) {
    fail('session_candidate_hashes_invalid', 409);
  }
  const candidateDir = rejectLinkedPath(manifest.candidateDirectory, 'candidate_directory');
  for (const [name, digest] of pboEntries) {
    const pbo = path.join(candidateDir, 'addons', name);
    rejectLinkedPath(pbo, 'candidate_pbo');
    const info = fs.lstatSync(pbo);
    if (!info.isFile() || info.isSymbolicLink() || hashFile(pbo).toLowerCase() !== digest.toLowerCase()) {
      fail('session_candidate_pbo_hash_mismatch', 409);
    }
  }
  return manifest;
}

function packageFields(pkg) {
  if (!pkg || typeof pkg !== 'object' || Array.isArray(pkg)
      || pkg.format !== 'war-architect-antistasi-campaign-package-v1'
      || pkg.status !== 'validated-unapplied' || !HASH.test(pkg.packageSha256 || '')) {
    fail('campaign_package_not_validated');
  }
  const target = pkg.target;
  const data = pkg.a3aSaveDataFields;
  if (!target || typeof target.worldId !== 'string' || !/^[A-Za-z0-9_]+$/.test(target.worldId)
      || typeof target.missionClass !== 'string' || !/^[A-Za-z0-9_-]+$/.test(target.missionClass)
      || !data || data.startType !== 'new'
      || !Array.isArray(data.factions) || data.factions.length !== 5 || data.factions.some(v => typeof v !== 'string' || !v)
      || !Array.isArray(data.params) || data.params.some(row => !Array.isArray(row) || row.length !== 2
        || typeof row[0] !== 'string' || !/^[A-Za-z0-9_]+$/.test(row[0]) || typeof row[1] !== 'number' || !Number.isFinite(row[1]))) {
    fail('campaign_package_fields_invalid');
  }
  if (!Array.isArray(data.addonVics) || data.addonVics.length !== 0 || !Array.isArray(data.DLC) || data.DLC.length !== 0) {
    fail('campaign_package_optional_fields_ambiguous');
  }
  return { target, data };
}

function buildImporterEnvelope(pkg, manifest, { now = new Date(), packageId = crypto.randomUUID(), ttlSeconds = 300 } = {}) {
  const { target, data } = packageFields(pkg);
  if (target.worldId !== manifest.worldName || target.missionClass !== manifest.missionClass) fail('campaign_package_target_mismatch', 409);
  if (!PACKAGE_ID.test(packageId) || !Number.isInteger(ttlSeconds) || ttlSeconds < 1 || ttlSeconds > MAX_TTL_SECONDS) {
    fail('package_id_or_ttl_invalid');
  }
  const issued = new Date(now);
  if (!Number.isFinite(issued.getTime())) fail('publisher_clock_invalid');
  const expires = new Date(issued.getTime() + ttlSeconds * 1000);
  const adapted = adaptCampaignPackage(pkg, {
    packageId,
    issuedUtc: utcArray(issued),
    expiresUtc: utcArray(expires),
    sessionManifest: manifest
  });
  if (adapted.database !== manifest.transport.setupDbName || adapted.section !== IN_SECTION || adapted.key !== packageId) {
    fail('adapter_transport_binding_mismatch', 500);
  }
  if (Buffer.byteLength(adapted.wire, 'utf8') > MAX_ENVELOPE_BYTES) fail('campaign_package_payload_too_large');
  return {
    packageId, issuedAtUtc: issued.toISOString(), expiresAtUtc: expires.toISOString(),
    fields: parseSqfValue(adapted.wire), encoded: adapted.wire
  };
}

function atomicCreateInbox(file, section, key, value, io = fs) {
  if (io.existsSync(file)) fail('setup_inbox_already_exists', 409);
  const payload = `[${section}]\r\n${key} = ${value}\r\n`;
  if (Buffer.byteLength(payload, 'utf8') > MAX_ENVELOPE_BYTES + 64) fail('setup_inbox_too_large');
  const temp = `${file}.${process.pid}.${crypto.randomBytes(8).toString('hex')}.tmp`;
  let fd;
  try {
    fd = io.openSync(temp, 'wx');
    io.writeFileSync(fd, payload, 'utf8');
    io.fsyncSync(fd);
    io.closeSync(fd);
    fd = undefined;
    // Hard-link is atomic and cannot overwrite an existing session DB file.
    io.linkSync(temp, file);
    io.unlinkSync(temp);
    if (io.readFileSync(file, 'utf8') !== payload) fail('setup_inbox_readback_mismatch', 500);
  } catch (error) {
    if (fd !== undefined) { try { io.closeSync(fd); } catch {} }
    try { io.unlinkSync(temp); } catch {}
    if (error.code === 'EEXIST') fail('setup_inbox_already_exists', 409);
    throw error;
  }
  return payload;
}

function decodeAck(file, packageId) {
  if (!fs.existsSync(file)) return null;
  const contents = fs.readFileSync(file, 'utf8');
  const ack = parseIniEntries(contents, OUT_SECTION).get(packageId);
  if (ack === undefined) return null;
  if (!Array.isArray(ack) || ack.length !== 5 || ack[0] !== 'WA_A3UE_SETUP_ACK_V1'
      || ack[1] !== packageId || !['APPLIED', 'APPLY_REJECTED'].includes(ack[2])
      || !ACK_REASONS.has(ack[3]) || ((ack[2] === 'APPLIED') !== (ack[3] === 'OK')) || !Array.isArray(ack[4]) || ack[4].length !== 6
      || ack[4].some((value, index) => !Number.isInteger(value) || value < [2020, 1, 1, 0, 0, 0][index] || value > [2200, 12, 31, 23, 59, 59][index])) {
    fail('setup_ack_invalid', 409);
  }
  const [year, month, day, hour, minute, second] = ack[4];
  const date = new Date(Date.UTC(year, month - 1, day, hour, minute, second));
  if (date.getUTCFullYear() !== year || date.getUTCMonth() + 1 !== month || date.getUTCDate() !== day
      || date.getUTCHours() !== hour || date.getUTCMinutes() !== minute || date.getUTCSeconds() !== second) fail('setup_ack_invalid', 409);
  return { status: ack[2] === 'APPLIED' ? 'applied' : 'apply-rejected', reasonCode: ack[3], acknowledgedAtUtc: ack[4] };
}

function readPackageReceipt(file, packageId, now = new Date()) {
  if (!fs.existsSync(file)) return { status: 'unknown-package', packageId };
  const contents = fs.readFileSync(file, 'utf8');
  const ack = decodeAck(file, packageId);
  if (ack) return ack;
  const incoming = parseIniEntries(contents, IN_SECTION).get(packageId);
  const consumedIds = parseIniEntries(contents, 'state').get('consumedPackageIds');
  const consumed = Array.isArray(consumedIds) && consumedIds.includes(packageId);
  if (incoming === undefined && !consumed) return { status: 'unknown-package', packageId };
  if (incoming !== undefined && (!Array.isArray(incoming) || incoming.length !== 10
      || incoming[0] !== 'WA_A3UE_CAMPAIGN_SETUP_V1' || incoming[1] !== packageId
      || !Array.isArray(incoming[3]) || incoming[3].length !== 6
      || incoming[3].some(value => !Number.isInteger(value)))) fail('setup_inbox_record_invalid', 409);
  if (incoming !== undefined) {
    const [year, month, day, hour, minute, second] = incoming[3];
    const expiresAt = Date.UTC(year, month - 1, day, hour, minute, second);
    if (!Number.isFinite(expiresAt)) fail('setup_inbox_expiry_invalid', 409);
    if (new Date(now).getTime() > expiresAt) return { status: 'expired-no-ack', packageId };
  }
  return { status: 'pending-ack', packageId };
}

function createPublisher({ env = process.env, verifyRunningSession = () => false, now = () => new Date(), packageId = () => crypto.randomUUID() } = {}) {
  async function readBinding() {
    const config = loadSetupConfig(env);
    const manifest = loadSessionManifest(config);
    if (await verifyRunningSession(manifest, config) !== true) fail('running_session_not_verified', 409);
    return { config, manifest };
  }
  async function publish(pkg, expectedSessionId = null) {
    const { config, manifest } = await readBinding();
    if (expectedSessionId !== null && expectedSessionId !== manifest.sessionId) fail('campaign_package_session_mismatch', 409);
    const envelope = buildImporterEnvelope(pkg, manifest, { now: now(), packageId: packageId() });
    const inbox = path.join(config.iniFolder, `${manifest.transport.setupDbName}.ini`);
    atomicCreateInbox(inbox, IN_SECTION, envelope.packageId, envelope.encoded);
    return {
      status: 'pending-ack', packageId: envelope.packageId,
      issuedAtUtc: envelope.issuedAtUtc, expiresAtUtc: envelope.expiresAtUtc,
      sessionId: manifest.sessionId, setupDbName: manifest.transport.setupDbName,
      worldName: manifest.worldName, missionClass: manifest.missionClass,
      packageSha256: pkg.packageSha256.toLowerCase()
    };
  }
  async function status(packageIdValue) {
    if (!PACKAGE_ID.test(packageIdValue || '')) fail('package_id_invalid');
    const { config, manifest } = await readBinding();
    const file = path.join(config.iniFolder, `${manifest.transport.setupDbName}.ini`);
    return { ...readPackageReceipt(file, packageIdValue, now()), sessionId: manifest.sessionId };
  }
  return { publish, status };
}

module.exports = {
  ACK_REASONS, CONFIG_ENV, IN_SECTION, OUT_SECTION, MAX_ENVELOPE_BYTES, MAX_TTL_SECONDS,
  atomicCreateInbox, buildImporterEnvelope, createPublisher, decodeAck, loadSetupConfig, loadSessionManifest,
  readPackageReceipt
};
