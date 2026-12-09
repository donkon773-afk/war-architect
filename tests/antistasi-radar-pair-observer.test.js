'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const cp = require('node:child_process');

const root = path.resolve(__dirname, '..');
const air = path.join(root, 'a3ue-extender', 'addons', 'air');
const functionFiles = [
  'fn_buildRadarCoverageObservation.sqf',
  'fn_checkRadarCoverageSampleRate.sqf',
  'fn_getRadarTemplateClasses.sqf',
  'fn_onRadarPairAIVehInit.sqf',
  'fn_onRadarPairLocationSpawned.sqf',
  'fn_pruneRadarCoverageSampleTicks.sqf',
  'fn_queryRadarCoverageObservation.sqf',
  'fn_reconcileRadarPairs.sqf',
  'fn_registerRadarPairObserver.sqf',
  'fn_resolveRadarTemplateRole.sqf',
  'fn_sampleRadarPairSensors.sqf',
  'fn_shouldLogSensorSummary.sqf',
  'fn_summarizeSensorContactRows.sqf',
];
const vm = path.join(root, 'tools', 'vendor', 'sqfvm-2026.04.03', 'runtime', 'sqfvm_windows_x64', 'sqfvm.exe');

test('passive A3U radar/SAM observer is registered and fail-closed on lifecycle evidence', () => {
  const config = fs.readFileSync(path.join(air, 'config.cpp'), 'utf8');
  assert.match(config, /class registerRadarPairObserver\s*\{\s*postInit\s*=\s*1;/);
  for (const name of ['buildRadarCoverageObservation', 'checkRadarCoverageSampleRate', 'getRadarTemplateClasses', 'onRadarPairAIVehInit', 'onRadarPairLocationSpawned', 'pruneRadarCoverageSampleTicks', 'queryRadarCoverageObservation', 'reconcileRadarPairs', 'sampleRadarPairSensors', 'shouldLogSensorSummary', 'summarizeSensorContactRows']) {
    assert.match(config, new RegExp(`class ${name}\\s*\\{\\s*\\};`));
  }
  assert.match(config, /class resolveRadarTemplateRole\s*\{\s*\};/);

  const source = Object.fromEntries(functionFiles.map(name => [name, fs.readFileSync(path.join(air, 'functions', name), 'utf8')]));
  assert.match(source['fn_registerRadarPairObserver.sqf'], /AIVehInit/);
  assert.match(source['fn_registerRadarPairObserver.sqf'], /locationSpawned/);
  assert.match(source['fn_registerRadarPairObserver.sqf'], /isServer \|\| \{!hasInterface\}/);
  assert.match(source['fn_onRadarPairLocationSpawned.sqf'], /"Milbase", "Airport"/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /"A3A_samMarker"/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /"vehicleRadar"/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /"vehicleSam"/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /local _vehicle/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /private _isRadar = _role isEqualTo "RADAR"/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /private _isSam = _role isEqualTo "SAM"/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /roleSource=%2/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /WA_A3UE_Air_fnc_resolveRadarTemplateRole/);
  assert.match(source['fn_resolveRadarTemplateRole.sqf'], /B_T_SAM_System_03_F/);
  assert.match(source['fn_resolveRadarTemplateRole.sqf'], /B_T_Radar_System_01_F/);
  assert.match(source['fn_resolveRadarTemplateRole.sqf'], /A3U_AEGIS_TROPICAL_ROLE_OVERRIDE/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /expiresAtTick/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /_logs < 128/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /_sensorSampleBudget = 8/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /_now \+ 20/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /if \(_pairChanged\) then \{_nextSensorSampleTick = 0\}/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /private _lastLoggedSummary = if \(_pairChanged\) then \{\[\]\} else \{_oldPair getOrDefault \["lastLoggedSensorSummary", \[\]\]\}/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /if \(_pairChanged\) then \{""\} else \{_oldPair getOrDefault \["sensorError", ""\]\}/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /if \(!_pairChanged\) then \{/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /event=SENSOR_SUMMARY/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /radarSource=radar radarContacts=%13 samSource=SAM samContacts=%14/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /sharedRangeCount=%15 sharedRangeSamples=%16/);
  assert.match(source['fn_registerRadarPairObserver.sqf'], /WA_A3UE_Air_RadarPairSensorLogCount/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /WA_A3UE_Air_fnc_shouldLogSensorSummary/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /lastLoggedSensorSummary/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /sensorSummaryTick/);
  assert.match(source['fn_shouldLogSensorSummary.sqf'], /_pairLogCount >= 64/);
  assert.match(source['fn_shouldLogSensorSummary.sqf'], /_globalLogCount >= 512/);
  assert.match(source['fn_shouldLogSensorSummary.sqf'], /_now \+ 60/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /_expireIfStale/);
  for (const reason of ['FACTION_MAP_UNRESOLVED_TTL', 'TEMPLATE_ROLE_UNRESOLVED_TTL', 'UNRESOLVED_LOCATION_TTL']) {
    assert.match(source['fn_reconcileRadarPairs.sqf'], new RegExp(reason));
  }
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /local _radar/);
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /local _sam/);
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /getSensorTargets _radar/);
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /getSensorTargets _sam/);
  assert.doesNotMatch(source['fn_sampleRadarPairSensors.sqf'], /\[true,\s*"OK",\s*_summary\]/);
  assert.match(source['fn_queryRadarCoverageObservation.sqf'], /!isServer \|\| \{clientOwner != 2\}/);
  assert.match(source['fn_queryRadarCoverageObservation.sqf'], /isRemoteExecuted/);
  assert.match(source['fn_queryRadarCoverageObservation.sqf'], /owner _radar == 2/);
  assert.match(source['fn_queryRadarCoverageObservation.sqf'], /owner _sam == 2/);
  assert.match(source['fn_queryRadarCoverageObservation.sqf'], /WA_A3UE_Air_fnc_sampleRadarPairSensors/);
  assert.match(source['fn_queryRadarCoverageObservation.sqf'], /WA_A3UE_Air_fnc_buildRadarCoverageObservation/);
  assert.match(source['fn_checkRadarCoverageSampleRate.sqf'], /SAMPLE_RATE_LIMITED/);
  assert.match(source['fn_queryRadarCoverageObservation.sqf'], /WA_A3UE_Air_fnc_checkRadarCoverageSampleRate/);
  assert.match(source['fn_queryRadarCoverageObservation.sqf'], /WA_A3UE_Air_fnc_pruneRadarCoverageSampleTicks/);
  assert.match(source['fn_buildRadarCoverageObservation.sqf'], /NOT_IDENTIFIABLE_FROM_SIDEWIDE_DATALINK/);
  assert.match(source['fn_buildRadarCoverageObservation.sqf'], /radarSamOverlapTrackIds/);
  assert.match(source['fn_registerRadarPairObserver.sqf'], /WA_A3UE_Air_RadarCoverageSampleTicks/);
  const pairChangedAt = source['fn_reconcileRadarPairs.sqf'].indexOf('private _pairChanged =');
  const summaryCarryAt = source['fn_reconcileRadarPairs.sqf'].indexOf('if !(_previousSummary isEqualTo []) then {');
  assert.ok(pairChangedAt >= 0 && summaryCarryAt > pairChangedAt, 'pair identity must be checked before previous sensor summaries are reused');
  assert.match(source['fn_summarizeSensorContactRows.sqf'], /count _radarRows > 512/);
  assert.match(source['fn_summarizeSensorContactRows.sqf'], /_sharedIds resize 16/);
  assert.match(source['fn_summarizeSensorContactRows.sqf'], /count _diagnosticRows < 8/);
  assert.match(source['fn_summarizeSensorContactRows.sqf'], /_radarDiagnosticRows, _samDiagnosticRows/);
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /typeOf _target/);
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /str \(side _target\)/);
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /TARGET_DIAGNOSTIC_LIMIT_EXCEEDED/);
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /TARGET_SENSOR_NAME_INVALID/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /count _current >= 256/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /forEach _candidateKeys/);
  assert.doesNotMatch(source['fn_reconcileRadarPairs.sqf'], /forEach vehicles/);
  assert.match(source['fn_onRadarPairAIVehInit.sqf'], /WA_A3UE_Air_RadarPairCandidates/);
  assert.match(source['fn_onRadarPairAIVehInit.sqf'], /CANDIDATE_CACHE_LIMIT/);
  assert.match(source['fn_onRadarPairLocationSpawned.sqf'], /count _locations >= 512/);
  assert.match(source['fn_onRadarPairLocationSpawned.sqf'], /LOCATION_DESPAWNED/);
  assert.match(source['fn_onRadarPairLocationSpawned.sqf'], /PAIR_CLEANUP reason=LOCATION_DESPAWNED/);
  assert.match(source['fn_onRadarPairLocationSpawned.sqf'], /A3A_samMarker/);
  assert.match(source['fn_onRadarPairLocationSpawned.sqf'], /count _candidate == 5/);
  assert.match(source['fn_onRadarPairAIVehInit.sqf'], /diag_tickTime\]\];/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /_candidateTtlSeconds = 30/);
  assert.match(source['fn_reconcileRadarPairs.sqf'], /event=CANDIDATE_CLEANUP reason=%1/);
  const refreshAt = source['fn_reconcileRadarPairs.sqf'].indexOf('_candidates set [_id, [_vehicle, _eventSide, _eventClass, _eventOwner, _observedAt]];');
  const expireAt = source['fn_reconcileRadarPairs.sqf'].indexOf('"UNRESOLVED_LOCATION_TTL"] call _expireIfStale');
  assert.ok(refreshAt >= 0 && expireAt > refreshAt, 'active-location candidates must refresh before unmatched TTL is evaluated');
  assert.match(source['fn_registerRadarPairObserver.sqf'], /A3A_Events_fnc_removeEventListener/);
  assert.match(source['fn_registerRadarPairObserver.sqf'], /LOCATION_LISTENER_FAILED_AIVEHINIT_ROLLED_BACK/);
  assert.match(fs.readFileSync(path.join(air, 'README.md'), 'utf8'), /does not increase the effective air-defense radius/i);

  const joined = Object.values(source).join('\n');
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /getPosASL _sensor/);
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /getPosASL _target/);
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /vectorDistance/);
  assert.match(source['fn_sampleRadarPairSensors.sqf'], /round \(_distance3D \* 10\) \/ 10/);
  assert.match(source['fn_summarizeSensorContactRows.sqf'], /sharedRangeRows/);
  assert.match(source['fn_summarizeSensorContactRows.sqf'], /sharedRangeCount/);
  for (const forbidden of [/\breportRemoteTarget\b/, /\bconfirmSensorTarget\b/, /\bdoTarget\b/, /\bfireAtTarget\b/, /\bcreateVehicle\b/, /\bdeleteVehicle\b/, /\bsetVehicleRadar\b/]) {
    assert.doesNotMatch(joined, forbidden);
  }
  assert.doesNotMatch(joined, /(?:_vehicle|_object|_radar|_sam)\s+setVariable\s*\[/);
});

