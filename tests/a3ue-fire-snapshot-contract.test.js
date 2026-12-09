'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const cp = require('node:child_process');

const root = path.resolve(__dirname, '..');
const helperPath = path.join(root, 'a3ue-extender', 'addons', 'fires', 'functions', 'fn_validateNoFireZoneSnapshot.sqf');
const configPath = path.join(root, 'a3ue-extender', 'addons', 'fires', 'config.cpp');
const vm = path.join(root, 'tools', 'vendor', 'sqfvm-2026.04.03', 'runtime', 'sqfvm_windows_x64', 'sqfvm.exe');

test('fire planner registers and invokes explicit complete no-fire-zone validation', () => {
  const config = fs.readFileSync(configPath, 'utf8');
  const planner = fs.readFileSync(path.join(root, 'a3ue-extender', 'addons', 'fires', 'functions', 'fn_planFireTask.sqf'), 'utf8');
  assert.match(config, /class validateNoFireZoneSnapshot\s*\{\s*\};/);
  assert.match(planner, /WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot/);
  assert.match(planner, /_noFireValidation/);
});

test('no-fire-zone snapshot rejects absent, incomplete, stale and malformed evidence in SQF-VM', () => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const helper = fs.readFileSync(helperPath, 'utf8');
  const script = `WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot={${helper}};\n` + String.raw`
private _check={params ["_condition"];if (!_condition) then {throw "no-fire-zone snapshot assertion failed";};};
private _limits=createHashMapFromArray [["noFireZoneSnapshotMaxAgeSeconds",30]];
private _valid=createHashMapFromArray [["noFireZones",[]],["noFireZonesComplete",true],["noFireZonesMeasuredAt",95]];
private _ok=[_valid,100,_limits] call WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot;
[_ok isEqualTo [true,"OK",[]]] call _check;
private _missing=createHashMapFromArray [["noFireZonesComplete",true],["noFireZonesMeasuredAt",100]];
private _missingResult=[_missing,100,_limits] call WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot;
[_missingResult isEqualTo [false,"NO_FIRE_ZONE_SNAPSHOT_MISSING",[]]] call _check;
private _incomplete=createHashMapFromArray [["noFireZones",[]],["noFireZonesComplete",false],["noFireZonesMeasuredAt",100]];
private _incompleteResult=[_incomplete,100,_limits] call WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot;
[_incompleteResult isEqualTo [false,"NO_FIRE_ZONE_SNAPSHOT_INCOMPLETE",[]]] call _check;
private _stale=createHashMapFromArray [["noFireZones",[]],["noFireZonesComplete",true],["noFireZonesMeasuredAt",69]];
private _staleResult=[_stale,100,_limits] call WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot;
[_staleResult isEqualTo [false,"NO_FIRE_ZONE_SNAPSHOT_STALE",[]]] call _check;
private _badZone=createHashMapFromArray [["protectedSide",east],["centerASL",[0,0]],["radiusM",100]];
private _malformed=createHashMapFromArray [["noFireZones",[_badZone]],["noFireZonesComplete",true],["noFireZonesMeasuredAt",100]];
private _malformedResult=[_malformed,100,_limits] call WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot;
[_malformedResult isEqualTo [false,"NO_FIRE_ZONE_ROW_INVALID",[]]] call _check;
private _largeZone=createHashMapFromArray [["protectedSide",east],["centerASL",[1000001,0,0]],["radiusM",100]];
private _largeSnapshot=createHashMapFromArray [["noFireZones",[_largeZone]],["noFireZonesComplete",true],["noFireZonesMeasuredAt",100]];
private _largeResult=[_largeSnapshot,100,_limits] call WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot;
[_largeResult isEqualTo [false,"NO_FIRE_ZONE_ROW_INVALID",[]]] call _check;
private _zone=createHashMapFromArray [["protectedSide",west],["centerASL",[100,200,0]],["radiusM",500]];
private _withZone=createHashMapFromArray [["noFireZones",[_zone]],["noFireZonesComplete",true],["noFireZonesMeasuredAt",100]];
private _zoneResult=[_withZone,100,_limits] call WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot;
[_zoneResult isEqualTo [true,"OK",[_zone]]] call _check;
diag_log "A3UE_NO_FIRE_ZONE_SNAPSHOT_TEST_OK";`;
  const scriptPath = path.join(require('node:os').tmpdir(), `wa-a3ue-no-fire-zone-${process.pid}.sqf`);
  try {
    fs.writeFileSync(scriptPath, script, 'utf8');
    const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', scriptPath], {
      cwd: root, encoding: 'utf8', windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /A3UE_NO_FIRE_ZONE_SNAPSHOT_TEST_OK/);
  } finally {
    fs.rmSync(scriptPath, { force: true });
  }
});

