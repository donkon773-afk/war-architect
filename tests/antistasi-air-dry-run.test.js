'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cp = require('node:child_process');

const root = path.resolve(__dirname, '..');
const sqfVm = path.join(root, 'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
const airFunctions = path.join(root, 'a3ue-extender/addons/air/functions');

test('Antistasi air dry-run planner and radar validator contracts in SQF-VM', () => {
  assert.ok(fs.existsSync(sqfVm), `SQF-VM not found: ${sqfVm}`);
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'a3ue-air-dry-run-'));
  try {
    const planSource = fs.readFileSync(path.join(airFunctions, 'fn_planEnemyLongRangeSortie.sqf'), 'utf8');
    const radarSource = fs.readFileSync(path.join(airFunctions, 'fn_validateLinkedRadarDryRun.sqf'), 'utf8');
    fs.writeFileSync(path.join(temp, 'plan.sqf'), planSource, 'utf8');
    fs.writeFileSync(path.join(temp, 'radar.sqf'), radarSource, 'utf8');
    const parse = cp.spawnSync(sqfVm, [
      '-a', '--suppress-welcome', '--parse-only',
      '--input-sqf', 'plan.sqf', '--input-sqf', 'radar.sqf',
    ], { cwd: temp, encoding: 'utf8', windowsHide: true, timeout: 20000, maxBuffer: 1024 * 1024 });
    const parseOutput = (parse.stdout || '') + (parse.stderr || '');
    assert.equal(parse.status, 0, parseOutput || parse.error?.message);
    assert.doesNotMatch(parseOutput, /\[(ERR|FAT)\]/);

    // SQF-VM 2026.04.03 does not implement Arma's `finite` unary command.
    // Runtime fixtures use ordinary finite scalars; neutralize only that engine
    // predicate in the temporary VM copy. SQF-VM also lacks hashmap getOrDefault;
    // these fixtures provide every referenced key, so use get in the VM copy.
    // Unmodified sources are parsed above; project source files are never changed.
    const adaptForVm = (source) => source
      .replace(/\bfinite\s+(?:\([^)]*\)|[A-Za-z_]\w*)/g, 'true')
      .replace(/\b([A-Za-z_]\w*)\s+getOrDefault\s+\[\s*("[^"]+")\s*,\s*(?:"[^"]*"|\[\]|-?\d+(?:\.\d+)?|true|false)\s*\]/g, '$1 get $2');
    const vmPlanSource = adaptForVm(planSource);
    const vmRadarSource = adaptForVm(radarSource);
    const script = `
WA_A3UE_Air_fnc_planEnemyLongRangeSortie = {
${vmPlanSource}
};
WA_A3UE_Air_fnc_validateLinkedRadarDryRun = {
${vmRadarSource}
};

private _assertEqual = {
    params ["_actual", "_expected", "_label"];
    if !(_actual isEqualTo _expected) then {
        throw format ["%1: expected %2, got %3", _label, _expected, _actual];
    };
};

private _makeRequest = {
    createHashMapFromArray [
        ["schemaVersion", 1], ["requestId", "req-1"], ["missionEpoch", "epoch-1"],
        ["issuedAtServerTime", 995], ["expiresAtServerTime", 1100],
        ["side", "OCCUPANTS"], ["aircraftClass", "Aircraft_A"],
        ["loadoutId", "Loadout_A"], ["weaponClass", "Weapon_Cruise"],
        ["magazineClass", "Magazine_Cruise"], ["weaponFamily", "CRUISE_MISSILE"],
        ["targetId", "target-1"], ["airbaseId", "airbase-1"],
        ["routeASL", [[0,0,0], [9000,0,0]]]
    ]
};
private _makeSnapshot = {
    params [
        ["_targetPos", [10000,0,0]], ["_hostile", true],
        ["_targetObserved", 1000], ["_snapshotAt", 1000], ["_now", 1000]
    ];
    private _target = createHashMapFromArray [
        ["id", "target-1"], ["side", "INVADERS"], ["positionASL", _targetPos],
        ["observedAtServerTime", _targetObserved], ["alive", true],
        ["known", true], ["hostile", _hostile],
        ["observationSource", "LOCAL_AI_GROUP_KNOWLEDGE"],
        ["sourceGroupId", "group-1"], ["observedByOwnerId", 2]
    ];
    private _airbase = createHashMapFromArray [
        ["id", "airbase-1"], ["side", "OCCUPANTS"], ["positionASL", [0,0,0]],
        ["available", true], ["spawnReady", true]
    ];
    createHashMapFromArray [
        ["missionEpoch", "epoch-1"], ["revision", 7],
        ["snapshotServerTime", _snapshotAt], ["nowServerTime", _now],
        ["provenance", createHashMapFromArray [
            ["producerId", "A3UE_SERVER_LOCAL_KNOWLEDGE"], ["contractVersion", 1],
            ["authoritativeServer", true], ["publisherOwnerId", 2]
        ]],
        ["worldBoundsASL", [-100000,-100000,100000,100000,-1000,10000]],
        ["targetRecords", [_target]], ["airbases", [_airbase]]
    ]
};
private _makeProfile = {
    params [
        ["_minRange", 1000], ["_maxRange", 2000],
        ["_status", "verified"], ["_family", "CRUISE_MISSILE"]
    ];
    createHashMapFromArray [
        ["aircraftClass", "Aircraft_A"], ["side", "OCCUPANTS"],
        ["loadoutId", "Loadout_A"], ["weaponClass", "Weapon_Cruise"],
        ["magazineClass", "Magazine_Cruise"], ["weaponFamily", _family],
        ["trajectory", "nativeCruise"], ["profileStatus", _status],
        ["minRangeM", _minRange], ["maxRangeM", _maxRange],
        ["classPresent", true], ["loadoutPresent", true], ["weaponPresent", true],
        ["magazinePresent", true], ["compatible", true], ["enabled", true]
    ]
};
private _runPlan = {
    params ["_request", "_snapshot", "_profiles"];
    [_request, _snapshot, _profiles] call WA_A3UE_Air_fnc_planEnemyLongRangeSortie
};

// Sortie candidate and its authorization boundary.
private _planResult = [call _makeRequest, [] call _makeSnapshot, [[] call _makeProfile]] call _runPlan;
[_planResult#0, true, "sortie valid candidate"] call _assertEqual;
[_planResult#1, "DRY_RUN_CANDIDATE_ONLY", "sortie candidate reason"] call _assertEqual;
[((_planResult#2) get "authorized"), false, "sortie never authorized"] call _assertEqual;
[((_planResult#2) get "spawnAuthorized"), false, "sortie never spawn-authorized"] call _assertEqual;
[((_planResult#2) get "snapshotPublisherOwnerId"), 2, "sortie captures snapshot publisher"] call _assertEqual;

private _requestMissing = call _makeRequest;
_requestMissing deleteAt "loadoutId";
private _r = [_requestMissing, call _makeSnapshot, [call _makeProfile]] call _runPlan;
[_r#1, "REQUEST_FIELD_MISSING", "missing sortie request field"] call _assertEqual;

private _r = [call _makeRequest, [[10000,0,0], false] call _makeSnapshot, [[] call _makeProfile]] call _runPlan;
[_r#1, "TARGET_NOT_LIVE_KNOWN_HOSTILE", "sortie hostility evidence"] call _assertEqual;

private _wrongPublisherSnapshot = call _makeSnapshot;
private _wrongPublisher = _wrongPublisherSnapshot get "provenance";
_wrongPublisher set ["publisherOwnerId", 42];
private _r = [call _makeRequest, _wrongPublisherSnapshot, [[] call _makeProfile]] call _runPlan;
[_r#1, "SNAPSHOT_PROVENANCE_REJECTED", "sortie rejects non-server publisher"] call _assertEqual;

private _wrongObserverSnapshot = call _makeSnapshot;
private _wrongObserverTarget = (_wrongObserverSnapshot get "targetRecords")#0;
_wrongObserverTarget set ["observedByOwnerId", 42];
private _r = [call _makeRequest, _wrongObserverSnapshot, [[] call _makeProfile]] call _runPlan;
[_r#1, "TARGET_PROVENANCE_REJECTED", "sortie rejects unverified contact owner"] call _assertEqual;

private _missingProvenanceSnapshot = call _makeSnapshot;
_missingProvenanceSnapshot deleteAt "provenance";
private _r = [call _makeRequest, _missingProvenanceSnapshot, [[] call _makeProfile]] call _runPlan;
[_r#1, "SNAPSHOT_FIELD_MISSING", "sortie requires provenance envelope"] call _assertEqual;

private _staleSnapshot = [] call _makeSnapshot;
_staleSnapshot set ["nowServerTime", 1016];
private _r = [call _makeRequest, _staleSnapshot, [[] call _makeProfile]] call _runPlan;
[_r#1, "SNAPSHOT_STALE", "sortie snapshot freshness"] call _assertEqual;

private _r = [call _makeRequest, [[10000,0,0]] call _makeSnapshot, [[1000,2000,"draft"] call _makeProfile]] call _runPlan;
[_r#1, "PROFILE_NOT_VERIFIED", "sortie verified profile gate"] call _assertEqual;

private _r = [call _makeRequest, [[10000,0,0]] call _makeSnapshot, [[1000,2000,"verified","BALLISTIC"] call _makeProfile]] call _runPlan;
[_r#1, "PROFILE_NOT_ALLOWLISTED", "sortie family allowlist gate"] call _assertEqual;

// Profile min/max boundaries are inclusive; outside values fail closed.
private _r = [call _makeRequest, [[10000,0,0]] call _makeSnapshot, [[1000,2000] call _makeProfile]] call _runPlan;
[_r#1, "DRY_RUN_CANDIDATE_ONLY", "sortie min-range boundary"] call _assertEqual;
private _r = [call _makeRequest, [[11000,0,0]] call _makeSnapshot, [[1000,2000] call _makeProfile]] call _runPlan;
[_r#1, "DRY_RUN_CANDIDATE_ONLY", "sortie max-range boundary"] call _assertEqual;
private _r = [call _makeRequest, [[9999.99,0,0]] call _makeSnapshot, [[1000,2000] call _makeProfile]] call _runPlan;
[_r#1, "RELEASE_POINT_INSIDE_PROFILE_MIN_RANGE", "sortie below min range"] call _assertEqual;
private _r = [call _makeRequest, [[11000.01,0,0]] call _makeSnapshot, [[1000,2000] call _makeProfile]] call _runPlan;
[_r#1, "RELEASE_POINT_OUT_OF_PROFILE_RANGE", "sortie above max range"] call _assertEqual;

// Linked radar validator positional contract (14 entries).
private _makeRadarInput = {
    params [
        ["_targetPos", [5000,0,0]], ["_targetAt", 98], ["_frameAt", 98],
        ["_trackAt", 98], ["_localRange", 4500], ["_radarRange", 16000],
        ["_samPos", [0,0,0]], ["_radarPos", [0,0,0]],
        ["_hostile", true], ["_los", true], ["_targetSide", east],
        ["_samSide", west], ["_radarSide", west], ["_frameSide", west],
        ["_expectedId", "radar-1"], ["_sourceId", "radar-1"],
        ["_live", true], ["_enabled", true], ["_stationary", true], ["_hasMissile", true],
        ["_now", 100]
    ];
    [
        _now,
        ["target-1", _targetSide, _targetPos, _targetAt, true, _hostile],
        [_sourceId, _frameSide, _frameAt, [["target-1", _trackAt, _los]]],
        _samPos, _radarPos, _samSide, _radarSide, _localRange, _radarRange,
        _expectedId, _live, _enabled, _stationary, _hasMissile
    ]
};
private _runRadar = { params ["_input"]; _input call WA_A3UE_Air_fnc_validateLinkedRadarDryRun };
private _evalRadar = {
    params ["_args"];
    private _input = _args call _makeRadarInput;
    [_input] call _runRadar
};

// Local branch accepts the inclusive 4500 m boundary and ignores radar evidence.
private _r = [[ [4500,0,0],98,98,98,4500,0,[0,0,0],[],true,true,east,west,sideUnknown,sideUnknown,"","",false,false,false,false,100 ]] call _evalRadar;
[_r, [true, "LOCAL_RANGE"], "local range at 4500 ignores radar"] call _assertEqual;
private _r = [[ [0,0,0],98,98,98,4500.01,16000 ]] call _evalRadar;
[_r, [false, "LOCAL_RANGE_OUT_OF_POLICY"], "local cap above 4500"] call _assertEqual;

// The 2-second age boundary is inclusive for frame, target and matching track.
private _r = [[ [5000,0,0],98,98,98,4500,16000 ]] call _evalRadar;
[_r, [true, "LINKED_RADAR_RANGE"], "frame/target/track age at 2 seconds"] call _assertEqual;
private _r = [[ [5000,0,0],97.99,98,98,4500,16000 ]] call _evalRadar;
[_r, [false, "STALE_TARGET_RECORD"], "target older than 2 seconds"] call _assertEqual;
private _r = [[ [5000,0,0],98,97.99,98,4500,16000 ]] call _evalRadar;
[_r, [false, "STALE_RADAR_FRAME"], "frame older than 2 seconds"] call _assertEqual;
private _r = [[ [5000,0,0],98,98,97.99,4500,16000 ]] call _evalRadar;
[_r, [false, "TRACK_MISSING_STALE_OR_NO_LOS"], "track older than 2 seconds"] call _assertEqual;

// Linked range, 3000 m link, 16000 m ceiling and ASL 3D distance boundaries.
private _r = [[ [16000,0,0],98,98,98,0,16000 ]] call _evalRadar;
[_r, [true, "LINKED_RADAR_RANGE"], "radar range at 16000"] call _assertEqual;
private _r = [[ [16000,0,0],98,98,98,0,16000.01 ]] call _evalRadar;
[_r, [false, "RADAR_RANGE_OUT_OF_POLICY"], "radar cap above 16000"] call _assertEqual;
private _r = [[ [6000,0,0],98,98,98,0,16000,[0,0,0],[3000,0,0] ]] call _evalRadar;
[_r, [true, "LINKED_RADAR_RANGE"], "SAM-radar link at 3000"] call _assertEqual;
private _r = [[ [6000.01,0,0],98,98,98,0,16000,[0,0,0],[3000.01,0,0] ]] call _evalRadar;
[_r, [false, "RADAR_SAM_LINK_TOO_FAR"], "SAM-radar link above 3000"] call _assertEqual;
private _r = [[ [16000.01,0,0],98,98,98,0,16000 ]] call _evalRadar;
[_r, [false, "TARGET_OUT_OF_RANGE"], "target beyond radar range"] call _assertEqual;
private _r = [[ [0,0,4500.1],98,98,98,4500,5000,[0,0,0],[0,0,0] ]] call _evalRadar;
[_r, [true, "LINKED_RADAR_RANGE"], "ASL height participates in 3D distance"] call _assertEqual;

// Caller-supplied trust evidence and identity/locality guards.
private _r = [[ [5000,0,0],98,98,98,4500,16000,[0,0,0],[0,0,0],false ]] call _evalRadar;
[_r, [false, "TARGET_NOT_HOSTILE"], "hostility evidence required"] call _assertEqual;
private _r = [[ [5000,0,0],98,98,98,4500,16000,[0,0,0],[0,0,0],true,false ]] call _evalRadar;
[_r, [false, "TRACK_MISSING_STALE_OR_NO_LOS"], "clear LOS evidence required"] call _assertEqual;
private _r = [[ [5000,0,0],98,98,98,4500,16000,[0,0,0],[0,0,0],true,true,civilian ]] call _evalRadar;
[_r, [false, "UNKNOWN_TARGET_SIDE"], "combat target side required"] call _assertEqual;
private _r = [[ [5000,0,0],98,98,98,4500,16000,[0,0,0],[0,0,0],true,true,west,west,west,west ]] call _evalRadar;
[_r, [true, "LINKED_RADAR_RANGE"], "hostility is explicit not inferred from side inequality"] call _assertEqual;
private _r = [[ [5000,0,0],98,98,98,4500,16000,[0,0,0],[0,0,0],true,true,east,west,west,west,"radar-expected","radar-other" ]] call _evalRadar;
[_r, [false, "RADAR_FRAME_ID_MISMATCH"], "frame identity binding"] call _assertEqual;
private _r = [[ [5000,0,0],98,98,98,4500,16000,[0,0,0],[0,0,0],true,true,east,west,west,east ]] call _evalRadar;
[_r, [false, "SENSOR_SIDE_MISMATCH"], "radar frame side binding"] call _assertEqual;
private _r = [[ [5000,0,0],98,98,98,4500,16000,[0,0,0],[0,0,0],true,true,east,west,west,west,"radar-1","radar-1",false ]] call _evalRadar;
[_r, [false, "RADAR_NOT_LIVE"], "live radar evidence required"] call _assertEqual;
private _r = [[ [5000,0,0],98,98,98,4500,16000,[0,0,0],[0,0,0],true,true,east,west,west,west,"radar-1","radar-1",true,false ]] call _evalRadar;
[_r, [false, "RADAR_NOT_ENABLED"], "enabled radar evidence required"] call _assertEqual;
private _r = [[ [5000,0,0],98,98,98,4500,16000,[0,0,0],[0,0,0],true,true,east,west,west,west,"radar-1","radar-1",true,true,false ]] call _evalRadar;
[_r, [false, "SAM_NOT_STATIONARY"], "stationary SAM required for linked path"] call _assertEqual;
private _r = [[ [5000,0,0],98,98,98,4500,16000,[0,0,0],[0,0,0],true,true,east,west,west,west,"radar-1","radar-1",true,true,true,false ]] call _evalRadar;
[_r, [false, "SAM_NO_MISSILE"], "missile evidence required for linked path"] call _assertEqual;

// Primitive type and positional-contract fail-closed cases.
private _badNow = [] call _makeRadarInput;
_badNow set [0, "100"];
private _r = [_badNow] call _runRadar;
[_r, [false, "INVALID_NOW"], "malformed now type"] call _assertEqual;
private _badFrame = [] call _makeRadarInput;
_badFrame set [2, ["radar-1", west, 98, [["target-1", "98", true]]]];
private _r = [_badFrame] call _runRadar;
[_r, [false, "TRACK_MISSING_STALE_OR_NO_LOS"], "malformed track type"] call _assertEqual;
private _badCount = [] call _makeRadarInput;
_badCount resize 13;
private _r = [_badCount] call _runRadar;
[_r, [false, "INVALID_INPUT_COUNT"], "malformed positional length"] call _assertEqual;

diag_log "ANTISTASI_AIR_DRY_RUN_OK";
`;
    const input = path.join(temp, 'air-dry-run.sqf');
    fs.writeFileSync(input, script, 'utf8');
    const result = cp.spawnSync(sqfVm, ['-a', '--suppress-welcome', '--input-sqf', input], {
      cwd: temp,
      encoding: 'utf8',
      windowsHide: true,
      timeout: 20000,
      maxBuffer: 1024 * 1024,
    });
    const output = (result.stdout || '') + (result.stderr || '');
    assert.equal(result.status, 0, output || result.error?.message);
    assert.doesNotMatch(output, /\[(ERR|FAT)\]/);
    assert.match(output, /ANTISTASI_AIR_DRY_RUN_OK/);
  } finally {
    fs.rmSync(temp, { recursive: true, force: true });
  }
});