test('server radar coverage observation stays bound to native Data Link evidence in SQF-VM', () => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const helper = fs.readFileSync(path.join(air, 'functions', 'fn_buildRadarCoverageObservation.sqf'), 'utf8');
  const script = `WA_A3UE_Air_fnc_buildRadarCoverageObservation={${helper}};\n` + String.raw`
private _check={params ["_condition",["_reason","assertion failed"]];if (!_condition) then {throw _reason;};};
private _pair=createHashMapFromArray [["marker","base_1"],["side",east],["radarNetId","2:11"],["samNetId","2:12"]];
private _summary=[2,1,0,1,1,["target_1"],[],[],[["target_1",13000,12000]],1];
private _valid=[_pair,_summary,50,2] call WA_A3UE_Air_fnc_buildRadarCoverageObservation;
[_valid#0 && {_valid#1 isEqualTo "RADAR_SAM_OVERLAP_NO_SOURCE_ATTRIBUTION"}] call _check;
private _observation=_valid#2;
[_observation get "schema" isEqualTo "WA_A3UE_RADAR_LINK_OBSERVATION_V1"] call _check;
[_observation get "ownerId" isEqualTo 2] call _check;
[_observation get "radarSamOverlapTrackIds" isEqualTo ["target_1"]] call _check;
[_observation get "sourceAttribution" isEqualTo "NOT_IDENTIFIABLE_FROM_SIDEWIDE_DATALINK"] call _check;
[_observation get "nativeRangeEffect" isEqualTo "NONE"] call _check;
[isNil {_observation get "targetPosition"}] call _check;

private _noShared=[_pair,[0,0,0,0,0,[],[],[],[],0],51,2] call WA_A3UE_Air_fnc_buildRadarCoverageObservation;
[_noShared#0 && {_noShared#1 isEqualTo "NO_RADAR_SAM_TRACK_OVERLAP"}] call _check;
[_noShared#2 get "radarSamOverlapTrackIds" isEqualTo []] call _check;

private _headless=[_pair,_summary,52,4] call WA_A3UE_Air_fnc_buildRadarCoverageObservation;
[_headless isEqualTo [false,"NOT_SERVER_OWNER",createHashMap]] call _check;
private _mismatch=[_pair,[2,1,0,1,1,["target_2"],[],[],[["target_1",13000,12000]],1],53,2] call WA_A3UE_Air_fnc_buildRadarCoverageObservation;
[_mismatch#1 isEqualTo "SHARED_TRACK_ROW_INVALID"] call _check;
private _duplicate=[_pair,[2,2,0,2,2,["target_1","target_2"],[],[],[["target_1",13000,12000],["target_1",13000,12000]],2],54,2] call WA_A3UE_Air_fnc_buildRadarCoverageObservation;
[_duplicate#1 isEqualTo "SHARED_TRACK_ROW_INVALID"] call _check;
private _badDistance=[_pair,[2,1,0,1,1,["target_1"],[],[],[["target_1",-1,12000]],1],55,2] call WA_A3UE_Air_fnc_buildRadarCoverageObservation;
[_badDistance#1 isEqualTo "SHARED_TRACK_ROW_INVALID"] call _check;
private _countMismatch=[_pair,[2,1,0,1,0,["target_1"],[],[],[["target_1",13000,12000]],1],56,2] call WA_A3UE_Air_fnc_buildRadarCoverageObservation;
[_countMismatch#1 isEqualTo "SENSOR_SUMMARY_COUNTS_INCONSISTENT"] call _check;
diag_log "RADAR_SERVER_COVERAGE_OBSERVATION_VM_OK";`;
  const pathToScript = path.join(require('node:os').tmpdir(), `wa-radar-coverage-${process.pid}.sqf`);
  try {
    fs.writeFileSync(pathToScript, script, 'utf8');
    const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', pathToScript], {
      cwd: root, encoding: 'utf8', windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /RADAR_SERVER_COVERAGE_OBSERVATION_VM_OK/);
  } finally {
    fs.rmSync(pathToScript, { force: true });
  }
});

