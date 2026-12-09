'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '..');
const read = relative => fs.readFileSync(path.join(root, relative), 'utf8');

test('ADR 0001 matches the source capability contract and passive air boundary', () => {
  const adr = read('a3ue-extender/docs/adr/0001-native-a3u-owns-combat-lifecycle.md');
  const capability = JSON.parse(read('a3ue-extender/addons/fires/schema/source-capability-contract.v1.json'));
  const air = read('a3ue-extender/addons/air/README.md');
  assert.match(adr, /A3U remains the sole owner of radar\/SAM target assignment and firing/);
  assert.match(adr, /must not change A3U radar settings.*create or delete assets/s);
  assert.equal(capability.runtimeVerified, false);
  assert.equal(capability.executionEnabled, false);
  for (const family of Object.values(capability.capabilities)) assert.equal(family.executionEnabled, false);
  assert.match(capability.capabilities.radarAndSam.boundary, /native target assignment and firing remain A3U-owned/);
  assert.match(air, /does not increase the effective air-defense radius/);
  assert.match(air, /does not.*target a SAM.*authorize fire/);
});

test('ADR 0002 describes the implemented owner/nonce checks and does not claim mode-2 is narrowed', () => {
  const adr = read('a3ue-extender/docs/adr/0002-remote-execution-owner-nonce-boundary.md');
  const config = read('a3ue-extender/addons/ai/config.cpp');
  const request = read('a3ue-extender/addons/ai/functions/fn_aiRequestTacticalContacts.sqf');
  const collect = read('a3ue-extender/addons/ai/functions/fn_aiCollectTacticalContacts.sqf');
  const accept = read('a3ue-extender/addons/ai/functions/fn_aiAcceptTacticalContacts.sqf');
  assert.match(adr, /mode-2 policy/);
  assert.match(adr, /not cryptographic peer authentication/);
  assert.match(config, /A3UE_fnc_aiCollectTacticalContacts\s*\{\s*allowedTargets\s*=\s*1/);
  assert.match(config, /A3UE_fnc_aiAcceptTacticalContacts\s*\{\s*allowedTargets\s*=\s*2/);
  assert.match(request, /_ownerId in hcArray/);
  assert.match(request, /remoteExecCall \["A3UE_fnc_aiCollectTacticalContacts"/);
  assert.match(collect, /remoteExecutedOwner != 2/);
  assert.match(accept, /remoteExecutedOwner/);
  assert.match(accept, /_pending deleteAt _nonce/);
  assert.match(accept, /_expectedOwner.*hcArray/s);
});

test('ADR 0003 stays aligned with snapshot rejection and dry-run-only fire behavior', () => {
  const adr = read('a3ue-extender/docs/adr/0003-fire-planner-requires-trusted-snapshot-provider.md');
  const contract = read('a3ue-extender/docs/server-snapshot-contract.md');
  const planner = read('a3ue-extender/addons/fires/functions/fn_planFireTask.sqf');
  const integration = read('a3ue-extender/addons/integration/README.md');
  assert.match(adr, /missing data is\s+never treated as an empty risk set/i);
  assert.match(adr, /dispatchAuthorized=false/);
  assert.match(contract, /partial provider does not set or prove completeness/i);
  assert.match(contract, /fails closed/);
  assert.match(planner, /dispatchAuthorized", false/);
  assert.match(planner, /ASSET_SNAPSHOT_MISSING/);
  assert.match(planner, /FRIENDLY_SNAPSHOT_MISSING/);
  assert.match(integration, /No trusted server snapshot provider is implemented/);
  assert.match(integration, /no A3U action is dispatched/);
});
