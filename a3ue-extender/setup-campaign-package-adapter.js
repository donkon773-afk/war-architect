'use strict';

const crypto = require('node:crypto');

const DATABASE_PREFIX = 'WA_A3UE_setup_';
const SECTION = 'in';
const KEY = 'packageId';
const FORMAT = 'WA_A3UE_CAMPAIGN_SETUP_V1';
const SOURCE_FORMAT = 'war-architect-antistasi-campaign-package-v1';
const FACTION_ORDER = Object.freeze(['Occ', 'Inv', 'Reb', 'Civ', 'Riv']);
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const token = /^[A-Za-z0-9_.:-]{1,96}$/;

function fail(message) { throw new Error(message); }

function stable(value) {
  if (Array.isArray(value)) return value.map(stable);
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.keys(value).sort().map(key => [key, stable(value[key])]));
  }
  return value;
}

function canonicalJson(value) { return JSON.stringify(stable(value)); }
function sha256(value) { return crypto.createHash('sha256').update(value).digest('hex'); }

function utcArray(value, label) {
  if (!Array.isArray(value) || value.length !== 6 || value.some((part, i) => !Number.isInteger(part) || part < (i === 1 ? 1 : 0))) {
    fail(`${label} must be [year,month,day,hour,minute,second].`);
  }
  const [year, month, day, hour, minute, second] = value;
  if (year < 2020 || year > 2200 || month > 12 || day < 1 || day > 31 || hour > 23 || minute > 59 || second > 59) {
    fail(`${label} is outside supported UTC bounds.`);
  }
  const roundTrip = new Date(Date.UTC(year, month - 1, day, hour, minute, second));
  if (roundTrip.getUTCFullYear() !== year || roundTrip.getUTCMonth() !== month - 1 || roundTrip.getUTCDate() !== day
      || roundTrip.getUTCHours() !== hour || roundTrip.getUTCMinutes() !== minute || roundTrip.getUTCSeconds() !== second) {
    fail(`${label} is not a real calendar time.`);
  }
  return [...value];
}

function sqfLiteral(value, depth = 0) {
  if (depth > 8) fail('Envelope exceeds nesting limit.');
  if (Array.isArray(value)) return `[${value.map(item => sqfLiteral(item, depth + 1)).join(',')}]`;
  if (typeof value === 'string') {
    if (value.includes('|') || /[\u0000-\u001f\u007f]/u.test(value)) fail('Envelope strings may not contain INIDBI separators or control characters.');
    return `"${value.replaceAll('"', '""')}"`;
  }
  if (typeof value === 'number' && Number.isFinite(value)) return String(value);
  fail(`Unsupported SQF literal type: ${typeof value}.`);
}

function adaptCampaignPackage(sourcePackage, options = {}) {
  if (!sourcePackage || typeof sourcePackage !== 'object' || Array.isArray(sourcePackage)) fail('Campaign package must be an object.');
  const { packageId, issuedUtc, expiresUtc, sessionManifest } = options;
  if (typeof packageId !== 'string' || !uuid.test(packageId)) fail('packageId must be a unique UUID.');
  const issued = utcArray(issuedUtc, 'issuedUtc');
  const expires = utcArray(expiresUtc, 'expiresUtc');
  const issuedMs = Date.UTC(issued[0], issued[1] - 1, issued[2], issued[3], issued[4], issued[5]);
  const expiresMs = Date.UTC(expires[0], expires[1] - 1, expires[2], expires[3], expires[4], expires[5]);
  if (expiresMs <= issuedMs || expiresMs - issuedMs > 600_000) fail('Package validity must be positive and no longer than ten minutes.');

  if (sourcePackage.format !== SOURCE_FORMAT || sourcePackage.status !== 'validated-unapplied') fail('Package is not a validated-unapplied Control Center package.');
  if (sourcePackage.target?.workshopId !== '3020755032') fail('Package targets a different Antistasi Ultimate Workshop item.');
  const target = sourcePackage.target;
  if (typeof target.worldId !== 'string' || !token.test(target.worldId) || typeof target.missionClass !== 'string' || !token.test(target.missionClass)) {
    fail('Package target world/mission is invalid.');
  }

  if (!sessionManifest || typeof sessionManifest !== 'object' || Array.isArray(sessionManifest)) fail('A selected runtime session manifest is required.');
  const sessionId = sessionManifest.sessionId;
  const sessionWorld = sessionManifest.worldName;
  const sessionMission = sessionManifest.missionClass;
  const sessionDb = sessionManifest.transport?.setupDbName;
  if (typeof sessionId !== 'string' || !/^[0-9a-f]{32}$/i.test(sessionId)) fail('sessionManifest.sessionId must be 32 hexadecimal characters.');
  if (sessionWorld !== target.worldId || sessionMission !== target.missionClass) fail('Selected runtime session world/mission does not match the campaign package.');
  const database = `${DATABASE_PREFIX}${sessionId.toLowerCase()}`;
  if (sessionDb !== database) fail('Selected runtime session setupDbName does not match its sessionId.');

  const fields = sourcePackage.a3aSaveDataFields;
  if (!fields || fields.startType !== 'new' || !Array.isArray(fields.factions) || fields.factions.length !== 5
      || fields.factions.some(value => typeof value !== 'string' || !token.test(value))) fail('Native A3U faction fields are invalid.');
  if (!Array.isArray(fields.addonVics) || fields.addonVics.length !== 0 || !Array.isArray(fields.DLC) || fields.DLC.length !== 0) {
    fail('This importer only accepts the empty addon/DLC selections emitted by the current builder.');
  }
  if (!Array.isArray(fields.params) || fields.params.length < 1 || fields.params.length > 160) fail('Native A3U params are missing or out of bounds.');
  const seen = new Set();
  const params = fields.params.map(pair => {
    if (!Array.isArray(pair) || pair.length !== 2 || typeof pair[0] !== 'string' || !token.test(pair[0])
        || typeof pair[1] !== 'number' || !Number.isFinite(pair[1]) || seen.has(pair[0])) fail('Native A3U param rows must be unique [configName, finite number] pairs.');
    seen.add(pair[0]);
    return [pair[0], pair[1]];
  });

  const payload = { ...sourcePackage };
  delete payload.packageSha256;
  const computedHash = sha256(canonicalJson(payload));
  if (typeof sourcePackage.packageSha256 !== 'string' || sourcePackage.packageSha256.toLowerCase() !== computedHash) {
    fail('Control Center packageSha256 does not match canonical package content.');
  }

  const displayName = `War Architect - ${target.worldId} - ${packageId.slice(0, 8)}`;
  const envelope = [FORMAT, packageId, issued, expires, target.worldId, target.missionClass,
    displayName, [...fields.factions], params, computedHash];
  const wire = sqfLiteral(envelope);
  if (Buffer.byteLength(wire, 'utf8') > 8192) fail('INIDBI2 setup envelope exceeds its 8192-byte value limit.');
  return {
    database,
    section: SECTION,
    key: packageId,
    wire,
    packageId,
    sourcePackageSha256: computedHash,
    expiresUtc: expires
  };
}

module.exports = { adaptCampaignPackage, canonicalJson, sqfLiteral, DATABASE_PREFIX, SECTION, KEY, FORMAT, FACTION_ORDER };
