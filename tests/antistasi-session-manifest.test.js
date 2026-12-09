'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const storeModule = require('../control-center/antistasi-session-manifest-store');

function withStore(fn) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-antistasi-manifest-'));
  try { return fn(storeModule.createStore(root)); }
  finally {
    if (!path.resolve(root).startsWith(path.resolve(os.tmpdir()) + path.sep) || !path.basename(root).startsWith('wa-antistasi-manifest-')) throw Error('Unsafe temp path');
    fs.rmSync(root, { recursive: true, force: true });
  }
}

test('new manifest preserves all unverified values as null and never reports running state', () => {
  const record = storeModule.blank();
  assert.equal(record.source.workshopId, '3020755032');
  assert.equal(record.source.version, null);
  assert.equal(record.source.installedFingerprint, null);
  assert.equal(record.extender.sha256, null);
  assert.deepEqual(record.references, { mapPlan: null, missionDraft: null, airDefenseDraft: null });
  assert.deepEqual(record.roles.server, { pid: null, executablePath: null, startedAt: null, logPath: null, observedAt: null });
  assert.equal(record.readiness, 'unknown');
  assert.equal(record.readinessBasis, 'metadata-only');
  assert.equal(Object.hasOwn(record, 'running'), false);
  assert.equal(Object.hasOwn(record, 'active'), false);
  assert.deepEqual(storeModule.validate(record), record);
});

test('save/load/list are revisioned records and reject stale writers', () => withStore(store => {
  const record = store.save(store.blank());
  assert.equal(record.revision, 1);
  assert.equal(store.get(record.id).revision, 1);
  assert.equal(store.list().length, 1);
  const updated = { ...record, readiness: 'incomplete', source: { ...record.source, version: 'v12.0.3' } };
  const stale = { ...updated };
  const next = store.save(updated);
  assert.equal(next.revision, 2);
  assert.throws(() => store.save(stale), /изменён в другом окне/);
}));

test('source provenance is pinned to AU Workshop and malformed fingerprints fail closed', () => {
  const record = storeModule.blank();
  record.source.workshopId = '3020755033';
  assert.throws(() => storeModule.validate(record), /3020755032/);
  const other = storeModule.blank();
  other.source.installedFingerprint = 'not-a-hash';
  assert.throws(() => storeModule.validate(other), /SHA-256/);
});

test('readiness cannot imply process state and metadata-complete needs linked evidence', () => {
  const record = storeModule.blank();
  record.readiness = 'running';
  assert.throws(() => storeModule.validate(record), /Readiness/);
  const incomplete = storeModule.blank();
  incomplete.readiness = 'metadata-complete';
  assert.throws(() => storeModule.validate(incomplete), /Readiness вычисляется/);
});

test('metadata-complete accepts only explicit source, extender, plan, draft and mod profile evidence', () => {
  const record = storeModule.blank(), fingerprint = 'a'.repeat(64), refId = '9d3e2a21-66c7-48b0-8d1a-dc34f2c3d101';
  record.readiness = 'metadata-complete';
  record.source.sourceCompatibilityRef = 'A3U v12.0.3 / ac1d1a2';
  record.source.installedFingerprint = fingerprint;
  record.extender.version = 'candidate-1';
  record.extender.sha256 = fingerprint;
  record.references.mapPlan = { id: refId, revision: 1 };
  record.references.missionDraft = { id: refId, revision: 2 };
  record.modProfile.fingerprint = fingerprint;
  assert.equal(storeModule.validate(record).readiness, 'metadata-complete');
  record.references.mapPlan.revision = 0;
  assert.throws(() => storeModule.validate(record), /положительная ревизия/);
});

test('unknown keys, paths with control characters, and invalid timestamps are rejected', () => {
  const record = storeModule.blank();
  record.sessionRunning = true;
  assert.throws(() => storeModule.validate(record), /неизвестные поля/);
  const badPath = storeModule.blank();
  badPath.roles.client.logPath = 'C:\\temp\\x\nmalicious';
  assert.throws(() => storeModule.validate(badPath), /строка или null/);
  const badTime = storeModule.blank();
  badTime.roles.server.observedAt = 'yesterday';
  assert.throws(() => storeModule.validate(badTime), /UTC timestamp/);
  const impossibleDate = storeModule.blank();
  impossibleDate.createdAt = '2026-02-31T11:20:00.000Z';
  assert.throws(() => storeModule.validate(impossibleDate), /дата некорректна/);
});

test('schema documents the same metadata-only contract and does not define active session state', () => {
  const schema = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'control-center', 'antistasi-session-manifest.schema.json'), 'utf8'));
  assert.equal(schema.properties.readinessBasis.const, 'metadata-only');
  assert.deepEqual(schema.properties.readiness.enum, ['unknown', 'incomplete', 'metadata-complete']);
  assert.equal(Object.hasOwn(schema.properties, 'running'), false);
  assert.equal(schema.properties.source.properties.workshopId.const, '3020755032');
  const record = storeModule.blank();
  for (const field of ['source', 'extender', 'references', 'modProfile', 'roles']) {
    assert.deepEqual([...schema.properties[field].required].sort(), Object.keys(record[field]).sort(), `${field} schema required fields match store shape`);
  }
  for (const role of ['server', 'client', 'headlessClient']) {
    assert.deepEqual([...schema.$defs.roleEvidence.required].sort(), Object.keys(record.roles[role]).sort());
  }
  assert.deepEqual([...schema.properties.modProfile.properties.entries.items.required].sort(), Object.keys(record.modProfile.entries[0] || { workshopId: null, name: null, version: null, sha256: null }).sort());
});