test('server radar coverage sample rate is bounded in SQF-VM', () => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const helper = fs.readFileSync(path.join(air, 'functions', 'fn_checkRadarCoverageSampleRate.sqf'), 'utf8');
  const script = `WA_A3UE_Air_fnc_checkRadarCoverageSampleRate={${helper}};\n` + String.raw`
private _check={params ["_actual","_expected"];if !(_actual isEqualTo _expected) then {throw format ["rate gate expected %1 got %2",_expected,_actual];};};
[[10,-1,true,0] call WA_A3UE_Air_fnc_checkRadarCoverageSampleRate,[true,"SAMPLE_ALLOWED"]] call _check;
[[10,6,false,1] call WA_A3UE_Air_fnc_checkRadarCoverageSampleRate,[true,"SAMPLE_ALLOWED"]] call _check;
[[9,6,false,1] call WA_A3UE_Air_fnc_checkRadarCoverageSampleRate,[false,"SAMPLE_RATE_LIMITED"]] call _check;
[[10,11,false,1] call WA_A3UE_Air_fnc_checkRadarCoverageSampleRate,[false,"INVALID_LAST_SAMPLE"]] call _check;
[[10,-1,true,256] call WA_A3UE_Air_fnc_checkRadarCoverageSampleRate,[false,"SAMPLE_LEDGER_LIMIT"]] call _check;
diag_log "RADAR_SERVER_COVERAGE_RATE_VM_OK";`;
  const pathToScript = path.join(require('node:os').tmpdir(), `wa-radar-rate-${process.pid}.sqf`);
  try {
    fs.writeFileSync(pathToScript, script, 'utf8');
    const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', pathToScript], {
      cwd: root, encoding: 'utf8', windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /RADAR_SERVER_COVERAGE_RATE_VM_OK/);
  } finally {
    fs.rmSync(pathToScript, { force: true });
  }
});

