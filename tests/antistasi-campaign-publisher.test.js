'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { toSqfValue } = require('../bridge/protocol');
const { createPublisher, buildImporterEnvelope, loadSetupConfig, loadSessionManifest, MAX_TTL_SECONDS } = require('../control-center/antistasi-campaign-publisher');

function sha(bytes) { return crypto.createHash('sha256').update(bytes).digest('hex'); }
function stable(value) {
  if (Array.isArray(value)) return value.map(stable);
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort().map(key => [key, stable(value[key])]));
  return value;
}
function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-campaign-publisher-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const candidateDirectory = path.join(root, 'candidate');
  const addons = path.join(candidateDirectory, 'addons');
  const iniFolder = path.join(root, 'inidbi');
  fs.mkdirSync(addons, { recursive: true });
  fs.mkdirSync(iniFolder);
  const pboBytes = Buffer.from('pbo-candidate-test');
  fs.writeFileSync(path.join(addons, 'wa_a3ue_integration.pbo'), pboBytes);
  const sessionId = 'b9789bb1aeb647939551668be0f189a6';
  const setupDbName = `WA_A3UE_setup_${sessionId}`;
  const manifest = {
    format: 'war-architect-a3ue-localhost-session-v1', status: 'running', sessionId,
    mode: 'local-host', startedAtUtc: '2026-10-29T13:00:00.000Z', clientPid: 1234,
    clientExe: path.join(root, 'arma3_x64.exe'), profileRoot: path.join(root, 'profile'),
    candidateDirectory, candidatePboSha256: { 'wa_a3ue_integration.pbo': sha(pboBytes) },
    candidateManifestSha256: 'a'.repeat(64), worldName: 'Australia', missionClass: 'Antistasi_Australia',
    transport: { iniFolder, setupDbName }
  };
  fs.writeFileSync(manifest.clientExe, 'test executable');
  fs.mkdirSync(manifest.profileRoot);
  const sessionManifestPath = path.join(root, 'session.json');
  fs.writeFileSync(sessionManifestPath, JSON.stringify(manifest));
  const configPath = path.join(root, 'setup-config.json');
  fs.writeFileSync(configPath, JSON.stringify({ enabled: true, sessionManifestPath, iniFolder }));
  const env = { WA_A3UE_SETUP_CONFIG: configPath };
  const pkg = {
    format: 'war-architect-antistasi-campaign-package-v1', status: 'validated-unapplied',
    target: { workshopId: '3020755032', version: '12.0.3', sourceCommit: 'pinned-source', worldId: 'Australia', missionClass: 'Antistasi_Australia' },
    catalogPins: { campaign: { sha256: 'c'.repeat(64) }, worlds: { sha256: 'd'.repeat(64) } },
    drafts: {
      campaign: { id: '11111111-1111-4111-8111-111111111111', revision: 1 },
      worldSelection: { id: '22222222-2222-4222-8222-222222222222', revision: 1 }
    },
    a3aSaveDataFields: {
      startType: 'new', factions: ['Occ_AUS', 'Inv_AUS', 'Reb_AUS', 'Civ_AUS', 'Riv_AUS'],
      addonVics: [], DLC: [], params: [['A3A_Param_A', 1], ['A3A_Param_B', 2]]
    },
    fieldEvidence: { factionOrder: ['Occ', 'Inv', 'Reb', 'Civ', 'Riv'] }
  };
  pkg.packageSha256 = sha(Buffer.from(JSON.stringify(stable(pkg))));
  return { root, iniFolder, manifest, sessionManifestPath, configPath, env, pkg };
}

test('requires an explicit enabled setup config and never falls back to the AI bridge config', t => {
  const f = fixture(t);
  assert.throws(() => loadSetupConfig({}), error => error.code === 'setup_config_missing');
  fs.writeFileSync(f.configPath, JSON.stringify({ enabled: false, sessionManifestPath: f.sessionManifestPath, iniFolder: f.iniFolder }));
  assert.throws(() => loadSetupConfig(f.env), error => error.code === 'setup_config_invalid_shape');
});

test('accepts canonical seven-digit UTC timestamps produced by the PowerShell launcher', t => {
  const f = fixture(t);
  f.manifest.startedAtUtc = '2026-10-29T13:00:00.1234567Z';
  fs.writeFileSync(f.sessionManifestPath, JSON.stringify(f.manifest));
  assert.equal(loadSessionManifest({ sessionManifestPath: f.sessionManifestPath, iniFolder: f.iniFolder }).sessionId, f.manifest.sessionId);
  f.manifest.startedAtUtc = '2026-10-29T15:00:00+02:00';
  fs.writeFileSync(f.sessionManifestPath, JSON.stringify(f.manifest));
  assert.throws(() => loadSessionManifest({ sessionManifestPath: f.sessionManifestPath, iniFolder: f.iniFolder }), error => error.code === 'session_manifest_contract_invalid');
});

test('builds the exact importer array with bounded expiry, world and source package hash', t => {
  const f = fixture(t);
  const result = buildImporterEnvelope(f.pkg, f.manifest, {
    now: new Date('2026-10-29T13:00:00.000Z'), packageId: '11111111-1111-4111-8111-111111111111', ttlSeconds: MAX_TTL_SECONDS
  });
  assert.deepEqual(result.fields, [
    'WA_A3UE_CAMPAIGN_SETUP_V1', '11111111-1111-4111-8111-111111111111', [2026, 10, 29, 13, 0, 0], [2026, 10, 29, 13, 10, 0],
    'Australia', 'Antistasi_Australia', 'War Architect - Australia - 11111111',
    ['Occ_AUS', 'Inv_AUS', 'Reb_AUS', 'Civ_AUS', 'Riv_AUS'],
    [['A3A_Param_A', 1], ['A3A_Param_B', 2]], f.pkg.packageSha256
  ]);
  assert.equal(result.encoded, toSqfValue(result.fields));
  assert.throws(() => buildImporterEnvelope(f.pkg, f.manifest, { now: new Date(), packageId: '22222222-2222-4222-8222-222222222222', ttlSeconds: 601 }), error => error.code === 'package_id_or_ttl_invalid');
  assert.throws(() => buildImporterEnvelope({ ...f.pkg, target: { ...f.pkg.target, worldId: 'Altis' } }, f.manifest), error => error.code === 'campaign_package_target_mismatch');
});

