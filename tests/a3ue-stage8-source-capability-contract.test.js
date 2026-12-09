const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '..');
const contractPath = path.join(root, 'a3ue-extender/addons/fires/schema/source-capability-contract.v1.json');

test('Stage 8 source capability contract remains explicitly non-runtime and non-executable', () => {
  const contract = JSON.parse(fs.readFileSync(contractPath, 'utf8'));
  assert.equal(contract.schemaVersion, 1);
  assert.equal(contract.status, 'source-audit-only');
  assert.equal(contract.runtimeVerified, false);
  assert.equal(contract.executionEnabled, false);
  assert.deepEqual(Object.keys(contract.capabilities).sort(), [
    'aircraft', 'artillery', 'ballisticMissiles', 'cruiseMissiles', 'radarAndSam'
  ]);
  for (const capability of Object.values(contract.capabilities)) {
    assert.equal(capability.executionEnabled, false);
    assert.equal(typeof capability.status, 'string');
    assert.ok(capability.boundary.length > 0);
    for (const reference of capability.sourceReferences) {
      assert.ok(reference.startsWith('A3A/'));
      assert.equal(path.posix.normalize(reference), reference, `source reference must be normalized: ${reference}`);
    }
  }
  assert.ok(contract.activationRequirements.length >= 4);
});

test('Stage 8 contract does not represent active A3U mutation APIs as safe probes', () => {
  const contract = JSON.parse(fs.readFileSync(contractPath, 'utf8'));
  assert.equal(contract.capabilities.artillery.status, 'native-active-interface-found');
  assert.match(contract.capabilities.artillery.boundary, /active request\/fire flows/);
  assert.equal(contract.capabilities.aircraft.executionEnabled, false);
  assert.match(contract.capabilities.aircraft.boundary, /mutating/);
  assert.equal(contract.capabilities.radarAndSam.executionEnabled, false);
  assert.match(contract.capabilities.radarAndSam.boundary, /snapshot producer/);
  assert.equal(contract.capabilities.ballisticMissiles.status, 'a3u-support-type-unconfirmed');
  assert.equal(contract.capabilities.cruiseMissiles.status, 'native-active-interface-found');
  assert.match(contract.capabilities.cruiseMissiles.boundary, /mission-owned cruise-missile support lifecycle/);
});
