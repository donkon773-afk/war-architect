'use strict';

// Australia 2038 Act I scenes: outcomes of the new operation kinds in SQF-VM, static rules of functions/sofOps.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cp = require('node:child_process');

const root = path.resolve(__dirname, '..');
const mission = path.join(root, 'missions', 'Australia2038.australia');
const vm = path.join(root, 'tools', 'vendor', 'sqfvm-2026.04.03', 'runtime', 'sqfvm_windows_x64', 'sqfvm.exe');
const read = rel => fs.readFileSync(path.join(mission, rel), 'utf8').replace(/\r\n/g, '\n');
const opsDir = path.join(mission, 'functions', 'sofOps');
const opsFiles = fs.readdirSync(opsDir).filter(f => /^fn_.+\.sqf$/.test(f));
const opsSource = f => read(path.join('functions', 'sofOps', f));

const PURE = {
 operationsUpdate: 'functions/missions/fn_operationsUpdate.sqf',
 sofActPlan: 'functions/sofAct/fn_sofActPlan.sqf'
};

function runSqf(label, body) {
 assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
 const defs = Object.entries(PURE).map(([name, rel]) => {
  const src = read(rel).split('\n').filter(l => !/^\s*#include/.test(l)).join('\n');
  return `A38_fnc_${name} = {\n${src}\n};`;
 }).join('\n');
 const script = `${read('a38_macros.hpp')}\n${defs}\nA38T_fail = { diag_log format ["A38FAIL %1", _this]; };\n${body}\ndiag_log "A38DONE";\n`;
 const file = path.join(os.tmpdir(), `a38-ops-${label}-${process.pid}.sqf`);
 fs.writeFileSync(file, script, 'utf8');
 try {
  const r = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', file], {cwd: root, encoding: 'utf8', windowsHide: true, timeout: 240000, maxBuffer: 64 * 1024 * 1024});
  const out = (r.stdout || '') + (r.stderr || '');
  assert.equal(r.status, 0, `${label}: exit ${r.status}\n${out.slice(-4000)}`);
  assert.doesNotMatch(out, /\[(ERR|FAT)\]/, `${label}:\n${out.slice(-4000)}`);
  const fails = out.split(/\r?\n/).filter(l => l.includes('A38FAIL'));
  assert.deepEqual(fails, [], `${label} assertions failed`);
  assert.match(out, /A38DONE/, `${label} did not finish`);
  return out;
 } finally {
  fs.rmSync(file, {force: true});
 }
}

// Sectors and operations built from the real plan, so the kinds and params here are the ones the story uses.
const WORLD = `
private _sectors = ["W_LEONORA", "W_NULLARBOR", "NW_WILLARE", "C_ALICE", "C_COOBER"] apply {
    [_x, _x, "W", [1000, 1000, 0], 400, SIDE_W, 80, "STABLE", 4, 60, 50, 80, [], [], [100, 0, 0], 0, 0, false, []]
};
private _forms = [];
private _story = [[], [], [], "", [], []];
private _mk = {
    params ["_stage", "_line", "_code", "_done", "_failed", "_progress", "_near", ["_deadLeads", []]];
    private _rows = ([_stage, _line, _deadLeads] call A38_fnc_sofActPlan) select 3;
    private _i = _rows findIf { (_x select 0) == _code };
    if (_i < 0) then { ["no plan row", _code] call A38T_fail; };
    private _row = _rows select (_i max 0);
    ["A38-ACT-" + _code, _row select 3, _row select 1, _row select 4, _row select 5, _row select 2, [1000, 1000, 0], [], 0, 1e7, "ACTIVE",
        [["lead", "ACCEPTED"], ["wing", "ACCEPTED"], ["away", "ACCEPTED"], ["no", "DECLINED"]], _row select 6, _row select 7, "", "WCOM",
        [_done, 1, [], "", _failed, _code, 0, _row select 8, _progress, _near], 0]
};
private _update = { params ["_op"]; [[_op], _sectors, _forms, _story, 500, [[], []], 30] call A38_fnc_operationsUpdate };
private _has = { params ["_text", "_part"]; (_text find _part) >= 0 };
`;

test('SQF-VM: SOF_EVAC pays everyone near the end, keeps the dead in the report and fails on its first person', () => {
 runSqf('evac', `${WORLD}
 private _op = [1, "GUR", "CONSUL", true, false, 0, ["lead", "wing", "no"]] call _mk;
 private _r = [_op] call _update;
 if ((_op select OP_STATE) != "SUCCEEDED") then { "evac not finished" call A38T_fail; };
 if (count (_r select 2) != 1) then { "evac reward missing" call A38T_fail; };
 private _reward = (_r select 2) select 0;
 if !((_reward select 2) isEqualTo ["lead", "wing"]) then { ["reward goes to accepted near players only", _reward select 2] call A38T_fail; };
 if ((_reward select 1) != 20 * (_op select OP_IMPORTANCE) + 10 * (_op select OP_DIFFICULTY)) then { "reward size changed" call A38T_fail; };
 if !([_op select OP_RESULT, "все живы"] call _has) then { ["evac text", _op select OP_RESULT] call A38T_fail; };

 _op = [2, "GUR", "NORTHSHORE", true, false, 2, ["lead"]] call _mk;
 _r = [_op] call _update;
 if ((_op select OP_STATE) != "SUCCEEDED" || {!([_op select OP_RESULT, "Погибших: 2"] call _has)}) then { ["losses of a successful evac", _op select OP_RESULT] call A38T_fail; };

 _op = [2, "GUR", "NORTHSHORE", false, true, 1, ["lead"]] call _mk;
 _r = [_op] call _update;
 if ((_op select OP_STATE) != "FAILED" || {count (_r select 2) != 0} || {count (_r select 1) != 0}) then { "dead first person must fail without pay" call A38T_fail; };
 if ([_op select OP_RESULT, "Проводник"] call _has) then { "evac failure talks about a guide" call A38T_fail; };
 if (((_op select OP_DATA) select 5) != "NORTHSHORE") then { "the war tick reads the code of the failed operation" call A38T_fail; };

 _op = [2, "", "NORTHSHORE", false, false, 0, []] call _mk;
 _r = [_op] call _update;
 if ((_op select OP_STATE) != "ACTIVE" || {count (_r select 3) != 0}) then { "running evac ended by itself" call A38T_fail; };
 `);
});

test('SQF-VM: REPORTER_3 lifts NATO unity on success, in both versions of the lead, and only on success', () => {
 runSqf('reporter', `${WORLD}
 {
   _x params ["_lead"];
   private _op = [4, "GUR", "REPORTER_3", true, false, 0, ["lead"], _lead] call _mk;
   private _r = [_op] call _update;
   if ((_op select OP_STATE) != "SUCCEEDED" || {!(["POLITICS", P_WUNITY, 10] in (_r select 1))}) then { ["REPORTER_3 effect", _lead] call A38T_fail; };
   _op = [4, "GUR", "REPORTER_3", false, true, 1, [], _lead] call _mk;
   _r = [_op] call _update;
   if ((_op select OP_STATE) != "FAILED" || {count (_r select 1) != 0}) then { ["failed REPORTER_3 has effects", _lead] call A38T_fail; };
 } forEach [[[]], [["REPORTER_3"]]];
 private _other = [1, "GUR", "CONSUL", true, false, 0, ["lead"]] call _mk;
 private _r = [_other] call _update;
 if (count (_r select 1) != 0) then { "only REPORTER_3 moves politics" call A38T_fail; };
 `);
});

test('SQF-VM: SOF_HOLD holds or falls, each with its own text', () => {
 runSqf('hold', `${WORLD}
 private _op = [3, "GUR", "POST_N", true, false, 420, ["lead", "away"]] call _mk;
 private _r = [_op] call _update;
 if ((_op select OP_STATE) != "SUCCEEDED" || {!(((_r select 2) select 0 select 2) isEqualTo ["lead", "away"])}) then { "hold success" call A38T_fail; };
 if !([_op select OP_RESULT, "Застава устояла"] call _has) then { ["hold text", _op select OP_RESULT] call A38T_fail; };

 _op = [3, "GUR", "POST_S", false, true, 80, []] call _mk;
 _r = [_op] call _update;
 if ((_op select OP_STATE) != "FAILED" || {count (_r select 2) != 0}) then { "hold failure" call A38T_fail; };
 if !([_op select OP_RESULT, "Застава пала"] call _has) then { ["hold failure text", _op select OP_RESULT] call A38T_fail; };

 _op = [3, "GUR", "POST_N", false, false, 300, []] call _mk;
 [_op] call _update;
 if ((_op select OP_STATE) != "ACTIVE") then { "the timer itself is not an outcome of the pure function" call A38T_fail; };
 `);
});

test('SQF-VM: SOF_HUNT failure costs the district 15 supply, success costs nothing', () => {
 runSqf('hunt', `${WORLD}
 private _op = [3, "GUR", "HUNT_S", false, true, 700, []] call _mk;
 private _r = [_op] call _update;
 if ((_op select OP_STATE) != "FAILED" || {!(["SUPPLY", "W_NULLARBOR", -15] in (_r select 1))} || {count (_r select 1) != 1}) then { ["hunt failure", _r select 1] call A38T_fail; };
 if ([_op select OP_RESULT, "Проводник"] call _has) then { "hunt failure talks about a guide" call A38T_fail; };
 if (count (_r select 2) != 0) then { "failed hunt paid" call A38T_fail; };

 _op = [3, "GUR", "HUNT_N", true, false, 300, ["wing"]] call _mk;
 _r = [_op] call _update;
 if ((_op select OP_STATE) != "SUCCEEDED" || {count (_r select 1) != 0} || {!(((_r select 2) select 0 select 2) isEqualTo ["wing"])}) then { "hunt success" call A38T_fail; };
 `);
});

test('SQF-VM: SOF_CORRIDOR ends by its flags, trust is left to the world tick', () => {
 runSqf('corridor', `${WORLD}
 private _op = [4, "GUR", "CORRIDOR_W", true, false, 480, ["lead"]] call _mk;
 private _r = [_op] call _update;
 if ((_op select OP_STATE) != "SUCCEEDED" || {count (_r select 1) != 0} || {count (_r select 2) != 1}) then { "corridor success" call A38T_fail; };
 if !([_op select OP_RESULT, "Коридор"] call _has) then { ["corridor text", _op select OP_RESULT] call A38T_fail; };

 _op = [4, "GUR", "CORRIDOR_S", false, true, 200, []] call _mk;
 _r = [_op] call _update;
 if ((_op select OP_STATE) != "FAILED" || {!([_op select OP_RESULT, "коридор сорван"] call _has)}) then { ["corridor failure", _op select OP_RESULT] call A38T_fail; };
 `);
});

test('SQF-VM: new kinds pay nobody outside the scene, and the old kinds still pay the one who acted', () => {
 runSqf('rewards', `${WORLD}
 private _op = [3, "GUR", "POST_N", true, false, 420, []] call _mk;
 private _r = [_op] call _update;
 if ((_op select OP_STATE) != "SUCCEEDED" || {count (_r select 2) != 0}) then { "nobody near must still end the operation, unpaid" call A38T_fail; };

 _op = [3, "GUR", "POST_N", true, false, 420, ["stranger"]] call _mk;
 _r = [_op] call _update;
 if (count (_r select 2) != 0) then { "only accepted players are paid" call A38T_fail; };

 _op = [4, "GUR", "FUEL", true, false, 2, ["wing"]] call _mk;
 (_op select OP_DATA) set [3, "lead"];
 _r = [_op] call _update;
 if ((_op select OP_STATE) != "SUCCEEDED" || {!(((_r select 2) select 0 select 2) isEqualTo ["lead"])}) then { "guarded demolition pays who blew it up" call A38T_fail; };
 if !(["SUPPLY", "NW_WILLARE", -10] in (_r select 1)) then { "guarded demolition lost its effect" call A38T_fail; };

 private _escort = ["SOF-MAIN-1-X", "MAIN", "SOF_ESCORT", "t", "d", "W_LEONORA", [1000, 1000, 0], [], 0, 1e7, "ACTIVE", [["lead", "ACCEPTED"]], 3, 3, "", "WCOM",
     [false, 1, [], "lead", true, "WITNESS"], 0];
 _r = [_escort] call _update;
 if ((_escort select OP_STATE) != "FAILED" || {!([_escort select OP_RESULT, "Проводник"] call _has)}) then { ["escort failure text", _escort select OP_RESULT] call A38T_fail; };
 `);
});

test('SQF-VM: air tasks end by their flags and pay the pilot', () => {
 runSqf('air', `${WORLD}
 private _make = { params ["_kind", "_data"]; ["A38-AIR-1", "AIR", _kind, "t", "d", "W_LEONORA", [0, 0, 0], [], 0, 1e9, "ACTIVE", [["u1", "ACCEPTED"]], 4, 3, "", "WCOM", _data, 0] };
 private _run = { params ["_op", "_now"]; ([[_op], _sectors, _forms, _story, _now, [[], []], 10] call A38_fnc_operationsUpdate) };
 private _won = ["AIR_RADAR", [true, 0, [], "u1", false, "RADAR"]] call _make;
 private _r = [_won, 10] call _run;
 if ((_won select OP_STATE) != "SUCCEEDED") then { ["radar", _won] call A38T_fail; };
 if (count (_r select 2) != 1 || {((_r select 2) select 0) select 1 != 110}) then { ["pay", _r select 2] call A38T_fail; };
 if (((_r select 1) findIf { (_x select 0) == "INTEL" }) < 0) then { "no intel for the radar" call A38T_fail; };
 private _lost = ["AIR_BOMBER", [false, 0, [], "", true, "BOMBER"]] call _make;
 _r = [_lost, 10] call _run;
 if ((_lost select OP_STATE) != "FAILED" || {count (_r select 2) != 0}) then { ["bomber", _lost] call A38T_fail; };
 if (((_r select 1) findIf { (_x select 0) == "SUPPLY" && {(_x select 2) == -20} }) < 0) then { ["no strike", _r select 1] call A38T_fail; };
 private _late = ["AIR_INTERCEPT", [false, 0, [], "", false, "STRIKERS"]] call _make;
 _late set [OP_DEADLINE, 5];
 _r = [_late, 10] call _run;
 if ((_late select OP_STATE) != "EXPIRED" || {count (_r select 2) != 0}) then { ["late", _late] call A38T_fail; };
 `);
});

test('SQF-VM: a scripted kind past its deadline expires without pay', () => {
 runSqf('expired', `${WORLD}
 {
   _x params ["_stage", "_code"];
   private _op = [_stage, "GUR", _code, false, false, 10, ["lead"]] call _mk;
   _op set [OP_DEADLINE, 400];
   private _r = [_op] call _update;
   if ((_op select OP_STATE) != "EXPIRED" || {count (_r select 2) != 0} || {count (_r select 1) != 0}) then { ["deadline", _code] call A38T_fail; };
 } forEach [[1, "CONSUL"], [3, "POST_N"], [3, "HUNT_N"], [4, "CORRIDOR_W"]];
 `);
});

test('SQF-VM: the landing report says that only part of the forces arrived', () => {
 runSqf('landing', `${WORLD}
 private _hold = ["A38-COALITION-HOLD", "MAIN", "COALITION_HOLD", "t", "d", "W_LEONORA", [0, 0, 0], [], 0, 1e7, "ACTIVE", [], 5, 3, "", "WCOM", [2, 0, [], "", false, "COALITION_HOLD"], 0];
 [_hold] call _update;
 if ((_hold select OP_STATE) != "SUCCEEDED" || {!([_hold select OP_RESULT, "В Перт дошла только часть сил НАТО."] call _has)}) then { ["landing text", _hold select OP_RESULT] call A38T_fail; };
 `);
});

test('SQF-VM: the plan gives every scene the settings its handler reads', () => {
 runSqf('plan-params', `
 private _value = { params ["_list", "_key"]; private _i = _list find _key; if (_i < 0) then { nil } else { _list select (_i + 1) } };
 private _lines = ["GUR", ""];
 private _check = {
   params ["_row"];
   private _kind = _row select 1;
   private _settings = _row select 8;
   if (count _settings % 2 != 0) then { ["settings are flat pairs", _row select 0] call A38T_fail; };
   private _need = switch (_kind) do {
     case "SOF_EVAC": { ["people", "names", "dest", "hot"] };
     case "SOF_HOLD": { ["seconds", "waves"] };
     case "SOF_HUNT": { ["team", "seconds", "side"] };
     case "SOF_CORRIDOR": { ["trucks", "seconds"] };
     default { [] };
   };
   { if !(_x in _settings) then { ["missing setting", _row select 0, _x] call A38T_fail; }; } forEach _need;
   if (_kind == "SOF_EVAC") then {
     private _people = _settings select ((_settings find "people") + 1);
     private _names = _settings select ((_settings find "names") + 1);
     if (count _names != _people) then { ["names against people", _row select 0] call A38T_fail; };
     private _dest = _settings select ((_settings find "dest") + 1);
     if !(_dest in ["BASE", "NEAR"]) then { ["dest", _row select 0] call A38T_fail; };
   };
 };
 {
   private _line = _x;
   {
     private _stage = _x;
     {
       private _leads = _x;
       { [_x] call _check; } forEach (([_stage, _line, _leads] call A38_fnc_sofActPlan) select 3);
     } forEach [[], ["NORTHSHORE", "REPORTER_3", "CONSUL"]];
   } forEach [1, 2, 3, 4];
 } forEach _lines;
 private _rows = ([4, "GUR", []] call A38_fnc_sofActPlan) select 3;
 {
   private _code = _x;
   private _row = _rows select (_rows findIf { (_x select 0) == _code });
   if (((_row select 8) find "guards") < 0) then { ["guards setting", _code] call A38T_fail; };
 } forEach ["FUEL", "MAST"];
 `);
});

// Static rules. The scenes need the engine, so what SQF-VM cannot run is held by these checks.

const stripComments = src => src.replace(/\/\*[\s\S]*?\*\//g, '').split('\n').filter(l => !/^\s*\/\//.test(l)).join('\n');

function balancedBlock(src, from) {
 const open = src.indexOf('{', from);
 assert.ok(open >= 0, 'no block');
 let depth = 0;
 let quote = false;
 for (let i = open; i < src.length; i++) {
  const c = src[i];
  if (c === '"') quote = !quote;
  if (quote) continue;
  if (c === '{') depth++;
  if (c === '}' && --depth === 0) return [open, i + 1];
 }
 assert.fail('unbalanced block');
}

test('static: every file of functions/sofOps starts with the server guard', () => {
 assert.equal(opsFiles.length, 7);
 for (const f of opsFiles) {
  const src = opsSource(f);
  assert.ok(!src.startsWith('﻿'), `${f}: BOM`);
  assert.ok(!/Stub, see/.test(src), `${f}: still a stub`);
  const first = stripComments(src).split('\n').map(l => l.trim()).filter(l => l && !l.startsWith('#')).shift();
  assert.equal(first, 'if (!isServer || {isRemoteExecuted}) exitWith {};', f);
 }
});

test('static: fn_sofSceneTick puts the new kinds into _live and skips the common branch for them', () => {
 const src = stripComments(read('functions/sofStory/fn_sofSceneTick.sqf'));
 const guard = 'if !(_kind in ["SOF_EVAC", "SOF_HOLD", "SOF_HUNT", "SOF_CORRIDOR"]) then';
 const at = src.indexOf(guard);
 assert.ok(at > 0, 'no guard of the new kinds');
 const live = src.lastIndexOf('_live pushBack _id;', at);
 assert.ok(live > 0 && !src.slice(live, at).includes('{'), '_live gets the id right before the guard');
 const [open, close] = balancedBlock(src, at);
 const inside = src.slice(open, close);
 const outside = src.slice(0, open) + src.slice(close);
 for (const creator of ['createVehicle', 'createUnit', 'createGroup', 'A38_SOF_OBJECTS set', '_obj doMove']) {
  assert.ok(inside.includes(creator), `${creator} left the common branch`);
  assert.ok(!outside.includes(creator), `${creator} runs for the new kinds`);
 }
 const scene = src.indexOf('[_humans, _live] call A38_fnc_sofOpsScene;');
 const orphans = src.indexOf('forEach (keys A38_SOF_OBJECTS)');
 const loopEnd = src.indexOf('} forEach A38_OPS;');
 assert.ok(scene > loopEnd && scene < orphans, 'the scenes run after the operations and before the orphan loop');
});

test('static: no sleep, no thread and no remote command in the scene chain', () => {
 const chain = [...opsFiles.map(opsSource), read('functions/sofStory/fn_sofSceneTick.sqf')].map(stripComments);
 for (const src of chain) {
  assert.doesNotMatch(src, /\b(sleep|uiSleep|waitUntil|execVM|canSuspend)\b/);
  assert.doesNotMatch(src, /\bspawn\b/);
 }
 for (const src of [...opsFiles.map(opsSource), read('functions/sofStory/fn_sofInteract.sqf')]) {
  for (const m of stripComments(src).matchAll(/remoteExec(?:Call)?\s*\[\s*"([^"]+)"/g)) {
   assert.match(m[1], /^A38_fnc_/, `remote command: ${m[1]}`);
  }
 }
});

test('static: every function called by the scenes exists', () => {
 const known = new Set();
 (function walk(dir) {
  for (const e of fs.readdirSync(dir, {withFileTypes: true})) {
   const p = path.join(dir, e.name);
   if (e.isDirectory()) walk(p);
   else if (/^fn_.+\.sqf$/.test(e.name)) known.add(e.name.slice(3, -4));
  }
 })(path.join(mission, 'functions'));
 for (const f of opsFiles) {
  for (const m of stripComments(opsSource(f)).matchAll(/A38_fnc_(\w+)/g)) assert.ok(known.has(m[1]), `${f}: ${m[0]}`);
 }
});

test('static: every local variable of the scene files is declared', () => {
 const magic = new Set(['_x', '_this', '_foreachindex', '_thiseventhandler']);
 for (const f of [...opsFiles.map(n => ['functions/sofOps/' + n, opsSource(n)]), ['functions/sofStory/fn_sofInteract.sqf', read('functions/sofStory/fn_sofInteract.sqf')]]) {
  const src = stripComments(f[1]);
  const code = src.replace(/"(?:[^"]|"")*"/g, m => /^"_[A-Za-z]\w*"$/.test(m) ? m : '""');
  const declared = new Set(magic);
  for (const m of code.matchAll(/private\s+(_\w+)/g)) declared.add(m[1].toLowerCase());
  for (const m of code.matchAll(/"(_[A-Za-z]\w*)"/g)) declared.add(m[1].toLowerCase());
  const used = new Set([...code.replace(/"[^"]*"/g, '""').matchAll(/(?<![\w"])(_[A-Za-z]\w*)/g)].map(m => m[1].toLowerCase()));
  for (const name of used) assert.ok(declared.has(name), `${f[0]}: ${name} is used but never declared`);
 }
});

