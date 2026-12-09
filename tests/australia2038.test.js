'use strict';

// Australia 2038 stage 1: static checks and SQF-VM runs of the pure simulation functions.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cp = require('node:child_process');

const root = path.resolve(__dirname, '..');
const mission = path.join(root, 'missions', 'Australia2038.australia');
const vm = path.join(root, 'tools', 'vendor', 'sqfvm-2026.04.03', 'runtime', 'sqfvm_windows_x64', 'sqfvm.exe');
const read = rel => fs.readFileSync(path.join(mission, rel), 'utf8');

function functionFiles() {
 const out = new Map();
 const walk = dir => {
  for (const e of fs.readdirSync(dir, {withFileTypes: true})) {
   const p = path.join(dir, e.name);
   if (e.isDirectory()) walk(p);
   else if (/^fn_.+\.sqf$/.test(e.name)) out.set(e.name.slice(3, -4), p);
  }
 };
 walk(path.join(mission, 'functions'));
 return out;
}

const PURE = ['formPower', 'combatResolve', 'controlStep', 'moveStep', 'supplyStep', 'arrivalsStep', 'infraStep', 'hasAirfield', 'intelStep', 'strategicDecide', 'applyOrders',
 'politicsStep', 'eventsEvaluate', 'effectsApply', 'outcomeCheck', 'operationsGenerate', 'operationsUpdate', 'rankOf', 'llmCandidates',
 'checksum', 'saveBuild', 'saveValidate', 'saveMigrate', 'campaignBuild', 'sofRadioParse', 'sofOrigin', 'sofStoryPlan', 'sofWorldRules', 'shopCategory',
 'sofActPlan', 'sofActLines', 'sofActTexts', 'sofActChatter', 'sofActPrologue', 'sofActStep', 'sofActSchedule', 'sofFreePlan', 'sofAirPlan',
 'supportCaps', 'supportDecide', 'supportValue', 'supportParse', 'supportLine'];

