'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const repo = path.resolve(__dirname, '..');
const config = fs.readFileSync(path.join(repo, 'a3ue-extender', 'addons', 'fires', 'config.cpp'), 'utf8');
const observer = fs.readFileSync(path.join(repo, 'a3ue-extender', 'addons', 'fires', 'functions', 'fn_registerArtilleryObserver.sqf'), 'utf8');

test('artillery shot observer is an idempotent server and HC postInit mission observer', () => {
  assert.match(config, /class registerArtilleryObserver\s*\{\s*postInit\s*=\s*1;\s*\}/);
  assert.match(observer, /isServer\s*\|\|\s*\{!hasInterface\}/);
  assert.match(observer, /WA_A3UE_Fires_ArtilleryObserverRegistered/);
  assert.match(observer, /addMissionEventHandler\s*\[\s*"ArtilleryShellFired"/);
  assert.match(observer, /_this params \["_vehicle", "_weapon", "_ammo", "_gunner", "_instigator", "_artilleryTarget", "_targetPosition", "_shell"\]/);
});

test('artillery observer filters to local A3U-marked assets and caps diagnostic volume', () => {
  assert.match(observer, /isNull _vehicle \|\| \{!local _vehicle\}/);
  assert.match(observer, /getVariable \["shellType", ""\]/);
  assert.match(observer, /_count >= 128/);
  assert.match(observer, /shot_observed/);
  assert.match(observer, /observer_registered/);
});

test('artillery observer reports only and does not request or perform fire actions', () => {
  for (const forbidden of [
    'doArtilleryFire', 'commandArtilleryFire', 'A3A_fnc_requestArtillery',
    'A3A_fnc_createSupport', 'createVehicle', 'removeAllEventHandlers',
  ]) {
    assert.equal(observer.includes(forbidden), false, `unexpected active operation: ${forbidden}`);
  }
  assert.match(observer, /diag_log format/);
  assert.match(observer, /missionNamespace setVariable/);
  assert.doesNotMatch(observer, /_vehicle\s+setVariable/);
});
