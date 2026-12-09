'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.join(__dirname, '..', 'a3ue-extender', 'addons', 'air');
test('aircraft config inspection is registered and stays server-local and observational', () => {
  const config = fs.readFileSync(path.join(root, 'config.cpp'), 'utf8');
  const sqf = fs.readFileSync(path.join(root, 'functions', 'fn_inspectAircraftClasses.sqf'), 'utf8');
  assert.match(config, /class inspectAircraftClasses\s*\{\s*\}/);
  assert.match(sqf, /!isServer/);
  assert.match(sqf, /isRemoteExecuted/);
  assert.match(sqf, /count _classes > 32/);
  assert.match(sqf, /configFile\s*>>\s*"CfgVehicles"/);
  assert.match(sqf, /isKindOf\s*\["Plane",\s*_cfg\]/);
  for (const marker of ['flightVerified', 'loadoutVerified', 'dispatchAuthorized']) {
    assert.match(sqf, new RegExp(`\\["${marker}", false\\]`));
  }
  assert.doesNotMatch(sqf, /\b(createVehicle|createUnit|remoteExec|doFire|setVelocity|addWaypoint)\b/i);
});