test('publishes atomically to the session-unique DB and refuses repeat publish or unverified live session', async t => {
  const f = fixture(t);
  const publisher = createPublisher({ env: f.env, verifyRunningSession: () => true, now: () => new Date('2026-10-29T13:00:00.000Z'), packageId: () => '33333333-3333-4333-8333-333333333333' });
  const result = await publisher.publish(f.pkg);
  assert.equal(result.status, 'pending-ack');
  assert.equal(result.setupDbName, `WA_A3UE_setup_${f.manifest.sessionId}`);
  const db = path.join(f.iniFolder, `${result.setupDbName}.ini`);
  assert.equal(fs.readFileSync(db, 'utf8').startsWith('[in]\r\n' + result.packageId + ' = ["WA_A3UE_CAMPAIGN_SETUP_V1"'), true);
  await assert.rejects(publisher.publish(f.pkg), error => error.code === 'setup_inbox_already_exists');
  const noGate = createPublisher({ env: f.env });
  await assert.rejects(noGate.publish(f.pkg), error => error.code === 'running_session_not_verified');
});

test('rejects mismatched session DB identity and changed candidate PBO bytes before writing', async t => {
  const f = fixture(t);
  const publisher = createPublisher({ env: f.env, verifyRunningSession: () => true, packageId: () => '44444444-4444-4444-8444-444444444444' });
  const manifest = { ...f.manifest, transport: { ...f.manifest.transport, setupDbName: 'WA_A3UE_setup_other' } };
  fs.writeFileSync(f.sessionManifestPath, JSON.stringify(manifest));
  await assert.rejects(publisher.publish(f.pkg), error => error.code === 'session_manifest_contract_invalid');
  fs.writeFileSync(f.sessionManifestPath, JSON.stringify(f.manifest));
  fs.writeFileSync(path.join(f.manifest.candidateDirectory, 'addons', 'wa_a3ue_integration.pbo'), 'changed');
  await assert.rejects(publisher.publish(f.pkg), error => error.code === 'session_candidate_pbo_hash_mismatch');
  assert.equal(fs.readdirSync(f.iniFolder).length, 0);
});

test('ACK polling accepts only the exact terminal envelope for this one-use package ID', async t => {
  const f = fixture(t);
  const publisher = createPublisher({ env: f.env, verifyRunningSession: () => true, now: () => new Date('2026-10-29T13:00:00.000Z'), packageId: () => '55555555-5555-4555-8555-555555555555' });
  const pending = await publisher.publish(f.pkg);
  assert.equal((await publisher.status(pending.packageId)).status, 'pending-ack');
  assert.equal((await publisher.status('66666666-6666-4666-8666-666666666666')).status, 'unknown-package');
  const db = path.join(f.iniFolder, `${pending.setupDbName}.ini`);
  let dbText = fs.readFileSync(db, 'utf8');
  dbText = dbText.replace(`[in]\r\n${pending.packageId} = ` + dbText.split(`${pending.packageId} = `)[1].split('\r\n')[0] + '\r\n', '[in]\r\n');
  dbText += `[state]\r\nconsumedPackageIds = ${toSqfValue([pending.packageId])}\r\n`;
  fs.writeFileSync(db, dbText);
  assert.equal((await publisher.status(pending.packageId)).status, 'pending-ack', 'claimed package remains pending until a terminal ACK');
  fs.appendFileSync(db, `[out]\r\n${pending.packageId} = ${toSqfValue(['WA_A3UE_SETUP_ACK_V1', pending.packageId, 'APPLIED', 'OK', [2026, 10, 29, 13, 1, 0]])}\r\n`);
  assert.deepEqual(await publisher.status(pending.packageId), {
    status: 'applied', reasonCode: 'OK', acknowledgedAtUtc: [2026, 10, 29, 13, 1, 0], sessionId: f.manifest.sessionId
  });
});

test('terminal ACK reports importer failure reasons and rejects inconsistent status', t => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-ack-test-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const file = path.join(dir, 'ack.ini');
  const id = '55555555-5555-4555-8555-555555555555';
  for (const reason of ['IMPORT_DISABLED', 'NEW_GAME_SELECTION_NOT_RETAINED']) {
    fs.writeFileSync(file, `[out]\r\n${id} = ${toSqfValue(['WA_A3UE_SETUP_ACK_V1', id, 'APPLY_REJECTED', reason, [2026, 10, 29, 13, 1, 0]])}\r\n`);
    assert.equal(require('../control-center/antistasi-campaign-publisher').decodeAck(file, id).reasonCode, reason);
    fs.writeFileSync(file, `[out]\r\n${id} = ${toSqfValue(['WA_A3UE_SETUP_ACK_V1', id, 'APPLIED', reason, [2026, 10, 29, 13, 1, 0]])}\r\n`);
    assert.throws(() => require('../control-center/antistasi-campaign-publisher').decodeAck(file, id), /setup_ack_invalid/);
  }
});
