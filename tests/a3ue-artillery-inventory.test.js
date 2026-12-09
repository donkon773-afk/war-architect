'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cp = require('node:child_process');
const root = path.resolve(__dirname, '..');
const base = path.join(root, 'a3ue-extender/addons/fires');
const vm = path.join(root, 'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
test('marked ammunition summary validates and counts distinct turret magazines', () => {
  const original = fs.readFileSync(path.join(base, 'functions/fn_summarizeArtilleryAmmo.sqf'), 'utf8');
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'wa-artillery-ammo-'));
  try {
    // SQF-VM lacks finite; substitute that predicate only for these finite fixtures.
    const source = original.replace(/finite\s+\(_x#2\)/g, 'true').replace(/finite\s+_x/g, 'true');
    const code = `private _fn = {${source}};
private _check = {params ["_a", "_b"]; if !(_a isEqualTo _b) then {throw format ["expected %1 got %2", _b, _a]}};
private _r = ["HE", [["HE", [0], 5, 1, 2], ["SMOKE", [0], 8, 2, 2], ["HE", [1], 3, 3, 2]]] call _fn;
[_r#0, true] call _check; [_r#2, 8] call _check;
_r = ["HE", []] call _fn; [_r#2, 0] call _check;
_r = ["HE", [["HE", [0], -1]]] call _fn; [_r#1, "MAGAZINE_ROW_INVALID"] call _check;
_r = ["HE", [["HE", [0], 1.5]]] call _fn; [_r#1, "MAGAZINE_ROW_INVALID"] call _check;
_r = ["", []] call _fn; [_r#1, "SHELL_TYPE_INVALID"] call _check;
private _many = []; for "_i" from 1 to 257 do {_many pushBack ["HE",[0],1]};
_r = ["HE", _many] call _fn; [_r#1, "MAGAZINE_ROWS_INVALID"] call _check;`;
    fs.writeFileSync(path.join(temp, 'test.sqf'), code);
    const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', 'test.sqf'], {cwd:temp, encoding:'utf8', windowsHide:true, timeout:20000});
    const output = (result.stdout || '') + (result.stderr || '');
    assert.equal(result.status, 0, output || result.error?.message);
    assert.doesNotMatch(output, /\[(ERR|FAT)\]/);
  } finally { fs.rmSync(temp, {recursive:true, force:true}); }
});
test('artillery candidate inventory has bounded local read-only contract', () => {
  const source = fs.readFileSync(path.join(base, 'functions/fn_inspectArtilleryCandidates.sqf'), 'utf8');
  for (const name of ['SERVER_LOCAL_ONLY', 'REMOTE_CALL_FORBIDDEN', 'PARTIAL_CANDIDATE_OBSERVATION', 'EXPLICIT_CANDIDATES_ONLY']) assert.ok(source.includes(name));
  for (const re of [/count _candidates <= 32/, /owner _vehicle != 2/, /getVariable \["ownerSide", sideUnknown\]/, /_ownerSide isEqualTo _side/, /\["vehicleSideAtSample", side _vehicle\]/, /magazinesAllTurrets _vehicle/, /getArtilleryAmmo \[_vehicle\]/, /\["dispatchAuthorized", false\]/]) assert.match(source, re);
  assert.doesNotMatch(source, /side _vehicle != _side/);
  assert.match(source, /_id != "0:0"/);
  assert.doesNotMatch(source, /\b(createVehicle|createUnit|remoteExec|doArtilleryFire|setVariable|setAmmo)\b/i);
});
