'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const manifestStore = require('../control-center/antistasi-session-manifest-store');
const { createEvidenceBundle } = require('../tools/antistasi-evidence-bundle');

function fixture() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-antistasi-evidence-'));
  const logPath = path.join(dir, 'server.rpt');
  const manifest = manifestStore.blank();
  manifest.extender = { buildId: 'candidate-build-7', version: '0.2.0-test', sha256: 'A'.repeat(64) };
  manifest.roles.server.logPath = logPath;
  manifest.readiness = 'incomplete';
  return { dir, logPath, manifest };
}

test('bundle records only hashes and manifest revision/build identity; selected log secrets and paths stay private', async () => {
  const f = fixture();
  try {
    const bytes = Buffer.from('api_key=sk-test-secret\nserver started\n', 'utf8');
    fs.writeFileSync(f.logPath, bytes);
    const result = await createEvidenceBundle({ manifest: f.manifest, logs: [{ role: 'server', path: f.logPath }], sessionEndedAt: '2026-10-28T20:15:00Z' });
    assert.equal(result.session.manifestId, f.manifest.id);
    assert.equal(result.session.manifestRevision, f.manifest.revision);
    assert.equal(result.extender.buildId, 'candidate-build-7');
    assert.equal(result.extender.sha256, 'a'.repeat(64));
    assert.equal(result.logs[0].sha256, crypto.createHash('sha256').update(bytes).digest('hex').toUpperCase());
    assert.equal(result.logs[0].bytes, bytes.length);
    assert.equal(result.contentIncluded, false);
    const serialized = JSON.stringify(result);
    assert.equal(serialized.includes('sk-test-secret'), false);
    assert.equal(serialized.includes(f.dir), false);
    assert.equal(serialized.includes('server.rpt'), false);
  } finally {
    assert.ok(path.resolve(f.dir).startsWith(path.resolve(os.tmpdir()) + path.sep));
    fs.rmSync(f.dir, { recursive: true, force: true });
  }
});

test('bundle refuses incomplete extender identity, absent manifest log path, mismatched file, and empty log', async () => {
  const f = fixture();
  try {
    fs.writeFileSync(f.logPath, 'log');
    const endedAt = '2026-10-28T20:15:00Z';
    const badBuild = structuredClone(f.manifest);
    badBuild.extender.sha256 = null;
    await assert.rejects(createEvidenceBundle({ manifest: badBuild, logs: [{ role: 'server', path: f.logPath }], sessionEndedAt: endedAt }), /buildId и SHA-256/);
    const noLogPath = structuredClone(f.manifest);
    noLogPath.roles.server.logPath = null;
    await assert.rejects(createEvidenceBundle({ manifest: noLogPath, logs: [{ role: 'server', path: f.logPath }], sessionEndedAt: endedAt }), /не записан logPath/);
    await assert.rejects(createEvidenceBundle({ manifest: f.manifest, logs: [{ role: 'server', path: path.join(f.dir, 'other.rpt') }], sessionEndedAt: endedAt }), /не совпадает с logPath/);
    fs.writeFileSync(f.logPath, '');
    await assert.rejects(createEvidenceBundle({ manifest: f.manifest, logs: [{ role: 'server', path: f.logPath }], sessionEndedAt: endedAt }), /пуст/);
  } finally {
    assert.ok(path.resolve(f.dir).startsWith(path.resolve(os.tmpdir()) + path.sep));
    fs.rmSync(f.dir, { recursive: true, force: true });
  }
});

test('bundle rejects unsupported roles, duplicate roles, unapproved extensions, and invalid end time', async () => {
  const f = fixture();
  try {
    fs.writeFileSync(f.logPath, 'log');
    const input = { manifest: f.manifest, sessionEndedAt: '2026-10-28T20:15:00Z' };
    await assert.rejects(createEvidenceBundle({ ...input, logs: [{ role: 'client-player', path: f.logPath }] }), /разрешённую роль/);
    await assert.rejects(createEvidenceBundle({ ...input, logs: [{ role: 'server', path: f.logPath }, { role: 'server', path: f.logPath }] }), /указана более одного раза/);
    const notLog = path.join(f.dir, 'secret.json');
    fs.writeFileSync(notLog, '{}');
    await assert.rejects(createEvidenceBundle({ ...input, logs: [{ role: 'bridge', path: notLog }] }), /Разрешены только файлы/);
    await assert.rejects(createEvidenceBundle({ ...input, sessionEndedAt: 'yesterday', logs: [{ role: 'server', path: f.logPath }] }), /UTC-время/);
  } finally {
    assert.ok(path.resolve(f.dir).startsWith(path.resolve(os.tmpdir()) + path.sep));
    fs.rmSync(f.dir, { recursive: true, force: true });
  }
});