test('cruise and ballistic fire candidates produce dry-run plans only in SQF-VM', () => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  // SQF-VM does not implement HashMap getOrDefault. Every field used on the
  // valid path is present in the fixture, so replace it with equivalent get.
  const vmCompat = source => source.replace(
    /(\w+)\s+getOrDefault\s+\["([^"]+)",\s*(?:\[\]|[^,\]]+)\]/g,
    '$1 get "$2"',
  )
    .replace('_allowedAmmo getOrDefault [_family, []]', '_allowedAmmo get _family')
    .replace('_costMap getOrDefault [_task get "weaponFamily", -1]', '_costMap get (_task get "weaponFamily")')
    .replace('_ammo getOrDefault [_task get "ammoClass", 0]', '_ammo get (_task get "ammoClass")');
  const fires = path.join(root, 'a3ue-extender', 'addons', 'fires', 'functions');
  const validator = vmCompat(fs.readFileSync(path.join(fires, 'fn_validateFireTask.sqf'), 'utf8'))
    .replace(/\bfinite\s+(\([^)]*\)|[A-Za-z_]\w*)/g, 'true');
  const noFire = vmCompat(fs.readFileSync(helperPath, 'utf8'))
    .replace(/\bfinite\s+(\([^)]*\)|[A-Za-z_]\w*)/g, 'true');
  const planner = vmCompat(fs.readFileSync(path.join(fires, 'fn_planFireTask.sqf'), 'utf8'))
    .replace(/\bfinite\s+(\([^)]*\)|[A-Za-z_]\w*)/g, 'true');
  const script = `
WA_A3UE_Fires_fnc_validateFireTask = { ${validator} };
WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot = { ${noFire} };
WA_A3UE_Fires_fnc_planFireTask = { ${planner} };
private _assertEqual = {params ["_actual", "_expected", "_label"]; if !(_actual isEqualTo _expected) then {throw format ["%1 expected %2 got %3", _label, _expected, _actual];};};
private _limits = createHashMapFromArray [
    ["maxEffectRadiusM", 1000], ["maxShotsPerTask", 4], ["maxFutureSkewSeconds", 1],
    ["maxTaskLifetimeSeconds", 60], ["minTargetConfidence", 0.8], ["maxIntelAgeSeconds", 30],
    ["allowPlayerDesignatedArea", false], ["allowedAmmoByFamily", createHashMapFromArray [
        ["CRUISE", ["TEST_Cruise_Missile"]], ["BALLISTIC", ["TEST_Ballistic_Missile"]]
    ]],
    ["friendlySafetyRadiusM", 100], ["playerSafetyRadiusM", 200], ["exposureSeconds", 1],
    ["friendlySnapshotMaxAgeSeconds", 10], ["noFireZoneSnapshotMaxAgeSeconds", 30],
    ["targetWindowSeconds", 300], ["sideWindowSeconds", 300], ["maxShotsPerTargetWindow", 8],
    ["maxShotsPerSideWindow", 20], ["minTaskIntervalSeconds", 1],
    ["resourceSnapshotMaxAgeSeconds", 10], ["resourceCostPerShotByFamily", createHashMapFromArray [["CRUISE", 100], ["BALLISTIC", 200]]],
    ["assetSnapshotMaxAgeSeconds", 10], ["maximumRangeM", 200000]
];
private _makeAsset = {
    params ["_family", "_ammoClass"];
    createHashMapFromArray [
        ["assetId", format ["test_%1_launcher", _family]], ["side", east], ["weaponFamily", _family],
        ["enabled", true], ["local", true], ["playerControlled", false], ["busy", false],
        ["ownerId", 2], ["measuredAt", 100], ["positionASL", [0,0,0]], ["minimumRangeM", 5000], ["maximumRangeM", 250000],
        ["reloadingUntil", 0], ["readyAt", 0], ["ammoByClass", createHashMapFromArray [[_ammoClass, 2]]]
    ]
};
private _makeTask = {
    params ["_id", "_family", "_ammoClass"];
    createHashMapFromArray [
        ["schemaVersion", 1], ["requestId", _id], ["sessionId", "test_session"], ["missionEpoch", "test_epoch"],
        ["issuerSide", east], ["targetId", "hostile_contact"], ["weaponFamily", _family], ["ammoClass", _ammoClass],
        ["shots", 1], ["effectRadiusM", 100], ["issuedAt", 99], ["expiresAt", 110],
        ["authority", "AUTONOMY"], ["roe", "KNOWN_HOSTILE"]
    ]
};
private _makeSnapshot = {
    params [["_asset", false]];
    createHashMapFromArray [
        ["sessionId", "test_session"], ["missionEpoch", "test_epoch"], ["now", 100],
        ["journalRecovered", true], ["authoritativeServer", true], ["seenRequestIds", []], ["limits", _limits],
        ["targetRecords", [createHashMapFromArray [
            ["recordId", "hostile_contact"], ["side", west], ["positionASL", [100000,100000,0]],
            ["known", true], ["hostile", true], ["confidence", 0.95], ["observedAt", 99], ["kind", "CONTACT"]
        ]]],
        ["noFireZones", []], ["noFireZonesComplete", true], ["noFireZonesMeasuredAt", 100],
        ["assets", if (_asset isEqualType createHashMap) then {[_asset]} else {[]}],
        ["executorOwnerId", 2], ["friendlies", [createHashMapFromArray [
            ["side", east], ["positionASL", [500000,500000,0]], ["measuredAt", 100],
            ["speedMps", 0], ["alive", true], ["isPlayer", false]
        ]]], ["friendlySides", [east]], ["recentFireLog", []],
        ["factionResources", [createHashMapFromArray [["side", east], ["available", 10000], ["reserved", 0], ["measuredAt", 100]]]]
    ]
};
{
    private _family = _x#0;
    private _ammoClass = _x#1;
    private _asset = [_family, _ammoClass] call _makeAsset;
    private _result = [[format ["req_%1", _family], _family, _ammoClass] call _makeTask, [_asset] call _makeSnapshot] call WA_A3UE_Fires_fnc_planFireTask;
    [_result#0, true, format ["%1 dry-run candidate accepted", _family]] call _assertEqual;
    [_result#1, "DRY_RUN_ACCEPTED", format ["%1 plan result", _family]] call _assertEqual;
    [(_result#3) get "mode", "DRY_RUN", format ["%1 mode", _family]] call _assertEqual;
    [(_result#3) get "dispatchAuthorized", false, format ["%1 dispatch remains disabled", _family]] call _assertEqual;
    [(_result#3) get "reservationMade", false, format ["%1 resources are not reserved", _family]] call _assertEqual;
    [(_result#3) get "effects", [], format ["%1 has no live effects", _family]] call _assertEqual;
    [(_result#3) get "weaponFamily", _family, format ["%1 profile family preserved", _family]] call _assertEqual;
} forEach [["CRUISE", "TEST_Cruise_Missile"], ["BALLISTIC", "TEST_Ballistic_Missile"]];

private _ballisticTask = ["req_ballistic_missing", "BALLISTIC", "TEST_Ballistic_Missile"] call _makeTask;
private _missingAsset = [_ballisticTask, [false] call _makeSnapshot] call WA_A3UE_Fires_fnc_planFireTask;
[_missingAsset#0, false, "ballistic plan requires a verified family asset"] call _assertEqual;
[_missingAsset#1, "ASSET_SNAPSHOT_MISSING", "ballistic without an asset stays unavailable"] call _assertEqual;
[(_missingAsset#3) get "dispatchAuthorized", false, "rejected ballistic candidate has no dispatch authority"] call _assertEqual;

private _staleAsset = ["BALLISTIC", "TEST_Ballistic_Missile"] call _makeAsset;
_staleAsset set ["measuredAt", 80];
private _staleResult = [_ballisticTask, [_staleAsset] call _makeSnapshot] call WA_A3UE_Fires_fnc_planFireTask;
[_staleResult#0, false, "stale ballistic launcher evidence is refused"] call _assertEqual;
[((( _staleResult#2) get "details")#0) get "reasonCode", "ASSET_SNAPSHOT_STALE", "stale launcher rejection is diagnosed"] call _assertEqual;
diag_log "A3UE_FIRE_MISSILE_DRY_RUN_VM_OK";
`;
  const temp = fs.mkdtempSync(path.join(require('node:os').tmpdir(), 'wa-a3ue-missile-fire-'));
  try {
    const input = path.join(temp, 'missile-fire.sqf');
    fs.writeFileSync(input, script, 'utf8');
    const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', input], {
      cwd: temp, encoding: 'utf8', windowsHide: true, timeout: 20000, maxBuffer: 1024 * 1024,
    });
    const output = (result.stdout || '') + (result.stderr || '');
    assert.equal(result.status, 0, output || result.error?.message);
    assert.doesNotMatch(output, /\[(ERR|FAT)\]/);
    assert.match(output, /A3UE_FIRE_MISSILE_DRY_RUN_VM_OK/);
  } finally {
    fs.rmSync(temp, { recursive: true, force: true });
  }
});
