'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { listActiveSessions, resolveActiveSession } = require('../control-center/antistasi-campaign-runtime');
const { publishSavedCampaignPackage } = require('../control-center/antistasi-campaign-publisher-api');

function hash(value) { return crypto.createHash('sha256').update(value).digest('hex'); }

function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-a3ue-runtime-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const tempRoot = path.join(root, 'temp');
  const projectRoot = path.join(root, 'project');
  const sessionRoot = path.join(tempRoot, 'WA_A3UE_test_session');
  const profileRoot = path.join(sessionRoot, 'profile');
  const iniFolder = path.join(sessionRoot, 'inidbi2', 'db');
  const candidateDirectory = path.join(projectRoot, 'dist', 'candidate-test');
  const reportPath = path.join(projectRoot, 'a3ue-extender', 'docs', 'candidate.json');
  fs.mkdirSync(profileRoot, { recursive: true });
  fs.mkdirSync(iniFolder, { recursive: true });
  fs.mkdirSync(path.join(candidateDirectory, 'addons'), { recursive: true });
  fs.mkdirSync(path.dirname(reportPath), { recursive: true });
  const files = {};
  for (const name of ['wa_a3ue_ai.pbo', 'wa_a3ue_air.pbo', 'wa_a3ue_fires.pbo', 'wa_a3ue_integration.pbo']) {
    const bytes = Buffer.from(`fixture:${name}`);
    fs.writeFileSync(path.join(candidateDirectory, 'addons', name), bytes);
    files[name] = { sha256: hash(bytes) };
  }
  const report = { verified: true, candidateBuild: { files } };
  fs.writeFileSync(reportPath, JSON.stringify(report));
  const sessionId = 'aaaaaaaa11111111bbbbbbbb22222222';
  const manifest = {
    format: 'war-architect-a3ue-localhost-session-v1', status: 'running', mode: 'local-host',
    sessionId, startedAtUtc: '2026-10-29T10:00:00.000Z', clientPid: 12345,
    clientExe: path.join(root, 'arma3_x64.exe'),
    clientArgs: ['-noLauncher', `-profiles=${profileRoot}`, '-name=WA_A3UE_Test', `-mod=${candidateDirectory}`],
    profileRoot, candidateDirectory,
    candidateManifestPath: reportPath,
    candidateManifestSha256: hash(fs.readFileSync(reportPath)),
    candidatePboSha256: Object.fromEntries(Object.entries(files).map(([name, row]) => [name, row.sha256])),
    worldName: 'Altis', missionClass: 'Antistasi_Altis', missionFile: 'Antistasi_Altis.Altis',
    transport: { iniFolder, setupDbName: `WA_A3UE_setup_${sessionId}` }
  };
  fs.writeFileSync(manifest.clientExe, 'test executable');
  fs.writeFileSync(path.join(sessionRoot, 'session.json'), JSON.stringify(manifest));
  return { root, tempRoot, projectRoot, sessionRoot, manifest, sessionId, reportPath };
}

test('lists only live local-host sessions with pinned four-PBO candidate evidence', async t => {
  const f = fixture(t);
  const rows = await listActiveSessions({
    tempRoot: f.tempRoot,
    projectRoot: f.projectRoot,
    verifyRunningSession: manifest => manifest.clientPid === f.manifest.clientPid
  });
  assert.deepEqual(rows, [{
    sessionId: f.sessionId,
    startedAtUtc: f.manifest.startedAtUtc,
    worldName: 'Altis',
    missionClass: 'Antistasi_Altis',
    candidate: 'candidate-test'
  }]);
  assert.equal(fs.existsSync(path.join(f.sessionRoot, 'control-center-setup-config.json')), false);
});

test('creates an external publisher binding only after the exact session is live and verified', async t => {
  const f = fixture(t);
  const binding = await resolveActiveSession(f.sessionId, {
    tempRoot: f.tempRoot,
    projectRoot: f.projectRoot,
    verifyRunningSession: manifest => manifest.clientPid === f.manifest.clientPid
  });
  assert.equal(binding.manifest.sessionId, f.sessionId);
  assert.equal(binding.env.WA_A3UE_SETUP_CONFIG, binding.configPath);
  assert.equal(JSON.parse(fs.readFileSync(binding.configPath, 'utf8')).sessionManifestPath, path.join(f.sessionRoot, 'session.json'));
  await assert.rejects(() => resolveActiveSession(f.sessionId, {
    tempRoot: f.tempRoot, projectRoot: f.projectRoot, verifyRunningSession: () => false
  }), error => error.code === 'active_session_not_found');
});

test('rejects candidate drift, an outside-dist candidate and malformed session IDs', async t => {
  const f = fixture(t);
  fs.appendFileSync(f.reportPath, ' ');
  await assert.rejects(() => resolveActiveSession(f.sessionId, {
    tempRoot: f.tempRoot, projectRoot: f.projectRoot, verifyRunningSession: () => true
  }), error => error.code === 'active_session_not_found');

  const manifestPath = path.join(f.sessionRoot, 'session.json');
  const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
  manifest.candidateManifestSha256 = hash(fs.readFileSync(f.reportPath));
  manifest.candidateDirectory = path.join(f.root, 'outside-candidate');
  fs.mkdirSync(path.join(manifest.candidateDirectory, 'addons'), { recursive: true });
  fs.writeFileSync(manifestPath, JSON.stringify(manifest));
  await assert.rejects(() => resolveActiveSession(f.sessionId, {
    tempRoot: f.tempRoot, projectRoot: f.projectRoot, verifyRunningSession: () => true
  }), error => error.code === 'active_session_not_found');
  await assert.rejects(() => resolveActiveSession('../invalid', { tempRoot: f.tempRoot, projectRoot: f.projectRoot }), error => error.code === 'session_id_invalid');
});

test('publishes only a server-rebuilt package to the selected live session', async t => {
  const f = fixture(t);
  const pkg = { format: 'war-architect-antistasi-campaign-package-v1', status: 'validated-unapplied', packageSha256: 'f'.repeat(64) };
  const calls = [];
  const result = await publishSavedCampaignPackage({
    campaignDraft: { id: '11111111-1111-4111-8111-111111111111', revision: 1 },
    worldSelectionDraft: { id: '22222222-2222-4222-8222-222222222222', revision: 2 },
    sessionId: f.sessionId
  }, {
    tempRoot: f.tempRoot,
    projectRoot: f.projectRoot,
    verifyRunningSession: () => true,
    buildSavedCampaignPackage: async refs => { calls.push(refs); return pkg; },
    createPublisher: () => ({ publish: async (candidate, sessionId) => { calls.push([candidate, sessionId]); return { status: 'pending-ack', sessionId }; } })
  });
  assert.deepEqual(calls[0], {
    campaignDraft: { id: '11111111-1111-4111-8111-111111111111', revision: 1 },
    worldSelectionDraft: { id: '22222222-2222-4222-8222-222222222222', revision: 2 }
  });
  assert.equal(calls[1][0], pkg);
  assert.equal(calls[1][1], f.sessionId);
  assert.deepEqual(result, { status: 'pending-ack', sessionId: f.sessionId });
  await assert.rejects(() => publishSavedCampaignPackage({
    campaignDraft: { id: '11111111-1111-4111-8111-111111111111', revision: 1 },
    worldSelectionDraft: { id: '22222222-2222-4222-8222-222222222222', revision: 2 },
    sessionId: f.sessionId,
    pkg
  }, { tempRoot: f.tempRoot, projectRoot: f.projectRoot }), /exactly/);
});