test('radar sample cooldown ledger prunes inactive pair keys in SQF-VM', () => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const helper = fs.readFileSync(path.join(air, 'functions', 'fn_pruneRadarCoverageSampleTicks.sqf'), 'utf8');
  const script = `WA_A3UE_Air_fnc_pruneRadarCoverageSampleTicks={${helper}};\n` + String.raw`
private _check={params ["_actual","_expected"];if !(_actual isEqualTo _expected) then {throw format ["sample ledger expected %1 got %2",_expected,_actual];};};
private _ticks=createHashMapFromArray [["active|WEST",12],["stale|EAST",15]];
private _pairs=createHashMapFromArray [["active|WEST",createHashMap]];
private _result=[_ticks,_pairs] call WA_A3UE_Air_fnc_pruneRadarCoverageSampleTicks;
[_result#0,true] call _check;
[_result#1,"OK"] call _check;
[keys (_result#2),["active|WEST"]] call _check;
private _bad=[[],_pairs] call WA_A3UE_Air_fnc_pruneRadarCoverageSampleTicks;
[_bad#0,false] call _check;
[_bad#1,"INVALID_LEDGER"] call _check;
diag_log "RADAR_SAMPLE_LEDGER_PRUNE_VM_OK";`;
  const pathToScript = path.join(require('node:os').tmpdir(), `wa-radar-prune-${process.pid}.sqf`);
  try {
    fs.writeFileSync(pathToScript, script, 'utf8');
    const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', pathToScript], {
      cwd: root, encoding: 'utf8', windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /RADAR_SAMPLE_LEDGER_PRUNE_VM_OK/);
  } finally {
    fs.rmSync(pathToScript, { force: true });
  }
});

