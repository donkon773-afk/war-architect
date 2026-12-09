'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '..');
const probePath = path.join(__dirname, 'arma', 'stage7-snapshot-probe.sqf');
const readmePath = path.join(__dirname, 'arma', 'README-stage7-snapshot-probe.md');

function stripSqfCommentsAndStrings(source) {
  return source
    .replace(/\/\*[\s\S]*?\*\//g, ' ')
    .replace(/\/\/[^\r\n]*/g, ' ')
    .replace(/"(?:[^"]|"")*"/g, ' ');
}

test('Stage 7 disposable probe is explicit opt-in, bounded, observational, and documented', () => {
  const source = fs.readFileSync(probePath, 'utf8');
  const executable = stripSqfCommentsAndStrings(source);
  const readme = fs.readFileSync(readmePath, 'utf8');

  assert.match(source, /WA_A3UE_PROBE_OPT_IN/);
  assert.match(source, /WA_A3UE_PROBE_CONFIRMATION/);
  assert.match(source, /READ_ONLY_STAGE7/);
  assert.match(source, /\[WA_A3UE_SNAPSHOT_PROBE\]\[SKIP\]/);
  assert.match(source, /\[WA_A3UE_SNAPSHOT_PROBE\]\[END\]/);
  assert.match(source, /\[WA_A3UE_SNAPSHOT_PROBE\]\[PATCH_CHECK\]/);
  assert.match(source, /CfgPatches.*A3_Characters_F/);
  for (const token of [
    'nearTargets', 'targets', 'targetKnowledge', 'groupOwner', 'owner', 'local',
    'magazinesAllTurrets', 'allUnits', 'allVehicles', 'allMapMarkers', 'diag_log',
    'serverTime', 'diag_tickTime', 'A3A_resourcesDefenceOcc', 'A3A_resourcesDefenceInv',
  ]) {
    assert.ok(source.includes(token), `probe missing expected read-only sample: ${token}`);
  }
  assert.match(source, /_range max 100\) min 5000/);
  assert.match(source, /_groupLimit max 1\) min 12/);
  assert.match(source, /_contactLimit max 1\) min 24/);
  assert.match(source, /_unitLimit max 1\) min 240/);
  assert.match(source, /_vehicleLimit max 1\) min 120/);
  assert.match(source, /subjectiveCostField3/);
  assert.match(source, /positionAccuracyField5/);
  assert.match(source, /knowledgeErrorMarginField5/);
  assert.match(source, /knowledgePositionField6/);
  assert.doesNotMatch(source, /distanceField3/);

  const forbidden = /\b(?:createVehicle|createVehicleLocal|createUnit|createGroup|deleteVehicle|setPos|setPosATL|setPosASL|setVariable|remoteExec(?:Call)?|addEventHandler|addMissionEventHandler|doMove|doTarget|doFire|fireAtTarget|forceWeaponFire|setVehicleAmmo|addMagazine|removeMagazine|setSkill|sleep|spawn|execVM)\b/i;
  assert.doesNotMatch(executable, forbidden, 'probe must not mutate world/state, dispatch, or launch follow-up code');
  assert.match(readme, /не подключен|not referenced/i);
  assert.match(readme, /server.*HC|HC.*server/i);
  assert.match(readme, /не.*полнот|not proof of a complete/i);
  assert.match(readme, /не запускай|No Arma run/i);
});
