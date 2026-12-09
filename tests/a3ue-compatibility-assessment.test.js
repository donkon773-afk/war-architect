'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { assessCompatibility } = require('../a3ue-extender/compatibility-assessment');
test('unknown observations never certify compatibility', () => {
  const r = assessCompatibility({ expectedVersion: '12.0.3', requiredPatches: ['A3A_core'] });
  assert.equal(r.status, 'unverified'); assert.equal(r.patchStatus, 'unknown'); assert.equal(r.versionStatus, 'unknown');
});
test('version mismatch and missing patches block even when another observation matches', () => {
  const r = assessCompatibility({ expectedVersion: '12.0.3', observedVersion: '12.2.0', requiredPatches: ['A3A_core', 'CBA_Main'], activePatches: ['a3a_CORE'] });
  assert.equal(r.status, 'blocked'); assert.equal(r.versionStatus, 'mismatch'); assert.deepEqual(r.missingPatches, ['CBA_Main']);
});
test('matching observations stay unverified because behavioral conflicts are unknown', () => {
  const r = assessCompatibility({ expectedVersion: '12.0.3', observedVersion: '12.0.3', requiredPatches: ['A3A_core', 'a3a_CORE'], activePatches: ['A3A_CORE'] });
  assert.equal(r.status, 'unverified'); assert.equal(r.patchStatus, 'present'); assert.deepEqual(r.missingPatches, []);
});
test('malformed inputs fail closed', () => {
  assert.throws(() => assessCompatibility({ expectedVersion: 'latest', requiredPatches: [] }));
  assert.throws(() => assessCompatibility({ expectedVersion: '12.0.3', requiredPatches: [''] }));
  assert.throws(() => assessCompatibility({ expectedVersion: '12.0.3', requiredPatches: [], activePatches: null }));
});

test('world assessment uses pinned catalog without interpreting installed scan as active runtime', () => {
  const { assessWorldCompatibility } = require('../a3ue-extender/addons/maps');
  const r = assessWorldCompatibility({ worldId: 'altis', observedVersion: '12.2.0' });
  assert.equal(r.worldId, 'Altis'); assert.equal(r.expectedVersion, '12.0.3');
  assert.equal(r.status, 'blocked'); assert.equal(r.patchStatus, 'unknown');
  assert.throws(() => assessWorldCompatibility({ worldId: 'Altis', activePatchInventory: { patches: [] } }));
  const missing = assessWorldCompatibility({ worldId: 'Altis', activePatchInventory: { complete: true, patches: [] } });
  assert.equal(missing.status, 'blocked'); assert.ok(missing.missingPatches.includes('A3A_core'));
  assert.throws(() => assessWorldCompatibility({ worldId: 'no-such-world' }));
});
