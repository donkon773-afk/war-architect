'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { assessWorldCompatibility } = require('../a3ue-extender/addons/maps/compatibility');
const catalog = require('../a3ue-extender/addons/maps/catalog/antistasi-ultimate-v12.0.3-worlds.json');
test('catalog worlds do not infer an active version or patch inventory', () => {
  for (const world of catalog.worlds) {
    const result = assessWorldCompatibility({ worldId: world.worldId });
    assert.equal(result.status, 'unverified');
    assert.equal(result.versionStatus, 'unknown');
    assert.equal(result.patchStatus, 'unknown');
    assert.equal(result.observedVersion, null);
    assert.deepEqual(result.missingPatches, []);
  }
  assert.throws(() => assessWorldCompatibility({ worldId: 'not-a-world' }), RangeError);
});