test('sensor contact summary is bounded and identifies only radar-to-SAM datalink overlap in SQF-VM', () => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const helper = fs.readFileSync(path.join(air, 'functions', 'fn_summarizeSensorContactRows.sqf'), 'utf8');
  const script = `WA_A3UE_Air_fnc_summarizeSensorContactRows={${helper}};\n` + String.raw`
private _check={params ["_condition"];if (!_condition) then {throw "sensor contact summary assertion failed";};};
private _radar=[["contact_1","air","enemy",["activeradar"],"plane_class","EAST",14300],["contact_2","ground","enemy",["datalink"],"tank_class","EAST",3000]];
private _sam=[["contact_1","air","enemy",["datalink"],"plane_class","EAST",12000],["contact_3","air","enemy",["datalink"],"missile_class","EAST",4000]];
private _summary=[_radar,_sam] call WA_A3UE_Air_fnc_summarizeSensorContactRows;
[_summary isEqualTo [true,"OK",[2,2,1,2,1,["contact_1"],[["contact_1","air","enemy",["activeradar"],"plane_class","EAST",14300],["contact_2","ground","enemy",["datalink"],"tank_class","EAST",3000]],[["contact_1","air","enemy",["datalink"],"plane_class","EAST",12000],["contact_3","air","enemy",["datalink"],"missile_class","EAST",4000]],[["contact_1",14300,12000]],1]]] call _check;
private _badRow=[[ ["contact_1","air","enemy",[1]] ],[]] call WA_A3UE_Air_fnc_summarizeSensorContactRows;
[_badRow isEqualTo [false,"SENSOR_NAME_INVALID",[]]] call _check;
private _duplicateAndEmpty=[[ ["contact_1","air","enemy",["activeradar"]],["contact_1","air","enemy",["activeradar"]],["","air","enemy",["activeradar"]] ],[ ["contact_1","air","enemy",["datalink"]] ]] call WA_A3UE_Air_fnc_summarizeSensorContactRows;
[_duplicateAndEmpty isEqualTo [true,"OK",[1,1,0,1,1,["contact_1"],[],[],[],0]]] call _check;
private _duplicateDistances=[[ ["contact_1","air","enemy",["activeradar"],"plane_class","EAST",14300],["contact_1","air","enemy",["activeradar"],"plane_class","EAST",14100] ],[ ["contact_1","air","enemy",["datalink"],"plane_class","EAST",12000],["contact_1","air","enemy",["datalink"],"plane_class","EAST",11800] ]] call WA_A3UE_Air_fnc_summarizeSensorContactRows;
[_duplicateDistances isEqualTo [true,"OK",[1,1,0,1,1,["contact_1"],[["contact_1","air","enemy",["activeradar"],"plane_class","EAST",14300],["contact_1","air","enemy",["activeradar"],"plane_class","EAST",14100]],[["contact_1","air","enemy",["datalink"],"plane_class","EAST",12000],["contact_1","air","enemy",["datalink"],"plane_class","EAST",11800]],[ ["contact_1",14100,11800] ],1]]] call _check;
private _manyRadar=[]; private _manySam=[];
for "_i" from 1 to 20 do {private _id=format ["shared_%1",_i];_manyRadar pushBack [_id,"air","enemy",["activeradar"]];_manySam pushBack [_id,"air","enemy",["datalink"]];};
private _truncated=[_manyRadar,_manySam] call WA_A3UE_Air_fnc_summarizeSensorContactRows;
private _truncatedSummary=_truncated select 2;
[(_truncated select 0) && {(_truncatedSummary select 4) == 20} && {count (_truncatedSummary select 5) == 16}] call _check;
private _diagnosticRadar=[]; private _diagnosticSam=[];
for "_i" from 1 to 12 do {private _row=[format ["diag_%1",_i],"air","unknown",["activeradar"],"plane_class","WEST"];_diagnosticRadar pushBack _row;_diagnosticSam pushBack _row;};
private _diagnostic=[_diagnosticRadar,_diagnosticSam] call WA_A3UE_Air_fnc_summarizeSensorContactRows;
private _diagnosticSummary=_diagnostic select 2;
[(_diagnostic select 0) && {(_diagnosticSummary select 0) == 12} && {(_diagnosticSummary select 1) == 12} && {count (_diagnosticSummary select 6) == 8} && {count (_diagnosticSummary select 7) == 8}] call _check;
[((_diagnosticSummary select 6) select 0) isEqualTo ["diag_1","air","unknown",["activeradar"],"plane_class","WEST"]] call _check;
[((_diagnosticSummary select 9) == 0) && {(_diagnosticSummary select 8) isEqualTo []}] call _check;
private _legacySummary=[[["legacy_1","air","unknown",["activeradar"]]],[]] call WA_A3UE_Air_fnc_summarizeSensorContactRows;
[_legacySummary select 0 && {(_legacySummary select 2) isEqualTo [1,0,0,0,0,[],[],[],[],0]}] call _check;
private _badDiagnostic=[[["bad_1","air","unknown",[],123,"WEST"]],[]] call WA_A3UE_Air_fnc_summarizeSensorContactRows;
[_badDiagnostic isEqualTo [false,"DIAGNOSTIC_FIELD_TYPE_INVALID",[]]] call _check;
private _badDistance=[[ ["bad_distance","air","unknown",[],"plane_class","EAST",-1] ],[]] call WA_A3UE_Air_fnc_summarizeSensorContactRows;
[_badDistance isEqualTo [false,"DISTANCE_FIELD_INVALID",[]]] call _check;
private _tooMany=[];
for "_i" from 1 to 513 do {_tooMany pushBack [format ["n%1",_i],"air","enemy",[]];};
private _bounded=[_tooMany,[]] call WA_A3UE_Air_fnc_summarizeSensorContactRows;
[_bounded isEqualTo [false,"TOO_MANY_ROWS",[]]] call _check;
diag_log "RADAR_PAIR_SENSOR_SUMMARY_TEST_OK";`;
  const pathToScript = path.join(require('node:os').tmpdir(), `wa-radar-sensor-summary-${process.pid}.sqf`);
  try {
    fs.writeFileSync(pathToScript, script, 'utf8');
    const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', pathToScript], {
      cwd: root, encoding: 'utf8', windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /RADAR_PAIR_SENSOR_SUMMARY_TEST_OK/);
  } finally {
    fs.rmSync(pathToScript, { force: true });
  }
});

