'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.join(__dirname, '..', 'a3ue-extender', 'addons', 'air');
test('physical defence inventory is bounded, local and makes no engagement claim', () => {
  const config = fs.readFileSync(path.join(root, 'config.cpp'), 'utf8');
  const sqf = fs.readFileSync(path.join(root, 'functions', 'fn_queryPhysicalDefenceAssets.sqf'), 'utf8');
  assert.match(config, /class queryPhysicalDefenceAssets\s*\{\s*\}/);
  for (const marker of ['SERVER_LOCAL_ONLY', 'REMOTE_CALL_FORBIDDEN', 'LOCATION_NOT_ACTIVE', 'OBSERVER_RECORD_INVALID', 'INCOMPLETE_OBSERVATION']) assert.ok(sqf.includes(marker));
  assert.match(sqf, /count _records <= 256/);
  for (const gate of [/alive _obj/, /local _obj/, /owner _obj == 2/, /netId _obj isEqualTo _id/, /_expires >= _now/]) assert.match(sqf, gate);
  assert.doesNotMatch(sqf, /\b(createVehicle|createUnit|remoteExec|doFire|setVariable|addWaypoint)\b/i);
});