test('static: limits of the scenes', () => {
 const spawn = stripComments(opsSource('fn_sofOpsSpawn.sqf'));
 assert.match(spawn, /A38_SOFOPS_PASS >= 1/, 'one group per pass');
 assert.match(spawn, /_here \+ _count > 16/, '16 living AI per scene');
 assert.match(spawn, /\[32, 48, 64\] select \(\(\["A38_Profile", 1\] call BIS_fnc_getParamValue\) min 2\)/, 'all scenes by profile');
 assert.match(spawn, /createGroup \[\[west, east, independent\] select _side, true\]/, 'group of the requested side');
 assert.match(spawn, /_grp setVariable \["A38_hostile", true, true\]/);
 const scene = stripComments(opsSource('fn_sofOpsScene.sqf'));
 assert.match(scene, /A38_SOFOPS_PASS = 0;/, 'the counter starts over each pass');
 assert.match(scene, /distance2D _spot\) < 500/, 'near list of the reward');
 assert.match(scene, /_data set \[9,/, 'OP_DATA[9] written at the end');
 assert.match(scene, /_now - \(_scene get "tickAt"\)/, 'progress by diag_tickTime');
 for (const f of ['fn_sofOpsHold.sqf', 'fn_sofOpsHunt.sqf', 'fn_sofOpsCorridor.sqf']) {
  assert.match(stripComments(opsSource(f)), /_data set \[8,/, `${f}: OP_DATA[8] grows`);
  assert.match(stripComments(opsSource(f)), /\+ _dt/, `${f}: real seconds`);
 }
});

test('static: hot scenes and posts are hostile from the start, only the handlers of the contract are', () => {
 const evac = stripComments(opsSource('fn_sofOpsEvac.sqf'));
 const hold = stripComments(opsSource('fn_sofOpsHold.sqf'));
 assert.match(evac, /"GROUP", _scene, SIDE_G, "", _plan select _sent, _at, "COMBAT"/, 'ORA in COMBAT');
 assert.match(hold, /"GROUP", _scene, selectRandom \[SIDE_E, SIDE_G\], "", 4 \+ floor random 3, _at, "COMBAT"/, 'waves of 4-6 in COMBAT');
 assert.match(hold, /"GROUP", _scene, SIDE_W, _senior, 6, _post, "AWARE"/, 'six allies');
 for (const f of opsFiles) {
  assert.match(stripComments(opsSource(f)), /A38_POOLS|A38_fnc_sofOpsSpawn|A38_SOF_OBJECTS|createHashMap/, f);
  if (f !== 'fn_sofOpsEvac.sqf') assert.doesNotMatch(opsSource(f), /A38_ACT_ENGAGED_REQ/, `${f}: only a hot evacuation signals S2_ENGAGED`);
 }
 assert.match(evac, /A38_ACT_ENGAGED_REQ = true/);
 assert.doesNotMatch(evac, /A38_EXT/, 'the war tick owns SOF_ACT');
 assert.doesNotMatch(evac, /A38_SUPPORT_QUEUE|A38_fnc_support/, 'shelling does not use the support queue');
});

test('static: civilians enter the player group safely and leave it safely', () => {
 const evac = stripComments(opsSource('fn_sofOpsEvac.sqf'));
 assert.match(evac, /_man setVariable \["A38_sofEvac", true, true\]/, 'public flag');
 const enable = evac.indexOf('_x enableAI "MOVE"');
 const join = evac.indexOf('[_x] joinSilent _target');
 assert.ok(enable > 0 && join > enable, 'prepared before joining');
 assert.match(evac.slice(evac.lastIndexOf('if (local _x)', enable), join), /enableAI/, 'local commands only while local');
 assert.match(evac, /remoteExecCall \["A38_fnc_sofRadioExecute"/, 'boarding runs where the units are local');
 assert.doesNotMatch(evac, /assignAsCargo|moveInCargo|orderGetIn/, 'no local vehicle command from the server');
 assert.doesNotMatch(evac, /\bmoveOut\b/, 'release belongs to the closing scene');
 const scene = stripComments(opsSource('fn_sofOpsScene.sqf'));
 for (const m of scene.matchAll(/moveOut _x/g)) {
  assert.match(scene.slice(Math.max(0, m.index - 60), m.index), /local _x/, 'moveOut only on a local unit');
 }
 assert.match(scene, /createGroup \[civilian, true\]/);
 assert.match(scene, /\[_x\] joinSilent _civ/);
 assert.match(scene, /\[_man\] call _unseen/, 'removed out of sight');
 assert.match(scene, /A38_SOF_OBJECTS deleteAt _key/);
});

test('static: closing a scene takes only its own crew and no vehicle with a player\'s men', () => {
 const scene = stripComments(opsSource('fn_sofOpsScene.sqf'));
 assert.match(scene, /\(\(crew _thing\) findIf \{ isPlayer _x \|\| \{isPlayer leader group _x\} \}\) < 0/);
 assert.match(scene, /forEach \(\(crew _thing\) arrayIntersect \(_scene get "crew"\)\);/);
 assert.doesNotMatch(scene, /deleteVehicle _x; \} forEach \(crew _thing\)/);
});

test('static: after a load people wait where they were, the fight and the truck are there, the dead stay dead', () => {
 const evac = stripComments(opsSource('fn_sofOpsEvac.sqf'));
 assert.doesNotMatch(evac, /getPosATL _actor/, 'people must not appear at the leader');
 assert.match(evac, /\(_data param \[10, \[\]\]\) params \[\["_lastPos", \[\]\], \["_lost", \[\]\]\];/);
 assert.match(evac, /if \(_restored && \{count _lastPos == 3\}\) then \{ _spot = \+_lastPos; \};/);
 assert.match(evac, /_data set \[10, \[\[_firstAt select 0, _firstAt select 1, 0\], _dead\]\];/);
 assert.match(evac, /if !\(_i in _lost\) then \{ _slots pushBack _i; \};/, 'the living are chosen by name');
 assert.match(evac, /remoteExec \["A38_fnc_opTask", _actor\]/, 'the leader is led back');
 assert.doesNotMatch(evac, /"restored"/);
 assert.match(evac, /if \(_hot && \{\(\(_scene get "spot"\) distance2D _origin\) < 1500\}\) then \{/);
 const truck = evac.indexOf('private _faction = _cfg getOrDefault ["truck", ""];');
 assert.ok(truck > 0);
 assert.doesNotMatch(evac.slice(evac.lastIndexOf('if (_restored) then {', truck), truck), /createVehicle/, 'the truck is not for a fresh scene only');
 assert.match(evac, /_spot getPos \[\[400, 60\] select _restored, _spot getDir _base\]/);
 assert.match(evac, /_man setVariable \["A38_sofName", _full, true\];/, 'setName is local');
 assert.match(evac, /_data set \[2, \+_spot\];/, 'a player who accepts later sees the building');
});

test('static: saboteurs and ambushes do not start over after a load', () => {
 const hunt = stripComments(opsSource('fn_sofOpsHunt.sqf'));
 assert.match(hunt, /\(\(_cfg getOrDefault \["team", 5\]\) - _out\) max 1/);
 assert.match(hunt, /_data set \[8, 0\];/, 'a walk from far away is timed from the start');
 assert.match(hunt, /_data set \[10, \(_scene getOrDefault \["out", 0\]\) \+ count _team - count _left\];/);
 const corridor = stripComments(opsSource('fn_sofOpsCorridor.sqf'));
 assert.match(corridor, /private _sent = _data param \[10, 0\];/);
 assert.match(corridor, /_data set \[10, _sent \+ 1\];/);
 assert.doesNotMatch(corridor, /"ambushes"/);
 assert.match(corridor, /if \(\(_data select 8\) <= 0\) then \{\s*\["INTEL", "Колонна"/, 'the convoy says it left once');
});

test('static: A38_SOF_OBJECTS of the scripted kinds holds only the action object', () => {
 for (const f of opsFiles) {
  for (const m of stripComments(opsSource(f)).matchAll(/A38_SOF_OBJECTS set \[_id, (.+)\];/g)) {
   assert.match(m[1], /, grpNull, diag_tickTime\]\]?$/, `${f}: ${m[1]}`);
  }
 }
});

test('static: fn_sofInteract finds SOF_EVAC by the object flag and calls nothing guarded', () => {
 const src = stripComments(read('functions/sofStory/fn_sofInteract.sqf'));
 assert.match(src, /_byId = _kind in \["SOF_EVAC", "SOF_HUNT"\]/);
 assert.match(src, /\{!_byId && \{\(_scene select 0\) != _obj\}\}/, 'equality with the first object is not for these kinds');
 assert.match(src, /\{!_byId\} && \{\(_data select 3\) != _uid\}/, 'any accepted player may act on them');
 const guarded = [];
 (function walk(dir) {
  for (const e of fs.readdirSync(dir, {withFileTypes: true})) {
   const p = path.join(dir, e.name);
   if (e.isDirectory()) walk(p);
   else if (/^fn_.+\.sqf$/.test(e.name) && /\{isRemoteExecuted\}\)?[^\n]*exitWith/.test(fs.readFileSync(p, 'utf8'))) guarded.push(e.name.slice(3, -4));
  }
 })(path.join(mission, 'functions'));
 assert.ok(guarded.includes('sofWorldTrust') && guarded.includes('sofOpsEvac'));
 for (const name of guarded) assert.ok(!src.includes(`A38_fnc_${name}`), `sofInteract runs remotely and would be turned away by ${name}`);
});

test('static: fn_operationsUpdate stays pure', () => {
 const src = stripComments(read('functions/missions/fn_operationsUpdate.sqf'));
 assert.doesNotMatch(src, /\b(createVehicle|createUnit|allPlayers|allUnits|diag_tickTime|remoteExec|remoteExecCall|missionNamespace|createHashMap|getOrDefault|getPos|distance2D|sort|forEachReversed)\b/);
 assert.doesNotMatch(src, /A38_fnc_(sofWorld|sofOps|support)/);
 assert.match(src, /case "SOF_HUNT": \{\s*_effects pushBack \["SUPPLY", _sid, -15\];/);
 assert.match(src, /_effects pushBack \["POLITICS", P_WUNITY, 10\];/);
});