test('sensor summary log decision retains a changed sample through cooldown and caps logs in SQF-VM', () => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const helper = fs.readFileSync(path.join(air, 'functions', 'fn_shouldLogSensorSummary.sqf'), 'utf8');
  const script = `WA_A3UE_Air_fnc_shouldLogSensorSummary={${helper}};\n` + String.raw`
private _check={params ["_condition"];if (!_condition) then {throw "sensor summary log decision assertion failed";};};
private _initial=[[0],[],0,0,0,0] call WA_A3UE_Air_fnc_shouldLogSensorSummary;
[_initial isEqualTo [true,"LOG",1,60,1,[0]]] call _check;
private _changedDuringCooldown=[[1],[0],20,60,1,1] call WA_A3UE_Air_fnc_shouldLogSensorSummary;
[_changedDuringCooldown isEqualTo [false,"RATE_LIMITED",1,60,1,[0]]] call _check;
private _changedStillStableAfterCooldown=[[1],[0],60,60,1,1] call WA_A3UE_Air_fnc_shouldLogSensorSummary;
[_changedStillStableAfterCooldown isEqualTo [true,"LOG",2,120,2,[1]]] call _check;
private _newerPending=[[2],[1],80,120,2,2] call WA_A3UE_Air_fnc_shouldLogSensorSummary;
[_newerPending isEqualTo [false,"RATE_LIMITED",2,120,2,[1]]] call _check;
private _newestStable=[[2],[1],120,120,2,2] call WA_A3UE_Air_fnc_shouldLogSensorSummary;
[_newestStable isEqualTo [true,"LOG",3,180,3,[2]]] call _check;
private _unchanged=[[2],[2],180,180,3,3] call WA_A3UE_Air_fnc_shouldLogSensorSummary;
[_unchanged isEqualTo [false,"UNCHANGED",3,180,3,[2]]] call _check;
private _pairCap=[[3],[2],180,180,64,3] call WA_A3UE_Air_fnc_shouldLogSensorSummary;
[_pairCap isEqualTo [false,"PAIR_LIMIT_REACHED",64,180,3,[2]]] call _check;
private _globalCap=[[3],[2],180,180,2,512] call WA_A3UE_Air_fnc_shouldLogSensorSummary;
[_globalCap isEqualTo [false,"GLOBAL_LIMIT_REACHED",2,180,512,[2]]] call _check;
private _badClock=[[3],[2],-1,0,0,0] call WA_A3UE_Air_fnc_shouldLogSensorSummary;
[_badClock isEqualTo [false,"INVALID_STATE",0,0,0,[]]] call _check;
diag_log "RADAR_PAIR_SENSOR_LOG_DECISION_TEST_OK";`;
  const pathToScript = path.join(require('node:os').tmpdir(), `wa-radar-sensor-log-decision-${process.pid}.sqf`);
  try {
    fs.writeFileSync(pathToScript, script, 'utf8');
    const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', pathToScript], {
      cwd: root, encoding: 'utf8', windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /RADAR_PAIR_SENSOR_LOG_DECISION_TEST_OK/);
  } finally {
    fs.rmSync(pathToScript, { force: true });
  }
});

