'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cp = require('node:child_process');
const root = path.resolve(__dirname, '..');
const functions = path.join(root, 'a3ue-extender/addons/air/functions');
const vm = path.join(root, 'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
test('faction aircraft extractor rejects unavailable, malformed and oversized input', () => {
  const source = fs.readFileSync(path.join(functions, 'fn_extractFactionAircraft.sqf'), 'utf8');
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-air-faction-'));
  try {
    const script = `private _fn = {${source}};
private _check = { params ["_actual", "_expected"]; if !(_actual isEqualTo _expected) then {throw format ["expected %1 got %2",_expected,_actual]}; };
private _missing = [createHashMap] call _fn; [_missing#1, "FACTION_AIRCRAFT_CATEGORIES_UNAVAILABLE"] call _check;
private _f = createHashMapFromArray [["vehiclesPlanesCAS", ["planeA", "planeB"]], ["vehiclesPlanesAA", ["planeA"]]];
private _result = [_f] call _fn; [_result#0, true] call _check; [_result#1, "FACTION_AIRCRAFT_CANDIDATES_PARTIAL"] call _check; [_result#2, ["planeA", "planeB"]] call _check;
{_f set [_x, []]} forEach ["vehiclesPlanesLargeCAS", "vehiclesPlanesLargeAA", "vehiclesPlanesTransport", "vehiclesPlanesGunship"];
_result = [_f] call _fn; [_result#1, "FACTION_AIRCRAFT_CANDIDATES_COMPLETE"] call _check;
_f set ["vehiclesPlanesAA", "broken"]; _result = [_f] call _fn; [_result#1, "FACTION_CATEGORY_INVALID"] call _check;
_f set ["vehiclesPlanesAA", [""]]; _result = [_f] call _fn; [_result#1, "FACTION_CLASS_INVALID"] call _check;
private _many = []; for "_i" from 1 to 33 do {_many pushBack str _i}; _f set ["vehiclesPlanesAA", _many];
_result = [_f] call _fn; [_result#1, "FACTION_CLASS_LIMIT_EXCEEDED"] call _check;`;
    fs.writeFileSync(path.join(temp, 'test.sqf'), script);
    const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', 'test.sqf'], {cwd:temp, encoding:'utf8', windowsHide:true, timeout:20000});
    const output = (result.stdout || '') + (result.stderr || '');
    assert.equal(result.status, 0, output || result.error?.message);
    assert.doesNotMatch(output, /\[(ERR|FAT)\]/);
  } finally { fs.rmSync(temp, {recursive:true, force:true}); }
});
test('server faction adapter reads only current explicit A3U factions', () => {
  const source = fs.readFileSync(path.join(functions, 'fn_inspectFactionAircraft.sqf'), 'utf8');
  for (const text of ['SERVER_LOCAL_ONLY', 'REMOTE_CALL_FORBIDDEN', 'A3A_faction_occ', 'A3A_faction_inv', 'WA_A3UE_Air_fnc_inspectAircraftClasses']) assert.ok(source.includes(text));
  assert.match(source, /PARTIAL_TEMPLATE_CONFIG_OBSERVATION/);
  assert.match(source, /COMPLETE_TEMPLATE_CONFIG_OBSERVATION/);
  assert.doesNotMatch(source, /\b(createVehicle|createUnit|remoteExec|setVariable|OO_INIDBI)\b/i);
});