function runSqf(label, body) {
 assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
 const files = functionFiles();
 const defs = PURE.map(name => {
  const src = fs.readFileSync(files.get(name), 'utf8').split(/\r?\n/).filter(l => !/^\s*#include/.test(l)).join('\n');
  return `A38_fnc_${name} = {\n${src}\n};`;
 }).join('\n');
 const script = `${read('a38_macros.hpp')}\n${defs}\nA38T_fail = { diag_log format ["A38FAIL %1", _this]; };\n${body}\ndiag_log "A38DONE";\n`;
 const file = path.join(os.tmpdir(), `a38-${label}-${process.pid}.sqf`);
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

const dataLiteral = rel => read(rel).split(/\r?\n/).filter(l => !/^\s*\/\//.test(l)).join('\n').replace(/\/\*[\s\S]*?\*\//g, '');

test('SQF-VM: actual model names override misleading truck/armour inheritance', () => {
 runSqf('catalog-categories', `
 {
   _x params ["_base","_class","_name","_flag","_expected"];
   private _actual = [_base,_class,_name,_flag] call A38_fnc_shopCategory;
   if (_actual != _expected) then {[_class,_name,_expected,_actual] call A38T_fail;};
 } forEach [
   ["LIGHT","rhsusf_M142_usarmy_D","M142 HIMARS",1,"MLRS"],
   ["SUPPORT","CUP_B_M270_HE_USA","M270 MLRS",1,"MLRS"],
   ["ARMOR","B_MBT_01_arty_F","M4 Scorcher",1,"ARTILLERY"],
   ["STATIC","B_Mortar_01_F","Mk6 Mortar",1,"ARTILLERY"],
   ["LIGHT","mod_X","рсзо град",0,"MLRS"],
   ["LIGHT","mod_Y","Гаубица M777",0,"ARTILLERY"],
   ["ARMOR","mod_9K37","Buk-M1",0,"AA"],
   ["STATIC","mod_UA_radar","рлс П-18",0,"AA"],
   ["SUPPORT","mod_BM_30","BM-30 Smerch",1,"MLRS"],
   ["LIGHT","CUP_B_HMMWV_Avenger_USA","HMMWV Avenger",0,"AA"],
   ["ARMOR","CUP_B_LAV25M240_USMC","LAV-25",0,"ARMOR"],
   ["LIGHT","CUP_B_LAV25M240_USMC","LAV-25",0,"ARMOR"],
   ["STATIC","B_Radar_System_01_F","AN/MPQ-105 Radar",0,"AA"],
   ["STATIC","B_SAM_System_01_F","MIM-145 Defender",0,"AA"],
   ["INF","B_soldier_AA_F","AA Specialist",0,"INF"],
   ["PLANE","mod_Avenger_air","Avenger Fighter",0,"PLANE"],
   ["UAV","B_UAV_02_F","Greyhawk",0,"UAV"],
   ["LIGHT","B_MRAP_01_F","Hunter",0,"LIGHT"],
   ["SUPPORT","B_Truck_01_ammo_F","HEMTT Ammo",0,"SUPPORT"]
 ];
 `);
});

test('SQF-VM: squad radio accepts orders without callsigns and rejects mixed or negated orders', () => {
 runSqf('radio-parse', `
 {
   _x params ["_line", "_want"];
   private _actual = [_line] call A38_fnc_sofRadioParse;
   if (_actual != _want) then { [_line, _actual, _want] call A38T_fail; };
 } forEach [
   ["держите позицию", "HOLD"], ["собирайтесь за мной", "FOLLOW"], ["выдвигайтесь туда", "MOVE"],
   ["огонь не открывать", "CEASE"], ["доложите состояние", "REPORT"],
   ["не двигайтесь туда", "NONE"], ["держитесь и выдвигайтесь туда", "NONE"],
   ["медик, ко мне", "FOLLOW"], ["2, 3, идите в квадрат 060181", "MOVE"],
   ["почему вы не садитесь в машину?", "NONE"], ["если увидите противника, открывайте огонь", "NONE"]
 ];
 `);
});

test('SQF-VM: strike uncertainty shrinks with confidence and grows with an older observation', () => {
 runSqf('world-strike-accuracy', `
 private _rough = ["ERROR_RADIUS", 50, 0] call A38_fnc_sofWorldRules;
 private _precise = ["ERROR_RADIUS", 95, 0] call A38_fnc_sofWorldRules;
 private _old = ["ERROR_RADIUS", 95, 70] call A38_fnc_sofWorldRules;
 if !(_rough > _precise && {_old > _precise} && {_precise >= 60}) then {
   [_rough, _precise, _old] call A38T_fail;
 };
 if ((["ALERT", 95, 25] call A38_fnc_sofWorldRules) != 100) then { ["alert cap"] call A38T_fail; };
 if ((["TRUST", -90, -30] call A38_fnc_sofWorldRules) != -100) then { ["trust cap"] call A38T_fail; };
 `);
});

test('every CfgFunctions class has a file and every function file is registered', () => {
 const hpp = read('config/functions.hpp');
 const declared = [...hpp.matchAll(/class (\w+) \{\};/g)].map(m => m[1]).sort();
 const files = [...functionFiles().keys()].sort();
 assert.deepEqual(declared, files);
 const macros = [...read('a38_macros.hpp').matchAll(/^#define ([A-Z][A-Z0-9_]*)\b/gm)].map(m => m[1]);
 for (const [, file] of functionFiles()) {
  const src = fs.readFileSync(file, 'utf8');
  const code = src.replace(/\/\*[\s\S]*?\*\/|\/\/[^\r\n]*|"(?:[^"]|"")*"/g, '');
  const tokens = new Set(code.match(/\b[A-Z][A-Z0-9_]*\b/g));
  if (src.includes('#include') || macros.some(name => tokens.has(name))) {
   assert.match(src, /#include "\.\.\\\.\.\\a38_macros\.hpp"/, file);
  }
 }
 assert.match(read('description.ext'), /#include "config\\functions\.hpp"/);
});

test('pure simulation functions avoid commands missing in SQF-VM and engine-only state', () => {
 const files = functionFiles();
 for (const name of PURE) {
  const src = fs.readFileSync(files.get(name), 'utf8');
  assert.doesNotMatch(src, /getOrDefault|createHashMap|\bsort\b|parseSimpleArray|hashValue/, name);
  assert.doesNotMatch(src, /\bA38_(SECTORS|FORMATIONS|COMMANDS|POLITICS|NOW|PHYS)\b/, `${name} must take state as parameters`);
 }
});

test('sector positions come from the map registry and links are symmetric', () => {
 const {resolveSectors} = require('../tools/build-australia2038.js');
 const {worldName, sectors} = resolveSectors();
 assert.equal(worldName, 'australia');
 assert.ok(sectors.length >= 12 && sectors.length <= 24, `${sectors.length} sectors`);
 const locations = JSON.parse(fs.readFileSync(path.join(root, 'docs', 'australia2038', 'data', 'australia-locations.json'), 'utf8'));
 const generated = read('data/sectors.sqf');
 for (const s of sectors) {
  const loc = locations.locations.find(l => l.class === s.location);
  // A sector may stand on the real houses next to its map label, never far from it.
  assert.ok(Math.hypot(s.position[0] - loc.position[0], s.position[1] - loc.position[1]) < 5000, s.id);
  if (!s.at) assert.deepEqual(s.position, loc.position, s.id);
  assert.ok(generated.includes(`"${s.id}"`) && generated.includes(`[${s.position[0]},${s.position[1]},0]`), `${s.id} not regenerated`);
 }
 const regions = new Set(sectors.map(s => s.region));
 for (const r of ['WEST', 'SOUTHWEST', 'SOUTH', 'SOUTHEAST', 'EAST', 'NORTHEAST', 'NORTH', 'NORTHWEST', 'CENTRAL', 'TASMANIA']) assert.ok(regions.has(r), r);
});

test('campaign start references only existing sectors and faction templates', () => {
 const ids = [...read('data/sectors.sqf').matchAll(/^ \["([A-Z_]+)"/gm)].map(m => m[1]);
 const start = read('data/campaignStart.sqf');
 const factions = [...read('data/factions.sqf').matchAll(/^\s*\["(\w+)",/gm)].map(m => m[1]);
 for (const m of start.matchAll(/"([A-Z]{1,2}_[A-Z]+)"/g)) assert.ok(ids.includes(m[1]) || m[1] === 'UA_HOLD', `unknown sector ${m[1]}`);
 for (const m of start.matchAll(/\["(AUS|US|USMC|UK|CA|FR|DE|UA|PLA|RU|IR|TK|ARD|SEP|SEPMIL)",\s*\d/g)) assert.ok(factions.includes(m[1]), m[1]);
 for (const id of ids) assert.ok(start.includes(`"${id}"`), `${id} has no start owner`);
});

test('SQF-VM: campaign builds from the real data files', () => {
 runSqf('build', `
private _p = [${dataLiteral('data/sectors.sqf')}, ${dataLiteral('data/campaignStart.sqf')}, "T"] call A38_fnc_campaignBuild;
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_player", "_ops", "_story"];
if (count _p != A38_PAYLOAD_SIZE) then { "payload size" call A38T_fail; };
if (count _meta != M_COUNT || {count _story != ST_COUNT}) then { "meta or story size" call A38T_fail; };
if (count _sectors != 21) then { "sector count" call A38T_fail; };
if (count _forms != 45) then { format ["formation count %1", count _forms] call A38T_fail; };
if (count _commands != 3) then { "command count" call A38T_fail; };
if (({ (_x select S_OWNER) == -1 } count _sectors) != 3) then { "central gray zone" call A38T_fail; };
private _ids = []; { if ((_x select F_ID) in _ids) then { "duplicate id" call A38T_fail; }; _ids pushBack (_x select F_ID); } forEach _forms;
if ((_forms findIf { count _x != F_COUNT }) >= 0) then { "formation size" call A38T_fail; };
if (((_commands select 0) select C_NEXTID) != 12) then { "west next id" call A38T_fail; };
`);
});

test('SQF-VM: virtual combat costs strength and never creates it', () => {
 runSqf('combat', `
private _sectors = [["A","A","R",[0,0,0],500,0,100,"STABLE",5,50,50,100,[],[],[0,0,0],0,0,false,[]]];
private _mk = { params ["_id","_side","_type","_str"]; [_id,"X",_side,_type,_str,_str,80,80,100,100,100,[0,0,0],"A","","HOLD","C",0,-100000,false,true] };
private _forms = [["W-1",0,"MECH",30] call _mk, ["E-1",1,"INF",10] call _mk];
private _rels = [[1,-1,-1],[-1,1,1],[-1,1,1]];
private _total0 = 40;
for "_i" from 1 to 20 do { [_sectors, _forms, _rels, 300, _i * 300, {1}] call A38_fnc_combatResolve; };
private _w = _forms select 0; private _e = _forms select 1;
if ((_w select F_STR) > 30 || (_e select F_STR) > 10) then { "strength grew" call A38T_fail; };
if (((_w select F_STR) + (_e select F_STR)) >= _total0) then { "no losses" call A38T_fail; };
if ((30 - (_w select F_STR)) / 30 >= (10 - (_e select F_STR)) / 10) then { "stronger side lost a larger share" call A38T_fail; };
if ((_e select F_ORDER) != "WITHDRAW" && {_e select F_ALIVE}) then { "broken formation did not withdraw" call A38T_fail; };
if ((_w select F_CONTACT) != 6000) then { "contact time not recorded" call A38T_fail; };
`);
});

test('SQF-VM: a sector changes hands only when no defender is left', () => {
 runSqf('control', `
private _sec = { params ["_id", "_owner"]; [_id,_id,"R",[0,0,0],500,_owner,60,"STABLE",5,50,50,100,[],[],[0,0,0],0,0,false,[]] };
private _mk = { params ["_id","_side","_str","_sid"]; [_id,"X",_side,"INF",_str,_str,80,80,100,100,100,[0,0,0],_sid,"","HOLD","C",0,-100000,false,true] };
private _rels = [[1,-1,-1],[-1,1,1],[-1,1,1]];
private _sectors = [["A", 0] call _sec];
private _forms = [["E-1",1,30,"A"] call _mk, ["W-1",0,5,"A"] call _mk];
for "_i" from 1 to 30 do { [_sectors, _forms, _rels, 60] call A38_fnc_controlStep; };
private _s = _sectors select 0;
if ((_s select S_OWNER) != 0) then { "captured while a defender holds" call A38T_fail; };
if ((_s select S_STATE) != "FIGHTING") then { format ["state %1", _s select S_STATE] call A38T_fail; };
(_forms select 1) set [F_ALIVE, false];
private _events = [];
for "_i" from 1 to 10 do { _events append (([_sectors, _forms, _rels, 60] call A38_fnc_controlStep) select 1); };
if ((_s select S_OWNER) != 1) then { "not captured after the defender fell" call A38T_fail; };
if ((_events findIf { (_x select 0) == "CAPTURED" }) < 0) then { "no CAPTURED event" call A38T_fail; };
`);
});

test('SQF-VM: strategic command respects truce, attacks with superiority, withdraws the damaged', () => {
 runSqf('strategic', `
private _sec = { params ["_id","_owner","_links","_intel"]; [_id,_id,"R",[0,0,0],500,_owner,80,"STABLE",5,80,50,100,_links,[],_intel,0,0,false,[]] };
private _mk = { params ["_id","_side","_type","_str","_sid"]; [_id,"X",_side,_type,_str,_str,90,90,100,100,100,[0,0,0],_sid,"","HOLD","C",0,-100000,false,true] };
private _rels = [[1,-1,-1],[-1,1,1],[-1,1,1]];
private _sectors = [["A",0,["B","C"],[100,0,0]] call _sec, ["B",1,["A"],[60,100,100]] call _sec, ["C",0,["A"],[100,0,0]] call _sec];
private _forms = [["W-1",0,"MECH",30,"A"] call _mk, ["W-2",0,"MECH",30,"A"] call _mk, ["W-3",0,"GAR",20,"A"] call _mk, ["E-1",1,"INF",8,"B"] call _mk];
private _cmd = [0,"WCOM",0,[],0,[],"A",0,10];

private _r = [0, _sectors, _forms, _rels, _cmd, 0, 1000] call A38_fnc_strategicDecide;
if (((_r select 0) findIf { (_x select 1) == "ATTACK" }) >= 0) then { "attack during truce" call A38T_fail; };

_r = [0, _sectors, _forms, _rels, _cmd, 3, 1000] call A38_fnc_strategicDecide;
private _attacks = (_r select 0) select { (_x select 1) == "ATTACK" && {(_x select 2) == "B"} };
if (count _attacks == 0) then { "no attack with clear superiority" call A38T_fail; };
if (count ((_r select 1) select C_ATTACKS) != 1) then { "offensive not recorded" call A38T_fail; };
if ((_attacks findIf { (_x select 0) == "W-3" }) >= 0) then { "garrison sent to attack" call A38T_fail; };

(_sectors select 1) set [S_INTEL, [0,100,100]];
private _f2 = +_forms; (_f2 select 3) set [F_STR, 200]; (_f2 select 3) set [F_MAX, 200];
_r = [0, _sectors, _f2, _rels, _cmd, 3, 1000] call A38_fnc_strategicDecide;
if (((_r select 0) findIf { (_x select 1) == "ATTACK" }) < 0) then { "unknown sector must be judged by doctrine estimate, not by hidden truth" call A38T_fail; };

(_sectors select 0) set [S_THREAT, 80];
private _f3 = +_forms; (_f3 select 0) set [F_STR, 5];
_r = [0, _sectors, _f3, _rels, _cmd, 2, 1000] call A38_fnc_strategicDecide;
if (((_r select 0) findIf { (_x select 0) == "W-1" && {(_x select 1) == "WITHDRAW"} && {(_x select 2) == "C"} }) < 0) then { format ["damaged formation not withdrawn: %1", _r select 0] call A38T_fail; };

private _cmd2 = +_cmd; _cmd2 set [C_ATTACKS, [["B", 0]]];
_r = [0, _sectors, _forms, _rels, _cmd2, 3, 1000] call A38_fnc_strategicDecide;
if (((_r select 1) select C_PAUSE) != 2800) then { "failed offensive must start an operational pause" call A38T_fail; };
`);
});

test('SQF-VM: twelve hours of autonomous war change the world without free reinforcements', () => {
 const out = runSqf('autonomy', `
private _p = [${dataLiteral('data/sectors.sqf')}, ${dataLiteral('data/campaignStart.sqf')}, "T"] call A38_fnc_campaignBuild;
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics"];
private _rels = _politics select P_RELATIONS;
private _total = {
    private _s = 0;
    { if (_x select F_ALIVE) then { _s = _s + (_x select F_STR); }; } forEach _forms;
    { _s = _s + (_x select C_RESERVE); { _s = _s + (_x select 3); } forEach (_x select C_ARRIVALS); } forEach _commands;
    _s
};
private _start = call _total;
private _pos0 = _forms apply { +(_x select F_POS) };
private _owners0 = _sectors apply { _x select S_OWNER };
private _now = 0; private _events = []; private _orders = 0;
for "_step" from 1 to 144 do {
    _now = _now + 300;
    _events append (([_sectors, _forms, 300] call A38_fnc_moveStep) select 1);
    _events append (([_sectors, _forms, _rels, 300, _now, {1}] call A38_fnc_combatResolve) select 1);
    _events append (([_sectors, _forms, _rels, 300] call A38_fnc_controlStep) select 1);
    [_sectors, _forms, _rels, 300] call A38_fnc_intelStep;
    _events append (([_sectors, _forms, _commands, _now] call A38_fnc_arrivalsStep) select 2);
    [_sectors, _forms, _commands, _rels, 300, _now] call A38_fnc_supplyStep;
    {
        private _r = [_x select C_SIDE, _sectors, _forms, _rels, _x, 2, _now] call A38_fnc_strategicDecide;
        _commands set [_forEachIndex, _r select 1];
        _orders = _orders + count ([_forms, _r select 0] call A38_fnc_applyOrders);
        _events append (_r select 2);
    } forEach +_commands;
    private _t = call _total;
    if (_t > _start + 0.5) then { format ["men appeared from nothing at step %1: %2 > %3", _step, _t, _start] call A38T_fail; };
};
private _moved = 0;
{ if !((_x select F_POS) isEqualTo (_pos0 select _forEachIndex)) then { _moved = _moved + 1; }; } forEach (_forms select [0, count _pos0]);
if (_moved == 0) then { "no formation moved in 12 hours" call A38T_fail; };
if (_orders == 0) then { "no orders issued" call A38T_fail; };
private _types = []; { _types pushBackUnique (_x select 0); } forEach _events;
diag_log format ["A38STAT moved=%1 orders=%2 events=%3 types=%4 total=%5/%6 owners=%7 captures=%8", _moved, _orders, count _events, _types, round (call _total), _start, (_sectors apply { _x select S_OWNER }) isEqualTo _owners0, { (_x select 0) == "CAPTURED" } count _events];
`);
 const stat = out.split(/\r?\n/).find(l => l.includes('A38STAT'));
 assert.ok(stat, 'missing statistics line');
 console.log(stat.replace(/^.*A38STAT/, 'autonomy:'));
});

test('SQF-VM: save records are versioned, checksummed and never keep physical flags', () => {
 runSqf('save', `
private _p = [${dataLiteral('data/sectors.sqf')}, ${dataLiteral('data/campaignStart.sqf')}, "T"] call A38_fnc_campaignBuild;
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
(_forms select 0) set [F_PHYS, true];
private _save = [_meta, _sectors, _forms, _commands, _politics, _players, _ops, _story] call A38_fnc_saveBuild;
if !(([_save] call A38_fnc_saveValidate) select 0) then { format ["valid save rejected: %1", ([_save] call A38_fnc_saveValidate) select 1] call A38T_fail; };
if ((((_save select 2) select 2) findIf { _x select F_PHYS }) >= 0) then { "physical flag stored" call A38T_fail; };
if !((_forms select 0) select F_PHYS) then { "live state modified by saveBuild" call A38T_fail; };

private _tampered = +_save;
(((_tampered select 2) select 2) select 0) set [F_STR, 999];
if (([_tampered] call A38_fnc_saveValidate) select 0) then { "tampered save accepted" call A38T_fail; };

private _old = +_save; _old set [0, 0];
if (([_old] call A38_fnc_saveValidate) select 0) then { "old version accepted" call A38T_fail; };

private _dup = +_save;
((_dup select 2) select 2) pushBack +(((_dup select 2) select 2) select 0);
_dup set [1, [_dup select 2] call A38_fnc_checksum];
if ((([_dup] call A38_fnc_saveValidate) select 1) find "duplicate" < 0) then { "duplicate formation accepted" call A38T_fail; };
if (([[]] call A38_fnc_saveValidate) select 0) then { "empty save accepted" call A38T_fail; };
if (([5] call A38_fnc_saveValidate) select 0) then { "scalar save accepted" call A38T_fail; };
private _badSection = +_save;
(_badSection select 2) set [5, 5];
_badSection set [1, [_badSection select 2] call A38_fnc_checksum];
if (([_badSection] call A38_fnc_saveValidate) select 0) then { "invalid payload section accepted" call A38T_fail; };
private _badRecord = +_save;
((_badRecord select 2) select 2) pushBack 5;
_badRecord set [1, [_badRecord select 2] call A38_fnc_checksum];
if (([_badRecord] call A38_fnc_saveValidate) select 0) then { "invalid formation record accepted" call A38T_fail; };

// v1 save (stage 1 format) migrates to v2 with the player kept
private _v1payload = [[1, "OLD", 3, 500, [2038,11,5,8,0]], _sectors, (_save select 2) select 2, _commands, _politics, [[1,2,3], 90, [], "AUS"]];
private _v1 = [1, [_v1payload] call A38_fnc_checksum, _v1payload];
private _m = [_v1] call A38_fnc_saveMigrate;
if !(([_m] call A38_fnc_saveValidate) select 0) then { format ["migrated save invalid: %1", ([_m] call A38_fnc_saveValidate) select 1] call A38T_fail; };
if ((((_m select 2) select 0) select M_NOW) != 500) then { "campaign time lost in migration" call A38T_fail; };
if (count ((_m select 2) select 5) != 1) then { "player lost in migration" call A38T_fail; };
private _bad = +_v1; _bad set [1, [0, 0]];
if (([_bad] call A38_fnc_saveMigrate) isNotEqualTo _bad) then { "corrupted v1 save was migrated" call A38T_fail; };
`);
});

const startLiteral = () => `[${dataLiteral('data/sectors.sqf')}, ${dataLiteral('data/campaignStart.sqf')}, "T"] call A38_fnc_campaignBuild`;

test('SQF-VM: the Western foothold is defended until the main forces actually land', () => {
 const out = runSqf('coalition-opening', `
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
private _ids = _sectors apply { _x select S_ID };
private _rels = _politics select P_RELATIONS;
private _west = _commands select SIDE_W;
private _westCount = { (_x select F_SIDE) == SIDE_W } count _forms;
private _waves = _west select C_ARRIVALS;
if ((_waves findIf { (_x param [5, ""]) in ["MAIN", "HELD1", "HELD2", "HELD3"] && {(_x select 0) < 1e9} }) >= 0) then { "main force dated before the Act ends" call A38T_fail; };
[_commands, ["MAIN"], 2400, 900, 300] call A38_fnc_sofActSchedule;
private _eta = 1e9;
{ if ((_x param [5, ""]) == "MAIN") then { _eta = _eta min (_x select 0); }; } forEach _waves;
if !((_sectors select { (_x select S_OWNER) == SIDE_W } apply { _x select S_ID })
      isEqualTo ["W_PERTH", "W_LEONORA", "W_NULLARBOR", "NW_WILLARE"]) then { "initial West ownership" call A38T_fail; };
{
    if (((_sectors select (_ids find _x)) select S_OWNER) != SIDE_E) then { [_x, "coast is not East"] call A38T_fail; };
} forEach ["N_DARWIN", "S_PORTLINCOLN", "S_ADELAIDE", "SE_MELBOURNE", "E_SYDNEY", "NE_BRISBANE", "NE_CAIRNS", "T_HOBART"];
if ((_forms findIf { (_x select F_SIDE) == SIDE_W && {!((_x select F_TYPE) in ["GAR", "INF", "MOT"])}}) >= 0) then {
    "main force deployed before campaign" call A38T_fail;
};
if (_eta < 2700 || {_eta > 3600}) then { ["defense ETA", _eta] call A38T_fail; };
private _mainEvents = [];
private _combatOnApproaches = false;
private _afterAttack = false;
private _supplyDt = 0;
for "_now" from 30 to 7200 step 30 do {
    [_sectors, _forms, 30] call A38_fnc_moveStep;
    private _events = ([_sectors, _forms, _rels, 30, _now] call A38_fnc_combatResolve) select 1;
    if ((_events findIf { (_x select 0) == "COMBAT" && {(_x select 1) in ["W_LEONORA", "W_NULLARBOR"]}}) >= 0 && {_now < _eta}) then {
        _combatOnApproaches = true;
    };
    [_sectors, _forms, _rels, 30] call A38_fnc_controlStep;
    [_sectors, _forms, _rels, 30] call A38_fnc_intelStep;
    _mainEvents append (([_sectors, _forms, _commands, _now, _story] call A38_fnc_arrivalsStep) select 2);
    private _phase = ((_story select ST_CHAINS) select 0) select 1;
    if (_now < _eta && {_phase != 1}) then { "premature offensive phase" call A38T_fail; };
    if (_now == _eta) then {
        if (_phase != 2) then { "West did not survive the opening without player intervention" call A38T_fail; };
        if (({ (_x select F_SIDE) == SIDE_W } count _forms) <= _westCount) then { "no actual landed formations" call A38T_fail; };
        if (({ (_x select S_OWNER) == SIDE_E && {(_x select S_REGION) == "CENTRAL"} } count _sectors) == 0) then {
            "East failed to move through the gray zone" call A38T_fail;
        };
    };
    _supplyDt = _supplyDt + 30;
    if (_supplyDt >= 300) then {
        [_sectors, _forms, _commands, _rels, _supplyDt, _now] call A38_fnc_supplyStep;
        _supplyDt = 0;
        {
            private _side = _x select C_SIDE;
            private _res = [_side, _sectors, _forms, _rels, _x, 3, _now, "", _side != SIDE_W || {_phase == 2}] call A38_fnc_strategicDecide;
            _res params ["_orders", "_cmd"];
            _commands set [_forEachIndex, _cmd];
            if (_side == SIDE_W && {(_orders findIf { (_x select 1) == "ATTACK" }) >= 0}) then {
                if (_phase == 1) then { "West attacked during the defense" call A38T_fail; } else { _afterAttack = true; };
            };
            [_forms, _orders] call A38_fnc_applyOrders;
        } forEach _commands;
    };
};
if (!_combatOnApproaches || {!_afterAttack}) then {
    ["opening lacked combat or a second phase offensive", _combatOnApproaches, _afterAttack, _sectors apply { [_x select S_ID, _x select S_OWNER] }] call A38T_fail;
};
if (({ (_x select 0) == "SYSTEM" } count _mainEvents) != 1) then { "phase transition announced more or less than once" call A38T_fail; };
diag_log format ["A38OPENING eta=%1 phase=%2 westArrivals=%3", _eta, ((_story select ST_CHAINS) select 0) select 1,
    { (_x select 0) == "ARRIVAL" && {(_x select 3) == SIDE_W} } count _mainEvents];
`);
 assert.match(out, /A38OPENING eta=3300 phase=2 westArrivals=4/);
});

test('SQF-VM: a lost port delays the landing and persists the phase through a save', () => {
 runSqf('coalition-delayed', `
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
private _ids = _sectors apply { _x select S_ID };
private _perth = _sectors select (_ids find "W_PERTH");
private _west = _commands select SIDE_W;
private _reserve = _west select C_RESERVE;
private _queued = count (_west select C_ARRIVALS);
private _before = count _forms;
[_commands, ["MAIN"], 2400, 900, 300] call A38_fnc_sofActSchedule;
_perth set [S_OWNER, SIDE_E];
private _events = ([_sectors, _forms, _commands, 3300, _story] call A38_fnc_arrivalsStep) select 2;
if (count _forms != _before || {count (_west select C_ARRIVALS) != _queued} || {!(((_story select ST_CHAINS) select 0) isEqualTo ["COALITION", 1, 0])}) then {
    "West landed despite enemy holding Perth" call A38T_fail;
};
if (({ (_x select 0) == "ARRIVAL_DELAYED" } count _events) != 1) then { "blocked wave not reported" call A38T_fail; };
if (([_sectors, _politics, _story, 3300] call A38_fnc_outcomeCheck) != "") then { "losing Perth alone ended a fresh campaign" call A38T_fail; };
private _legacyStory = [[], [], [], ["", 0], [], -1];
if (([_sectors, _politics, _legacyStory, 3300] call A38_fnc_outcomeCheck) != "SEP_VICTORY") then { "changed legacy outcome" call A38T_fail; };
private _political = [${dataLiteral('data/events.sqf')}, _politics, _commands, _sectors, _story, 3300, 60, { 0 }] call A38_fnc_eventsEvaluate;
[_political select 1, _sectors, _forms, _commands, _politics, _story, 3300] call A38_fnc_effectsApply;
if (count (_west select C_ARRIVALS) != _queued) then { "political effect cancelled delayed arrivals" call A38T_fail; };
{
    (_sectors select (_ids find _x)) set [S_OWNER, SIDE_E];
} forEach ["W_LEONORA", "W_NULLARBOR", "NW_WILLARE"];
if (([_sectors, _politics, _story, 3300] call A38_fnc_outcomeCheck) != "SEP_VICTORY") then { "loss of last West foothold ignored" call A38T_fail; };
_perth set [S_OWNER, SIDE_W];
[_sectors, _forms, _commands, 3600, _story] call A38_fnc_arrivalsStep;
if !(((_story select ST_CHAINS) select 0) isEqualTo ["COALITION", 2, 3600]) then { "recovered port did not reopen landings" call A38T_fail; };
if ((_west select C_RESERVE) != _reserve) then { "expeditionary wave drew twice on reserves" call A38T_fail; };
if (((_forms select _before) select F_DEST) != "") then { "arrival staged into a lost approach sector" call A38T_fail; };
private _save = _p call A38_fnc_saveBuild;
if !(([_save] call A38_fnc_saveValidate) select 0) then { "phase save rejected" call A38T_fail; };
if !(((((_save select 2) select 7) select ST_CHAINS) select 0) isEqualTo ["COALITION", 2, 3600]) then { "phase not in campaign save" call A38T_fail; };
`);
});

test('SQF-VM: main operations depend on landings and sustained territorial control', () => {
 runSqf('coalition-objectives', `
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
private _ids = _sectors apply { _x select S_ID };
private _mk = {
    params ["_code", "_kind", "_sid", "_name", "_desc", "_importance", "_difficulty", ["_state", 0]];
    private _sec = _sectors select (_ids find _sid);
    ["A38-COALITION-" + _code, "MAIN", _kind, _name, _desc, _sid, +(_sec select S_POS), [], 0, 3300, "ACTIVE",
        [["_SP_PLAYER_", "ACCEPTED"]], _importance, _difficulty, "", "WCOM", [_state, 0, [], "", false, _code], 0]
};
private _hold = ["HOLD", "COALITION_HOLD", "W_PERTH", "Hold", "", 5, 3, 1] call _mk;
private _obj = (([-1, "", 2] call A38_fnc_sofStoryPlan) select 0) call _mk;
_ops append [_hold, _obj];
[_ops, _sectors, _forms, _story, 3300, [[], []], 30] call A38_fnc_operationsUpdate;
if ((_hold select OP_STATE) != "ACTIVE" || {(_obj select OP_STATE) != "ACTIVE"}) then { "timer alone finished an operation" call A38T_fail; };
private _willare = _sectors select (_ids find "NW_WILLARE");
_willare set [S_OWNER, SIDE_W];
_willare set [S_CONTROL, 10];
[_ops, _sectors, _forms, _story, 3600, [[], []], 30] call A38_fnc_operationsUpdate;
if ((_obj select OP_STATE) != "ACTIVE") then { "mere flag change completed reconquest" call A38T_fail; };
_willare set [S_CONTROL, 60];
_willare set [S_STATE, "FIGHTING"];
[_ops, _sectors, _forms, _story, 3660, [[], []], 30] call A38_fnc_operationsUpdate;
if ((_obj select OP_STATE) != "ACTIVE") then { "ongoing battle completed reconquest" call A38T_fail; };
_willare set [S_STATE, "RESTORING"];
(_hold select OP_DATA) set [0, 2];
private _result = [_ops, _sectors, _forms, _story, 3690, [[], []], 30] call A38_fnc_operationsUpdate;
if ((_hold select OP_STATE) != "SUCCEEDED" || {(_obj select OP_STATE) != "SUCCEEDED"} || {count (_result select 2) != 2}) then {
    "did not credit completed strategic objectives" call A38T_fail;
};
private _retained = ([_sectors, _forms, _ops, _politics, _story, 6000, 1] call A38_fnc_operationsGenerate) select 0;
if ((_retained findIf { (_x select OP_ID) == (_hold select OP_ID) && {(_x select OP_STATE) == "SUCCEEDED"} }) < 0) then {
    "campaign milestone pruned, could be offered again" call A38T_fail;
};
`);
});

test('SQF-VM: infrastructure wears in battle; aircraft support linked fights from an airfield only', () => {
 runSqf('logistics', `
private _sec = { params ["_id","_owner","_state","_links","_objects"]; [_id,_id,"R",[0,0,0],500,_owner,80,_state,5,80,50,100,_links,_objects,[100,100,100],0,0,false,[]] };
private _mk = { params ["_id","_side","_type","_str","_sid"]; [_id,"X",_side,_type,_str,_str,90,90,100,100,100,[0,0,0],_sid,"","HOLD","C",0,-100000,false,true] };
private _rels = [[1,-1,-1],[-1,1,1],[-1,1,1]];
private _s = [["A",0,"FIGHTING",["B"],[]] call _sec, ["B",0,"STABLE",["A"],[["airport","x",[0,0,0]]]] call _sec];
[_s, 600] call A38_fnc_infraStep;
if (((_s select 0) select S_INFRA) >= 100) then { "fighting did not damage infrastructure" call A38T_fail; };
if (!([_s select 1] call A38_fnc_hasAirfield) || {[_s select 0] call A38_fnc_hasAirfield}) then { "airfield detection" call A38T_fail; };

private _base = [["W-1",0,"INF",20,"A"] call _mk, ["E-1",1,"INF",20,"A"] call _mk];
private _withAir = +_base; _withAir pushBack (["W-AIR",0,"AIR",10,"B"] call _mk);
[_s, _base, _rels, 600, 600, {1}] call A38_fnc_combatResolve;
[_s, _withAir, _rels, 600, 600, {1}] call A38_fnc_combatResolve;
if ((((_withAir select 1) select F_STR)) >= ((_base select 1) select F_STR)) then { "air support had no effect" call A38T_fail; };
if ((((_withAir select 2) select F_STR)) != 10) then { "supporting aircraft took ground losses" call A38T_fail; };
if ((((_withAir select 2) select F_AMMO)) >= 100) then { "air support did not spend ammunition" call A38T_fail; };

// aircraft away from an airfield burn fuel and are sent to one
private _air = [["W-AIR",0,"AIR",10,"A"] call _mk];
private _cmds = [[0,"WCOM",0,[],0,[],"B",0,5]];
[_s, _air, _cmds, _rels, 600, 10000] call A38_fnc_supplyStep;
if (((_air select 0) select F_FUEL) >= 100) then { "aircraft refuelled without an airfield" call A38T_fail; };
private _r = [0, _s, _air, _rels, _cmds select 0, 2, 10000] call A38_fnc_strategicDecide;
if (((_r select 0) findIf { (_x select 0) == "W-AIR" && {(_x select 2) == "B"} }) < 0) then { format ["aircraft not sent to the airfield: %1", _r select 0] call A38T_fail; };
`);
});

test('SQF-VM: operations come from the war and finish without the player', () => {
 runSqf('operations', `
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
[_sectors, _forms, _politics select P_RELATIONS, 60] call A38_fnc_controlStep;
[_sectors, _forms, _politics select P_RELATIONS, 60] call A38_fnc_intelStep;
private _g = [_sectors, _forms, [], _politics, _story, 100, 1] call A38_fnc_operationsGenerate;
_ops = _g select 0;
private _kinds = []; { _kinds pushBackUnique (_x select OP_KIND); } forEach _ops;
if (count _ops == 0) then { "no operations generated" call A38T_fail; };
if !("DEFEND" in _kinds) then { format ["no defence operation at the threatened front: %1", _kinds] call A38T_fail; };
if !("RECON" in _kinds) then { "no reconnaissance operation" call A38T_fail; };
if ((_ops findIf { count _x != OP_COUNT }) >= 0) then { "operation record size" call A38T_fail; };
private _ids = _sectors apply { _x select S_ID };
if ((_ops findIf { !((_x select OP_SECTOR) in _ids) }) >= 0) then { "operation outside known sectors" call A38T_fail; };
private _again = ([_sectors, _forms, _ops, _politics, _story, 200, _g select 1] call A38_fnc_operationsGenerate) select 0;
if (count _again != count _ops) then { "duplicate operations generated" call A38T_fail; };

// declined operation still resolves from the world: lose the defended sector
private _def = _ops select (_ops findIf { (_x select OP_KIND) == "DEFEND" });
(_def select OP_PLAYERS) pushBack ["_SP_PLAYER_", "DECLINED"];
private _j = _ids find (_def select OP_SECTOR);
(_sectors select _j) set [S_OWNER, 1];
private _u = [_ops, _sectors, _forms, _story, 300, [[], []], 60] call A38_fnc_operationsUpdate;
if ((_def select OP_STATE) != "FAILED") then { format ["defence of a lost sector: %1", _def select OP_STATE] call A38T_fail; };
if (count (_u select 2) != 0) then { "reward for a declined operation" call A38T_fail; };

// player reconnaissance completes a recon operation and rewards only those who accepted
private _rec = _ops select (_ops findIf { (_x select OP_KIND) == "RECON" });
(_rec select OP_PLAYERS) pushBack ["_SP_PLAYER_", "ACCEPTED"];
_u = [_ops, _sectors, _forms, _story, 400, [[_rec select OP_SECTOR], []], 60] call A38_fnc_operationsUpdate;
if ((_rec select OP_STATE) != "SUCCEEDED") then { "recon not completed by presence" call A38T_fail; };
if (((_u select 2) findIf { (_x select 0) == (_rec select OP_ID) && {(_x select 2) isEqualTo ["_SP_PLAYER_"]} }) < 0) then { "no reward for the accepted operation" call A38T_fail; };
if (((_u select 1) findIf { (_x select 0) == "INTEL" }) < 0) then { "recon gave no intelligence" call A38T_fail; };
if (([449] call A38_fnc_rankOf) != 2 || {([1400] call A38_fnc_rankOf) != 6}) then { "rank thresholds" call A38T_fail; };
`);
});

test('SQF-VM: SOF stories require their objectives and pay the actual participant', () => {
 runSqf('sof-story', `
 private _unitNames = [];
 {
   private _dossier = [_x] call A38_fnc_sofOrigin;
   if ((_dossier select 0) != _x || {count (_dossier select 2) < 50}) then { ["invalid dossier", _x] call A38T_fail; };
   _unitNames pushBackUnique (_dossier select 1);
 } forEach ["AUS", "US", "UK", "USMC", "CA", "FR", "DE", "UA"];
 if (count _unitNames != 8) then { "shared faction story" call A38T_fail; };
 private _p = ${startLiteral()};
 _p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
 private _ids = _sectors apply { _x select S_ID };
 private _mk = {
   params ["_row", "_done", "_dead"];
   _row params ["_code", "_kind", "_sid", "_title", "_brief", "_importance", "_difficulty"];
   private _j = _ids find _sid;
   if (_j < 0) then { ["unknown location", _sid] call A38T_fail; };
   ["T-" + _code, "MAIN", _kind, _title, _brief, _sid, (_sectors select (_j max 0)) select S_POS, [], 0, 900,
     "ACTIVE", [["lead","ACCEPTED"],["other","ACCEPTED"]], _importance, _difficulty, "", "WCOM",
     [_done, 1, [], "lead", _dead, _code], 0]
 };
 private _path = [1, ""] call A38_fnc_sofStoryPlan;
 if (count ([-3,"",1] call A38_fnc_sofStoryPlan) != 3) then {"missing phase-one choices" call A38T_fail;};
 {
   if (count ([_x,"WITNESS",2] call A38_fnc_sofStoryPlan) == 0 || {count ([_x,"RELAY",2] call A38_fnc_sofStoryPlan) == 0}) then {
     ["broken chapter continuation",_x] call A38T_fail;
   };
 } forEach [0,1,2,3,4];
 if (count ([5,"WITNESS",2] call A38_fnc_sofStoryPlan) != 0) then {"story has no end" call A38T_fail;};
 private _escort = [_path select 0, false, false] call _mk;
 private _r = [[_escort], _sectors, _forms, _story, 60, [[_escort select OP_SECTOR], []], 60] call A38_fnc_operationsUpdate;
 if ((_escort select OP_STATE) != "ACTIVE" || {count (_r select 2) != 0}) then { "escort resolved by idle presence" call A38T_fail; };
 (_escort select OP_DATA) set [4, true];
 _r = [[_escort], _sectors, _forms, _story, 90, [[],[]], 30] call A38_fnc_operationsUpdate;
 if ((_escort select OP_STATE) != "FAILED" || {count (_r select 2) != 0}) then { "failed escort paid rewards" call A38T_fail; };
 private _disclose = [(([2, "WITNESS"] call A38_fnc_sofStoryPlan) select 0), true, false] call _mk;
 private _deny = [(([2, "RELAY"] call A38_fnc_sofStoryPlan) select 0), true, false] call _mk;
 _r = [[_disclose, _deny], _sectors, _forms, _story, 120, [[],[]], 30] call A38_fnc_operationsUpdate;
 if ((_disclose select OP_STATE) != "SUCCEEDED" || {(_deny select OP_STATE) != "SUCCEEDED"}) then { "completed branch failed" call A38T_fail; };
 if !(["POLITICS", P_NEGOT, 8] in (_r select 1) && {["SUPPLY", _deny select OP_SECTOR, -8] in (_r select 1)}) then { "branch endings have no distinct effects" call A38T_fail; };
 if (count (_r select 2) != 2 || {((_r select 2) findIf {!((_x select 2) isEqualTo ["lead"])}) >= 0}) then { "non-participant received supply reward" call A38T_fail; };
 `);
});

test('SQF-VM: political events fire on conditions, respect groups and change the world', () => {
 runSqf('politics', `
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
private _defs = ${dataLiteral('data/events.sqf')};
private _always = { 0 };

// Chain 1 needs 30 minutes of war and Tailem Bend in East hands
private _r = [_defs, _politics, _commands, _sectors, _story, 1000, 60, _always] call A38_fnc_eventsEvaluate;
if (((_r select 0) findIf { (_x select 0) == "S1_SOUTH_PUSH" }) >= 0) then { "chain 1 fired too early" call A38T_fail; };
_r = [_defs, _politics, _commands, _sectors, _story, 2000, 60, _always] call A38_fnc_eventsEvaluate;
if (((_r select 0) findIf { (_x select 0) == "S1_SOUTH_PUSH" }) < 0) then { "chain 1 did not start" call A38T_fail; };
private _ecmd = _commands select 1;
private _res0 = _ecmd select C_RESERVE;
private _arr0 = count (_ecmd select C_ARRIVALS);
[_r select 1, _sectors, _forms, _commands, _politics, _story, 2000] call A38_fnc_effectsApply;
if ((_ecmd select C_RESERVE) != _res0 - 20 || {count (_ecmd select C_ARRIVALS) != _arr0 + 1}) then { "chain 1 reinforcements are not taken from the reserve" call A38T_fail; };
if (((_story select ST_HOLD) select 0) != 3) then { "chain 1 did not raise intensity" call A38T_fail; };
_r = [_defs, _politics, _commands, _sectors, _story, 2100, 60, _always] call A38_fnc_eventsEvaluate;
if (((_r select 0) findIf { (_x select 0) == "S1_SOUTH_PUSH" }) >= 0) then { "one-shot event fired twice" call A38T_fail; };

// A: US crisis needs losses; then the US contingents are cancelled
(_commands select 0) set [C_LOSSES, 200];
_politics set [P_WSTAB, 50];
_r = [_defs, _politics, _commands, _sectors, _story, 3000, 60, _always] call A38_fnc_eventsEvaluate;
if (((_r select 0) findIf { (_x select 0) == "A_US_CRISIS" }) < 0) then { "event A did not fire" call A38T_fail; };
[_r select 1, _sectors, _forms, _commands, _politics, _story, 3000] call A38_fnc_effectsApply;
if ((((_commands select 0) select C_ARRIVALS) findIf { (_x select 1) == "US" }) >= 0) then { "US arrivals not cancelled" call A38T_fail; };

// D and E share the CRISIS group: never both in the same window
_politics set [P_CIVIL, 20]; _politics set [P_NEGOT, 60];
_r = [_defs, _politics, _commands, _sectors, _story, 4000, 60, _always] call A38_fnc_eventsEvaluate;
private _crisis = { (_x select 0) in ["D_HUMANITARIAN", "E_TALKS_FAIL", "CEASEFIRE"] } count (_r select 0);
if (_crisis > 1) then { format ["exclusive group fired %1 events", _crisis] call A38T_fail; };

// separatist split: allies become neutral, engine relations follow
_politics set [P_SEPSUP, 30]; (_commands select 2) set [C_LOSSES, 100];
_r = [_defs, _politics, _commands, _sectors, _story, 5000, 60, _always] call A38_fnc_eventsEvaluate;
[_r select 1, _sectors, _forms, _commands, _politics, _story, 5000] call A38_fnc_effectsApply;
_r = [_defs, _politics, _commands, _sectors, _story, 5100, 60, _always] call A38_fnc_eventsEvaluate;
[_r select 1, _sectors, _forms, _commands, _politics, _story, 5100] call A38_fnc_effectsApply;
if (REL(_politics select P_RELATIONS, 1, 2) != 0) then { "split did not end the East-separatist alliance" call A38T_fail; };

// chance 0 never fires
private _never = { 0.999 };
private _story2 = [[], [], [], ["", 0], [], -1];
_r = [[["X", "t", "x", [], 0.01, 0, "", []]], _politics, _commands, _sectors, _story2, 0, 60, _never] call A38_fnc_eventsEvaluate;
if (count (_r select 0) != 0) then { "rare event fired on a high roll" call A38T_fail; };

// political model reacts to captures and losses; intensity follows escalation
private _pol = +(${startLiteral()} select 4);
private _st = [[], [], [], ["", 0], [], -1];
[_pol, _sectors, _forms, _commands, _st, [[0, "CAPTURED", "S_ADELAIDE", 0, 1], [0, "COMBAT", "S_ADELAIDE", [[0, 10], [1, 5]], -1]], 60, 0] call A38_fnc_politicsStep;
if ((_pol select P_ESCAL) <= 55) then { "loss of a West sector did not raise escalation" call A38T_fail; };
_pol set [P_ESCAL, 90];
[_pol, _sectors, _forms, _commands, _st, [], 60, 0] call A38_fnc_politicsStep;
if ((_pol select P_INTENSITY) != 4) then { format ["intensity %1 at escalation 90", _pol select P_INTENSITY] call A38T_fail; };
`);
});

test('SQF-VM: outcomes are reached only through the state of the world', () => {
 runSqf('outcomes', `
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
if (([_sectors, _politics, _story, 0] call A38_fnc_outcomeCheck) != "") then { "outcome decided at start" call A38T_fail; };
private _ids = _sectors apply { _x select S_ID };
{ (_sectors select (_ids find _x)) set [S_OWNER, 0]; } forEach ["E_SYDNEY", "NE_BRISBANE", "SE_MELBOURNE", "N_DARWIN", "NW_WILLARE", "S_ADELAIDE"];
if (([_sectors, _politics, _story, 0] call A38_fnc_outcomeCheck) != "FED_VICTORY") then { "federal victory not detected" call A38T_fail; };
private _p2 = ${startLiteral()};
private _s2 = _p2 select 1; private _pol2 = _p2 select 4; private _st2 = _p2 select 7;
_st2 set [ST_TRUCE, 0];
if (([_s2, _pol2, _st2, 172800] call A38_fnc_outcomeCheck) != "PARTITION") then { "partition after 48 h truce not detected" call A38T_fail; };
_st2 set [ST_TRUCE, -1]; _pol2 set [P_NEGOT, 95]; _pol2 set [P_ESCAL, 30];
if (([_s2, _pol2, _st2, 1000] call A38_fnc_outcomeCheck) != "SETTLEMENT") then { "settlement not detected" call A38T_fail; };
_pol2 set [P_NEGOT, 20]; _pol2 set [P_ESCAL, 99];
if (([_s2, _pol2, _st2, 1000] call A38_fnc_outcomeCheck) != "ESCALATION") then { "escalation not detected" call A38T_fail; };
`);
});

test('SQF-VM: 24 hours of war with politics, events and operations stay consistent', () => {
 const out = runSqf('integrated', `
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
private _defs = ${dataLiteral('data/events.sqf')};
private _total = {
    private _s = 0;
    { if ((_x select F_ALIVE) || {(_x select F_CMD) == "LEAVING"}) then { _s = _s + (_x select F_STR); }; } forEach _forms;
    { _s = _s + (_x select C_RESERVE); { _s = _s + (_x select 3); } forEach (_x select C_ARRIVALS); } forEach _commands;
    _s
};
private _start = call _total;
private _added = 0;
private _now = 0; private _opNext = 1; private _fired = []; private _opsDone = 0; private _kinds = [];
for "_step" from 1 to 288 do {
    _now = _now + 300;
    private _rels = _politics select P_RELATIONS;
    private _ev = [];
    _ev append (([_sectors, _forms, 300] call A38_fnc_moveStep) select 1);
    _ev append (([_sectors, _forms, _rels, 300, _now, {1}] call A38_fnc_combatResolve) select 1);
    _ev append (([_sectors, _forms, _rels, 300] call A38_fnc_controlStep) select 1);
    [_sectors, _forms, _rels, 300] call A38_fnc_intelStep;
    [_sectors, 300] call A38_fnc_infraStep;
    _ev append (([_sectors, _forms, _commands, _now] call A38_fnc_arrivalsStep) select 2);
    private _u = [_ops, _sectors, _forms, _story, _now, [[], []], 300] call A38_fnc_operationsUpdate;
    [_u select 1, _sectors, _forms, _commands, _politics, _story, _now] call A38_fnc_effectsApply;
    _opsDone = _opsDone + count (_u select 3);
    private _g = [_sectors, _forms, _ops, _politics, _story, _now, _opNext] call A38_fnc_operationsGenerate;
    _ops = _g select 0; _opNext = _g select 1;
    { _kinds pushBackUnique (_x select OP_KIND); } forEach _ops;
    [_politics, _sectors, _forms, _commands, _story, _ev apply { [_now] + _x }, 300, _now] call A38_fnc_politicsStep;
    private _e = [_defs, _politics, _commands, _sectors, _story, _now, 300, { 0.3 }] call A38_fnc_eventsEvaluate;
    { if ((_x select 0) == "ADD_ARRIVAL") then { _added = _added + (_x select 5); }; } forEach (_e select 1);
    { _fired pushBack (_x select 0); } forEach (_e select 0);
    [_e select 1, _sectors, _forms, _commands, _politics, _story, _now] call A38_fnc_effectsApply;
    [_sectors, _forms, _commands, _politics select P_RELATIONS, 300, _now] call A38_fnc_supplyStep;
    {
        private _r = [_x select C_SIDE, _sectors, _forms, _politics select P_RELATIONS, _x, _politics select P_INTENSITY, _now] call A38_fnc_strategicDecide;
        _commands set [_forEachIndex, _r select 1];
        [_forms, _r select 0] call A38_fnc_applyOrders;
    } forEach +_commands;
    private _t = call _total;
    if (_t > _start + _added + 0.5) then { format ["men from nothing at step %1: %2 > %3 + %4", _step, _t, _start, _added] call A38T_fail; };
    if ((_politics findIf { _x isEqualType 0 && {_x < 0 || {_x > 100}} }) >= 0) then { "political indicator out of range" call A38T_fail; };
};
private _save = [_meta, _sectors, _forms, _commands, _politics, _players, _ops, _story] call A38_fnc_saveBuild;
if !(([_save] call A38_fnc_saveValidate) select 0) then { format ["state after 24 h does not save: %1", ([_save] call A38_fnc_saveValidate) select 1] call A38T_fail; };
if (_opsDone == 0) then { "no operation finished in 24 h" call A38T_fail; };
if (count _fired == 0) then { "no political event in 24 h" call A38T_fail; };
diag_log format ["A38STAT fired=%1 opsFinished=%2 kinds=%3 intensity=%4 escal=%5 negot=%6 civil=%7 outcome=%8 added=%9", _fired, _opsDone, _kinds, _politics select P_INTENSITY, round (_politics select P_ESCAL), round (_politics select P_NEGOT), round (_politics select P_CIVIL), [_sectors, _politics, _story, _now] call A38_fnc_outcomeCheck, _added];
`);
 const stat = out.split(/\r?\n/).find(l => l.includes('A38STAT'));
 assert.ok(stat, 'missing statistics line');
 console.log(stat.replace(/^.*A38STAT/, 'integrated:'));
});

test('LLM advisor accepts only offered options and survives garbage', () => {
 const advisor = require('../bridge/a38-advisor.js');
 const envelope = ['request', [1, 'a38_0_1', 0, [['S_TAILEM', 'Тейлем-Бенд', 4, 70, 120], ['SE_MILDURA', 'Милдьюра', 4, 60, 30]], 2, 60, 3600]];
 const req = advisor.validateRequest('a38_0_1', envelope);
 assert.ok(req && req.options.length === 2);
 assert.equal(advisor.validateRequest('other', envelope), null);
 assert.equal(advisor.validateRequest('a38_0_1', ['request', [2, 'a38_0_1', 0, [], 2, 0, 0]]), null);
 assert.deepEqual(advisor.parseReply('{"choice":"S_TAILEM","report":"Наступаем"}', req), {choice: 'S_TAILEM', report: 'Наступаем'});
 assert.equal(advisor.parseReply('{"choice":"W_PERTH","report":"x"}', req).choice, 'NONE');
 assert.equal(advisor.parseReply('not json', req).choice, 'NONE');
 assert.deepEqual(advisor.parseReply('null', req), {choice: 'NONE', report: ''});
 assert.equal(advisor.parseReply('{"choice":"SE_MILDURA","report":"a\\"b\\nc"}', req).report, 'a b c');
 assert.deepEqual(advisor.responseSchema(req).schema.properties.choice.enum, ['S_TAILEM', 'SE_MILDURA', 'NONE']);
 const text = advisor.buildMessages(req).map(m => m.content).join('\n');
 assert.match(text, /S_TAILEM/);
 assert.doesNotMatch(text, /W_PERTH/);
});

test('SQF-VM: LLM candidates reveal only what the command knows', () => {
 runSqf('llm', `
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics"];
private _c = [0, _sectors, _forms, _politics select P_RELATIONS] call A38_fnc_llmCandidates;
if (count _c == 0) then { "no candidates for the West" call A38T_fail; };
private _ids = _sectors apply { _x select S_ID };
{
    private _sec = _sectors select (_ids find (_x select 0));
    if ((_sec select S_OWNER) == 0) then { "own sector offered as a target" call A38T_fail; };
    if (((_sec select S_INTEL) select 0) < 15 && {(_x select 3) != (_sec select S_VALUE) * 15}) then { "hidden enemy strength leaked to the model" call A38T_fail; };
} forEach _c;
`);
});

/* ─── Act I (docs/australia2038/ACT1_CONTRACT_RU.md, sections 5 and 6) ─── */

const actSrc = name => fs.readFileSync(functionFiles().get(name), 'utf8');

test('CfgFunctions folders exist on disk', () => {
 const hpp = read('config/functions.hpp');
 for (const [, dir] of hpp.matchAll(/file = "([^"]+)";/g)) {
  assert.ok(fs.existsSync(path.join(mission, dir.replace(/\\/g, '/'))), `CfgFunctions points at a missing folder: ${dir}`);
 }
});

test('Act I functions start with the guard of their context and the war loop never waits', () => {
 const server = ['sofActInit', 'sofActTick', 'sofActBeat'];
 const client = ['sofActClient', 'sofActDiary', 'sofActRoe'];
 const firstLine = name => actSrc(name).replace(/\/\*[\s\S]*?\*\//g, '').split(/\r?\n/).map(l => l.trim()).filter(l => l && !l.startsWith('#') && !l.startsWith('//'))[0];
 for (const name of server) assert.equal(firstLine(name), 'if (!isServer || {isRemoteExecuted}) exitWith {};', name);
 for (const name of client) assert.equal(firstLine(name), 'if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};', name);
 for (const name of ['sofActTick', 'sofStoryTick', 'operationsTick', 'strategicTick', 'operationsGenerate']) {
  const code = actSrc(name).replace(/\/\*[\s\S]*?\*\//g, '').replace(/"(?:[^"]|"")*"/g, '""');
  assert.doesNotMatch(code, /\bsleep\b|\bwaitUntil\b|\buiSleep\b/, `${name} runs in the server loop`);
 }
 assert.match(actSrc('sofActTick'), /\[_lines\] spawn A38_fnc_sofActBeat/);
 assert.doesNotMatch(actSrc('sofActBeat'), /A38_(EXT|SECTORS|FORMATIONS|COMMANDS|POLITICS|OPS)\b/, 'the spawned beat writes no war state');
 assert.match(read('initPlayerLocal.sqf'), /\[\] spawn A38_fnc_sofActClient;/);
 assert.match(actSrc('sofStoryInit'), /\[\] call A38_fnc_sofActInit;\s*$/, 'sofActInit closes sofStoryInit');
 assert.match(actSrc('sofStoryInit'), /params \["_killed", "_killer", "_instigator"\]/);
});

test('SQF-VM: stages count their own operations, in order, once', () => {
 runSqf('act-step', `
 private _op = { params ["_id", ["_state", "SUCCEEDED"], ["_cat", "MAIN"], ["_end", 100]]; [_id, _cat, "K", "", "", "W_PERTH", [0,0,0], [], 0, _end, _state, [], 1, 1, "", "WCOM", [], 0] };
 private _ev = { params ["_events", "_name"]; (_events findIf { (_x select 0) == _name }) >= 0 };
 if ((([0, ""] call A38_fnc_sofActPlan) select 0) != 10) then { "need does not sum to 10" call A38T_fail; };
 private _sum = 0;
 { _sum = _sum + (([_x, "GUR", []] call A38_fnc_sofActPlan) select 2); } forEach [1, 2, 3, 4];
 if (_sum != 10) then { ["plan needs", _sum] call A38T_fail; };

 private _s0 = [1, 0, 0, 0, 0, [], 100, "GUR", [], [], false, 0];
 private _copy = +_s0;
 private _r = [_s0, [["A38-ACT-SHARDS"] call _op], 200, 2] call A38_fnc_sofActStep;
 if !(_s0 isEqualTo _copy) then { "state passed in was modified" call A38T_fail; };
 if (count _r != 4) then { "result layout" call A38T_fail; };
 private _s = _r select 0;
 if ((_s select 1) != 1 || {(_s select 2) != 1} || {!("A38-ACT-SHARDS" in (_s select 5))}) then { ["not counted", _s] call A38T_fail; };
 _r = [_s, [["A38-ACT-SHARDS"] call _op], 210, 2] call A38_fnc_sofActStep;
 if (((_r select 0) select 1) != 1 || {count (_r select 1) != 0}) then { "counted twice" call A38T_fail; };

 // what never counts on stages 1-2
 private _foreign = [["A38-ACT-EYES", "SUCCEEDED", "MAIN", 99] call _op, ["A38-ACT-EYES", "FAILED"] call _op, ["A38-ACT-NORTHSHORE"] call _op,
     ["SOF-SIDE-1", "SUCCEEDED", "SOF"] call _op, ["OP-7", "SUCCEEDED", "DEF"] call _op, ["A38-COALITION-LEONORA", "SUCCEEDED", "DEF"] call _op, ["A38-COALITION-HOLD"] call _op];
 _r = [_s, _foreign, 220, 2, ["OP-7", "A38-COALITION-LEONORA", "SOF-SIDE-1", "A38-COALITION-HOLD"]] call A38_fnc_sofActStep;
 if (((_r select 0) select 1) != 1) then { ["foreign operation counted on stage 1", (_r select 0) select 5] call A38T_fail; };

 // the stage moves at the need, once per call, and only then
 _r = [_s, [["A38-ACT-EYES"] call _op, ["A38-ACT-CONSUL"] call _op], 300, 2] call A38_fnc_sofActStep;
 _s = _r select 0;
 if ((_s select 0) != 2 || {(_s select 1) != 0} || {(_s select 2) != 2} || {(_s select 6) != 300}) then { ["stage 2", _s] call A38T_fail; };
 if !(["STAGE", 2] in (_r select 1)) then { "no STAGE event" call A38T_fail; };
 if ("A38-ACT-CONSUL" in (_s select 5)) then { "third operation counted after the stage closed" call A38T_fail; };

 _r = [_s, [["A38-ACT-NORTHSHORE", "SUCCEEDED", "MAIN", 300] call _op], 400, 1] call A38_fnc_sofActStep;
 _s = _r select 0;
 if ((_s select 0) != 3 || {!(["SCHEDULE", ["QRF1"], 600, 0] in (_r select 1))}) then { ["stage 3 and QRF1", _r select 1] call A38T_fail; };

 // stage 3 takes the side rotation and worked war operations
 private _war = [["A38-COALITION-HOLD"] call _op, ["A38-COALITION-LEONORA", "SUCCEEDED", "DEF"] call _op, ["OP-1", "SUCCEEDED", "RECON"] call _op, ["SOF-MAIN-1-X"] call _op, ["A38-ACT-SHARDS"] call _op];
 { (_x) set [OP_DEADLINE, 500]; } forEach _war;
 _r = [_s, _war, 500, 3, []] call A38_fnc_sofActStep;
 if (((_r select 0) select 1) != 0) then { ["unworked operation counted", (_r select 0) select 5] call A38T_fail; };
 _r = [_s, _war, 500, 3, ["OP-1", "A38-COALITION-HOLD", "A38-COALITION-LEONORA"]] call A38_fnc_sofActStep;
 if (((_r select 0) select 1) != 2 || {"A38-COALITION-HOLD" in ((_r select 0) select 5)}) then { ["worked operations", (_r select 0) select 5] call A38T_fail; };
 _s = _r select 0;
 private _r3 = [_s, [["SOF-SIDE-4", "SUCCEEDED", "SOF", 500] call _op], 600, 3] call A38_fnc_sofActStep;
 _s = _r3 select 0;
 if ((_s select 0) != 4 || {!(["SCHEDULE", ["QRF2", "QRF3"], 600, 600] in (_r3 select 1))}) then { ["stage 4 and QRF2, QRF3", _r3 select 1] call A38T_fail; };

 // the reporter line is not lost on a change of stage
 _r = [_s, [["A38-ACT-REPORTER_1", "SUCCEEDED", "MAIN", 600] call _op, ["A38-ACT-MAST", "SUCCEEDED", "MAIN", 610] call _op, ["A38-ACT-FUEL", "SUCCEEDED", "MAIN", 610] call _op, ["A38-ACT-CENTRE_A", "SUCCEEDED", "MAIN", 610] call _op], 700, 4] call A38_fnc_sofActStep;
 _s = _r select 0;
 if ((_s select 0) != 5 || {!([["ACT_END"]] isEqualTo ((_r select 1) select { (_x select 0) in ["ACT_END", "STAGE"] }))}) then { ["act end", _r select 1] call A38T_fail; };
 if !(["SCHEDULE", ["MAIN"], 900, 300] in (_r select 1)) then { "the act end does not call the main forces" call A38T_fail; };
 if ((_s select 4) != 1) then { "evidence ignored on a later stage" call A38T_fail; };
 if ((_s select 2) != 10) then { ["total", _s select 2] call A38T_fail; };

 // the people the story cannot lose
 private _d = [2, 0, 2, 0, 0, [], 100, "GUR", [], [], false, 0];
 _r = [_d, [["A38-ACT-NORTHSHORE", "FAILED"] call _op], 200, 1] call A38_fnc_sofActStep;
 if !("NORTHSHORE" in ((_r select 0) select 9)) then { "dead lead not recorded" call A38T_fail; };
 if (((_r select 0) select 0) != 2) then { "a failed operation moved the stage" call A38T_fail; };
 private _row = (([2, "GUR", (_r select 0) select 9] call A38_fnc_sofActPlan) select 3) select 0;
 if (((_row select 8) select 1) != 2 || {!(((_row select 8) select 3) isEqualTo ["Данило Бондар", "Степан Олейник"])}) then { ["second citizen carries on", _row select 8] call A38T_fail; };
 `);
});

test('SQF-VM: the pace table of the war follows the stage, the clock and the phase', () => {
 runSqf('act-pace', `
 private _at = { params ["_stage", "_stageAt", "_now", "_scale", ["_phase", 1]];
     ([[_stage, 0, 0, 0, 0, [], _stageAt, "", [], [], false, 0], [], _now, 1, [], [_phase, 0, 0, _scale]] call A38_fnc_sofActStep) select [2, 2] };
 private _four = ["W_PERTH", "W_LEONORA", "W_NULLARBOR", "NW_WILLARE"];
 {
     _x params ["_args", "_forbidden", "_pinned"];
     private _r = _args call _at;
     if !((_r select 0) isEqualTo _forbidden && {(_r select 1) isEqualTo _pinned}) then { [_args, _r] call A38T_fail; };
 } forEach [
     [[1, 0, 100, 1], _four, ["NW_WILLARE"]],
     [[2, 0, 1e6, 8], _four, ["NW_WILLARE"]],
     [[3, 0, 1e6, 1], ["W_PERTH"], []],
     [[4, 1000, 8199, 1], ["W_PERTH"], []],
     [[4, 1000, 8200, 1], [], []],
     [[4, 1000, 8200, 8], ["W_PERTH"], []],
     [[4, 1000, 58600, 8], [], []],
     [[5, 1000, 1e6, 1], ["W_PERTH"], []],
     [[5, 1000, 1e6, 1, 2], [], []]
 ];
 `);
});

test('SQF-VM: schedule brings only the tagged West rows forward and never delays them', () => {
 runSqf('act-schedule', `
 private _commands = [
     [0, "WCOM", 0, [[1e9, "US", "MECH", 24, "W_PERTH", "MAIN"], [500, "UK", "INF", 12, "W_PERTH", "MAIN"], [1e9, "CA", "INF", 10, "W_PERTH", "MAIN"], [1e9, "US", "ARM", 24, "W_PERTH", "HELD1"], [7200, "X", "INF", 1, "W_PERTH"]], 0, [], "W_PERTH", 0, 1],
     [1, "ECOM", 0, [[1e9, "PLA", "MECH", 24, "N_DARWIN", "MAIN"]], 0, [], "N_DARWIN", 0, 1]
 ];
 private _back = [_commands, ["MAIN"], 1000, 900, 300] call A38_fnc_sofActSchedule;
 private _t = ((_commands select 0) select C_ARRIVALS) apply { _x select 0 };
 if !(_t isEqualTo [1900, 500, 2500, 1e9, 7200]) then { ["west rows", _t] call A38T_fail; };
 if ((((_commands select 1) select C_ARRIVALS) select 0) select 0 != 1e9) then { "east row moved" call A38T_fail; };
 if !(_back isEqualTo _commands) then { "commands not returned" call A38T_fail; };
 [_commands, ["HELD1", "HELD2"], 2000, 1800, 600] call A38_fnc_sofActSchedule;
 if ((((_commands select 0) select C_ARRIVALS) select 3) select 0 != 3800) then { "second tag" call A38T_fail; };
 `);
 const start = read('data/campaignStart.sqf');
 for (const row of ['[ 7200, "USMC", "MECH", 14, "W_PERTH", "QRF1", "W_NULLARBOR"]', '[10800, "UK",   "INF",  14, "W_PERTH", "QRF2", "W_NULLARBOR"]', '[14400, "CA",   "INF",  10, "W_PERTH", "QRF3", "W_LEONORA"]',
  '[1e9,   "US",   "MECH", 24, "W_PERTH", "MAIN", "W_LEONORA"]', '[1e9,   "UA",   "MECH", 24, "W_PERTH", "HELD3", "W_NULLARBOR"]']) assert.ok(start.includes(row), row);
});

test('SQF-VM: held forces stay at home without evidence, HELD1 comes with time or evidence, HELD2 needs unity too', () => {
 runSqf('act-held', `
 private _s = [5, 0, 10, 0, 0, [], 0, "GUR", [], [], false, 0];
 private _go = { params ["_state", "_now", "_unity", ["_scale", 1], ["_phase", 2]]; [_state, [], _now, 0, [], [_phase, 1000, _unity, _scale]] call A38_fnc_sofActStep };
 private _r = [_s, 1000, 60] call _go;
 if (count (_r select 1) != 0 || {((_r select 0) select 11) != 0}) then { ["moved with evidence 0 at the landing", _r select 1] call A38T_fail; };
 _r = [_s, 15399, 60] call _go;
 if (count (_r select 1) != 0) then { "released before four hours" call A38T_fail; };
 _r = [_s, 15400, 60] call _go;
 if (((_r select 0) select 11) != 1 || {!(["SCHEDULE", ["HELD1"], 1800, 600] in (_r select 1))}) then { ["time releases HELD1", _r select 1] call A38T_fail; };
 _r = [_s, 15400, 60, 8] call _go;
 if (((_r select 0) select 11) != 0) then { "four hours are real hours" call A38T_fail; };
 _r = [_s, 116200, 60, 8] call _go;
 if (((_r select 0) select 11) != 1) then { "x8 release" call A38T_fail; };
 _r = [_s, 1e6, 90, 1, 1] call _go;
 if (count (_r select 1) != 0) then { "held forces moved before phase II" call A38T_fail; };

 private _e = +_s; _e set [4, 3];
 _r = [_e, 1000, 69] call _go;
 if (((_r select 0) select 11) != 1 || {(((_r select 1) findIf { (_x select 1) isEqualTo "HELD2" }) >= 0)}) then { ["unity 69", _r select 1] call A38T_fail; };
 _r = [_e, 1000, 70] call _go;
 if (((_r select 0) select 11) != 3 || {!(["SCHEDULE", ["HELD2"], 2400, 600] in (_r select 1))}) then { ["unity 70", _r select 1] call A38T_fail; };
 _r = [(_r select 0), 2000, 90] call _go;
 if (count (_r select 1) != 0) then { "held forces scheduled twice" call A38T_fail; };
 `);
 assert.doesNotMatch(read('functions/sofAct/fn_sofActStep.sqf').replace(/\/\*[\s\S]*?\*\//g, ''), /HELD3"/, 'HELD3 is not scheduled');
});

test('SQF-VM: a pinned sector holds at 15 control, keeps its owner and falls once released', () => {
 runSqf('act-pinned', `
 private _sec = ["P", "P", "R", [0,0,0], 500, 0, 40, "FIGHTING", 5, 50, 50, 100, [], [], [0,0,0], 0, 0, false, []];
 private _mk = { params ["_id", "_side", "_str"]; [_id, "X", _side, "INF", _str, _str, 80, 80, 100, 100, 100, [0,0,0], "P", "", "HOLD", "C", 0, -100000, false, true] };
 private _rels = [[1,-1,-1],[-1,1,1],[-1,1,1]];
 private _forms = [["G-1", 2, 30] call _mk, ["W-1", 0, 2] call _mk];
 for "_i" from 1 to 20 do { [[_sec], _forms, _rels, 60, ["P"]] call A38_fnc_controlStep; };
 if ((_sec select S_CONTROL) != 15) then { ["defended pin", _sec select S_CONTROL] call A38T_fail; };
 (_forms select 1) set [F_ALIVE, false];
 private _events = [];
 for "_i" from 1 to 20 do { _events append (([[_sec], _forms, _rels, 60, ["P"]] call A38_fnc_controlStep) select 1); };
 if ((_sec select S_OWNER) != 0 || {(_sec select S_CONTROL) != 15} || {count _events != 0}) then { ["empty pin fell", _sec select S_OWNER] call A38T_fail; };
 for "_i" from 1 to 3 do { _events append (([[_sec], _forms, _rels, 60, []] call A38_fnc_controlStep) select 1); };
 if ((_sec select S_OWNER) != 2 || {count _events != 1}) then { ["released pin", _sec select S_OWNER] call A38T_fail; };
 `);
});

test('SQF-VM: a forbidden sector gets no offensive or reinforcement and instructors stay in reserve', () => {
 runSqf('act-forbidden', `
 private _sec = { params ["_id","_owner","_links"]; [_id,_id,"R",[0,0,0],500,_owner,80,"STABLE",5,80,50,100,_links,[],[100,100,100],0,0,false,[]] };
 private _mk = { params ["_id","_side","_type","_str","_sid",["_cmd","C"]]; [_id,"X",_side,_type,_str,_str,90,90,100,100,100,[0,0,0],_sid,"","HOLD",_cmd,0,-100000,false,true] };
 private _rels = [[1,-1,-1],[-1,1,1],[-1,1,1]];
 private _sectors = [["A",1,["B","C"]] call _sec, ["B",0,["A"]] call _sec, ["C",0,["A"]] call _sec];
 private _forms = [["E-1",1,"MECH",40,"A"] call _mk, ["E-2",1,"MECH",40,"A"] call _mk, ["E-3",1,"GAR",20,"A"] call _mk, ["W-1",0,"INF",5,"B"] call _mk, ["W-2",0,"INF",5,"C"] call _mk];
 private _cmd = [1,"ECOM",0,[],0,[],"A",0,10];
 private _targets = { params ["_forbidden"]; (([1, _sectors, _forms, _rels, _cmd, 3, 1000, "", true, _forbidden] call A38_fnc_strategicDecide) select 0) apply { _x select 2 } };
 private _free = [[]] call _targets;
 if !("B" in _free || {"C" in _free}) then { ["no attack without a ban", _free] call A38T_fail; };
 private _one = [["B"]] call _targets;
 if ("B" in _one || {!("C" in _one)}) then { ["one sector banned", _one] call A38T_fail; };
 if (count ([["B", "C"]] call _targets) != 0) then { "attack on a forbidden sector" call A38T_fail; };

 // NATO keeps its men out of a pinned sector, and the instructors out of everything
 private _west = [["P",0,["Q"]] call _sec, ["Q",0,["P"]] call _sec];
 (_west select 1) set [S_THREAT, 80];
 private _wf = [["W-1",0,"INF",20,"P"] call _mk, ["W-2",0,"INF",20,"P"] call _mk];
 private _wc = [0,"WCOM",0,[],0,[],"P",0,10];
 private _go = { ((([0, _west, _wf, _rels, _wc, 3, 1000, "", false, _this] call A38_fnc_strategicDecide) select 0) select { (_x select 1) == "REINFORCE" }) };
 if (count ([] call _go) != 1) then { "no reinforcement without a pin" call A38T_fail; };
 if (count (["Q"] call _go) != 0) then { "reinforcement into a pinned sector" call A38T_fail; };
 { _x set [F_CMD, "UA_HOLD"]; } forEach _wf;
 if (count ([] call _go) != 0) then { "UA_HOLD picked for a mission" call A38T_fail; };
 `);
});

test('SQF-VM: generator keeps Act I operations, skips forbidden DEFEND and combat of the neutral group', () => {
 runSqf('act-generate', `
 private _p = ${startLiteral()};
 _p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
 private _rels = _politics select P_RELATIONS;
 [_sectors, _forms, _rels, 60] call A38_fnc_controlStep;
 [_sectors, _forms, _rels, 60] call A38_fnc_intelStep;
 (_forms select 0) set [F_ORDER, "ATTACK"]; (_forms select 0) set [F_DEST, "C_COOBER"];
 private _kinds = { params ["_list"]; private _k = []; { _k pushBackUnique (_x select OP_CAT); } forEach _list; _k };
 private _all = ([_sectors, _forms, [], _politics, _story, 100, 1] call A38_fnc_operationsGenerate) select 0;
 if (!("DEF" in ([_all] call _kinds)) || {!("OFF" in ([_all] call _kinds))}) then { ["default run", [_all] call _kinds] call A38T_fail; };
 private _quiet = ([_sectors, _forms, [], _politics, _story, 100, 1, true] call A38_fnc_operationsGenerate) select 0;
 if ("DEF" in ([_quiet] call _kinds) || {"OFF" in ([_quiet] call _kinds)}) then { "combat offered to a neutral group" call A38T_fail; };
 if !("RECON" in ([_quiet] call _kinds)) then { "noCombat removed more than DEF and OFF" call A38T_fail; };
 private _banned = ([_sectors, _forms, [], _politics, _story, 100, 1, false, ["W_PERTH", "W_LEONORA", "W_NULLARBOR", "NW_WILLARE"]] call A38_fnc_operationsGenerate) select 0;
 if ((_banned findIf { (_x select OP_KIND) == "DEFEND" }) >= 0) then { "DEFEND on a forbidden sector" call A38T_fail; };

 private _rec = { params ["_id", "_state", "_end"]; [_id, "MAIN", "SOF_INTEL", "", "", "W_PERTH", [0,0,0], [], 0, _end, _state, [], 1, 1, "", "WCOM", [], 0] };
 private _old = [["A38-ACT-SHARDS", "SUCCEEDED", 10] call _rec, ["A38-ACT-CONSUL", "FAILED", 10] call _rec, ["OP-9", "SUCCEEDED", 10] call _rec];
 private _kept = ([_sectors, _forms, _old, _politics, _story, 100000, 50] call A38_fnc_operationsGenerate) select 0;
 if ((_kept findIf { (_x select OP_ID) == "A38-ACT-SHARDS" }) < 0 || {(_kept findIf { (_x select OP_ID) == "A38-ACT-CONSUL" }) < 0}) then { "finished Act I operation pruned" call A38T_fail; };
 if ((_kept findIf { (_x select OP_ID) == "OP-9" }) >= 0) then { "routine operation kept forever" call A38T_fail; };

 // twelve Act I operations leave the limit of routine operations free
 private _busy = [];
 for "_i" from 1 to 12 do { _busy pushBack ([format ["A38-ACT-X%1", _i], "ACTIVE", 1e7] call _rec); };
 if (count (([_sectors, _forms, +_busy, _politics, _story, 100, 1] call A38_fnc_operationsGenerate) select 0) <= 12) then { "Act I operations ate the limit" call A38T_fail; };
 private _full = [];
 for "_i" from 1 to 12 do { _full pushBack ([format ["OP-%1", _i], "ACTIVE", 1e7] call _rec); };
 if (count (([_sectors, _forms, +_full, _politics, _story, 100, 13] call A38_fnc_operationsGenerate) select 0) != 12) then { "limit of routine operations is gone" call A38T_fail; };
 `);
});

test('SQF-VM: event conditions compare with != and phase I keeps its wave and the inquiry out', () => {
 runSqf('act-events', `
 private _p = ${startLiteral()};
 _p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
 private _defs = ${dataLiteral('data/events.sqf')};
 private _def = { params ["_id"]; _defs select (_defs findIf { (_x select 0) == _id }) };
 private _fires = { params ["_id", "_now"]; (([[[_id] call _def], _politics, _commands, _sectors, _story, _now, 300, { 0 }] call A38_fnc_eventsEvaluate) select 0) isNotEqualTo [] };
 _politics set [P_WUNITY, 70];
 if (["S2_SECOND_WAVE", 50000] call _fires) then { "second wave in phase I" call A38T_fail; };
 if (["S4_INQUIRY_OPEN", 50000] call _fires) then { "inquiry in phase I" call A38T_fail; };
 ((_story select ST_CHAINS) select 0) set [1, 2];
 if !(["S2_SECOND_WAVE", 50000] call _fires) then { "no second wave in phase II" call A38T_fail; };
 if !(["S4_INQUIRY_OPEN", 50000] call _fires) then { "no inquiry in phase II" call A38T_fail; };
 _story set [ST_FIRED, []];
 private _fx = (["S2_SECOND_WAVE"] call _def) select 7;
 if !(_fx isEqualTo [["ADD_ARRIVAL", 0, 1800, "US", "MECH", 14, "W_PERTH"]]) then { ["second wave effects", _fx] call A38T_fail; };
 private _legacy = [[], [], [], ["", 0], [], -1];
 if (count (([[["S4_INQUIRY_OPEN"] call _def], _politics, _commands, _sectors, _legacy, 50000, 300, { 0 }] call A38_fnc_eventsEvaluate) select 0) != 1) then { "legacy campaign lost its inquiry" call A38T_fail; };
 if ((((["S5_INTL_EXPAND"] call _def) select 7) findIf { (_x select 0) == "ADD_ARRIVAL" && {(_x select 1) == 0} }) >= 0) then { "free West arrival in S5" call A38T_fail; };
 `);
});

test('SQF-VM: undated contingents wait, the first MAIN landing tells the truth about phase II', () => {
 const out = runSqf('act-landing', `
 private _p = ${startLiteral()};
 _p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
 private _before = count _forms;
 private _r = [_sectors, _forms, _commands, 1e7, _story] call A38_fnc_arrivalsStep;
 private _rows = (_commands select SIDE_W) select C_ARRIVALS;
 if ((_rows findIf { (_x param [5, ""]) in ["QRF1", "QRF2", "QRF3"] }) >= 0) then { "quick reaction forces did not land" call A38T_fail; };
 if ((_rows findIf { (_x param [5, ""]) in ["MAIN", "HELD1", "HELD2", "HELD3"] }) < 0) then { "undated rows landed" call A38T_fail; };
 if (((_story select ST_CHAINS) select 0) select 1 != 1) then { "phase II without MAIN" call A38T_fail; };
 [_commands, ["MAIN"], 1e7, 900, 300] call A38_fnc_sofActSchedule;
 _r = [_sectors, _forms, _commands, 1e7 + 900, _story] call A38_fnc_arrivalsStep;
 if (((_story select ST_CHAINS) select 0) select 1 != 2) then { "no phase II on the first MAIN landing" call A38T_fail; };
 private _text = (_r select 2) select ((_r select 2) findIf { (_x select 0) == "SYSTEM" });
 diag_log format ["A38LANDING %1", _text select 2];
 `);
 const line = out.split(/\r?\n/).find(l => l.includes('A38LANDING'));
 assert.match(line, /часть сил/);
 assert.match(line, /угрозы РФ/);
 assert.match(line, /не подтверждён/);
});

/* The server code of Act I talks to the engine, so it runs here on stand-ins: the logic of the files is
   the logic under test, only hashmaps, remote calls and map queries are replaced by plain arrays.
   Everything else (the pure functions, the real data files) is the mission itself. */
const SHIMS = [
 [/#include[^\r\n]*/g, ''],
 [/\bisRemoteExecuted\b/g, 'false'],
 [/\bisServer\b/g, 'true'],
 [/\bisMultiplayer\b/g, 'false'],
 [/A38_EXT getOrDefault \[("\w+"), (\[[^\]]*\])\]/g, '([$1, $2] call A38T_extGet)'],
 [/A38_EXT set \[("\w+"), (.+)\];/g, '([$1, $2] call A38T_extSet);'],
 [/\bkeys A38_ACT_PRESENCE\b/g, '(A38T_presence apply { _x select 0 })'],
 [/A38_ACT_PRESENCE get _id/g, '([_id] call A38T_presenceGet)'],
 [/missionNamespace setVariable \[_name, \+_value, true\]/g, 'missionNamespace setVariable [_name, +_value]'],
 [/\bpublicVariable _x\b/g, 'A38T_published = _x'],
 [/private _audience = allPlayers select \{[\s\S]*?\n    \};/g, 'private _audience = A38T_audience;'],
 [/private _ready = allPlayers select \{[^\n]*\};/g, 'private _ready = A38T_audience;'],
 [/\ballPlayers\b/g, '[]'],
 [/_from getPos \[2500, _from getDir _pos\]/g, '([_from, _pos] call A38T_towards)'],
 [/_spot nearRoads 500/g, '[]'],
 [/_cands sort true;/g, ''],
 [/_x getVariable \["A38_sofReady", false\]/g, 'false'],
];
const shimmed = name => SHIMS.reduce((src, [from, to]) => src.replace(from, to), actSrc(name));

const WORLD = `
A38T_EXT = [];
A38T_extGet = { params ["_key", "_default"]; private _i = A38T_EXT findIf { (_x select 0) == _key }; if (_i < 0) then { _default } else { (A38T_EXT select _i) select 1 } };
A38T_extSet = { params ["_key", "_value"]; private _i = A38T_EXT findIf { (_x select 0) == _key }; if (_i < 0) then { A38T_EXT pushBack [_key, _value]; } else { (A38T_EXT select _i) set [1, _value]; }; };
A38T_presence = [];
A38T_presenceGet = { params ["_id"]; (A38T_presence select (A38T_presence findIf { (_x select 0) == _id })) select 1 };
A38T_towards = { params ["_from", "_to"]; private _d = _from distance2D _to; [(_from select 0) + ((_to select 0) - (_from select 0)) * 2500 / _d, (_from select 1) + ((_to select 1) - (_from select 1)) * 2500 / _d, 0] };
A38T_audience = [];
A38T_wallet = [];
A38T_trust = [];
A38T_beats = [];
A38_fnc_log = {};
A38_fnc_walletAdd = { A38T_wallet pushBack [_this select 0, _this select 1]; 0 };
A38_fnc_walletPublish = {};
A38_fnc_supportTrust = { A38T_trust pushBack _this; };
A38_fnc_sofActBeat = { A38T_beats pushBack (((_this select 0) select 0) select 2); };
A38_fnc_applyOrders = A38_fnc_applyOrders;
A38_fnc_handleEvents = {};
A38_fnc_physOrders = {};
A38_fnc_sofTeam = {};
A38_fnc_sofActInit = { ${shimmed('sofActInit')} };
A38_fnc_sofActTick = { ${shimmed('sofActTick')} };
A38_fnc_sofFreeTick = { ${shimmed('sofFreeTick')} };
A38_fnc_radioSay = { A38T_radio pushBack (_this select 2); };
A38T_radio = [];
A38_fnc_sofStoryTick = { ${shimmed('sofStoryTick')} };
A38_fnc_strategicTick = { ${shimmed('strategicTick')} };
A38_fnc_macsDispatch = { ${shimmed('macsDispatch')} };
A38_fnc_activityPlan = { ${actSrc('activityPlan').replace(/#include[^\r\n]*/g, '')} };
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
A38_META = _meta; A38_SECTORS = _sectors; A38_FORMATIONS = _forms; A38_COMMANDS = _commands; A38_POLITICS = _politics; A38_STORY = _story;
A38_OPS = []; A38_NOW = 0; A38_TIMESCALE = 1; A38_PENDING_EVENTS = []; A38_SAVE_REQUEST = false; A38_INTENSITY_OVERRIDE = 3; A38_ACTIVITY = 1; A38_DEBUG = false; A38_PROFILE = [6, 12, 1300, 2200, 4000];
A38_RADIO_PUBLIC = [["C_COOBER", 83.5, 4700, [0,0,0], -1, "Кубер-Педи"]];
A38T_op = { params ["_id"]; private _i = A38_OPS findIf { (_x select OP_ID) == _id }; if (_i < 0) then { [] } else { A38_OPS select _i } };
A38T_state = { ["SOF_ACT", []] call A38T_extGet };
A38T_setStage = { params ["_stage", ["_line", "GUR"]]; private _s = [] call A38T_state; _s set [0, _stage]; _s set [7, _line]; };
A38T_tick = { params ["_dt"]; A38_NOW = A38_NOW + _dt; [] call A38_fnc_sofActTick; };
A38T_win = { params ["_code"]; private _o = ["A38-ACT-" + _code] call A38T_op; _o set [OP_STATE, "SUCCEEDED"]; _o set [OP_DEADLINE, A38_NOW]; };
A38T_ids = { (A38_OPS select { (_x select OP_STATE) == "ACTIVE" }) apply { _x select OP_ID } };
[] call A38_fnc_sofActInit;
`;
const world = body => `${WORLD}\n${body}`;

test('SQF-VM: the first tick without profiles publishes only, the first profile opens the stage', () => {
 runSqf('act-first-tick', world(`
 [] call A38_fnc_sofStoryTick;
 if (([] call A38T_ids) findIf { (_x find "A38-ACT-") == 0 } >= 0) then { ["operations before the first profile", [] call A38T_ids] call A38T_fail; };
 if !("A38-COALITION-HOLD" in ([] call A38T_ids)) then { "HOLD is not published as before" call A38T_fail; };
 A38T_audience = [1];
 [30] call A38T_tick;
 if (count A38T_beats != 0 || {count (([] call A38T_state) select 8) != 0}) then { "beat before the first profile" call A38T_fail; };
 if !((missionNamespace getVariable ["A38_ACT_PUBLIC", []]) isEqualTo [1, "Что осталось", 0, 2, 0, 10, "", 1, false]) then { ["public without profiles", missionNamespace getVariable ["A38_ACT_PUBLIC", []]] call A38T_fail; };
 if !((missionNamespace getVariable ["A38_ACT_FORBIDDEN", []]) isEqualTo ["W_PERTH", "W_LEONORA", "W_NULLARBOR", "NW_WILLARE"]) then { "forbidden list does not wait for profiles" call A38T_fail; };

 ["SOF", [["u1", "UA", "x", []]]] call A38T_extSet;
 [30] call A38T_tick;
 if !(["A38-ACT-SHARDS", "A38-ACT-CONSUL", "A38-ACT-EYES"] isEqualTo ([] call A38T_ids select { (_x find "A38-ACT-") == 0 })) then { ["first offer", [] call A38T_ids] call A38T_fail; };
 if ("INTRO" in (([] call A38T_state) select 8)) then { "INTRO over the prologue window" call A38T_fail; };
 A38_ACT_BEAT_UNTIL = 0;
 [30] call A38T_tick;
 private _consul = ["A38-ACT-CONSUL"] call A38T_op;
 if ((_consul select OP_DEADLINE) != (_consul select OP_START) + 1e7) then { "deadline" call A38T_fail; };
 if !((_consul select OP_DATA) isEqualTo [false, 0, [], "", false, "CONSUL", 0, ["people", 1, "names", ["Тарас Литвин"], "dest", "BASE", "hot", false], 0, []]) then { ["OP_DATA", _consul select OP_DATA] call A38T_fail; };
 if !("INTRO" in (([] call A38T_state) select 8)) then { "no INTRO after the first profile" call A38T_fail; };
 if (((missionNamespace getVariable ["A38_ACT_PUBLIC", []]) select 1) != "Чужая война") then { "title of the GUR line" call A38T_fail; };
 `));
});

test('SQF-VM: a NATO group gets free play: orders instead of the story, the stages of the war stay', () => {
 runSqf('act-free', world(`
 A38T_audience = [1];
 ["SOF", [["u1", "US", "x", []]]] call A38T_extSet;
 [30] call A38T_tick;
 if ((([] call A38T_state) select 7) != "FREE") then { ["line", [] call A38T_state] call A38T_fail; };
 if (([] call A38T_ids) findIf { (_x find "A38-ACT-") == 0 } >= 0) then { ["story operation in free play", [] call A38T_ids] call A38T_fail; };
 if (((missionNamespace getVariable ["A38_ACT_PUBLIC", []]) select 1) != "Подступы") then { "stage title" call A38T_fail; };
 private _free = { ([] call A38T_ids) select { (_x find "A38-FREE-") == 0 } };
 if (count (call _free) != 0) then { "offered before the first minute" call A38T_fail; };
 [120] call A38T_tick;
 if (count (call _free) != 1) then { ["first order", [] call A38T_ids] call A38T_fail; };
 if (count A38T_radio == 0) then { "the order was not announced" call A38T_fail; };
 [120] call A38T_tick;
 [120] call A38T_tick;
 if (count (call _free) != 2) then { ["two at a time", [] call A38T_ids] call A38T_fail; };
 [240] call A38T_tick;
 if (count (call _free) != 2) then { ["never more than two", [] call A38T_ids] call A38T_fail; };

 // two orders done close stage 1, stage 2 and on run the same way
 private _finish = {
     private _o = [(call _free) select 0] call A38T_op;
     _o set [OP_STATE, "SUCCEEDED"];
     _o set [OP_DEADLINE, A38_NOW];
     [120] call A38T_tick;
 };
 call _finish;
 call _finish;
 if ((([] call A38T_state) select 0) != 2) then { ["stage after two orders", [] call A38T_state] call A38T_fail; };
 call _finish;
 if ((([] call A38T_state) select 0) != 3) then { ["stage after one more", [] call A38T_state] call A38T_fail; };
 if (([] call A38T_ids) findIf { (_x find "A38-ACT-REPORTER") == 0 } >= 0) then { "reporter line in free play" call A38T_fail; };

 // a side operation counts from the start of free play, a Ukrainian who joins later turns the story on
 ["SOF", [["u1", "US", "x", []], ["u2", "UA", "x", []]]] call A38T_extSet;
 [30] call A38T_tick;
 if ((([] call A38T_state) select 7) != "GUR") then { "a Ukrainian group does not start the story" call A38T_fail; };
 `));
});

test('SQF-VM: free play has an order for every state of the war, in the fields the scenes read', () => {
 runSqf('free-plan', world(`
 private _seen = [];
 for "_seq" from 0 to 23 do {
     private _row = [_seq, A38_SECTORS] call A38_fnc_sofFreePlan;
     if (count _row != 8) then { ["row", _seq, _row] call A38T_fail; };
     _row params ["_code", "_kind", "_sid", "_title", "_brief", "_importance", "_difficulty", "_settings"];
     _seen pushBackUnique _code;
     if ((A38_SECTORS findIf { (_x select S_ID) == _sid }) < 0) then { ["sector", _row] call A38T_fail; };
     if ((_brief find "%") >= 0) then { ["unformatted", _brief] call A38T_fail; };
     if (_kind == "SOF_EVAC" && {!("names" in _settings)}) then { ["evac without names", _row] call A38T_fail; };
 };
 if (count _seen != 14) then { ["only some orders come up", _seen] call A38T_fail; };
 if (!("TAKE_A" in _seen) || {!("TAKE_B" in _seen)}) then { ["no order to take a district", _seen] call A38T_fail; };

 // no enemy on the line: only orders of NATO districts
 private _calm = +A38_SECTORS;
 private _row = [1, _calm select { (_x select S_OWNER) == SIDE_W }] call A38_fnc_sofFreePlan;
 if (count _row == 0 || {(_row select 0) in ["FUEL", "POST", "PILOT", "SIGNAL", "COUNT", "CREW"]}) then { ["front order without a front", _row] call A38T_fail; };
 if (count ([0, []] call A38_fnc_sofFreePlan) != 0) then { "an order without a map" call A38T_fail; };

 // the circle of air tasks; without a Tu-95 the special task gives way
 if (([0, true] call A38_fnc_sofAirPlan) select 0 != "RADAR") then { "first air task" call A38T_fail; };
 if (([1, true] call A38_fnc_sofAirPlan) select 0 != "STRIKERS") then { "second air task" call A38T_fail; };
 if (([2, true] call A38_fnc_sofAirPlan) select 0 != "BOMBER") then { "third air task" call A38T_fail; };
 if (([2, false] call A38_fnc_sofAirPlan) select 0 != "STRIKERS") then { "bomber without the mod" call A38T_fail; };
 `));
});

test('SQF-VM: operations live by the rules: line, stage change, retry, lost sector, relay', () => {
 runSqf('act-life', world(`
 // line "" first, a NATO group of an older save: accepted keeps its text, untouched is rebuilt
 (([] call A38T_state) select 8) pushBack "INTRO";
 ["SOF", [["u1", "US", "x", []]]] call A38T_extSet;
 [30] call A38T_tick;
 private _shards = ["A38-ACT-SHARDS"] call A38T_op;
 private _eyes = ["A38-ACT-EYES"] call A38T_op;
 private _text = _shards select OP_DESC;
 (_shards select OP_PLAYERS) pushBack ["u1", "ACCEPTED"];
 ["SOF", [["u1", "US", "x", []], ["u2", "UA", "x", []]]] call A38T_extSet;
 [30] call A38T_tick;
 if ((["A38-ACT-SHARDS"] call A38T_op) select OP_DESC != _text) then { "accepted operation changed its text" call A38T_fail; };
 if ((["A38-ACT-CONSUL"] call A38T_op) select OP_TITLE != "Консул") then { "untouched operation kept the old line" call A38T_fail; };
 if ((["A38-ACT-EYES"] call A38T_op) select OP_DESC == (_eyes select OP_DESC)) then { "untouched operation not rebuilt" call A38T_fail; };

 // a change of stage ends what nobody accepted and leaves the accepted running
 ["CONSUL"] call A38T_win;
 ["EYES"] call A38T_win;
 [30] call A38T_tick;
 private _s = [] call A38T_state;
 if ((_s select 0) != 2) then { ["stage 2", _s] call A38T_fail; };
 if (((["A38-ACT-SHARDS"] call A38T_op) select OP_STATE) != "ACTIVE") then { "accepted operation closed" call A38T_fail; };
 if (!("A38-ACT-NORTHSHORE" in ([] call A38T_ids))) then { "stage 2 not offered" call A38T_fail; };
 if (count A38_PENDING_EVENTS != 1) then { "stage change not reported" call A38T_fail; };

 // failed: back after 600 s of campaign time, now with the second citizen
 private _north = ["A38-ACT-NORTHSHORE"] call A38T_op;
 _north set [OP_STATE, "FAILED"]; _north set [OP_DEADLINE, A38_NOW];
 [300] call A38T_tick;
 if (!("NORTHSHORE" in (([] call A38T_state) select 9))) then { "dead lead" call A38T_fail; };
 if (((["A38-ACT-NORTHSHORE"] call A38T_op) select OP_STATE) != "FAILED") then { "offered again too early" call A38T_fail; };
 [300] call A38T_tick;
 private _again = ["A38-ACT-NORTHSHORE"] call A38T_op;
 if ((_again select OP_STATE) != "ACTIVE" || {(_again select OP_TITLE) != "Записи Ткача"}) then { ["retry", _again select OP_TITLE] call A38T_fail; };

 // stage 3: the instructors go to the line, the bonus goes to whoever kept the rule
 private _w = ((_commands select SIDE_W) select C_ARRIVALS) select 0;
 (_again select OP_PLAYERS) pushBack ["u2", "ACCEPTED"];
 ["NORTHSHORE"] call A38T_win;
 [30] call A38T_tick;
 if (((A38_FORMATIONS select { (_x select F_CMD) == "UA_HOLD" }) isNotEqualTo [])) then { "UA_HOLD kept after stage 3" call A38T_fail; };
 if !(A38T_wallet isEqualTo [["u2", 150]] && {A38T_trust isEqualTo [["u2", 10]]}) then { ["bonus", A38T_wallet, A38T_trust] call A38T_fail; };
 if ((_w select 0) != (A38_NOW + 600) min 7200) then { ["QRF1 date", _w select 0] call A38T_fail; };

 // a lost sector moves what is not accepted and ends what is
 private _post = ["A38-ACT-POST_S"] call A38T_op;
 private _hunt = ["A38-ACT-HUNT_S"] call A38T_op;
 (_hunt select OP_PLAYERS) pushBack ["u2", "ACCEPTED"];
 (A38_SECTORS select (A38_SECTORS findIf { (_x select S_ID) == "W_NULLARBOR" })) set [S_OWNER, 1];
 [30] call A38T_tick;
 _post = ["A38-ACT-POST_S"] call A38T_op;
 if ((_post select OP_SECTOR) != "W_PERTH" || {((_post select OP_POS) distance2D [5445,18695,0]) > 2501}) then { ["post did not move", _post select OP_SECTOR] call A38T_fail; };
 if ((_post select OP_DESC find "Перт") < 0) then { "brief does not name the actual sector" call A38T_fail; };
 if (((["A38-ACT-HUNT_S"] call A38T_op) select OP_STATE) != "EXPIRED") then { "accepted operation in a lost sector" call A38T_fail; };
 [600] call A38T_tick;
 private _back = ["A38-ACT-HUNT_S"] call A38T_op;
 if ((_back select OP_STATE) != "ACTIVE" || {(_back select OP_SECTOR) != "W_PERTH"}) then { "lost hunt not offered near Perth" call A38T_fail; };
 `));
});

test('SQF-VM: the reporter line goes step by step across stages and into phase II', () => {
 runSqf('act-reporter', world(`
 ["SOF", [["u1", "UA", "x", []]]] call A38T_extSet;
 [30] call A38T_tick;
 if ("A38-ACT-REPORTER_1" in ([] call A38T_ids)) then { "reporter before stage 3" call A38T_fail; };
 [3] call A38T_setStage;
 [30] call A38T_tick;
 private _ids = [] call A38T_ids;
 if !("A38-ACT-REPORTER_1" in _ids) then { "no REPORTER_1 on stage 3" call A38T_fail; };
 if ("A38-ACT-REPORTER_2" in _ids) then { "REPORTER_2 ahead of evidence" call A38T_fail; };

 // a change of stage does not close it
 [4] call A38T_setStage;
 ([] call A38T_state) set [6, A38_NOW];
 [30] call A38T_tick;
 if !("A38-ACT-REPORTER_1" in ([] call A38T_ids)) then { "stage closed the reporter line" call A38T_fail; };
 ["REPORTER_1"] call A38T_win;
 [30] call A38T_tick;
 if ((([] call A38T_state) select 4) != 1 || {!("A38-ACT-REPORTER_2" in ([] call A38T_ids))}) then { ["after REPORTER_1", [] call A38T_state] call A38T_fail; };
 if (((["A38-ACT-REPORTER_2"] call A38T_op) select OP_KIND) != "SOF_INTERCEPT") then { "intercept while the relay stands" call A38T_fail; };

 // the relay falls: the same line goes through the terminal
 A38_RADIO_PUBLIC = [];
 [30] call A38T_tick;
 if (((["A38-ACT-REPORTER_2"] call A38T_op) select OP_KIND) != "SOF_INTEL") then { "kind did not change with the relay" call A38T_fail; };
 ["REPORTER_2"] call A38T_win;
 [30] call A38T_tick;
 if ((([] call A38T_state) select 4) != 2 || {!("A38-ACT-REPORTER_3" in ([] call A38T_ids))}) then { "after REPORTER_2" call A38T_fail; };

 // phase II keeps it open; the dead reporter leaves the memory card
 ((A38_STORY select ST_CHAINS) select 0) set [1, 2];
 ((A38_STORY select ST_CHAINS) select 0) set [2, A38_NOW];
 [5] call A38T_setStage;
 private _third = ["A38-ACT-REPORTER_3"] call A38T_op;
 _third set [OP_STATE, "FAILED"]; _third set [OP_DEADLINE, A38_NOW];
 [600] call A38T_tick;
 if (((["A38-ACT-REPORTER_3"] call A38T_op) select OP_TITLE) != "Карта памяти") then { "memory card after the reporter died" call A38T_fail; };
 ["REPORTER_3"] call A38T_win;
 [30] call A38T_tick;
 if ((([] call A38T_state) select 4) != 3) then { "evidence 3" call A38T_fail; };
 private _rows = (A38_COMMANDS select SIDE_W) select C_ARRIVALS;
 if ((_rows select { (_x param [5, ""]) == "HELD1" && {(_x select 0) < 1e9} }) isEqualTo []) then { "evidence did not bring HELD1" call A38T_fail; };
 if ((_rows select { (_x param [5, ""]) == "HELD3" && {(_x select 0) < 1e9} }) isNotEqualTo []) then { "HELD3 scheduled" call A38T_fail; };
 if (count (([] call A38T_ids) select { (_x find "REPORTER_") >= 0 }) != 0) then { "the line goes on after evidence 3" call A38T_fail; };
 `));
});

test('SQF-VM: beats wait for ready players, play one at a time and survive into the diary state', () => {
 runSqf('act-beats', world(`
 ["SOF", [["u1", "UA", "x", []]]] call A38T_extSet;
 [30] call A38T_tick;
 A38_ACT_BEAT_UNTIL = 0;
 [30] call A38T_tick;
 if (count (([] call A38T_state) select 8) != 0) then { "beat with nobody to hear it" call A38T_fail; };
 A38T_audience = [1];
 [30] call A38T_tick;
 if !((([] call A38T_state) select 8) isEqualTo ["INTRO"]) then { "INTRO" call A38T_fail; };
 [2] call A38T_setStage;
 [30] call A38T_tick;
 if ((count (([] call A38T_state) select 8)) != 1) then { "beats overlapped" call A38T_fail; };
 A38_ACT_BEAT_UNTIL = 0;
 [30] call A38T_tick;
 if !((([] call A38T_state) select 8) isEqualTo ["INTRO", "S1_DONE"]) then { "queue order" call A38T_fail; };
 A38_ACT_SHOTS = 1;
 A38_ACT_ENGAGED_REQ = true;
 A38_ACT_BEAT_UNTIL = 0;
 [30] call A38T_tick;
 private _s = [] call A38T_state;
 if ((_s select 3) != 1 || {!(_s select 10)} || {A38_ACT_SHOTS != 0}) then { ["requests merged", _s] call A38T_fail; };
 if !((_s select 8) isEqualTo ["INTRO", "S1_DONE", "FIRST_SHOT"]) then { ["FIRST_SHOT goes first", _s select 8] call A38T_fail; };
 if !((missionNamespace getVariable ["A38_ACT_BEATS", []]) isEqualTo [_s select 8, 1, 0, [], []]) then { "beats are not published for the diary" call A38T_fail; };
 if (((missionNamespace getVariable ["A38_ACT_PUBLIC", []]) select 8) isNotEqualTo true) then { "engaged is not public" call A38T_fail; };

 // all twelve beats are text in both lines, and the REPORTER step has its line for each evidence
 {
     private _beat = _x;
     { if (count ([_beat, _x, [0, 3, []]] call A38_fnc_sofActLines) == 0) then { [_beat, _x] call A38T_fail; }; } forEach ["GUR", ""];
 } forEach ["INTRO", "S1_DONE", "S2_START", "S2_ENGAGED", "S2_DONE", "S3_DONE", "S4_START", "ACT_END", "LANDING", "HOLD_RELEASE", "FIRST_SHOT", "REPORTER_EVIDENCE"];
 `));
});

test('SQF-VM: an old save in phase II closes the Act without beats, the side rotation waits for stage 3', () => {
 runSqf('act-legacy', world(`
 A38T_audience = [1];
 ["SOF", [["u1", "US", "x", []]]] call A38T_extSet;
 ["SOF_ACT", [2, 1, 3, 0, 0, [], 0, "", ["INTRO"], [], false, 0]] call A38T_extSet;
 A38_OPS = [["A38-ACT-NORTHSHORE", "MAIN", "SOF_EVAC", "", "", "NW_WILLARE", [0,0,0], [], 0, 1e7, "ACTIVE", [], 5, 4, "", "WCOM", [false, 0, [], "", false, "NORTHSHORE", 0, [], 0, []], 0]];
 (A38_STORY select ST_CHAINS) set [0, ["COALITION", 2, 500]];
 [] call A38_fnc_sofActInit;
 private _s = [] call A38T_state;
 if ((_s select 0) != 5 || {((A38_OPS select 0) select OP_STATE) != "EXPIRED"}) then { ["legacy phase II", _s] call A38T_fail; };
 [30] call A38T_tick;
 if (count A38T_beats != 0) then { ["beat in an old save", A38T_beats] call A38T_fail; };
 ["SOF_ACT", "garbage"] call A38T_extSet;
 [] call A38_fnc_sofActInit;
 if (count ([] call A38T_state) != 12) then { "state of a wrong type survived" call A38T_fail; };

 // a campaign without the chain has no Act at all
 A38T_EXT = [];
 (A38_STORY select ST_CHAINS) deleteAt 0;
 [] call A38_fnc_sofActInit;
 if ((([] call A38T_state) select 0) != 5) then { "legacy campaign in phase 0" call A38T_fail; };

 // fresh campaign: stages 1-2 no rotation, stage 3 rotation, GUR gets no zaslon before stage 3
 private _p2 = ${startLiteral()};
 A38_STORY = _p2 select 7; A38_SECTORS = _p2 select 1; A38_FORMATIONS = _p2 select 2; A38_COMMANDS = _p2 select 3;
 A38_OPS = []; A38T_EXT = [["SOF", [["u1", "UA", "x", []]]]];
 [] call A38_fnc_sofActInit;
 [] call A38_fnc_sofActTick;
 [] call A38_fnc_sofStoryTick;
 private _ids = [] call A38T_ids;
 if ((_ids findIf { (_x find "SOF-SIDE-") == 0 }) >= 0) then { "rotation on stage 1" call A38T_fail; };
 if ("A38-COALITION-LEONORA" in _ids || {"A38-COALITION-WATCH" in _ids}) then { ["phase I offers", _ids] call A38T_fail; };
 [3] call A38T_setStage;
 A38_NOW = 400;
 [] call A38_fnc_sofStoryTick;
 _ids = [] call A38T_ids;
 if ((_ids findIf { (_x find "SOF-SIDE-") == 0 }) < 0) then { "no rotation on stage 3" call A38T_fail; };
 if !("A38-COALITION-LEONORA" in _ids) then { "no LEONORA from stage 3" call A38T_fail; };
 if ((["A38-COALITION-HOLD"] call A38T_op) select OP_DEADLINE != 1e9) then { "HOLD deadline with undated MAIN" call A38T_fail; };
 `));
});

test('SQF-VM: the pace holds through the strategic tick, the activity plan and MACS; losing Perth changes the rule', () => {
 runSqf('act-bypass', world(`
 ["SOF", [["u1", "UA", "x", []]]] call A38T_extSet;
 [30] call A38T_tick;
 private _at = { params ["_sid"]; (A38_SECTORS select (A38_SECTORS findIf { (_x select S_ID) == _sid })) };

 // MACS: no enemy to a forbidden sector, the rest as before
 if (count ([SIDE_E, "W_LEONORA", 2, "ATTACK"] call A38_fnc_macsDispatch) != 0) then { "MACS sent OSPD to a forbidden sector" call A38T_fail; };
 if (count ([SIDE_G, "W_PERTH", 2, "ATTACK"] call A38_fnc_macsDispatch) != 0) then { "MACS sent ORA to a forbidden sector" call A38T_fail; };
 if (count ([SIDE_W, "W_LEONORA", 1, "ATTACK"] call A38_fnc_macsDispatch) != 0) then { "MACS attack by NATO in phase I" call A38T_fail; };

 // the activity plan does not press a forbidden sector with a player standing in it
 private _sec = ["W_LEONORA"] call _at;
 private _pos = _sec select S_POS;
 private _near = [[(_pos select 0) + 100, _pos select 1, 0]];
 private _hostile = ["E-X", "PLA", 1, "MECH", 20, 20, 80, 80, 100, 100, 100, [(_pos select 0) + 5000, _pos select 1, 0], "C_PINEGAP", "", "HOLD", "ECOM", 0, -100000, false, true];
 private _forms = A38_FORMATIONS + [_hostile];
 _sec set [S_THREAT, 80];
 private _plan = { params ["_ban"]; [A38_SECTORS, _forms, [], A38_POLITICS select P_RELATIONS, A38_NOW, _near, 2, [1300, 2200], [], _ban] call A38_fnc_activityPlan };
 if (count (([[]] call _plan) select 0) == 0) then { "the plan does not press without a ban" call A38T_fail; };
 private _r = [["W_LEONORA"]] call _plan;
 if (count (_r select 0) != 0 || {count (_r select 2) != 0}) then { ["pressed a forbidden sector", _r] call A38T_fail; };
 A38_ACT_FORBIDDEN = ["W_LEONORA"];
 _r = [A38_SECTORS, _forms, [], A38_POLITICS select P_RELATIONS, A38_NOW, _near, 2, [1300, 2200], []] call A38_fnc_activityPlan;
 if (count (_r select 0) != 0) then { "the plan ignores A38_ACT_FORBIDDEN" call A38T_fail; };
 A38_ACT_FORBIDDEN = ["W_PERTH", "W_LEONORA", "W_NULLARBOR", "NW_WILLARE"];

 // strategic tick: the list goes to OSPD and ORA, no offensive starts against it
 for "_i" from 1 to 40 do {
     A38_NOW = A38_NOW + 300;
     [] call A38_fnc_strategicTick;
     [A38_SECTORS, A38_FORMATIONS, 300] call A38_fnc_moveStep;
     {
         if ((_x select C_SIDE) != SIDE_W) then {
             private _bad = (_x select C_ATTACKS) select { (_x select 0) in ["W_PERTH", "W_NULLARBOR", "NW_WILLARE"] && {(_x select 1) > 0} };
             if (count _bad > 0) then { ["offensive against a forbidden sector", _bad] call A38T_fail; };
         };
     } forEach A38_COMMANDS;
 };
 if ((A38_FORMATIONS findIf { (_x select F_ORDER) == "ATTACK" && {(_x select F_SIDE) == SIDE_W} }) >= 0) then { "NATO attacked while holding Perth" call A38T_fail; };

 // Perth lost: NATO may attack, only Perth, and MACS follows
 private _perth = ["W_PERTH"] call _at;
 _perth set [S_OWNER, SIDE_E];
 { if ((_x select F_SIDE) == SIDE_W && {(_x select F_SECTOR) == "W_PERTH"}) then { _x set [F_SECTOR, "W_LEONORA"]; _x set [F_DEST, ""]; _x set [F_ORDER, "HOLD"]; }; } forEach A38_FORMATIONS;
 private _sent = [SIDE_W, "W_PERTH", 1, "ATTACK"] call A38_fnc_macsDispatch;
 if (count _sent != 1) then { "MACS did not lift the ban for Perth" call A38T_fail; };
 if (count ([SIDE_W, "S_ADELAIDE", 1, "ATTACK"] call A38_fnc_macsDispatch) != 0) then { "MACS attack on another sector in phase I" call A38T_fail; };
 { _x set [F_READY, 100]; _x set [F_STR, _x select F_MAX]; _x set [F_DEST, ""]; _x set [F_ORDER, "HOLD"]; } forEach (A38_FORMATIONS select { (_x select F_SIDE) == SIDE_W });
 (A38_COMMANDS select SIDE_W) set [C_PAUSE, 0];
 private _leonora = ["W_LEONORA"] call _at;
 _leonora set [S_SUPPLY, 90]; _leonora set [S_THREAT, 0];
 [] call A38_fnc_strategicTick;
 private _targets = [];
 { if ((_x select F_SIDE) == SIDE_W && {(_x select F_ORDER) == "ATTACK"}) then { _targets pushBackUnique (_x select F_DEST); }; } forEach A38_FORMATIONS;
 if !(_targets isEqualTo ["W_PERTH"]) then { ["targets of NATO with Perth lost", _targets] call A38T_fail; };
 `));
});

// The diary is client code: only the calls on the player's unit and the hashmap of titles are replaced.
const diary = () => [
 [/if \(!hasInterface[^\n]*\n/, ''],
 [/private _origin = missionNamespace getVariable \["A38_SOF_ORIGIN", ""\];/, 'private _origin = A38T_origin;'],
 [/if \(_origin == "" \|\| \{!alive player\}\) exitWith \{\};/, ''],
 [/player getVariable \["A38_actDiary", \[\]\]/, '[]'],
 [/player createDiarySubject \["A38ACT", "Хроника"\];/, ''],
 [/player createDiaryRecord \["A38ACT", \[_title, _text\]\];/, 'A38T_diary pushBack [_key, _text];'],
 [/player setVariable \["A38_actDiary", _done\];/, ''],
 [/private _titles = createHashMapFromArray \[[\s\S]*?\n\];/, ''],
 [/_titles getOrDefault \[_beat, "Эфир"\]/, '"Эфир"'],
].reduce((src, [from, to]) => src.replace(from, to), actSrc('sofActDiary'));

const DIARY = `
A38T_origin = "UA";
A38T_diary = [];
A38T_readDiary = { A38T_diary = []; ${diary()} };
A38T_keys = { A38T_diary apply { _x select 0 } };
A38T_entry = { params ["_key"]; private _i = A38T_diary findIf { (_x select 0) == _key }; if (_i < 0) then { "" } else { (A38T_diary select _i) select 1 } };
`;

test('SQF-VM: the diary tells what the radio told', () => {
 runSqf('act-diary', world(`${DIARY}
 A38_ACT_PUBLIC = [5, "Высадка", 0, 0, 10, 10, "GUR", 1, true];
 A38_ACT_BEATS = [["S1_DONE", "ACT_END"], 0, 0, [], ["A38-ACT-SHARDS", "A38-ACT-MAST"]];
 [] call A38T_readDiary;
 if ((["S1_DONE"] call A38T_entry) find "калибром 155" < 0) then { ["the diary lost the shards", ["S1_DONE"] call A38T_entry] call A38T_fail; };
 if ((["ACT_END"] call A38T_entry) find "Киев пробился" < 0) then { ["the diary lost the mast", ["ACT_END"] call A38T_entry] call A38T_fail; };
 if !("STAGE4" in (call A38T_keys)) then { "stages of a played Act" call A38T_fail; };
 A38_ACT_BEATS = [["S1_DONE", "ACT_END"], 0, 0, [], []];
 [] call A38T_readDiary;
 if ((["S1_DONE"] call A38T_entry) find "снимков осколков" < 0) then { "without the shards the other line" call A38T_fail; };
 `));
});

test('SQF-VM: closing the Act keeps the unplayed out of the diary and takes accepted tasks off the map', () => {
 runSqf('act-close', world(`${DIARY}
 A38T_audience = [1];
 ["SOF", [["u1", "UA", "x", []]]] call A38T_extSet;
 ["SOF_ACT", [2, 0, 2, 0, 0, ["A38-ACT-SHARDS", "A38-ACT-EYES"], 0, "GUR", ["INTRO", "S1_DONE"], [], false, 0]] call A38T_extSet;
 A38_OPS = [["A38-ACT-NORTHSHORE", "MAIN", "SOF_EVAC", "Трое", "", "NW_WILLARE", [0,0,0], [], 0, 1e7, "ACTIVE", [["u1", "ACCEPTED"]], 5, 4, "", "WCOM", [false, 0, [], "", false, "NORTHSHORE", 0, [], 0, []], 0]];
 (A38_STORY select ST_CHAINS) set [0, ["COALITION", 2, 500]];
 [] call A38_fnc_sofActInit;
 private _s = [] call A38T_state;
 if ((_s select 0) != 5) then { "not closed" call A38T_fail; };
 if (((_s select 8) select (count (_s select 8) - 1)) != "ACT_CLOSED:2:2") then { ["mark", _s select 8] call A38T_fail; };
 if (count A38_PENDING_EVENTS != 1 || {((A38_PENDING_EVENTS select 0) select 3) find "Трое" < 0}) then { ["the player must hear of it", A38_PENDING_EVENTS] call A38T_fail; };
 if (((missionNamespace getVariable ["A38_ACT_PUBLIC", []]) select 1) == "") then { "an empty title on the tablet" call A38T_fail; };
 [] call A38T_readDiary;
 if !((call A38T_keys) isEqualTo ["CHRONICLE", "STAGE1", "STAGE2", "INTRO", "S1_DONE"]) then { ["the diary after a close", call A38T_keys] call A38T_fail; };
 [30] call A38T_tick;
 if (count A38T_beats != 0) then { ["a closed beat sounded", A38T_beats] call A38T_fail; };
 ([] call A38T_state) select 4;
 (([] call A38T_state) select 8) pushBack "REPORTER_EVIDENCE1";
 A38_ACT_BEATS = [([] call A38T_state) select 8, 0, 1, [], []];
 [] call A38T_readDiary;
 if !("REPORTER_EVIDENCE1" in (call A38T_keys)) then { ["a beat played after the close", call A38T_keys] call A38T_fail; };

 // nothing was played: nothing goes into the diary
 ["SOF_ACT", "garbage"] call A38T_extSet;
 [] call A38_fnc_sofActInit;
 [] call A38T_readDiary;
 if !((call A38T_keys) isEqualTo []) then { ["a campaign without the Act", call A38T_keys] call A38T_fail; };
 `));
});

test('SQF-VM: a save of the older build closes the Act, a lost state of this build keeps its way forward', () => {
 runSqf('act-older', world(`
 A38_LOADED_FROM = "SAVE";
 private _willare = A38_SECTORS select (A38_SECTORS findIf { (_x select S_ID) == "NW_WILLARE" });
 _willare set [S_OWNER, SIDE_E];
 A38T_EXT = [];
 [] call A38_fnc_sofActInit;
 if ((([] call A38T_state) select 0) != 5) then { "the texts of the Act do not fit that war" call A38T_fail; };

 _willare set [S_OWNER, SIDE_W];
 A38_NOW = 5000;
 A38T_EXT = [["SOF", [["u1", "UA", "x", []]]]];
 A38_OPS = ["SHARDS", "EYES"] apply {
    ["A38-ACT-" + _x, "MAIN", "SOF_RECON", "", "", "W_NULLARBOR", [0,0,0], [], 0, 900, "SUCCEEDED", [["u1", "ACCEPTED"]], 3, 2, "", "WCOM", [true, 0, [], "", false, _x, 0, [], 0, []], 0]
 };
 [] call A38_fnc_sofActInit;
 private _s = [] call A38T_state;
 if ((_s select 0) != 1 || {(_s select 6) != 0}) then { ["a lost state", _s] call A38T_fail; };
 [30] call A38T_tick;
 if ((([] call A38T_state) select 0) != 2) then { ["operations already won must count, or the stage never ends", [] call A38T_state] call A38T_fail; };
 `));
});

test('static: a campaign that never had the Act gets neither its prologue nor its opening text', () => {
 for (const name of ['sofActClient', 'briefing']) {
  assert.match(actSrc(name), /\(_x find "ACT_CLOSED:0:"\) == 0/, name);
  assert.match(actSrc(name), /!_untold/, name);
 }
});

test('SQF-VM: real seconds of an accepting player in the sector turn war operations into stage work', () => {
 const tick = actSrc('operationsTick');
 const block = tick.slice(tick.indexOf('if (isNil "A38_ACT_PRESENCE")'), tick.indexOf('private _before = A38_OPS'))
  .replace('if (isNil "A38_ACT_PRESENCE") then { A38_ACT_PRESENCE = createHashMap; };', '')
  .replace(/getPlayerUID _x/g, '(_x select 0)')
  .replace('(_x distance2D (_sec select S_POS))', '((_x select 1) distance2D (_sec select S_POS))')
  .replace('A38_ACT_PRESENCE set [_id, (A38_ACT_PRESENCE getOrDefault [_id, 0]) + _dt / A38_TIMESCALE];', '[_id, _dt / A38_TIMESCALE] call A38T_presenceAdd;');
 assert.notEqual(block, '', 'presence block not found');
 runSqf('act-presence', world(`
 A38T_presenceAdd = { params ["_id", "_add"]; private _i = A38T_presence findIf { (_x select 0) == _id }; if (_i < 0) then { A38T_presence pushBack [_id, _add]; } else { (A38T_presence select _i) set [1, ((A38T_presence select _i) select 1) + _add]; }; };
 ["SOF", [["u1", "US", "x", []]]] call A38T_extSet;
 [] call A38_fnc_sofActTick;
 [3, ""] call A38T_setStage;
 ([] call A38T_state) set [6, 0];
 private _leonora = (A38_SECTORS select (A38_SECTORS findIf { (_x select S_ID) == "W_LEONORA" })) select S_POS;
 private _def = ["OP-5", "DEF", "DEFEND", "", "", "W_LEONORA", _leonora, [], 0, 1e7, "ACTIVE", [["u1", "ACCEPTED"]], 3, 3, "", "WCOM", [], 0];
 private _free = ["OP-6", "DEF", "DEFEND", "", "", "W_LEONORA", _leonora, [], 0, 1e7, "ACTIVE", [["u2", "ACCEPTED"]], 3, 3, "", "WCOM", [], 0];
 A38_OPS append [_def, _free];
 private _players = [["u1", _leonora]];
 private _dt = 0;
 private _pass = { params ["_dt", "_scale"]; A38_TIMESCALE = _scale; ${block} };
 [40, 8] call _pass;
 if !(A38T_presence isEqualTo [["OP-5", 5]]) then { ["x8: forty campaign seconds are five real ones", A38T_presence] call A38T_fail; };
 for "_i" from 1 to 23 do { [40, 8] call _pass; };
 private _end = { _def set [OP_STATE, "SUCCEEDED"]; _def set [OP_DEADLINE, A38_NOW]; A38_TIMESCALE = 1; A38_NOW = A38_NOW + 30; [] call A38_fnc_sofActTick; ([] call A38T_state) select 1 };
 if (([] call _end) != 1) then { ["120 real seconds in the sector do not count", A38T_presence] call A38T_fail; };

 A38T_presence = [];
 ([] call A38T_state) set [1, 0]; ([] call A38T_state) set [5, []];
 _def set [OP_STATE, "ACTIVE"];
 for "_i" from 1 to 3 do { [30, 1] call _pass; };
 if (([] call _end) != 0) then { "90 real seconds counted" call A38T_fail; };
 _def set [OP_STATE, "ACTIVE"];
 _players = [["u1", [0, 0, 0]]];
 for "_i" from 1 to 10 do { [30, 1] call _pass; };
 if (([] call _end) != 0) then { "time outside the sector counted" call A38T_fail; };
 `));
});

/* Balance: section 6 of the contract. The war runs without players, at the real step of the server loop:
   at x1 a world pass every 30 s of campaign time, at x8 every 40 s, a strategic pass near every 300 s.
   A stage lasts as long in real time at any tempo, so x8 gives the enemy eight times the campaign time.
   The strategic intensity is the one A38_fnc_strategicTick would pass with the raised activity. */
const WAR = (scale, stageReal, rng, step) => `
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
private _scale = ${scale};
private _stageReal = ${JSON.stringify(stageReal)};
private _dt = ${step};
private _rng = ${rng};
private _ids = _sectors apply { _x select S_ID };
private _owner = { params ["_sid"]; (_sectors select (_ids find _sid)) select S_OWNER };
private _men = {
    private _s = 0;
    { if ((_x select F_ALIVE) || {(_x select F_CMD) == "LEAVING"}) then { _s = _s + (_x select F_STR); }; } forEach _forms;
    { _s = _s + (_x select C_RESERVE); { _s = _s + (_x select 3); } forEach (_x select C_ARRIVALS); } forEach _commands;
    _s
};
private _state = [1, 0, 0, 0, 0, [], 0, "GUR", [], [], false, 0];
private _forbidden = ["W_PERTH", "W_LEONORA", "W_NULLARBOR", "NW_WILLARE"];
private _pinned = ["NW_WILLARE"];
private _now = 0; private _acc = 270; private _start = call _men;
private _due = (_stageReal select 0) * _scale;
private _defs = ${dataLiteral('data/events.sqf')};
private _added = 0; private _fired = []; private _accPol = 0;
private _lost = []; private _bothUntil = -1; private _oneUntil = -1; private _endStage = [0, 0, 0, 0];
private _peak = 0;
while { (_state select 0) < 4 } do {
    _now = _now + _dt;
    private _rels = _politics select P_RELATIONS;
    private _ev = [];
    _ev append (([_sectors, _forms, _dt] call A38_fnc_moveStep) select 1);
    _ev append (([_sectors, _forms, _rels, _dt, _now, _rng] call A38_fnc_combatResolve) select 1);
    _ev append (([_sectors, _forms, _rels, _dt, _pinned] call A38_fnc_controlStep) select 1);
    [_sectors, _forms, _rels, _dt] call A38_fnc_intelStep;
    [_sectors, _dt] call A38_fnc_infraStep;
    _ev append (([_sectors, _forms, _commands, _now, _story] call A38_fnc_arrivalsStep) select 2);
    { if ((_x select 0) == "CAPTURED" && {(_x select 2) == SIDE_W}) then { _lost pushBack [_x select 1, round (_now / 60), _state select 0]; }; } forEach _ev;
    private _stage = _state select 0;
    private _plan = [_stage, "GUR", []] call A38_fnc_sofActPlan;
    private _done = [];
    if (_now >= _due) then {
        { if (_forEachIndex < (_plan select 2)) then { _done pushBack ["A38-ACT-" + (_x select 0), "MAIN", "K", "", "", "", [], [], 0, _now, "SUCCEEDED", [], 1, 1, "", "", [], 0]; }; } forEach (_plan select 3);
        _due = _now + (_stageReal select (_stage min 2)) * _scale;
    };
    private _r = [_state, _done, _now, _plan select 2, [], [1, 0, _politics select P_WUNITY, _scale]] call A38_fnc_sofActStep;
    _state = _r select 0; _forbidden = _r select 2; _pinned = _r select 3;
    {
        if ((_x select 0) == "SCHEDULE") then { [_commands, _x select 1, _now, (_x select 2) * _scale, (_x select 3) * _scale] call A38_fnc_sofActSchedule; };
        if ((_x select 0) == "STAGE") then { _endStage set [_stage - 1, _now]; };
    } forEach (_r select 1);
    if ((_state select 0) >= 3) then { { if ((_x select F_CMD) == "UA_HOLD") then { _x set [F_CMD, "WCOM"]; }; } forEach _forms; };
    _accPol = _accPol + _dt;
    [_politics, _sectors, _forms, _commands, _story, _ev apply { [_now] + _x }, _dt, _now] call A38_fnc_politicsStep;
    if (_accPol >= 60) then {
        private _e = [_defs, _politics, _commands, _sectors, _story, _now, _accPol, { 0.2 }] call A38_fnc_eventsEvaluate;
        { if ((_x select 0) == "ADD_ARRIVAL") then { _added = _added + (_x select 5); }; } forEach (_e select 1);
        { _fired pushBack (_x select 0); } forEach (_e select 0);
        [_e select 1, _sectors, _forms, _commands, _politics, _story, _now] call A38_fnc_effectsApply;
        _accPol = 0;
    };
    _acc = _acc + _dt;
    if (_acc >= 300) then {
        [_sectors, _forms, _commands, _politics select P_RELATIONS, _acc, _now] call A38_fnc_supplyStep;
        _acc = 0;
        private _int = (_politics select P_INTENSITY) max 3;
        {
            private _side = _x select C_SIDE;
            private _res = [_side, _sectors, _forms, _politics select P_RELATIONS, _x, _int, _now, "", _side != SIDE_W, [_forbidden, _pinned] select (_side == SIDE_W)] call A38_fnc_strategicDecide;
            _commands set [_forEachIndex, _res select 1];
            [_forms, _res select 0] call A38_fnc_applyOrders;
            if (_side != SIDE_W) then {
                { if ((_x select 0) == "OFFENSIVE_START" && {(_x select 1) in _forbidden}) then { ["offensive against a forbidden sector", _x] call A38T_fail; }; } forEach (_res select 2);
            };
        } forEach +_commands;
    };
    private _leo = ["W_LEONORA"] call _owner == SIDE_W;
    private _nul = ["W_NULLARBOR"] call _owner == SIDE_W;
    private _per = ["W_PERTH"] call _owner == SIDE_W;
    if (_bothUntil < 0 && {!_leo || {!_nul} || {!_per}}) then { _bothUntil = _now; };
    if (_oneUntil < 0 && {!_per || {!_leo && {!_nul}}}) then { _oneUntil = _now; };
    if ((_state select 0) <= 2 && {["NW_WILLARE"] call _owner != SIDE_W}) then { "Willare fell on stages 1-2" call A38T_fail; };
    private _t = call _men;
    if (_t > _start + _added + 0.5) then { format ["men from nothing at %1: %2 > %3 + %4", _now, _t, _start, _added] call A38T_fail; };
};
private _westMen = 0; { if ((_x select F_ALIVE) && {(_x select F_SIDE) == SIDE_W}) then { _westMen = _westMen + (_x select F_STR); }; } forEach _forms;
private _stage2End = _endStage select 1;
if (_oneUntil >= 0) then { ["Perth or both approaches lost before the end of stage 3", _oneUntil, _lost] call A38T_fail; };
if (_bothUntil >= 0 && {_bothUntil <= _stage2End}) then { ["an approach lost on stages 1-2", _bothUntil, _lost] call A38T_fail; };
diag_log format ["A38BAL x%1 stage2=%2h stage3=%3h west=%4 lost=%5 sectors=%6 fired=%7", _scale, round (_stage2End / 360) / 10, round (_now / 360) / 10, round _westMen, _lost, (_sectors select { (_x select S_OWNER) == SIDE_W }) apply { _x select S_ID }, _fired];
`;

const balance = (label, scale, stageReal, rng, step) => {
 const out = runSqf(`act-war-${label}`, WAR(scale, stageReal, rng, step));
 const stat = out.split(/\r?\n/).find(l => l.includes('A38BAL'));
 assert.ok(stat, 'missing balance line');
 console.log(stat.replace(/^.*A38BAL/, `balance ${label}:`));
};
const FAIR = '{ 1 }';
const HARD = '{ [1.15, 0.85] select (_s != 0) }'; // the worst roll of A38_fnc_combatResolve: NATO high, the others low

test('SQF-VM balance x1: Perth and an approach stand to the end of stage 3', () => {
 balance('x1', 1, [2400, 2400, 3600], FAIR, 30);
 balance('x1-hard', 1, [2400, 2400, 3600], HARD, 30);
 balance('x1-slow', 1, [4800, 4800, 7200], FAIR, 30);
});

test('SQF-VM balance x8: eight times the campaign time on the same stages', () => {
 balance('x8', 8, [2400, 2400, 3600], FAIR, 40);
 balance('x8-hard', 8, [2400, 2400, 3600], HARD, 40);
 balance('x8-fast-player', 8, [900, 900, 1200], FAIR, 40);
});

/* 04.11.2026: every file of the mission must compile. On 2 November a bare `exitWith {}` in
   fn_terminalFill.sqf reached the installed build because the suite only compiled the PURE list,
   and the whole function stopped working in game. */
test('SQF-VM: the line of a witness ends when the last carrier dies, stage 2 moves on', () => {
 runSqf('act-second-death', `
private _op = { params ["_code", "_state", "_settings"]; ["A38-ACT-" + _code, "MAIN", "SOF_EVAC", "", "", "NW_WILLARE", [0,0,0], [], 0, 100, _state, [], 5, 4, "", "WCOM", [false, 0, [], "", false, _code, 0, _settings, 0, []], 0] };
private _state = [2, 0, 2, 0, 0, [], 0, "GUR", [], [], false, 0];
private _first = [["NORTHSHORE", "FAILED", ["people", 3]] call _op];
private _r = [_state, _first, 100, 1, []] call A38_fnc_sofActStep;
if !("NORTHSHORE" in ((_r select 0) select 9)) then { "first death not written" call A38T_fail; };
if (((_r select 0) select 0) != 2) then { "the stage moved on the first death" call A38T_fail; };
_r = [_r select 0, _first, 200, 1, []] call A38_fnc_sofActStep;
if ("NORTHSHORE_2" in ((_r select 0) select 9)) then { "the same failed operation counted as a second death" call A38T_fail; };
private _plan = [2, "GUR", ["NORTHSHORE"]] call A38_fnc_sofActPlan;
private _row = ((_plan select 3) select 0) select 8;
if !("lead2" in _row) then { "the replacement row has no lead2" call A38T_fail; };
private _second = [["NORTHSHORE", "FAILED", _row] call _op];
_r = [_r select 0, _second, 900, 1, []] call A38_fnc_sofActStep;
if !("NORTHSHORE_2" in ((_r select 0) select 9)) then { "second death not written" call A38T_fail; };
if (((_r select 0) select 0) != 3) then { "stage 2 did not move on" call A38T_fail; };
if (((_r select 1) findIf { (_x select 0) == "SCHEDULE" }) < 0) then { "QRF1 not scheduled" call A38T_fail; };
private _lines = ["S2_DONE", "GUR", [0, 0, ["NORTHSHORE", "NORTHSHORE_2"], []]] call A38_fnc_sofActLines;
if (count _lines != 3) then { ["lost variant", _lines] call A38T_fail; };
`);
});

test('SQF-VM: radio beats follow what was actually done', () => {
 runSqf('act-beats-counted', `
private _text = { params ["_rows"]; (_rows apply { _x select 2 }) joinString " " };
private _noShards = [["S1_DONE", "GUR", [0, 0, [], []]] call A38_fnc_sofActLines] call _text;
private _shards = [["S1_DONE", "GUR", [0, 0, [], ["A38-ACT-SHARDS"]]] call A38_fnc_sofActLines] call _text;
if ((_noShards find "155") >= 0) then { "caliber named without the photos" call A38T_fail; };
if ((_shards find "155") < 0) then { "caliber missing with the photos" call A38T_fail; };
private _noMast = [["ACT_END", "GUR", [0, 3, [], []]] call A38_fnc_sofActLines] call _text;
private _mast = [["ACT_END", "GUR", [0, 3, [], ["A38-ACT-MAST"]]] call A38_fnc_sofActLines] call _text;
if ((_noMast find "пробился") >= 0) then { "Kyiv got through past a working jammer" call A38T_fail; };
if ((_mast find "пробился") < 0) then { "Kyiv silent after the mast" call A38T_fail; };
`);
});

test('static: a save keeps the numbers of free orders and air tasks', () => {
 const init = read('functions/core/fn_serverInit.sqf');
 const list = init.match(/_key in \[([^\]]+)\]/)[1];
 for (const key of ['SOF_ACT', 'SOF_FREE', 'SOF_AIR', 'SUPPORT']) assert.match(list, new RegExp('"' + key + '"'));
 const files = [];
 (function walk(dir) { for (const e of fs.readdirSync(dir, { withFileTypes: true })) { const p = path.join(dir, e.name); if (e.isDirectory()) walk(p); else if (e.name.endsWith('.sqf')) files.push(p); } })(path.join(mission, 'functions'));
 for (const file of files) {
  for (const m of fs.readFileSync(file, 'utf8').matchAll(/A38_EXT set \["([A-Z_]+)"/g)) {
   assert.ok(list.includes('"' + m[1] + '"') || m[1] === 'SOF_STRIKE_DENIED_UNTIL', path.basename(file) + ' stores ' + m[1] + ', which a load throws away');
  }
 }
});

test('static: a district is taken by its flag, and it is on the loop', () => {
 const hpp = read('config/functions.hpp');
 for (const name of ['flagInit', 'flagEnemies', 'flagTick', 'flagRaise', 'flagClient', 'sofAirDown']) assert.match(hpp, new RegExp('class ' + name + ' \\{\\}'));
 assert.match(read('functions/core/fn_serverInit.sqf'), /A38_fnc_flagInit/);
 assert.match(read('functions/core/fn_serverLoop.sqf'), /A38_fnc_flagTick/);
 assert.match(read('initPlayerLocal.sqf'), /A38_fnc_flagClient/);
 const tick = read('functions/sofFlags/fn_flagTick.sqf');
 assert.match(tick, /S_CONTROL, 100/);
 assert.match(tick, /A38_PENDING_EVENTS pushBack \[A38_NOW, "CAPTURED"/);
 assert.match(read('functions/sofFlags/fn_flagRaise.sqf'), /remoteExecutedOwner != owner _unit/);
});

test('static: nothing on the battlefield names a vanilla vehicle but the radar and the last air defence', () => {
 for (const rel of ['functions/sofWorld/fn_sofWorldInit.sqf', 'functions/sofWorld/fn_sofWorldStrike.sqf', 'functions/sofAir/fn_sofAirTick.sqf']) {
  const text = read(rel).replace(/O_Radar_System_02_F|O_SAM_System_04_F/g, '');
  assert.doesNotMatch(text, /"[BOI]_(Plane|APC|MBT|Heli|LSV|MRAP)_/, rel);
 }
 assert.match(read('functions/factions/fn_factionsResolve.sqf'), /configSourceAddonList/);
 assert.match(read('functions/players/fn_buyCatalog.sqf'), /configSourceAddonList/);
});

test('SQF-VM: NATO takes a sector and settles in it faster than the others', () => {
 runSqf('control-rates', `
private _rels = [[1, -1, -1], [-1, 1, 1], [-1, 1, 1]];
private _row = { params ["_owner", "_control"]; private _s = []; _s resize S_COUNT; _s set [S_ID, "P"]; _s set [S_OWNER, _owner]; _s set [S_CONTROL, _control]; _s set [S_STATE, "CONTESTED"]; _s set [S_LINKS, []]; _s };
private _form = { params ["_side"]; private _f = []; _f resize F_COUNT; _f set [F_ALIVE, true]; _f set [F_DEST, ""]; _f set [F_SECTOR, "P"]; _f set [F_SIDE, _side]; _f set [F_STR, 20]; _f set [F_MAX, 20]; _f set [F_READY, 100]; _f set [F_MORALE, 100]; _f set [F_AMMO, 100]; _f set [F_TYPE, "INF"]; _f };
private _a = [1, 100] call _row;
[[_a], [[SIDE_W] call _form], _rels, 60] call A38_fnc_controlStep;
if ((_a select S_CONTROL) != 75) then { ["NATO attack", _a select S_CONTROL] call A38T_fail; };
private _b = [SIDE_W, 100] call _row;
[[_b], [[SIDE_E] call _form], _rels, 60] call A38_fnc_controlStep;
if ((_b select S_CONTROL) != 90) then { ["attack on NATO", _b select S_CONTROL] call A38T_fail; };
private _c = [SIDE_W, 50] call _row;
[[_c], [], _rels, 60] call A38_fnc_controlStep;
if ((_c select S_CONTROL) != 58) then { ["settling", _c select S_CONTROL] call A38T_fail; };
`);
});

test('every sector stands among houses of the map', () => {
 const v = JSON.parse(fs.readFileSync(path.join(root, 'control-center/data/map-tiles/Australia/vector.json'), 'utf8'));
 const houses = [];
 for (const f of [v.layers.house, v.layers.building]) for (let i = 0; i + 7 < f.length; i += 8) houses.push([(f[i] + f[i + 2] + f[i + 4] + f[i + 6]) / 40, (f[i + 1] + f[i + 3] + f[i + 5] + f[i + 7]) / 40]);
 const text = fs.readFileSync(path.join(root, 'missions/Australia2038.australia/data/sectors.sqf'), 'utf8');
 const rows = [...text.matchAll(/\["([A-Z]+_[A-Z]+)","[^"]+","[A-Z]+",\[(\d+),(\d+),0\]/g)];
 assert.equal(rows.length, 21);
 for (const row of rows) {
  const near = houses.filter(h => Math.hypot(h[0] - row[2], h[1] - row[3]) < 300).length;
  assert.ok(near >= 5, row[1] + ' has ' + near + ' houses within 300 m');
 }
});

test('SQF-VM: every mission SQF file parses', () => {
 assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
 const files = [];
 (function walk(dir) {
  for (const e of fs.readdirSync(dir, {withFileTypes: true})) {
   const p = path.join(dir, e.name);
   // cba_settings.sqf is a CBA settings list ("force force name = value;"), not SQF.
   if (e.isDirectory()) walk(p); else if (/\.sqf$/i.test(e.name) && e.name !== 'cba_settings.sqf') files.push(p);
  }
 })(mission);
 assert.ok(files.length >= 140, `too few files found: ${files.length}`);
 for (const file of files) {
  const r = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--parse-only', '--input-sqf', file], {encoding: 'utf8', timeout: 30000, cwd: mission});
  const out = (r.stdout || '') + (r.stderr || '');
  assert.equal(r.status, 0, path.relative(mission, file) + ' ' + out);
  assert.doesNotMatch(out, /\[(ERR|FAT)\]/, path.relative(mission, file) + ' ' + out);
 }
});