test('template class reader validates and deduplicates A3U faction values in SQF-VM', () => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const helper = fs.readFileSync(path.join(air, 'functions', 'fn_getRadarTemplateClasses.sqf'), 'utf8');
  const script = `WA_A3UE_Air_fnc_getRadarTemplateClasses={${helper}};\n` + String.raw`
private _check={params ["_condition"];if (!_condition) then {throw "radar template reader assertion failed";};};
private _empty=[""] call WA_A3UE_Air_fnc_getRadarTemplateClasses;
[_empty isEqualTo [true,[],"OK"]] call _check;
private _single=[["radar_class","radar_class","sam_class"]] call WA_A3UE_Air_fnc_getRadarTemplateClasses;
[_single isEqualTo [true,["radar_class","sam_class"],"OK"]] call _check;
private _wrongType=[123] call WA_A3UE_Air_fnc_getRadarTemplateClasses;
[_wrongType isEqualTo [false,[],"INVALID_TEMPLATE_TYPE"]] call _check;
private _badRow=[["radar_class",123]] call WA_A3UE_Air_fnc_getRadarTemplateClasses;
[_badRow isEqualTo [false,[],"CLASS_NOT_STRING"]] call _check;
private _badArity=[] call WA_A3UE_Air_fnc_getRadarTemplateClasses;
[_badArity isEqualTo [false,[],"INVALID_INPUT"]] call _check;
diag_log "RADAR_PAIR_TEMPLATE_TEST_OK";`;
  const pathToScript = path.join(require('node:os').tmpdir(), `wa-radar-pair-${process.pid}.sqf`);
  try {
    fs.writeFileSync(pathToScript, script, 'utf8');
    const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', pathToScript], {
      cwd: root, encoding: 'utf8', windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /RADAR_PAIR_TEMPLATE_TEST_OK/);
  } finally {
    fs.rmSync(pathToScript, { force: true });
  }
});

test('Aegis Tropical radar/SAM roles are corrected only in the extender observer', () => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const helper = fs.readFileSync(path.join(air, 'functions', 'fn_resolveRadarTemplateRole.sqf'), 'utf8');
  const script = `WA_A3UE_Air_fnc_resolveRadarTemplateRole={${helper}};\n` + String.raw`
private _check={params ["_condition"];if (!_condition) then {throw "radar role resolver assertion failed";};};
private _tropicalSam=["B_T_SAM_System_03_F",["B_T_SAM_System_03_F"],["B_T_Radar_System_01_F"]] call WA_A3UE_Air_fnc_resolveRadarTemplateRole;
[_tropicalSam isEqualTo [true,"SAM","A3U_AEGIS_TROPICAL_ROLE_OVERRIDE"]] call _check;
private _tropicalRadar=["B_T_Radar_System_01_F",["B_T_SAM_System_03_F"],["B_T_Radar_System_01_F"]] call WA_A3UE_Air_fnc_resolveRadarTemplateRole;
[_tropicalRadar isEqualTo [true,"RADAR","A3U_AEGIS_TROPICAL_ROLE_OVERRIDE"]] call _check;
private _temperateRadar=["B_W_Radar_System_01_F",["B_W_Radar_System_01_F"],["B_W_SAM_System_03_F"]] call WA_A3UE_Air_fnc_resolveRadarTemplateRole;
[_temperateRadar isEqualTo [true,"RADAR","TEMPLATE_ROLE"]] call _check;
private _temperateSam=["B_W_SAM_System_03_F",["B_W_Radar_System_01_F"],["B_W_SAM_System_03_F"]] call WA_A3UE_Air_fnc_resolveRadarTemplateRole;
[_temperateSam isEqualTo [true,"SAM","TEMPLATE_ROLE"]] call _check;
private _ambiguous=["CUSTOM_AA",["CUSTOM_AA"],["CUSTOM_AA"]] call WA_A3UE_Air_fnc_resolveRadarTemplateRole;
[_ambiguous isEqualTo [false,"","TEMPLATE_ROLE_AMBIGUOUS"]] call _check;
private _ambiguousTropicalSam=["B_T_SAM_System_03_F",["B_T_SAM_System_03_F"],["B_T_SAM_System_03_F"]] call WA_A3UE_Air_fnc_resolveRadarTemplateRole;
[_ambiguousTropicalSam isEqualTo [false,"","TEMPLATE_ROLE_AMBIGUOUS"]] call _check;
private _ambiguousTropicalRadar=["B_T_Radar_System_01_F",["B_T_Radar_System_01_F"],["B_T_Radar_System_01_F"]] call WA_A3UE_Air_fnc_resolveRadarTemplateRole;
[_ambiguousTropicalRadar isEqualTo [false,"","TEMPLATE_ROLE_AMBIGUOUS"]] call _check;
private _unknown=["UNKNOWN_AA",["RADAR"],["SAM"]] call WA_A3UE_Air_fnc_resolveRadarTemplateRole;
[_unknown isEqualTo [false,"","TEMPLATE_CLASS_UNKNOWN"]] call _check;
private _overrideNotInTemplate=["B_T_SAM_System_03_F",[],["OTHER_SAM"]] call WA_A3UE_Air_fnc_resolveRadarTemplateRole;
[_overrideNotInTemplate isEqualTo [false,"","TEMPLATE_CLASS_UNKNOWN"]] call _check;
diag_log "RADAR_TEMPLATE_ROLE_COMPAT_TEST_OK";`;
  const pathToScript = path.join(require('node:os').tmpdir(), `wa-radar-role-resolver-${process.pid}.sqf`);
  try {
    fs.writeFileSync(pathToScript, script, 'utf8');
    const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', pathToScript], {
      cwd: root, encoding: 'utf8', windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /RADAR_TEMPLATE_ROLE_COMPAT_TEST_OK/);
  } finally {
    fs.rmSync(pathToScript, { force: true });
  }
});

test('SQF-VM parses every new lifecycle observer function', () => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const args = ['-a', '--suppress-welcome', '--parse-only'];
  for (const name of functionFiles) args.push('--input-sqf', path.join(air, 'functions', name));
  const result = cp.spawnSync(vm, args, { cwd: root, encoding: 'utf8', windowsHide: true, timeout: 15000 });
  assert.equal(result.status, 0, result.stdout + result.stderr);
  assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
});
