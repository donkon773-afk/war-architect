'use strict';

// Australia 2038 act I: reports and NATO support. SQF-VM runs of the pure functions on real data and statics
// of the execution rules. Contract: docs/australia2038/ACT1_CONTRACT_RU.md, sections 4 and 7.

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

const PURE = ['supportCaps', 'supportDecide', 'supportValue', 'supportParse', 'supportLine', 'supportBearing', 'supportFront', 'supportReact',
 'campaignBuild', 'supplyStep', 'controlStep', 'formPower', 'hasAirfield', 'radioChunks', 'textEscape', 'sofActLines'];

function runSqf(label, body) {
 assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
 const files = functionFiles();
 const defs = PURE.map(name => {
  const src = fs.readFileSync(files.get(name), 'utf8').split(/\r?\n/).filter(l => !/^\s*#include/.test(l)).join('\n');
  return `A38_fnc_${name} = {\n${src}\n};`;
 }).join('\n');
 const script = `${read('a38_macros.hpp')}\n${defs}\nA38T_fail = { diag_log format ["A38FAIL %1", _this]; };\n${body}\ndiag_log "A38DONE";\n`;
 const file = path.join(os.tmpdir(), `a38-support-${label}-${process.pid}.sqf`);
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
const startLiteral = () => `[${dataLiteral('data/sectors.sqf')}, ${dataLiteral('data/campaignStart.sqf')}, "T"] call A38_fnc_campaignBuild`;

// Small sectors and formations for the capability tables
const WORLD = `
private _sec = { params ["_id", "_owner", "_supply", "_threat"]; [_id,_id,"R",[0,0,0],500,_owner,80,"STABLE",5,_supply,50,100,[],[],[100,0,0],0,_threat,false,[]] };
private _mk = { params ["_id", "_side", "_type", "_str", "_sid", ["_phys", false], ["_alive", true]]; [_id,"US",_side,_type,_str,_str,90,90,100,100,100,[0,0,0],_sid,"","HOLD","WCOM",0,-100000,_phys,_alive] };
private _politics = [40,40,45,72,65,50,30,65,30,15,80,65,[[1,-1,-1],[-1,1,1],[-1,1,1]],3];
private _sectors = [["W_PERTH",0,90,0] call _sec, ["W_LEONORA",0,50,0] call _sec, ["NW_WILLARE",1,70,0] call _sec];
private _strong = [["W-1",0,"GAR",20,"W_PERTH"] call _mk, ["W-2",0,"MECH",60,"W_PERTH"] call _mk, ["W-3",0,"ARM",40,"W_LEONORA"] call _mk];
private _codeOf = { params ["_rows", "_key"]; (_rows select (_rows findIf { (_x select 0) == _key })) select 3 };
private _maxOf = { params ["_rows", "_key"]; (_rows select (_rows findIf { (_x select 0) == _key })) select 1 };
`;

test('SQF-VM: NATO capabilities grow by act stage and phase', () => {
 runSqf('caps-stages', `${WORLD}
{
    _x params ["_phase", "_stage", "_want"];
    private _rows = [_sectors, _strong, [], _politics, _phase, _stage] call A38_fnc_supportCaps;
    private _got = _rows apply { _x select 1 };
    if !(_got isEqualTo _want) then { [_phase, _stage, _got, _want] call A38T_fail; };
    if !((_rows apply { _x select 0 }) isEqualTo ["SQUAD", "ARMOR", "ARTY", "MLRS", "CAS", "INTERCEPT"]) then { "key order" call A38T_fail; };
    if !((_rows apply { _x select 2 }) isEqualTo [1500, 2400, 1500, 2700, 2400, 1800]) then { "regeneration" call A38T_fail; };
} forEach [
    // SQUAD, ARMOR, ARTY, MLRS, CAS, INTERCEPT
    [1, 1, [1, 0, 1, 0, 1, 1]],
    [1, 2, [1, 0, 1, 1, 1, 1]],
    [1, 3, [1, 3, 2, 1, 2, 2]],
    [1, 4, [1, 3, 2, 1, 2, 2]],
    [1, 5, [1, 3, 2, 1, 2, 2]],
    [2, 5, [2, 3, 3, 2, 4, 4]],
    [0, 5, [2, 3, 3, 2, 4, 4]]
];
// heavy counts MECH and ARM in full, MOT by half
{
    _x params ["_forms", "_want"];
    private _rows = [_sectors, _forms, [], _politics, 1, 3] call A38_fnc_supportCaps;
    private _got = [_rows, "ARMOR"] call _maxOf;
    if (_got != _want) then { ["armor max", _got, _want] call A38T_fail; };
} forEach [
    [[["A",0,"MECH",39,"W_PERTH"] call _mk], 1],
    [[["A",0,"MECH",40,"W_PERTH"] call _mk], 2],
    [[["A",0,"MECH",20,"W_PERTH"] call _mk, ["B",0,"MOT",40,"W_PERTH"] call _mk], 2],
    [[["A",0,"ARM",60,"W_PERTH"] call _mk, ["B",0,"MECH",19,"W_PERTH"] call _mk], 2],
    [[["A",0,"ARM",60,"W_PERTH"] call _mk, ["B",0,"MECH",20,"W_PERTH"] call _mk], 3],
    [[["A",1,"ARM",90,"W_PERTH"] call _mk], 1]
];
private _low = +_politics;
_low set [P_WUNITY, 49];
private _slow = ([_sectors, _strong, [], _low, 1, 3] call A38_fnc_supportCaps) apply { _x select 2 };
if !(_slow isEqualTo [2250, 3600, 2250, 4050, 3600, 2700]) then { ["unity below 50", _slow] call A38T_fail; };
_low set [P_WUNITY, 50];
_slow = ([_sectors, _strong, [], _low, 1, 3] call A38_fnc_supportCaps) apply { _x select 2 };
if !(_slow isEqualTo [1500, 2400, 1500, 2700, 2400, 1800]) then { ["unity of 50 is not below 50", _slow] call A38T_fail; };
`);
});

test('SQF-VM: every capability code follows the state of the war', () => {
 runSqf('caps-codes', `${WORLD}
private _caps = { params ["_s", "_f", ["_stage", 3]]; [_s, _f, [], _politics, 1, _stage] call A38_fnc_supportCaps };
private _rows = [_sectors, _strong] call _caps;
if (({ (_x select 3) != "" } count _rows) != 0) then { ["all should work", _rows] call A38T_fail; };

// infantry: a living western INF, MOT or GAR, not physical, 12 men, in a sector with threat below 60
{
    _x params ["_forms", "_want"];
    private _code = [[_sectors, _forms] call _caps, "SQUAD"] call _codeOf;
    if (_code != _want) then { ["squad", _forms, _code] call A38T_fail; };
} forEach [
    [[["A",0,"INF",12,"W_PERTH"] call _mk], ""],
    [[["A",0,"MOT",12,"W_PERTH"] call _mk], ""],
    [[["A",0,"GAR",12,"W_PERTH"] call _mk], ""],
    [[["A",0,"INF",11.9,"W_PERTH"] call _mk], "NO_RESERVE"],
    [[["A",0,"MECH",40,"W_PERTH"] call _mk], "NO_RESERVE"],
    [[["A",0,"INF",20,"W_PERTH",true] call _mk], "NO_RESERVE"],
    [[["A",0,"INF",20,"W_PERTH",false,false] call _mk], "NO_RESERVE"],
    [[["A",1,"INF",20,"W_PERTH"] call _mk], "NO_RESERVE"],
    [[["A",0,"INF",20,"NOWHERE"] call _mk], "NO_RESERVE"]
];
// The instructors held in Perth stand outside the front until the war tick hands them to the West command.
private _held = ["A",0,"INF",40,"W_PERTH"] call _mk;
_held set [F_CMD, "UA_HOLD"];
if (([[_sectors, [_held]] call _caps, "SQUAD"] call _codeOf) != "NO_RESERVE") then { "UA_HOLD gives no reserve" call A38T_fail; };
_held set [F_CMD, "WCOM"];
if (([[_sectors, [_held]] call _caps, "SQUAD"] call _codeOf) != "") then { "WCOM gives the reserve back" call A38T_fail; };
private _hot = [["W_PERTH",0,90,60] call _sec];
if (([[_hot, [["A",0,"INF",20,"W_PERTH"] call _mk]] call _caps, "SQUAD"] call _codeOf) != "NO_RESERVE") then { "threat 60 keeps the men in place" call A38T_fail; };
_hot = [["W_PERTH",0,90,59] call _sec];
if (([[_hot, [["A",0,"INF",20,"W_PERTH"] call _mk]] call _caps, "SQUAD"] call _codeOf) != "") then { "threat 59 is quiet" call A38T_fail; };

// armour: nothing on stages 1 and 2 whatever the force; from stage 3 a donor of 6 men in a quiet sector
if (([[_sectors, _strong, 2] call _caps, "ARMOR"] call _codeOf) != "NO_HEAVY") then { "no armour on stage 2" call A38T_fail; };
{
    _x params ["_forms", "_want"];
    private _code = [[_sectors, _forms] call _caps, "ARMOR"] call _codeOf;
    if (_code != _want) then { ["armor", _forms, _code] call A38T_fail; };
} forEach [
    [[["A",0,"MECH",6,"W_PERTH"] call _mk], ""],
    [[["A",0,"ARM",6,"W_PERTH"] call _mk], ""],
    [[["A",0,"MOT",6,"W_PERTH"] call _mk], ""],
    [[["A",0,"MECH",5,"W_PERTH"] call _mk], "NO_HEAVY"],
    [[["A",0,"INF",30,"W_PERTH"] call _mk], "NO_HEAVY"]
];

// fires: a western sector with supply 25; rockets: Perth with 40; aircraft: Perth held with 30
private _with = { params ["_perth", "_leonora", ["_owner", 0]]; [["W_PERTH",_owner,_perth,0] call _sec, ["W_LEONORA",0,_leonora,0] call _sec, ["NW_WILLARE",1,90,0] call _sec] };
{
    _x params ["_perth", "_leonora", "_owner", "_arty", "_mlrs", "_air"];
    private _r = [[_perth, _leonora, _owner] call _with, _strong] call _caps;
    private _got = [[_r, "ARTY"] call _codeOf, [_r, "MLRS"] call _codeOf, [_r, "CAS"] call _codeOf, [_r, "INTERCEPT"] call _codeOf];
    if !(_got isEqualTo [_arty, _mlrs, _air, _air]) then { [_x, _got] call A38T_fail; };
} forEach [
    [40, 0, 0, "", "", ""],
    [39, 0, 0, "", "NO_SUPPLY", ""],
    [30, 0, 0, "", "NO_SUPPLY", ""],
    [29, 0, 0, "", "NO_SUPPLY", "NO_AIRBASE"],
    [24, 25, 0, "", "NO_SUPPLY", "NO_AIRBASE"],
    [24, 24, 0, "NO_SUPPLY", "NO_SUPPLY", "NO_AIRBASE"],
    [90, 25, 1, "", "NO_SUPPLY", "NO_AIRBASE"],
    [90, 24, 1, "NO_SUPPLY", "NO_SUPPLY", "NO_AIRBASE"]
];
`);
});

test('SQF-VM: SQUAD survives ten supply steps of the real campaign, which eat the command reserve', () => {
 const out = runSqf('caps-real', `
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
private _rels = _politics select P_RELATIONS;
private _before = (_commands select SIDE_W) select C_RESERVE;
{
    _x params ["_key", "_max"];
    private _rows = [_sectors, _forms, _commands, _politics, 1, 1] call A38_fnc_supportCaps;
    private _row = _rows select (_rows findIf { (_x select 0) == _key });
    if ((_row select 1) != _max || {(_row select 3) != ""}) then { ["campaign start", _row] call A38T_fail; };
} forEach [["SQUAD", 1], ["ARTY", 1], ["CAS", 1], ["INTERCEPT", 1]];
for "_i" from 1 to 10 do {
    [_sectors, _forms, _commands, _rels, 300, _i * 300] call A38_fnc_supplyStep;
    [_sectors, _forms, _rels, 300] call A38_fnc_controlStep;
    private _rows = [_sectors, _forms, _commands, _politics, 1, 1] call A38_fnc_supportCaps;
    if (((_rows select 0) select 3) != "") then { ["step", _i, _rows select 0, (_commands select SIDE_W) select C_RESERVE] call A38T_fail; };
};
private _after = (_commands select SIDE_W) select C_RESERVE;
if (_after >= _before) then { ["the reserve was not spent", _before, _after] call A38T_fail; };
diag_log format ["A38RESERVE before=%1 after=%2", _before, _after];
`);
 assert.match(out, /A38RESERVE before=\d/);
});

const ALL_OK = '[true, true, true, 1000, false, false, 0, 50, false, false]';

test('SQF-VM: every refusal reason comes in the contract order', () => {
 runSqf('decide-order', `
private _cap = { params ["_key", ["_code", ""]]; [_key, 3, 1500, _code] };
private _ask = {
    params ["_key", "_code", "_stock", "_ctx"];
    ([_key, [_key, _code] call _cap, _stock, 2000, 1500, _ctx] call A38_fnc_supportDecide)
};
private _walk = {
    params ["_key", "_steps"];
    // Start with everything wrong, put right the reason just heard, the next one must follow.
    private _code = _steps select 0;
    private _stock = 0;
    private _ctx = [false, false, false, 10, false, true, 60, 10, true, true];
    {
        _x params ["_want", "_index", "_value"];
        private _got = [_key, _code, _stock, _ctx] call _ask;
        if ((_got select 1) != _want) then { [_key, "want", _want, "got", _got] call A38T_fail; };
        if !((_got select 0) isEqualTo (_want == "OK")) then { [_key, "granted", _got] call A38T_fail; };
        switch (_index) do {
            case -1: { _code = ""; };
            case -2: { _stock = _value; };
            case -3: {};
            default { _ctx set [_index, _value]; };
        };
    } forEach (_steps select 1);
};
["ARTY", ["NO_SUPPLY", [
    ["NO_POINT", 0, true], ["NO_SUPPLY", -1, 0], ["NEUTRAL", 8, false], ["LOW_TRUST", 7, 20], ["OUT_OF_RANGE", 1, true],
    ["DANGER_CLOSE", 3, 1000], ["CIVILIANS", 5, false], ["BUSY", 9, false], ["NO_STOCK", -2, 1], ["PRIORITY", 6, 59], ["OK", -3, 0]
]]] call _walk;
["MLRS", ["NO_SUPPLY", [
    ["NO_POINT", 0, true], ["NO_SUPPLY", -1, 0], ["NEUTRAL", 8, false], ["LOW_TRUST", 7, 20], ["OUT_OF_RANGE", 1, true],
    ["DANGER_CLOSE", 3, 1000], ["CIVILIANS", 5, false], ["BUSY", 9, false], ["NO_STOCK", -2, 1], ["PRIORITY", 6, 59], ["OK", -3, 0]
]]] call _walk;
["CAS", ["NO_AIRBASE", [
    ["NO_POINT", 0, true], ["NO_AIRBASE", -1, 0], ["NEUTRAL", 8, false], ["LOW_TRUST", 7, 20],
    ["CIVILIANS", 5, false], ["BUSY", 9, false], ["NO_STOCK", -2, 1], ["PRIORITY", 6, 59], ["OK", -3, 0]
]]] call _walk;
["INTERCEPT", ["NO_AIRBASE", [
    ["NO_POINT", 0, true], ["NO_AIRBASE", -1, 0], ["BUSY", 9, false], ["NO_STOCK", -2, 1], ["PRIORITY", 6, 59], ["OK", -3, 0]
]]] call _walk;
["SQUAD", ["NO_RESERVE", [
    ["NO_POINT", 0, true], ["NO_RESERVE", -1, 0], ["NO_ROUTE", 2, true], ["BUSY", 9, false], ["NO_STOCK", -2, 1], ["PRIORITY", 6, 59], ["OK", -3, 0]
]]] call _walk;
["ARMOR", ["NO_HEAVY", [
    ["NO_POINT", 0, true], ["NO_HEAVY", -1, 0], ["NO_ROUTE", 2, true], ["BUSY", 9, false], ["NO_STOCK", -2, 1], ["PRIORITY", 6, 59], ["OK", -3, 0]
]]] call _walk;
`);
});

test('SQF-VM: each refusal rule has its own limits', () => {
 runSqf('decide-limits', `
private _ask = {
    params ["_key", "_index", "_value", ["_stock", 2], ["_extra", []]];
    private _ctx = ${ALL_OK};
    _ctx set [_index, _value];
    { _ctx set [_x select 0, _x select 1]; } forEach _extra;
    ([_key, [_key, 3, 1500, ""], _stock, 2000, 1500, _ctx] call A38_fnc_supportDecide) select 1
};
private _check = { params ["_label", "_got", "_want"]; if (_got != _want) then { [_label, _got, _want] call A38T_fail; }; };

// friends close to the point: 75/120 always, 150/250 for an unconfirmed target
{
    _x params ["_key", "_dist", "_confirmed", "_want"];
    ["danger", [_key, 3, _dist, 2, [[4, _confirmed]]] call _ask, _want] call _check;
} forEach [
    ["ARTY", 74, true, "DANGER_CLOSE"], ["ARTY", 75, true, "OK"], ["ARTY", 149, false, "DANGER_CLOSE"], ["ARTY", 150, false, "OK"],
    ["MLRS", 119, true, "DANGER_CLOSE"], ["MLRS", 120, true, "OK"], ["MLRS", 249, false, "DANGER_CLOSE"], ["MLRS", 250, false, "OK"],
    ["CAS", 10, false, "OK"], ["SQUAD", 10, false, "OK"]
];
// trust below 20 only stops strikes
{
    _x params ["_key", "_trust", "_want"];
    ["trust", [_key, 7, _trust] call _ask, _want] call _check;
} forEach [["ARTY", 19, "LOW_TRUST"], ["ARTY", 20, "OK"], ["MLRS", 0, "LOW_TRUST"], ["CAS", 19, "LOW_TRUST"], ["SQUAD", 0, "OK"], ["ARMOR", 0, "OK"], ["INTERCEPT", 0, "OK"]];
// neutrality stops strikes only
{ ["neutral", [_x select 0, 8, true] call _ask, _x select 1] call _check; } forEach [["ARTY", "NEUTRAL"], ["MLRS", "NEUTRAL"], ["CAS", "NEUTRAL"], ["SQUAD", "OK"], ["ARMOR", "OK"], ["INTERCEPT", "OK"]];
// range concerns shells, route concerns men and vehicles
{ ["range", [_x select 0, 1, false] call _ask, _x select 1] call _check; } forEach [["ARTY", "OUT_OF_RANGE"], ["MLRS", "OUT_OF_RANGE"], ["CAS", "OK"], ["SQUAD", "OK"]];
{ ["route", [_x select 0, 2, false] call _ask, _x select 1] call _check; } forEach [["SQUAD", "NO_ROUTE"], ["ARMOR", "NO_ROUTE"], ["ARTY", "OK"], ["INTERCEPT", "OK"]];
// civilians: a populated point with no confirmed target, not for an interceptor or a squad
{ ["civil", [_x select 0, 5, true] call _ask, _x select 1] call _check; } forEach [["ARTY", "CIVILIANS"], ["MLRS", "CIVILIANS"], ["CAS", "CIVILIANS"], ["INTERCEPT", "OK"], ["SQUAD", "OK"]];
["civil confirmed", ["ARTY", 5, true, 2, [[4, true]]] call _ask, "OK"] call _check;
// the last round stays with Perth at threat 60
["priority last", ["CAS", 6, 60, 1] call _ask, "PRIORITY"] call _check;
["priority spare", ["CAS", 6, 60, 2] call _ask, "OK"] call _check;
["priority quiet", ["CAS", 6, 59, 1] call _ask, "OK"] call _check;

// the wait is told only for an empty stock, in simulated seconds
private _r = ["ARTY", ["ARTY", 3, 1500, ""], 0, 2000, 1500, ${ALL_OK}] call A38_fnc_supportDecide;
if !(_r isEqualTo [false, "NO_STOCK", 500]) then { ["eta", _r] call A38T_fail; };
_r = ["ARTY", ["ARTY", 3, 1500, ""], 0, 1000, 1500, ${ALL_OK}] call A38_fnc_supportDecide;
if !(_r isEqualTo [false, "NO_STOCK", 0]) then { ["eta overdue", _r] call A38T_fail; };
_r = ["ARTY", ["ARTY", 3, 1500, ""], 1, 2000, 1500, ${ALL_OK}] call A38_fnc_supportDecide;
if !(_r isEqualTo [true, "OK", 0]) then { ["granted", _r] call A38T_fail; };
`);
});

test('SQF-VM: a report is valued by what was found', () => {
 runSqf('report-value', `
private _value = { (_this call A38_fnc_supportValue) select 0 };
{
    _x params ["_args", "_want"];
    private _got = _args call _value;
    if (_got != _want) then { [_args, _got, _want] call A38T_fail; };
} forEach [
    // base rates, no bonus for one man, full closeness, trust 50 is neutral
    [["INF", "INF", 1, 1, 50, false], 18],
    [["LOG", "LOG", 0, 1, 50, false], 22],
    [["ARM", "ARM", 0, 1, 50, false], 32],
    [["AIR", "AIR", 0, 1, 50, false], 30],
    [["ARTY", "ARTY", 0, 1, 50, false], 38],
    [["AD", "AD", 0, 1, 50, false], 42],
    // +3 for every 4 men, +5 for a vehicle, at most +18
    [["INF", "INF", 3, 1, 50, false], 18],
    [["INF", "INF", 4, 1, 50, false], 21],
    [["INF", "INF", 8, 1, 50, false], 24],
    [["INF", "INF", 100, 1, 50, false], 36],
    [["ARM", "ARM", 1, 1, 50, false], 37],
    [["ARM", "ARM", 3, 1, 50, false], 47],
    [["ARM", "ARM", 9, 1, 50, false], 50],
    // closeness scales 0.6..1 and stays inside its range
    [["ARM", "ARM", 0, 0, 50, false], 19],
    [["ARM", "ARM", 0, 0.5, 50, false], 26],
    [["ARM", "ARM", 0, 5, 50, false], 32],
    [["ARM", "ARM", 0, -5, 50, false], 19],
    // a wrong kind costs 40%, the pay rests on what was found. No stated kind means infantry:
    // enough for men, trucks and aircraft, not for armour, air defence and guns
    [["AD", "ARM", 0, 1, 50, false], 19],
    [["ARM", "AD", 0, 1, 50, false], 25],
    [["", "INF", 1, 1, 50, false], 18],
    [["", "LOG", 0, 1, 50, false], 22],
    [["", "AIR", 0, 1, 50, false], 30],
    [["", "ARM", 0, 1, 50, false], 19],
    [["", "AD", 0, 1, 50, false], 25],
    [["", "ARTY", 0, 1, 50, false], 23],
    // trust from 0.8 to 1.2
    [["ARM", "ARM", 0, 1, 0, false], 26],
    [["ARM", "ARM", 0, 1, 100, false], 38],
    // the result stays within 10..70
    [["AD", "AD", 10, 1, 100, false], 70],
    [["INF", "ARM", 0, 0, 0, false], 10],
    [["AD", "INF", 0, 0, 0, false], 10]
];
private _r = ["ARM", "ARM", 3, 1, 50, false] call A38_fnc_supportValue;
if ((_r select 1) != 1) then { ["reliability", _r] call A38T_fail; };
_r = ["AD", "ARM", 3, 0, 50, false] call A38_fnc_supportValue;
if (abs ((_r select 1) - 0.36) > 0.0001) then { ["reliability", _r] call A38T_fail; };
`);
});

test('SQF-VM: a duplicate or an empty report pays nothing, however good it looks', () => {
 runSqf('report-duplicate', `
{
    private _r = _x call A38_fnc_supportValue;
    if !(_r isEqualTo [0, 0]) then { [_x, _r] call A38T_fail; };
} forEach [
    ["ARM", "ARM", 5, 1, 100, true],
    ["AD", "AD", 10, 1, 100, true],
    ["", "INF", 12, 1, 50, true],
    ["ARM", "", 0, 0, 50, false],
    ["", "", 0, 0, 50, false]
];
`);
});

test('SQF-VM: the radio mode of a request reads a bare noun as what is asked for', () => {
 runSqf('parse-request', `
{
    _x params ["_line", "_want"];
    private _got = [_line, true] call A38_fnc_supportParse;
    if !(_got isEqualTo _want) then { [_line, _got, _want] call A38T_fail; };
} forEach [
    ["отделение ко мне", ["SQUAD", ""]],
    ["штурмовик сюда", ["CAS", ""]],
    ["артиллерию ко мне", ["ARTY", ""]],
    ["броня", ["ARMOR", ""]],
    ["броня по квадрату 054186", ["ARMOR", ""]],
    ["артиллерия", ["ARTY", ""]],
    ["штурмовик", ["CAS", ""]],
    ["рсзо по квадрату 054186", ["MLRS", ""]],
    ["перехватчик", ["INTERCEPT", ""]],
    ["подкрепление", ["SQUAD", ""]],
    ["по квадрату 054186 артиллерию", ["ARTY", ""]],
    ["вижу два танка, нужна артиллерия", ["ARTY", ""]],
    ["вышлите отделение ко мне", ["SQUAD", ""]],
    ["вижу два танка", ["REPORT", "ARM"]],
    ["отделение и броню ко мне", ["NONE", ""]],
    ["как дела", ["NONE", ""]],
    ["отделение ко мне?", ["NONE", ""]]
];
if !((["штурмовик сюда"] call A38_fnc_supportParse) isEqualTo ["REPORT", "AIR"]) then { "the report mode reads as before" call A38T_fail; };
`);
});

test('SQF-VM: free text gives one intent, or none', () => {
 runSqf('parse', `
{
    _x params ["_line", "_want"];
    private _got = [_line] call A38_fnc_supportParse;
    if !(_got isEqualTo _want) then { [_line, _got, _want] call A38T_fail; };
} forEach [
    ["вижу два танка у моста", ["REPORT", "ARM"]],
    ["наблюдаю пехоту на дороге", ["REPORT", "INF"]],
    ["заметил вертолёт над городом", ["REPORT", "AIR"]],
    ["обнаружил зенитку за холмом", ["REPORT", "AD"]],
    ["вижу батарею гаубиц", ["REPORT", "ARTY"]],
    ["колонна грузовиков на шоссе", ["REPORT", "LOG"]],
    ["пехота идёт по дороге", ["REPORT", "INF"]],
    ["авиация над базой", ["REPORT", "AIR"]],
    ["противник в лесу", ["REPORT", ""]],
    ["вижу танки и пехоту", ["REPORT", "ARM"]],

    ["нужна артиллерия по квадрату 054186", ["ARTY", ""]],
    ["прошу рсзо", ["MLRS", ""]],
    ["рсзо по квадрату 054186", ["MLRS", ""]],
    ["дайте штурмовик", ["CAS", ""]],
    ["запрашиваю перехватчик в сектор", ["INTERCEPT", ""]],
    ["перехватчик в сектор", ["INTERCEPT", ""]],
    ["вышлите отделение ко мне", ["SQUAD", ""]],
    ["нужна бронетехника", ["ARMOR", ""]],
    ["подкрепление к нам", ["SQUAD", ""]],
    ["удар артиллерией по колонне", ["ARTY", ""]],
    ["огонь по танкам", ["ARTY", ""]],
    ["дайте огонь по вражеским танкам", ["ARTY", ""]],
    ["вижу танки дайте артиллерию", ["ARTY", ""]],

    ["не вижу противника", ["NONE", ""]],
    ["не нужна артиллерия", ["NONE", ""]],
    ["отставить рсзо", ["NONE", ""]],
    ["где наша артиллерия?", ["NONE", ""]],
    ["дайте артиллерию и авиацию", ["NONE", ""]],
    ["нужна поддержка", ["NONE", ""]],
    ["привет штаб", ["NONE", ""]],
    ["", ["NONE", ""]]
];
`);
});

test('SQF-VM: the duty officer has a line for every reason and event of the support chain', () => {
 runSqf('lines', `
{
    private _event = _x;
    {
        private _text = [_event, _x, 3] call A38_fnc_supportLine;
        if (_text == "") then { ["silent", _event, _x] call A38T_fail; };
    } forEach ["SQUAD", "ARMOR", "ARTY", "MLRS", "CAS", "INTERCEPT"];
} forEach ["ACCEPT", "NO_POINT", "NO_RESERVE", "NO_HEAVY", "NO_SUPPLY", "NO_AIRBASE", "NEUTRAL", "LOW_TRUST", "OUT_OF_RANGE", "NO_ROUTE",
    "DANGER_CLOSE", "CIVILIANS", "BUSY", "NO_STOCK", "PRIORITY", "LINK", "SHOT", "SPLASH", "ONSTATION", "ARRIVED", "DONE"];
{
    private _event = _x;
    {
        if (([_event, _x, 1] call A38_fnc_supportLine) == "") then { ["silent", _event, _x] call A38T_fail; };
    } forEach ["INF", "ARM", "AIR", "AD", "ARTY", "LOG", ""];
} forEach ["REPORT_OK", "REPORT_NO", "REPORT_DUP", "REPORT_SENT"];
`);
});

// Engine mock -------------------------------------------------------------------------------------------------------
// SQF-VM has objects with variables but no groups, vision or world queries. The server functions are rewritten
// token by token so those commands become calls of the M_* mocks below; the SQF of the mission itself runs unchanged.
// This proves the flow of the code, not the behaviour of the game: no real AI, vision or spawning takes part.

const MOCK_VALUES = {isServer: 'true', isRemoteExecuted: 'false', isMultiplayer: 'false', worldSize: '40960',
 remoteExecutedOwner: '0', allPlayers: 'M_players', vehicles: 'M_vehicles', diag_tickTime: 'M_tick', forEachReversed: 'forEach', spawn: 'call', createHashMap: '[]', configFile: '"cfg"'};
const MOCK_UNARY = new Set(['getPosATL', 'getPosASL', 'eyePos', 'aimPos', 'effectiveCommander', 'getPlayerUID', 'isPlayer', 'group', 'vehicle', 'units', 'crew',
 'driver', 'side', 'finite', 'surfaceIsWater', 'mapGridPosition', 'terrainIntersectASL', 'lineIntersectsSurfaces', 'publicVariable', 'waypoints',
 'createVehicleCrew', 'fullCrew', 'createMarker', 'deleteMarker', 'createVehicle', 'deleteVehicle', 'deleteGroup', 'typeOf', 'unitIsUAV', 'owner', 'deleteWaypoint',
 'forceUnicode', 'getDir', 'getPos', 'selectRandom', 'isClass', 'getNumber', 'getText', 'createGroup', 'nearestTerrainObjects', 'objectParent', 'behaviour', 'expectedDestination', 'canMove']);
const MOCK_BINARY = new Set(['knowsAbout', 'findNearestEnemy', 'setFormation', 'forceFollowRoad', 'setConvoySeparation', 'getDir', 'getPos', 'nearEntities', 'nearRoads', 'findEmptyPosition', 'createUnit', 'moveInAny', 'addWaypoint', 'setWaypointType',
 'setBehaviour', 'setCombatMode', 'setSpeedMode', 'setMarkerType', 'setMarkerColor', 'setMarkerText', 'setDir', 'setSkill', 'reveal', 'joinSilent',
 'remoteExec', 'remoteExecCall', 'regexFind', 'isKindOf', 'param', 'sort', '>>']);

const MOCK_HASHES = new Set(['A38_EXT', 'A38_SUPPORT_COOLDOWN', 'A38_SUPPORT_SEEN', 'A38_SUPPORT_RATE', 'A38_SUPPORT_KINDS']);
const MOCK_HASH_CALLS = {getOrDefault: 'M_hashDefault', get: 'M_hashGet', set: 'M_hashSet', deleteAt: 'M_hashDelete'};

function mockRewrite(source) {
 let text = source;
 for (let previous = ''; text !== previous;) {
  previous = text;
  text = mockPass(previous);
 }
 return text;
}

function mockPass(source) {
 const toks = source.match(/"(?:[^"]|"")*"|\/\*[\s\S]*?\*\/|\/\/[^\n]*|#[^\n]*|[A-Za-z_]\w*|\d+\.?\d*(?:e[+-]?\d+)?|\s+|\|\||&&|==|!=|>=|<=|>>|./g)
  .filter(t => !/^(\/\*|\/\/|#)/.test(t) && !/^\s+$/.test(t))
  .map(t => (Object.hasOwn(MOCK_VALUES, t) ? MOCK_VALUES[t] : t));
 const closing = {'(': ')', '[': ']', '{': '}'};
 const opening = {')': '(', ']': '[', '}': '{'};
 const forward = i => {
  if (['format', 'count', 'toLower'].includes(toks[i])) return forward(i + 1);
  if (!closing[toks[i]]) return i;
  let depth = 0;
  for (let j = i; j < toks.length; j++) {
   if (toks[j] === toks[i]) depth++;
   else if (toks[j] === closing[toks[i]] && --depth === 0) return j;
  }
  throw new Error('unbalanced');
 };
 const back = i => {
  if (!opening[toks[i]]) return i;
  let depth = 0;
  for (let j = i; j >= 0; j--) {
   if (toks[j] === toks[i]) depth++;
   else if (toks[j] === opening[toks[i]] && --depth === 0) return j;
  }
  throw new Error('unbalanced');
 };
 const isOperandEnd = t => t !== undefined && (t === ')' || t === ']' || /^["\d_(]/.test(t));
 // SQF-VM has no working hashmap: the server tables are arrays of pairs here
 for (let i = toks.length - 1; i >= 0; i--) {
  if (MOCK_HASHES.has(toks[i]) && MOCK_HASH_CALLS[toks[i + 1]]) {
   const end = forward(i + 2);
   toks.splice(i, end - i + 1, `([${toks[i]}, ${toks.slice(i + 2, end + 1).join(' ')}] call ${MOCK_HASH_CALLS[toks[i + 1]]})`);
  } else if (toks[i] === 'keys' && MOCK_HASHES.has(toks[i + 1])) {
   toks.splice(i, 2, `(${toks[i + 1]} call M_keys)`);
  }
 }
 for (let i = toks.length - 1; i >= 0; i--) {
  if (MOCK_UNARY.has(toks[i]) && !(MOCK_BINARY.has(toks[i]) && isOperandEnd(toks[i - 1]))) {
   const end = forward(i + 1);
   const constant = {isClass: 'true', getNumber: '0', getText: '""'}[toks[i]];
   toks.splice(i, end - i + 1, constant || `(${toks.slice(i + 1, end + 1).join(' ')} call M_${toks[i]})`);
  }
 }
 for (let i = 0; i < toks.length; i++) {
  if (MOCK_BINARY.has(toks[i])) {
   const start = back(i - 1);
   const end = forward(i + 1);
   toks.splice(start, end - start + 1, `([${toks.slice(start, i).join(' ')}, ${toks.slice(i + 1, end + 1).join(' ')}] call M_${toks[i] === '>>' ? 'cfg' : toks[i]})`);
   i = start;
  }
 }
 return toks.join(' ');
}

const MOCK_ENGINE = String.raw`
M_tick = 1000;
M_players = [];
M_world = [];
M_said = [];
M_markers = [];
M_public = [];
M_messages = [];
M_blocked = false;
M_water = false;
M_roads = true;
M_hashAt = { params ["_hash", "_key"]; _hash findIf { (_x select 0) isEqualTo _key } };
M_hashDefault = {
    params ["_hash", "_query"];
    private _i = [_hash, _query select 0] call M_hashAt;
    if (_i < 0) then { _query select 1 } else { (_hash select _i) select 1 }
};
M_hashGet = { params ["_hash", "_key"]; (_hash select ([_hash, _key] call M_hashAt)) select 1 };
M_hashSet = {
    params ["_hash", "_pair"];
    private _i = [_hash, _pair select 0] call M_hashAt;
    if (_i < 0) then { _hash pushBack _pair; } else { (_hash select _i) set [1, _pair select 1]; };
};
M_hashDelete = {
    params ["_hash", "_key"];
    private _i = [_hash, _key] call M_hashAt;
    if (_i >= 0) then { _hash deleteAt _i; };
};
M_keys = { _this apply { _x select 0 } };
M_ext = { [A38_EXT, _this] call M_hashGet };
M_extSet = { [A38_EXT, _this] call M_hashSet; };
M_new = {
    params ["_class", "_pos", "_side", ["_kinds", []], ["_player", false]];
    private _o = _class createVehicle _pos;
    _o setVariable ["m_type", _class];
    _o setVariable ["m_side", _side];
    _o setVariable ["m_kinds", _kinds];
    _o setVariable ["m_player", _player];
    M_world pushBack _o;
    _o
};
M_getPosATL = { if (_this isEqualType []) then { _this } else { position _this } };
M_getPosASL = { position _this };
M_eyePos = { position _this };
M_aimPos = { position _this };
M_effectiveCommander = { _this };
M_getPlayerUID = { _this getVariable ["m_uid", ""] };
M_isPlayer = { _this getVariable ["m_player", false] };
// SQF-VM crashes on a variable of a group, so a group here is an object too
M_createGroup = { private _g = "Group" createVehicle [0, 0, 0]; _g setVariable ["m_side", _this select 0]; _g };
M_group = { if (isNull _this) exitWith { objNull }; _this getVariable ["m_group", _this] };
M_vehicle = { _this };
M_units = { private _g = _this; M_world select { (_x getVariable ["m_group", objNull]) isEqualTo _g } };
M_crew = { _this getVariable ["m_crew", []] };
M_driver = { (_this getVariable ["m_crew", []]) param [0, objNull] };
M_side = { if (isNull _this) exitWith { civilian }; _this getVariable ["m_side", civilian] };
M_finite = { true };
M_surfaceIsWater = { M_water };
M_mapGridPosition = { format ["%1%2", floor ((_this select 0) / 100), floor ((_this select 1) / 100)] };
M_terrainIntersectASL = { M_blocked };
M_lineIntersectsSurfaces = { [] };
M_publicVariable = { M_public pushBack _this; };
M_waypoints = { [] };
M_createVehicleCrew = {
    private _man = ["Crew", position _this, west, ["CAManBase"]] call M_new;
    _this setVariable ["m_crew", [_man]];
    private _g = [west] call M_createGroup;
    _man setVariable ["m_group", _g];
    _g
};
M_seats = 9;
M_fullCrew = { private _seat = []; for "_i" from 1 to M_seats do { _seat pushBack _i; }; _seat };
M_createMarker = { M_markers pushBack (_this select 0); _this select 0 };
M_deleteMarker = { M_markers = M_markers - [_this]; };
M_createVehicle = { [_this select 0, _this select 1, west, ["LandVehicle", "Car"]] call M_new };
M_deleteVehicle = { M_world = M_world - [_this]; };
M_deleteGroup = { };
M_typeOf = { _this getVariable ["m_type", ""] };
M_unitIsUAV = { true };
M_owner = { 0 };
M_deleteWaypoint = { };
M_forceUnicode = { };
M_getDir = { if (_this isEqualType []) then { 90 } else { _this getVariable ["m_dir", 0] } };
M_getPos = { params ["_from", "_shift"]; private _p = if (_from isEqualType []) then { _from } else { position _from }; [(_p select 0) + (_shift select 0), (_p select 1) + 1, 0] };
M_selectRandom = { _this select 0 };
M_nearEntities = {
    params ["_centre", "_query"];
    _query params ["_types", "_reach"];
    if (_types isEqualType "") then { _types = [_types]; };
    M_world select {
        private _o = _x;
        private _kinds = _o getVariable ["m_kinds", []];
        (_o distance2D _centre) <= _reach && {alive _o} && {(_types findIf { _x in _kinds }) >= 0}
    }
};
M_nearRoads = { params ["_centre"]; if (M_roads) then { [_centre] } else { [] } };
M_nearestTerrainObjects = { [] };
M_findEmptyPosition = { +(_this select 0) };
M_createUnit = {
    params ["_group", "_args"];
    private _man = [_args select 0, _args select 1, _group getVariable ["m_side", west], ["CAManBase"]] call M_new;
    _man setVariable ["m_group", _group];
    _man
};
M_moveInAny = { true };
M_addWaypoint = { (_this select 1) select 0 };
M_setWaypointType = { M_lastWaypoint = _this select 1; };
M_vehicles = [];
M_expectedDestination = { _this getVariable ["m_goal", [[0, 0, 0], "DoNotPlan", false]] };
M_canMove = { !(_this getVariable ["m_broken", false]) };
M_orders = [];
M_stance = "SAFE";
M_enemy = objNull;
M_behaviour = { M_stance };
M_findNearestEnemy = { M_enemy };
M_setFormation = { M_orders pushBack ["FORMATION", _this select 1]; };
M_forceFollowRoad = { M_orders pushBack ["ROAD", _this select 1]; };
M_setConvoySeparation = { M_orders pushBack ["SEPARATION", _this select 1]; };
M_setBehaviour = { M_orders pushBack ["BEHAVIOUR", _this select 1]; };
M_setCombatMode = { M_orders pushBack ["COMBAT", _this select 1]; };
M_setSpeedMode = { M_orders pushBack ["SPEED", _this select 1]; };
M_setMarkerType = { };
M_setMarkerColor = { };
M_setMarkerText = { M_lastMarkerText = _this select 1; };
M_setDir = { };
M_setSkill = { };
M_reveal = { M_revealed = (missionNamespace getVariable ["M_revealed", 0]) + 1; };
M_joinSilent = {
    params ["_men", "_group"];
    { _x setVariable ["m_group", _group]; } forEach _men;
};
M_remote = [];
M_remoteExec = { M_remote pushBack (_this select 0); M_messages pushBack ((_this select 0) select 0); };
M_getMarkerPos = { [5000, 18000, 0] };
M_leader = { _this };
M_local = { !(_this getVariable ["m_remote", false]) };
M_objectParent = { _this getVariable ["m_ride", objNull] };
M_captive = { false };
M_nearestObjects = { [] };
M_setName = { (_this select 0) setVariable ["m_name", (_this select 1) select 0]; };
M_noop = { };
M_remoteExecCall = { M_messages pushBack ((_this select 0) select 0); };
M_regexFind = { [] };
M_knowsAbout = { 0 };
M_param = { params ["_list", "_query"]; if ((_query select 0) < count _list) then { _list select (_query select 0) } else { _query select 1 } };
M_cfg = { "cfg" };
// SQF-VM does not order arrays of arrays
M_sort = {
    params ["_list"];
    private _key = { if (_this isEqualType []) then { _this select 0 } else { _this } };
    for "_i" from 1 to (count _list - 1) do {
        for "_j" from _i to 1 step -1 do {
            private _a = _list select (_j - 1);
            private _b = _list select _j;
            if ((_a call _key) > (_b call _key)) then { _list set [_j - 1, _b]; _list set [_j, _a]; };
        };
    };
};
M_isKindOf = { (_this select 1) in ((_this select 0) getVariable ["m_kinds", []]) };

A38_fnc_log = { };
A38_fnc_radioSay = { M_said pushBack (_this select 2); };
A38_fnc_sofRadioKit = { [(_this select 0) getVariable ["m_radio", true], false] };
A38_fnc_sofWorldDisposition = { ["Город", "", M_townTrust] };
A38_fnc_sofWorldTrust = { M_townChange = (missionNamespace getVariable ["M_townChange", 0]) + (_this select 2); };
A38_fnc_supportFire = { M_fired = _this; };
A38_fnc_sofWorldSpawn = {
    params ["_kind", "_coalition", "_centre", "_heading", "_class"];
    if (!M_airFree) exitWith { [objNull, objNull] };
    private _jet = [_class, [(_centre select 0) + M_jetGap, _centre select 1, 300], west, ["Air"]] call M_new;
    private _g = [west] call M_createGroup;
    private _pilot = ["Pilot", position _jet, west, ["CAManBase"]] call M_new;
    _pilot setVariable ["m_group", _g];
    _jet setVariable ["m_crew", [_pilot]];
    A38_WORLD_ASSETS pushBack [_kind, _jet, _g, [_pilot], M_tick, M_tick + 280, _centre];
    [_jet, _g]
};
BIS_fnc_getParamValue = { _this select 1 };
BIS_fnc_allTurrets = { [] };
`;

const MOCK_FILES = ['supportInit', 'supportTick', 'supportLink', 'supportPoint', 'supportTrust', 'supportReport', 'supportRequest', 'supportLook',
 'supportGround', 'supportAir', 'walletAdd', 'walletGet', 'walletPublish'];
const MOCK_PURE = ['supportCaps', 'supportDecide', 'supportValue', 'supportParse', 'supportLine', 'supportBearing', 'supportFront', 'supportReact', 'shopCategory', 'campaignBuild'];

// The scene handlers on the same mock: these words stay out of the rewriting of the support files.
const SCENE_UNARY = ['getMarkerPos', 'leader', 'local', 'objectParent', 'captive', 'nearestObjects'];
const SCENE_BINARY = ['setName', 'allowFleeing', 'disableAI', 'enableAI', 'setUnitPos', 'setPosATL', 'allowDamage'];
const SCENE_HASHES = ['_scene', '_cfg', 'A38_SOF_OBJECTS'];
const SCENE_NOOPS = ['allowFleeing', 'disableAI', 'enableAI', 'setUnitPos', 'setPosATL', 'allowDamage'].map(name => `M_${name} = M_noop;`).join('\n');

function runMock(label, body, scenes = []) {
 const files = functionFiles();
 const clean = name => fs.readFileSync(files.get(name), 'utf8').split(/\r?\n/).filter(l => !/^\s*#include/.test(l)).join('\n');
 // SQF-VM takes no public flag on an object variable.
 const noPublic = text => text.replace(/setVariable \[("[^"]+"), ([^,\]]+), true\]/g, 'setVariable [$1, $2]');
 const rewriteScene = name => {
  // Only what this call adds goes away again: a word may belong to both lists.
  const added = [[MOCK_UNARY, SCENE_UNARY], [MOCK_BINARY, SCENE_BINARY], [MOCK_HASHES, SCENE_HASHES]].map(([set, words]) => [set, [...words].filter(w => !set.has(w))]);
  for (const [set, words] of added) words.forEach(w => set.add(w));
  try { return mockRewrite(noPublic(fs.readFileSync(files.get(name), 'utf8'))); }
  finally { for (const [set, words] of added) words.forEach(w => set.delete(w)); }
 };
 const defs = [...MOCK_PURE.map(name => `A38_fnc_${name} = {\n${clean(name)}\n};`),
  ...MOCK_FILES.map(name => `A38_fnc_${name} = {\n${mockRewrite(noPublic(fs.readFileSync(files.get(name), 'utf8')))}\n};`),
  ...scenes.map(name => `A38_fnc_${name} = {\n${rewriteScene(name)}\n};`), SCENE_NOOPS].join('\n');
 const script = `${read('a38_macros.hpp')}\n${MOCK_ENGINE}\n${defs}\nA38T_fail = { diag_log format ["A38FAIL %1", _this]; };
private _p = ${startLiteral()};
_p params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
A38_SECTORS = _sectors; A38_FORMATIONS = _forms; A38_COMMANDS = _commands; A38_POLITICS = _politics; A38_STORY = _story;
A38_NOW = 0; A38_TIMESCALE = 4; A38_ORIGIN = "US"; A38_SKILL = 0.5; A38_WALLETS = []; A38_START_FUNDS = 0;
A38_EXT = [];
["SOF_ACT", [3, 0, 0, 0, 0, [], 0, "GUR", [], [], false, 0]] call M_extSet;
A38_RADIO_PUBLIC = [["W_PERTH", 79.4, 6200, [5445, 18695, 0], 0, "Перт"], ["W_LEONORA", 85.3, 4200, [9596, 21421, 0], 0, "Леонора"]];
A38_WORLD_AIR = [["B_Plane_Fighter_01_F", "B_Plane_CAS_01_dynamicLoadout_F"], []];
A38_WORLD_FIGHTERS = [["B_Plane_Fighter_01_F"], []];
A38_WORLD_STRIKERS = [["B_Plane_CAS_01_dynamicLoadout_F"], []];
A38_WORLD_ASSETS = [];
A38_POOLS = ["US", "AUS", "USMC", "UK", "FR", "CA", "UA"] apply { [_x, 0, "f", ["man"], ["car"], ["ifv"], ["tank"], [], [], ["truck"], false] };
M_townTrust = 0;
M_airFree = true;
M_jetGap = 3000;
M_sector = { params ["_id"]; A38_SECTORS select (A38_SECTORS findIf { (_x select S_ID) == _id }) };
[] call A38_fnc_supportInit;
private _me = ["Sniper", [9600, 21400, 0], west, ["CAManBase"], true] call M_new;
_me setVariable ["m_uid", "U1"];
private _myGroup = [west] call M_createGroup;
_me setVariable ["m_group", _myGroup];
M_players = [_me];
private _wallet = { (A38_WALLETS select (A38_WALLETS findIf { (_x select 0) == "U1" })) select 1 };
private _lastSaid = { M_said select (count M_said - 1) };
private _row = { params ["_key"]; private _l = ("SUPPORT" call M_ext) select 0; _l select (_l findIf { (_x select 0) == _key }) };
${body}
diag_log "A38DONE";
`;
 const file = path.join(os.tmpdir(), `a38-support-mock-${label}-${process.pid}.sqf`);
 fs.writeFileSync(file, script, 'utf8');
 try {
  const r = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', file], {cwd: root, encoding: 'utf8', windowsHide: true, timeout: 240000, maxBuffer: 64 * 1024 * 1024});
  const out = (r.stdout || '') + (r.stderr || '');
  assert.equal(r.status, 0, `${label}: exit ${r.status}\n${out.slice(-4000)}`);
  assert.doesNotMatch(out, /\[(ERR|FAT)\]/, `${label}:\n${out.slice(-6000)}`);
  const fails = out.split(/\r?\n/).filter(l => l.includes('A38FAIL'));
  assert.deepEqual(fails, [], `${label} assertions failed`);
  assert.match(out, /A38DONE/, `${label} did not finish`);
  return out;
 } finally {
  fs.rmSync(file, {force: true});
 }
}

test('mock: the ledger fills, spends, regenerates by the time scale and follows the stage', () => {
 runMock('ledger', `
[] call A38_fnc_supportTick;
if (((["ARTY"] call _row) select 1) != 2) then { ["stage 3 ARTY", ["ARTY"] call _row] call A38T_fail; };
if (((["MLRS"] call _row) select 1) != 1) then { ["stage 3 MLRS", ["MLRS"] call _row] call A38T_fail; };
if (count A38_SUPPORT_PUBLIC != 6 || {!("A38_SUPPORT_PUBLIC" in M_public)} || {!("A38_SUPPORT_TARGETS" in M_public)}) then { ["published", A38_SUPPORT_PUBLIC] call A38T_fail; };

// the next stock point comes after regenSec of real time, regen * scale of campaign time
private _r = ["ARTY"] call _row;
_r set [1, 0];
[] call A38_fnc_supportTick;
private _due = 1500 * A38_TIMESCALE;
if ((_r select 2) != _due) then { ["nextAt", _r] call A38T_fail; };
A38_NOW = _due - 1;
[] call A38_fnc_supportTick;
if ((_r select 1) != 0) then { ["too early", _r] call A38T_fail; };
M_tick = M_tick + 16;
[] call A38_fnc_supportTick;
private _public = A38_SUPPORT_PUBLIC select (A38_SUPPORT_PUBLIC findIf { (_x select 0) == "ARTY" });
if !(_public isEqualTo ["ARTY", 0, 2, 1, ""]) then { ["real seconds to wait", _public] call A38T_fail; };
A38_NOW = _due;
[] call A38_fnc_supportTick;
if ((_r select 1) != 1 || {(_r select 2) != _due + 1500 * A38_TIMESCALE}) then { ["one point back, the next counted", _r] call A38T_fail; };
A38_NOW = _due + 1500 * A38_TIMESCALE;
[] call A38_fnc_supportTick;
if ((_r select 1) != 2 || {(_r select 2) != 0}) then { ["full stock", _r] call A38T_fail; };

// max falls with the stage, stock follows; a raised max waits for its regeneration
("SOF_ACT" call M_ext) set [0, 1];
[] call A38_fnc_supportTick;
if ((_r select 1) != 1) then { ["stock above max", _r] call A38T_fail; };
("SOF_ACT" call M_ext) set [0, 3];
[] call A38_fnc_supportTick;
if ((_r select 1) != 1 || {(_r select 2) <= A38_NOW}) then { ["rises by regeneration, not at once", _r] call A38T_fail; };
`);
});

test('mock: a saved ledger is checked on load', () => {
 runMock('init', `
["SUPPORT", [[["ARTY", 2, 500], ["BOGUS", 1, 0], ["CAS", "x", 0], "junk", ["ARTY", 9, 9]], [["U9", 150], ["", 10], ["U8", "x"], 5, ["U7", 60]]]] call M_extSet;
[] call A38_fnc_supportInit;
private _s = "SUPPORT" call M_ext;
if !((_s select 0) isEqualTo [["ARTY", 2, 500]]) then { ["ledger", _s select 0] call A38T_fail; };
if !((_s select 1) isEqualTo [["U9", 100], ["U7", 60]]) then { ["trust", _s select 1] call A38T_fail; };
["SUPPORT", "garbage"] call M_extSet;
[] call A38_fnc_supportInit;
if !(("SUPPORT" call M_ext) isEqualTo [[], [], [], []]) then { "not an array" call A38T_fail; };
if (((["U1", 0] call A38_fnc_supportTrust) != 50) || {count (("SUPPORT" call M_ext) select 1) != 0}) then { "a read creates no row" call A38T_fail; };
if ((["U1", -6] call A38_fnc_supportTrust) != 44) then { "trust down" call A38T_fail; };
if ((["U1", -600] call A38_fnc_supportTrust) != 0) then { "floor" call A38T_fail; };
if ((["U1", 600] call A38_fnc_supportTrust) != 100) then { "ceiling" call A38T_fail; };
`);
});

test('mock: a report is checked against a snapshot, paid once, answered later', () => {
 runMock('report', `
private _tank = ["Tank", [9700, 21500, 0], east, ["Tank", "LandVehicle"]] call M_new;
private _trust = { ["U1", 0] call A38_fnc_supportTrust };
[_me, "ARM", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportReport;
if (count A38_SUPPORT_QUEUE != 1) then { "not queued" call A38T_fail; };
[_me, "ARM", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportReport;
if (count A38_SUPPORT_QUEUE != 1) then { "20 s pause" call A38T_fail; };
[] call A38_fnc_supportTick;
if (count M_said != 1 || {(call _lastSaid) == ""}) then { ["sent", M_said] call A38T_fail; };
if (count A38_WALLETS != 0) then { "paid before the answer" call A38T_fail; };
// the snapshot stands even if the target leaves
M_world = M_world - [_tank];
M_tick = M_tick + 44;
[] call A38_fnc_supportTick;
if (count A38_WALLETS != 0) then { "answered before 45 s" call A38T_fail; };
M_tick = M_tick + 62;
[] call A38_fnc_supportTick;
if ((call _wallet) != 37) then { ["credits", call _wallet] call A38T_fail; };
if ((call _trust) != 54) then { ["trust", call _trust] call A38T_fail; };
if (count A38_SUPPORT_TARGETS != 1 || {count M_markers != 1}) then { ["target", A38_SUPPORT_TARGETS, M_markers] call A38T_fail; };
(A38_SUPPORT_TARGETS select 0) params ["_id", "_kind", "_pos", "_until"];
if (_kind != "ARM" || {_until != 600 * A38_TIMESCALE} || {(_pos distance2D [9700, 21500, 0]) > 1}) then { ["target row", A38_SUPPORT_TARGETS] call A38T_fail; };
if (((["W_LEONORA"] call M_sector) select S_INTEL) select SIDE_W < 70) then { "intel" call A38T_fail; };

// the same target again: nothing changes and headquarters says so
M_world pushBack _tank;
M_said = [];
M_tick = M_tick + 21;
[_me, "ARM", [9700, 21500, 0], "", "RADIO"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
M_tick = M_tick + 106;
[] call A38_fnc_supportTick;
if ((call _wallet) != 37 || {(call _trust) != 54} || {count A38_SUPPORT_TARGETS != 1}) then { ["duplicate changed something", call _wallet, call _trust, A38_SUPPORT_TARGETS] call A38T_fail; };
if !((call _lastSaid) in ["Эта цель у нас уже есть. Новых данных нет.", "Уже знаем, другой пост передал раньше."]) then { ["duplicate line", M_said] call A38T_fail; };
M_world = M_world - [_tank];

// an empty point costs trust; a report with no point costs nothing
M_tick = M_tick + 21;
[_me, "INF", [11000, 21500, 0], "", "TABLET"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
M_tick = M_tick + 106;
[] call A38_fnc_supportTick;
if ((call _trust) != 48 || {(call _wallet) != 37}) then { ["false report", call _trust] call A38T_fail; };
M_tick = M_tick + 21;
[_me, "INF", [], "", "TABLET"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
if ((call _trust) != 48 || {count A38_SUPPORT_QUEUE != 0}) then { ["no point", call _trust, A38_SUPPORT_QUEUE] call A38T_fail; };

// a target out of sight is not confirmed; a record lapses with its marker
private _hidden = ["Truck", [9800, 21400, 0], east, ["Car", "LandVehicle"]] call M_new;
M_blocked = true;
M_tick = M_tick + 21;
[_me, "LOG", [9800, 21400, 0], "", "TABLET"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
M_tick = M_tick + 106;
[] call A38_fnc_supportTick;
if ((call _trust) != 42) then { ["hidden target", call _trust] call A38T_fail; };
M_blocked = false;
A38_NOW = 600 * A38_TIMESCALE;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_TARGETS != 0 || {count M_markers != 0}) then { ["expiry", A38_SUPPORT_TARGETS, M_markers] call A38T_fail; };
`);
});

test('mock: a load keeps the report registry: a known target is not paid twice, the limit stays', () => {
 runMock('registry', `
private _tank = ["Tank", [9700, 21500, 0], east, ["Tank", "LandVehicle"]] call M_new;
_tank setVariable ["A38_fid", "E-7"];
[_me, "ARM", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
M_tick = M_tick + 106;
[] call A38_fnc_supportTick;
private _paid = call _wallet;
private _store = "SUPPORT" call M_ext;
if !((_store select 2) isEqualTo [["F:E-7", 900 * A38_TIMESCALE]]) then { ["saved target", _store select 2] call A38T_fail; };
if !((_store select 3) isEqualTo [["U1", [0]]]) then { ["saved limit", _store select 3] call A38T_fail; };

["SUPPORT", +_store] call M_extSet;
[] call A38_fnc_supportInit;
M_tick = M_tick + 21;
M_said = [];
[_me, "ARM", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
M_tick = M_tick + 106;
[] call A38_fnc_supportTick;
if ((call _wallet) != _paid) then { ["the load paid for the same target again", call _wallet] call A38T_fail; };
if !((call _lastSaid) in ["Эта цель у нас уже есть. Новых данных нет.", "Уже знаем, другой пост передал раньше."]) then { ["duplicate after a load", M_said] call A38T_fail; };

// what ran out stays behind, and so does what is not a saved record
A38_NOW = 900 * A38_TIMESCALE + 1;
[] call A38_fnc_supportInit;
if !((("SUPPORT" call M_ext) select [2, 2]) isEqualTo [[], []]) then { ["stale rows", "SUPPORT" call M_ext] call A38T_fail; };
["SUPPORT", [[], [], [["R:5", 1e6], ["F:X", "x"], "junk", ["F:Y", 1e6]], [["U1", "x"], ["U2", [1e6, "y"]], 7]]] call M_extSet;
[] call A38_fnc_supportInit;
if !((("SUPPORT" call M_ext) select [2, 2]) isEqualTo [[["F:Y", 1e6]], [["U2", [1e6]]]]) then { ["bad rows", "SUPPORT" call M_ext] call A38T_fail; };
`);
});

test('mock: a grid that cannot be read is refused, it never turns into the look or the mark', () => {
 runMock('bad-grid', `
private _src = { params ["_text", "_point", "_via"]; ([_me, _text, _point, _via] call A38_fnc_supportPoint) select 1 };
[_me, [9700, 21500, 0], 45, objNull] call A38_fnc_supportLook;
{
    _x params ["_text", "_via"];
    if (([_text, [100, 100], _via] call _src) != "BAD_GRID") then { ["not refused", _text, _via] call A38T_fail; };
} forEach [["05418", "TABLET"], ["0541867", "RADIO"], ["054 18", "RADIO"], ["в квадрате у дороги", "RADIO"], ["по координатам", "RADIO"], ["абв", "TABLET"]];
if ((["2 танка, 1500 метров", [], "RADIO"] call _src) != "LOOK") then { "a count and a distance are not a grid" call A38T_fail; };
if ((["абв", [100, 100], "RADIO"] call _src) != "MAP") then { "the words of the radio are free" call A38T_fail; };
if ((["у перта", [], "TABLET"] call _src) != "SECTOR") then { "a sector in the field" call A38T_fail; };
if (([" ", [100, 100], "TABLET"] call _src) != "MAP") then { "an empty field is no grid" call A38T_fail; };

[_me, "ARTY", [], "05418", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (!isNil "M_fired") then { "shells went to the look" call A38T_fail; };
if ("Q:U1" in (A38_SUPPORT_COOLDOWN call M_keys)) then { "a typing mistake costs no pause" call A38T_fail; };
private _line = call _lastSaid;
if (_line find "шесть цифр" < 0) then { ["the answer names the mistake", _line] call A38T_fail; };

private _plane = ["Plane", [9650, 21600, 300], east, ["Air"]] call M_new;
[_me, "AIR", [], "05418", "TABLET"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_QUEUE != 0) then { ["a bad grid fell through to the sector of view", A38_SUPPORT_QUEUE] call A38T_fail; };
if ("R:U1" in (A38_SUPPORT_COOLDOWN call M_keys)) then { "a typing mistake costs no pause" call A38T_fail; };
`);
});

test('mock: a report on aircraft needs no point: headquarters looks all around the player', () => {
 runMock('air-around', `
private _helo = ["Heli", [12600, 21500, 300], east, ["Air"]] call M_new;
[_me, "", [], "вижу самолёт противника", "RADIO"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
private _row = A38_SUPPORT_QUEUE select 0;
if ((_row select 5) != "AIR") then { ["the aircraft 3 km away was not found", _row] call A38T_fail; };
if ((_row select 7) != 1) then { ["no point to miss, full closeness", _row] call A38T_fail; };
`);
});

test('mock: up to 1 km a side of the world is enough, the kind is optional', () => {
 runMock('report-direct', `
private _trust = { ["U1", 0] call A38_fnc_supportTrust };
private _man = ["Man", [10300, 21400, 0], east, ["CAManBase"]] call M_new;
// every bearing is 90 in the mock: the man is to the east
[_me, "", [], "восток", "RADIO"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
private _row = A38_SUPPORT_QUEUE select 0;
if ((_row select 5) != "INF" || {(_row select 7) != 1} || {(_row select 10) != "DIRECT"}) then { ["east", _row] call A38T_fail; };
A38_SUPPORT_QUEUE = [];
M_world = M_world - [_man];

// the wrong side: nothing was found, the usual penalty
private _other = ["Man", [10000, 21400, 0], east, ["CAManBase"]] call M_new;
M_tick = M_tick + 21;
[_me, "", [], "на западе пехота", "RADIO"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
if (((A38_SUPPORT_QUEUE select 0) select 5) != "") then { ["west matched", A38_SUPPORT_QUEUE] call A38T_fail; };
A38_SUPPORT_QUEUE = [];
M_world = M_world - [_other];

// further than a kilometre: no penalty and a hint about coordinates
private _far = ["Man", [11500, 21400, 0], east, ["CAManBase"]] call M_new;
M_tick = M_tick + 21;
M_said = [];
private _before = call _trust;
[_me, "", [], "восток", "RADIO"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_QUEUE != 0) then { ["far contact queued", A38_SUPPORT_QUEUE] call A38T_fail; };
if ((call _trust) != _before) then { "far contact cost trust" call A38T_fail; };
if ((((call _lastSaid) find "координат") < 0)) then { ["no hint", M_said] call A38T_fail; };
`);
});

test('mock: coordinates may be 5 figures off on each axis, and unnamed armour pays less and draws a remark', () => {
 runMock('report-grid', `
M_regexFind = { [[["", 0], ["100", 1], ["214", 2]]] };
// the cell of 100 214 has its centre at 10050 21450
private _tank = ["Tank", [10500, 21900, 0], east, ["Tank", "LandVehicle"]] call M_new;
[_me, "", [], "100 214", "RADIO"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
private _row = A38_SUPPORT_QUEUE select 0;
if ((_row select 5) != "ARM" || {(_row select 10) != "GRID"} || {(_row select 7) != 1}) then { ["within 5 figures", _row] call A38T_fail; };
A38_SUPPORT_QUEUE = [];
M_world = M_world - [_tank];

private _out = ["Tank", [10700, 21450, 0], east, ["Tank", "LandVehicle"]] call M_new;
M_tick = M_tick + 21;
A38_fnc_supportReact = { "" };
[_me, "ARM", [], "танк 100 214", "RADIO"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
if (((A38_SUPPORT_QUEUE select 0) select 5) != "") then { ["6 figures off was found", A38_SUPPORT_QUEUE] call A38T_fail; };
`);
});

test('mock: confirmed coordinates may bring help that takes nothing from the player, a side of the world never does', () => {
 runMock('report-react', `
private _man = ["Man", [10300, 21400, 0], east, ["CAManBase"]] call M_new;
A38_fnc_supportReact = { M_reacted = M_reacted + 1; "LIGHT" };
M_reacted = 0;
[_me, "", [], "восток", "RADIO"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
M_tick = M_tick + 106;
[] call A38_fnc_supportTick;
if (M_reacted != 0) then { "a side of the world drew a reaction" call A38T_fail; };

M_regexFind = { [[["", 0], ["100", 1], ["214", 2]]] };
private _tank = ["Tank", [10100, 21500, 0], east, ["Tank", "LandVehicle"]] call M_new;
M_tick = M_tick + 21;
M_said = [];
["SOF_ACT", [3, 0, 0, 0, 0, [], 0, "FREE", [], [], false, 0]] call M_extSet;
[_me, "ARM", [], "танк 100 214", "RADIO"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
M_tick = M_tick + 106;
[] call A38_fnc_supportTick;
if (M_reacted != 1) then { "no reaction to coordinates" call A38T_fail; };
if (count A38_SUPPORT_GROUND != 1 || {((A38_SUPPORT_GROUND select 0) select 0) != "HQ"}) then { ["element", A38_SUPPORT_GROUND] call A38T_fail; };
if (M_said findIf { (_x find "отряд") >= 0 } < 0) then { ["not told", M_said] call A38T_fail; };

// four minutes between two reactions
private _second = ["Tank", [10000, 21500, 0], east, ["Tank", "LandVehicle"]] call M_new;
M_tick = M_tick + 21;
[_me, "ARM", [], "танк 100 214", "RADIO"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
M_tick = M_tick + 106;
[] call A38_fnc_supportTick;
if (M_reacted != 1) then { "two reactions in a row" call A38T_fail; };

// the player's own request is not refused because of the element of headquarters
M_tick = M_tick + 31;
M_said = [];
[_me, "SQUAD", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_GROUND != 2) then { ["own squad refused", M_said] call A38T_fail; };
`);
});

test('SQF-VM: a side of the world is read in every usual form', () => {
 runSqf('bearing', `
{
    _x params ["_text", "_want"];
    private _got = [_text] call A38_fnc_supportBearing;
    if (_got != _want) then { [_text, _got, _want] call A38T_fail; };
} forEach [
    // Capitals are checked on the engine: SQF-VM keeps a string as bytes (tests/australia2038-act1-native.sqf, DIRECT_CAPITALS).
    ["юг", 180], ["на юге", 180], ["южнее", 180], ["с севера", 0], ["восток", 90], ["на востоке пехота", 90], ["запад", 270],
    ["юго-восток", 135], ["юговосток", 135], ["юго восток", 135], ["на юго-востоке", 135], ["юго-запад", 225], ["северо-восток", 45], ["северозапад", 315], ["северо запад", 315],
    ["вижу пехоту, юго-восток", 135], ["танк, северо-западнее", 315], ["вижу самолёт", -1], ["011 122", -1], ["", -1], ["в городе", -1]
];
`);
});

test('SQF-VM: the chances of headquarters follow the front and what it has', () => {
 runSqf('react', `
private _at = { (_this call A38_fnc_supportReact) };
{
    _x params ["_args", "_want"];
    private _got = _args call _at;
    if (_got != _want) then { [_args, _got, _want] call A38T_fail; };
} forEach [
    // at a front of 1: 1/6 aircraft, 1/5 helicopter, 1/3 men, the rest nothing
    [[0.10, 1, true, true, true], "CAS"],
    [[0.20, 1, true, true, true], "HELI"],
    [[0.40, 1, true, true, true], "LIGHT"],
    [[0.65, 1, true, true, true], "HEAVY"],
    [[0.75, 1, true, true, true], ""],
    // no armour: all men go light; no aircraft: only men
    [[0.65, 1, true, true, false], "LIGHT"],
    [[0.10, 1, false, true, true], "LIGHT"],
    [[0.40, 1, false, true, true], ""],
    // a bad front gives less, a good one more, and there is always a chance of nothing
    [[0.10, 0.4, true, true, true], "HELI"],
    [[0.50, 0.4, true, true, true], ""],
    [[0.72, 1.4, true, true, true], "HEAVY"],
    [[0.91, 1.4, true, true, true], ""],
    [[0.10, 1, false, false, false], ""]
];
if ((abs (([1, 1, 60, 0, 6, 0] call A38_fnc_supportFront) - 1)) > 0.001) then { "neutral front" call A38T_fail; };
if ((abs (([2, 5, 80, 0, 6, 0] call A38_fnc_supportFront) - 1.3)) > 0.001) then { "good front" call A38T_fail; };
if ((abs (([1, 1, 40, 80, 2, 2] call A38_fnc_supportFront) - 0.4)) > 0.001) then { "bad front" call A38T_fail; };
`);
});

test('mock: no more than four confirmed reports in ten minutes', () => {
 runMock('report-limit', `
for "_i" from 1 to 5 do {
    private _man = ["Man", [9700 + 100 * _i, 21500, 0], east, ["CAManBase"]] call M_new;
    private _g = [east] call M_createGroup;
    _man setVariable ["m_group", _g];
    M_tick = M_tick + 21;
    [_me, "INF", [9700 + 100 * _i, 21500, 0], "", "TABLET"] call A38_fnc_supportReport;
    [] call A38_fnc_supportTick;
    M_tick = M_tick + 106;
    [] call A38_fnc_supportTick;
    M_tick = M_tick - 106;
};
if (count A38_SUPPORT_TARGETS != 4) then { ["limit", count A38_SUPPORT_TARGETS, M_said] call A38T_fail; };
`);
});

test('mock: no link means no report and no spent pause; a radio operator delays the answer', () => {
 runMock('link', `
_me setVariable ["m_radio", false];
[_me, "ARM", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_QUEUE != 0 || {count M_said != 1}) then { ["no radio", A38_SUPPORT_QUEUE, M_said] call A38T_fail; };
if ("R:U1" in (A38_SUPPORT_COOLDOWN call M_keys)) then { "the pause survived a lost link" call A38T_fail; };
_me setVariable ["m_radio", true];
M_said = [];
A38_RADIO_PUBLIC = [];
[_me, "SQUAD", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (count M_said != 1 || {count A38_SUPPORT_GROUND != 0}) then { ["no relay", M_said] call A38T_fail; };
private _r = [_me] call A38_fnc_supportLink;
if !(_r isEqualTo [false, 1]) then { ["link", _r] call A38T_fail; };
A38_BUILT_PUBLIC = [["S1", "COMMS", [9600, 28000, 0]]];
_r = [_me] call A38_fnc_supportLink;
if !(_r isEqualTo [true, 1]) then { ["comms site", _r] call A38T_fail; };
A38_BUILT_PUBLIC = [["S1", "COMMS", [9600, 30000, 0]], ["S2", "BASE", [9600, 21400, 0]]];
_r = [_me] call A38_fnc_supportLink;
if !(_r isEqualTo [false, 1]) then { ["comms too far", _r] call A38T_fail; };
private _op = ["Radioman", [9610, 21400, 0], west, ["CAManBase"]] call M_new;
_op setVariable ["m_group", _myGroup];
_op setVariable ["A38_sofRole", "Радист"];
_r = [_me] call A38_fnc_supportLink;
if !(_r isEqualTo [true, 1.4]) then { ["radio operator", _r] call A38T_fail; };
M_tick = M_tick + 21;
[_me, "ARM", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportReport;
[] call A38_fnc_supportTick;
private _due = (A38_SUPPORT_QUEUE select 0) select 1;
if (count A38_SUPPORT_QUEUE != 1 || {_due < M_tick + 45 * 1.4} || {_due > M_tick + 105 * 1.4}) then { ["slower answer", A38_SUPPORT_QUEUE] call A38T_fail; };
_op setVariable ["A38_sofRole", "Медик"];
_r = [_me] call A38_fnc_supportLink;
if !(_r isEqualTo [false, 1]) then { ["not a radio operator", _r] call A38T_fail; };
`);
});

test('mock: a salvo spends stock only when it starts and hits two virtual formations on a later pass', () => {
 runMock('fire', `
[] call A38_fnc_supportTick;
private _f = A38_FORMATIONS select { (_x select F_SIDE) == SIDE_E };
private _near = [_f select 0, _f select 1, _f select 2];
{ _x set [F_POS, [9900 + 100 * _forEachIndex, 21700, 0]]; _x set [F_STR, 100]; } forEach _near;

// an empty stock: nothing fires and the request is gone
(["ARTY"] call _row) set [1, 0];
(["ARTY"] call _row) set [2, 1e9];
[_me, "ARTY", [9900, 21700, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (!isNil "M_fired") then { "fired with no stock" call A38T_fail; };
if (count A38_SUPPORT_QUEUE != 0) then { ["queue after a refusal", A38_SUPPORT_QUEUE] call A38T_fail; };

(["ARTY"] call _row) set [1, 2];
(["ARTY"] call _row) set [2, 0];
M_tick = M_tick + 31;
[_me, "ARTY", [9900, 21700, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (isNil "M_fired") then { ["no salvo", M_said] call A38T_fail; };
if (((["ARTY"] call _row) select 1) != 1 || {((["ARTY"] call _row) select 2) <= 0}) then { ["stock", ["ARTY"] call _row] call A38T_fail; };
if (((_near select 0) select F_STR) != 100) then { "effect came with the order" call A38T_fail; };
M_fired params ["_key", "_pos", "_flight", "_who"];
if (_key != "ARTY" || {_flight < 40} || {_flight > 60} || {!(_me in _who)}) then { ["salvo", M_fired] call A38T_fail; };
M_tick = M_tick + 90;
private _civil = A38_POLITICS select P_CIVIL;
[] call A38_fnc_supportTick;
private _left = _near apply { _x select F_STR };
if !(_left isEqualTo [96, 96, 100]) then { ["two nearest formations lose 4%", _left] call A38T_fail; };
// the point is outside every sector radius: no civilian penalty
if (!isNil "M_townChange" || {(A38_POLITICS select P_CIVIL) != _civil}) then { "civil effect" call A38T_fail; };
`);
});

test('mock: a blind strike into a town is refused, then paid for where people turned against NATO', () => {
 runMock('civil', `
[] call A38_fnc_supportTick;
private _town = (["W_LEONORA"] call M_sector) select S_POS;
("SOF_ACT" call M_ext) set [10, true];
M_world = M_world - [_me];
[_me, "MLRS", _town, "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (!isNil "M_fired") then { "fired into a populated point" call A38T_fail; };
if !((call _lastSaid) in ["В точке жилой район, цель не подтверждена. Вслепую по домам не работаю. Передайте донесение и повторите.", "Там живут люди. Дайте подтверждённую цель, тогда посмотрю."]) then { ["line", M_said] call A38T_fail; };
M_townTrust = -31;
M_tick = M_tick + 31;
[_me, "MLRS", _town, "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (isNil "M_fired") then { ["a hostile town is no shield", M_said] call A38T_fail; };
private _civil = A38_POLITICS select P_CIVIL;
M_tick = M_tick + 120;
[] call A38_fnc_supportTick;
if ((missionNamespace getVariable ["M_townChange", 0]) != -6 || {(A38_POLITICS select P_CIVIL) != _civil - 1}) then { "penalty" call A38T_fail; };
`);
});

test('mock: a squad comes from a donor, one per player, and goes home', () => {
 runMock('squad', `
[] call A38_fnc_supportTick;
private _total = { private _s = 0; { _s = _s + (_x select F_STR); } forEach A38_FORMATIONS; _s };
private _before = call _total;
[_me, "SQUAD", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_GROUND != 1) then { ["no squad", M_said] call A38T_fail; };
if ((call _total) != _before - 8) then { ["donor paid", _before, call _total] call A38T_fail; };
if (((["SQUAD"] call _row) select 1) != 0) then { "stock" call A38T_fail; };
(A38_SUPPORT_GROUND select 0) params ["_uid", "_key", "_group", "_vehicles", "_men", "_until", "_target", "_arrived", "_leaving"];
if (_uid != "U1" || {count _men != 8} || {count _vehicles != 1} || {_until != M_tick + 1500}) then { ["row", A38_SUPPORT_GROUND select 0] call A38T_fail; };
if (M_lastWaypoint != "SAD") then { ["waypoint", M_lastWaypoint] call A38T_fail; };

// one per player
(["SQUAD"] call _row) set [1, 1];
M_tick = M_tick + 31;
[_me, "SQUAD", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_GROUND != 1 || {((["SQUAD"] call _row) select 1) != 1}) then { ["second squad", M_said] call A38T_fail; };

// arrival, then home, then gone once out of sight
(A38_SUPPORT_GROUND select 0) set [6, position (_men select 0)];
[] call A38_fnc_supportTick;
if !((A38_SUPPORT_GROUND select 0) select 7) then { "arrival" call A38T_fail; };
M_tick = M_tick + 1500;
[] call A38_fnc_supportTick;
if !((A38_SUPPORT_GROUND select 0) select 8) then { "leaving" call A38T_fail; };
if (count A38_SUPPORT_GROUND != 1) then { "removed in sight of a player" call A38T_fail; };
M_players = [];
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_GROUND != 0) then { "not removed" call A38T_fail; };
if (({ _x in M_world } count _men) != 0) then { "men left behind" call A38T_fail; };
`);
});

test('mock: ground support marches on the road, fights on contact or at the line and goes home on the march', () => {
 runMock('march', `
private _march = [["FORMATION", "COLUMN"], ["BEHAVIOUR", "SAFE"], ["COMBAT", "YELLOW"], ["SPEED", "NORMAL"], ["ROAD", true]];
private _fight = [["ROAD", false], ["BEHAVIOUR", "AWARE"], ["COMBAT", "RED"], ["SPEED", "FULL"]];
private _state = { (A38_SUPPORT_GROUND select 0) select 12 };
[] call A38_fnc_supportTick;
[_me, "SQUAD", [9700, 24900, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_GROUND != 1) then { ["no squad", M_said] call A38T_fail; };
if !(M_orders isEqualTo _march) then { ["departure", M_orders] call A38T_fail; };
private _men = (A38_SUPPORT_GROUND select 0) select 4;
private _at = position (_men select 0);
if (((call _state) select 0) != "MARCH") then { ["starts on the march", call _state] call A38T_fail; };

// A second pass with nothing new gives no orders at all
M_orders = [];
[] call A38_fnc_supportTick;
if (count M_orders != 0) then { ["orders every pass", M_orders] call A38T_fail; };

// Contact: an enemy it knows of, once
M_enemy = ["Soldier", [_at select 0, (_at select 1) + 300, 0], east, ["CAManBase"]] call M_new;
M_tick = M_tick + 5;
[] call A38_fnc_supportTick;
if !(M_orders isEqualTo _fight) then { ["contact", M_orders] call A38T_fail; };
M_orders = [];
M_tick = M_tick + 5;
[] call A38_fnc_supportTick;
if (count M_orders != 0 || {((call _state) select 0) != "FIGHT"}) then { ["fight is one change", M_orders] call A38T_fail; };

// An enemy further than 800 m is no contact, and 59 quiet seconds are not 60
M_enemy = ["Soldier", [_at select 0, (_at select 1) + 1500, 0], east, ["CAManBase"]] call M_new;
M_tick = M_tick + 59;
[] call A38_fnc_supportTick;
if (count M_orders != 0) then { ["back too early", M_orders] call A38T_fail; };
M_tick = M_tick + 1;
[] call A38_fnc_supportTick;
if !(M_orders isEqualTo _march) then { ["back on the march", M_orders] call A38T_fail; };

// COMBAT of the lead is contact without any enemy known
M_orders = [];
M_enemy = objNull;
M_stance = "COMBAT";
M_tick = M_tick + 5;
[] call A38_fnc_supportTick;
if !(M_orders isEqualTo _fight) then { ["stance", M_orders] call A38T_fail; };
M_stance = "SAFE";
M_orders = [];
M_tick = M_tick + 60;
[] call A38_fnc_supportTick;
if !(M_orders isEqualTo _march) then { ["stance over", M_orders] call A38T_fail; };

// The line stays a fight with no contact at all, for as long as the element is there
(A38_SUPPORT_GROUND select 0) set [6, [_at select 0, (_at select 1) + 500, 0]];
M_orders = [];
M_tick = M_tick + 5;
[] call A38_fnc_supportTick;
if !(M_orders isEqualTo _fight) then { ["line", M_orders] call A38T_fail; };
M_orders = [];
M_tick = M_tick + 120;
[] call A38_fnc_supportTick;
if (count M_orders != 0) then { ["left the line by itself", M_orders] call A38T_fail; };

// An element that has arrived stays in the fight, the way home is a march whatever the distance to the point
(A38_SUPPORT_GROUND select 0) set [6, position (_men select 0)];
[] call A38_fnc_supportTick;
if !((A38_SUPPORT_GROUND select 0) select 7) then { "arrival" call A38T_fail; };
M_orders = [];
M_tick = M_tick + 1500;
[] call A38_fnc_supportTick;
if !((A38_SUPPORT_GROUND select 0) select 8) then { "leaving" call A38T_fail; };
if !(M_orders isEqualTo _march) then { ["home on the march", M_orders] call A38T_fail; };
if (M_lastWaypoint != "MOVE") then { ["way home", M_lastWaypoint] call A38T_fail; };
`);
});

test('mock: a vehicle is tied to the road only while it has a long way to go and nothing else to do', () => {
 runMock('road-rule', `
private _car = ["Truck", [6000, 18000, 0], west, ["LandVehicle"]] call M_new;
private _man = ["Driver", [6000, 18000, 0], west, ["CAManBase"]] call M_new;
_car setVariable ["m_crew", [_man]];
M_vehicles = [_car];
private _far = [[6000, 22000, 0], "VehiclePlanned", false];
private _pass = { M_tick = M_tick + _this; M_orders = []; [] call A38_fnc_roadMarch; M_orders };
private _on = [["ROAD", true]];
private _off = [["ROAD", false]];

if !((5 call _pass) isEqualTo []) then { "no destination: nothing to change" call A38T_fail; };
_man setVariable ["m_goal", _far];
if !((5 call _pass) isEqualTo _on) then { ["far destination", M_orders] call A38T_fail; };
if !((5 call _pass) isEqualTo []) then { ["command every pass", M_orders] call A38T_fail; };
_man setVariable ["m_goal", [[6000, 18200, 0], "VehiclePlanned", false]];
if !((5 call _pass) isEqualTo _off) then { ["the last 300 m", M_orders] call A38T_fail; };
_man setVariable ["m_goal", _far];
if !((5 call _pass) isEqualTo _on) then { ["far again", M_orders] call A38T_fail; };
_man setVariable ["m_goal", [[0, 0, 0], "DoNotPlan", false]];
if !((5 call _pass) isEqualTo _off) then { ["order over", M_orders] call A38T_fail; };

// Contact: a known enemy within 800 m, then 60 quiet seconds
_man setVariable ["m_goal", _far];
5 call _pass;
M_enemy = ["Soldier", [6000, 18500, 0], east, ["CAManBase"]] call M_new;
if !((5 call _pass) isEqualTo _off) then { ["contact", M_orders] call A38T_fail; };
M_enemy = ["Soldier", [6000, 19500, 0], east, ["CAManBase"]] call M_new;
if !((59 call _pass) isEqualTo []) then { ["59 s are not 60, and 1500 m is no contact", M_orders] call A38T_fail; };
if !((1 call _pass) isEqualTo _on) then { ["back after 60 s", M_orders] call A38T_fail; };
M_enemy = objNull;
M_stance = "COMBAT";
if !((5 call _pass) isEqualTo _off) then { ["COMBAT is contact", M_orders] call A38T_fail; };
M_stance = "SAFE";
60 call _pass;

// Not moving for 40 s frees it for 90 s
if !((40 call _pass) isEqualTo _off) then { ["stuck", M_orders] call A38T_fail; };
if !((89 call _pass) isEqualTo []) then { ["free for 90 s", M_orders] call A38T_fail; };
if !((1 call _pass) isEqualTo _on) then { ["tied again", M_orders] call A38T_fail; };

// No road near: stays free
_man setVariable ["m_goal", [[0, 0, 0], "DoNotPlan", false]];
5 call _pass;
M_roads = false;
_man setVariable ["m_goal", _far];
if !((5 call _pass) isEqualTo []) then { ["no road within 500 m", M_orders] call A38T_fail; };
M_roads = true;

// Tied in AWARE: an AI-led crew goes SAFE, the group of a player keeps its stance
M_stance = "AWARE";
if !((5 call _pass) isEqualTo [["ROAD", true], ["BEHAVIOUR", "SAFE"]]) then { ["AI-led crew", M_orders] call A38T_fail; };
_man setVariable ["m_goal", [[0, 0, 0], "DoNotPlan", false]];
5 call _pass;
private _led = [west] call M_createGroup;
_led setVariable ["m_player", true];
_man setVariable ["m_group", _led];
_man setVariable ["m_goal", _far];
if !((5 call _pass) isEqualTo _on) then { ["the stance of a player's group", M_orders] call A38T_fail; };
M_stance = "SAFE";
`, ['roadMarch']);
});

test('mock: the road rule leaves alone what is not an AI vehicle of this machine and sees a column as one', () => {
 runMock('road-who', `
private _make = {
    params ["_kinds"];
    private _car = ["Truck", [6000, 18000, 0], west, _kinds] call M_new;
    private _man = ["Driver", [6000, 18000, 0], west, ["CAManBase"]] call M_new;
    _car setVariable ["m_crew", [_man]];
    _man setVariable ["m_goal", [[6000, 22000, 0], "VehiclePlanned", false]];
    M_vehicles pushBack _car;
    [_car, _man]
};
([["LandVehicle"]] call _make) params ["_excluded"];
_excluded setVariable ["A38_noRoad", true];
([["LandVehicle"]] call _make) params ["", "_player"];
_player setVariable ["m_player", true];
([["LandVehicle"]] call _make) params ["_remote"];
_remote setVariable ["m_remote", true];
([["LandVehicle"]] call _make) params ["_broken"];
_broken setVariable ["m_broken", true];
[["LandVehicle", "StaticWeapon"]] call _make;
[["Air"]] call _make;
private _empty = ["Truck", [6000, 18000, 0], west, ["LandVehicle"]] call M_new;
M_vehicles pushBack _empty;
[] call A38_fnc_roadMarch;
if (count M_orders != 0) then { ["left alone", M_orders] call A38T_fail; };

// A column: two vehicles of one group, the second follows its leader's destination
M_vehicles = [];
M_orders = [];
private _group = [west] call M_createGroup;
([["LandVehicle"]] call _make) params ["_first", "_lead"];
([["LandVehicle"]] call _make) params ["_second", "_follower"];
{ _x setVariable ["m_group", _group]; } forEach [_lead, _follower];
_lead setVariable ["m_ride", _first];
_follower setVariable ["m_ride", _second];
_follower setVariable ["m_goal", [[6000, 18050, 0], "FormationPlanned", false]];
_group setVariable ["m_goal", [[6000, 22000, 0], "LeaderPlanned", false]];
[] call A38_fnc_roadMarch;
if (({ _x isEqualTo ["ROAD", true] } count M_orders) != 2) then { ["both on the road", M_orders] call A38T_fail; };
if (({ _x isEqualTo ["SEPARATION", 30] } count M_orders) != 2) then { ["separation", M_orders] call A38T_fail; };
`, ['roadMarch']);
});

test('static: vehicles of scripted elements stay out of the road rule, the loops call it once', () => {
 for (const name of ['fn_supportGround', 'fn_sofOpsEvac', 'fn_sofOpsCorridor']) {
  assert.match(read(`functions/${name === 'fn_supportGround' ? 'sofSupport' : 'sofOps'}/${name}.sqf`), /setVariable \["A38_noRoad", true, true\]/, name);
 }
 assert.match(read('functions/core/fn_serverLoop.sqf'), /A38_fnc_supportTick;\r?\n\s*\[\] call A38_fnc_sofAirTick;\r?\n\s*\[\] call A38_fnc_flagTick;\r?\n\s*\[\] call A38_fnc_roadMarch;/);
 assert.match(read('functions/interface/fn_clientLoop.sqf'), /if \(!isServer\) then \{ \[\] call A38_fnc_roadMarch; \};/);
 assert.match(read('initPlayerLocal.sqf'), /if \(!hasInterface && \{!isServer\}\) then \{ \[\] spawn \{ while \{ true \} do \{ \[\] call A38_fnc_roadMarch;/);
 const orders = read('functions/tacticalAI/fn_groupOrders.sqf');
 assert.match(orders, /setWaypointFormation "COLUMN"/);
 assert.match(orders, /\["AWARE", "SAFE"\] select _column/);
});

test('mock: a march of several vehicles keeps its distance', () => {
 runMock('convoy', `
[] call A38_fnc_supportTick;
M_seats = 2;
[_me, "SQUAD", [9700, 24900, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
private _cars = (A38_SUPPORT_GROUND select 0) select 3;
if (count _cars < 2) then { ["one vehicle only", _cars] call A38T_fail; };
if (({ _x isEqualTo ["SEPARATION", 30] } count M_orders) != count _cars) then { ["separation", M_orders] call A38T_fail; };
if (({ _x isEqualTo ["ROAD", true] } count M_orders) != count _cars) then { ["road", M_orders] call A38T_fail; };
`);
});

test('mock: a destroyed squad stays in place while a human is near and no longer takes up a slot', () => {
 runMock('squad-dead', `
[] call A38_fnc_supportTick;
[_me, "SQUAD", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
(A38_SUPPORT_GROUND select 0) params ["", "", "", "_vehicles", "_men"];
{ _x setDamage 1; } forEach _men;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_GROUND != 1 || {({ _x in M_world } count (_men + _vehicles)) != 9}) then { "removed in sight of a player" call A38T_fail; };
if !((A38_SUPPORT_GROUND select 0) select 8) then { "a dead squad is not at work" call A38T_fail; };
M_players = [];
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_GROUND != 0 || {({ _x in M_world } count (_men + _vehicles)) != 0}) then { "not removed when nobody is near" call A38T_fail; };
`);
});

const SCENE = `
A38_SOF_OBJECTS = [];
A38_SOFOPS_PASS = 0;
private _scene = { [["id", "T"], ["kind", "T"], ["pos", [9000, 21000, 0]], ["men", []], ["groups", []], ["people", []], ["crew", []], ["vehicles", []], ["props", []], ["sticky", false]] };
private _value = { params ["_rows", "_key"]; (_rows select (_rows findIf { (_x select 0) == _key })) select 1 };
private _evac = {
    params ["_phase", "_owner", "_progress", "_memo"];
    ["A38-ACT-NORTHSHORE", "MAIN", "SOF_EVAC", "T", "D", "NW_WILLARE", [9000, 21000, 0], [], 0, 1e7, "ACTIVE", [["U1", "ACCEPTED"]], 5, 4, "", "WCOM",
        [false, _phase, [5000, 18000, 0], _owner, false, "NORTHSHORE", 0, [], _progress, []] + _memo, 0]
};
private _settings = [["people", 3], ["names", ["Первый", "Второй", "Третий"]], ["hot", false], ["truck", "AUS"]];
`;

test('mock: after a load the people are where they were, the dead stay dead, a truck waits, the leader is led to them', () => {
 runMock('evac-load', `${SCENE}
// the leader stands 150 m from the place the save kept, the second of three is dead
private _op = [1, "U1", 1, [[[9500, 21300, 0], [1]]]] call _evac;
private _s = call _scene;
private _r = [_op, _s, _settings, [["U1", _me]], 5, _me, 700] call A38_fnc_sofOpsEvac;
private _people = [_s, "people"] call _value;
if (_r != "" || {count _people != 2}) then { ["two come back", _r, _people] call A38T_fail; };
if (({ (_x distance2D [9500, 21300, 0]) > 1 } count _people) != 0) then { "they appeared somewhere else" call A38T_fail; };
if !((_people apply { _x getVariable ["A38_sofEvacName", ""] }) isEqualTo ["Первый", "Третий"]) then { ["the dead one came back", _people apply { _x getVariable ["A38_sofEvacName", ""] }] call A38T_fail; };
if !((_people apply { _x getVariable ["A38_sofName", ""] }) isEqualTo ["Первый", "Третий"]) then { "the name for the player's machine" call A38T_fail; };
private _trucks = [_s, "vehicles"] call _value;
if (count _trucks != 1 || {(_trucks select 0) distance2D [9500, 21300, 0] > 100}) then { ["a truck next to the people", _trucks] call A38T_fail; };

// next pass: they go with the leader, the save has their place and their dead, the goal has not moved
A38_SOFOPS_PASS = 0;
_r = [_op, _s, _settings, [["U1", _me]], 5, _me, 700] call A38_fnc_sofOpsEvac;
private _data = _op select OP_DATA;
if !((_data select 10) isEqualTo [[9500, 21300, 0], [1]]) then { ["what a save keeps", _data select 10] call A38T_fail; };
if ((_data select 8) != 1 || {_r != ""}) then { ["one dead, not arrived", _data select 8, _r] call A38T_fail; };
if (({ (_x getVariable ["m_group", objNull]) isEqualTo (_me getVariable ["m_group", objNull]) } count _people) != 2) then { "they join the leader" call A38T_fail; };

// one more dies: he goes into the record, the first one dying ends it
(_people select 1) setDamage 1;
A38_SOFOPS_PASS = 0;
_r = [_op, _s, _settings, [["U1", _me]], 5, _me, 700] call A38_fnc_sofOpsEvac;
if (!(((_data select 10) select 1) isEqualTo [1, 2]) || {(_data select 8) != 2}) then { ["the second dead", _data] call A38T_fail; };
(_people select 0) setDamage 1;
_r = [_op, _s, _settings, [["U1", _me]], 5, _me, 700] call A38_fnc_sofOpsEvac;
if (_r != "FAILED") then { ["the first one is the operation", _r] call A38T_fail; };

// far from the place: nobody appears at the leader, his task leads him back, once
_op = [1, "U1", 0, [[[20000, 30000, 0], []]]] call _evac;
_s = call _scene;
M_remote = [];
[_op, _s, _settings, [["U1", _me]], 5, _me, 700] call A38_fnc_sofOpsEvac;
[_op, _s, _settings, [["U1", _me]], 5, _me, 700] call A38_fnc_sofOpsEvac;
if (count ([_s, "people"] call _value) != 0) then { "people came to the leader" call A38T_fail; };
if (count M_remote != 1 || {!(((M_remote select 0) select 3) isEqualTo [20000, 30000, 0])}) then { ["the task leads to the people", M_remote] call A38T_fail; };
if !([_s, "sticky"] call _value) then { "the scene closes while he is on his way" call A38T_fail; };

// a save from before the record: the point of the operation, not the leader
_me setVariable ["m_group", _myGroup];
_op = [1, "U1", 0, []] call _evac;
(_op select OP_POS) set [0, 9400];
_s = call _scene;
A38_SOFOPS_PASS = 0;
[_op, _s, _settings, [["U1", _me]], 5, _me, 700] call A38_fnc_sofOpsEvac;
private _old = [_s, "people"] call _value;
if (count _old != 3 || {(_old select 0) distance2D [9400, 21000, 0] > 1}) then { ["an old save", _old] call A38T_fail; };

// a fresh scene gives the building to whoever accepts later
_op = [0, "", 0, []] call _evac;
_s = call _scene;
A38_SOFOPS_PASS = 0;
[_op, _s, _settings, [["U1", _me]], 5, _me, 700] call A38_fnc_sofOpsEvac;
if !(((_op select OP_DATA) select 2) isEqualTo [9000, 21000, 0]) then { ["the point of the people in OP_DATA", (_op select OP_DATA) select 2] call A38T_fail; };
`, ['sofOpsEvac']);
});

test('mock: saboteurs after a load: only those left come back and their walk is timed anew', () => {
 runMock('hunt-load', `${SCENE}
A38_fnc_sofOpsSpawn = {
    params ["_mode", "", "", "", "_count"];
    if (_mode == "PLACE") exitWith { [9000, 20000, 0] };
    private _g = [east] call M_createGroup;
    for "_i" from 1 to _count do {
        private _m = ["Man", [9000, 20000, 0], east, ["CAManBase"]] call M_new;
        _m setVariable ["m_group", _g];
    };
    _g
};
private _op = ["A38-ACT-HUNT_N", "MAIN", "SOF_HUNT", "T", "D", "W_LEONORA", [9200, 21000, 0], [], 0, 1e7, "ACTIVE", [["U1", "ACCEPTED"]], 4, 3, "", "WCOM",
    [false, 1, [], "", false, "HUNT_N", 0, [], 590, [], 2], 0];
private _s = call _scene;
private _cfg = [["team", 5], ["seconds", 600], ["side", "E"]];
M_said = [];
[_op, _s, _cfg, [["U1", _me]], 5, _me, 500] call A38_fnc_sofOpsHunt;
private _team = [_s, "team"] call _value;
private _data = _op select OP_DATA;
if (count _team != 3) then { ["three of five are left", _team] call A38T_fail; };
if ((_data select 8) != 0) then { ["the time of the walk", _data select 8] call A38T_fail; };
if (count M_said != 0) then { ["the patrol saw them leave the road once already", M_said] call A38T_fail; };
(_team select 0) setDamage 1;
private _r = [_op, _s, _cfg, [["U1", _me]], 5, _me, 500] call A38_fnc_sofOpsHunt;
if (_r != "" || {(_data select 10) != 3}) then { ["one more out", _r, _data select 10] call A38T_fail; };
if ((_data select 8) != 5) then { ["the clock runs on", _data select 8] call A38T_fail; };
`, ['sofOpsHunt']);
});

test('mock: a failed spawn gives everything back', () => {
 runMock('squad-fail', `
[] call A38_fnc_supportTick;
private _total = { private _s = 0; { _s = _s + (_x select F_STR); } forEach A38_FORMATIONS; _s };
private _before = call _total;
M_roads = false;
[_me, "SQUAD", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_GROUND != 0 || {(call _total) != _before} || {((["SQUAD"] call _row) select 1) != 1}) then { ["spawn failure", ["SQUAD"] call _row, M_said] call A38T_fail; };
`);
});

test('mock: armour is taken from a donor with a crew of its own', () => {
 runMock('armor', `
A38_FORMATIONS pushBack ["W-90", "UK", 0, "MECH", 30, 30, 90, 90, 100, 100, 100, [9000, 21000, 0], "W_LEONORA", "", "HOLD", "WCOM", 0, -100000, false, true];
[] call A38_fnc_supportTick;
[_me, "ARMOR", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_GROUND != 1) then { ["no armour", M_said] call A38T_fail; };
if (((A38_FORMATIONS select (count A38_FORMATIONS - 1)) select F_STR) != 27) then { ["donor pays 3", A38_SUPPORT_GROUND, A38_FORMATIONS select { (_x select F_SIDE) == 0 }] call A38T_fail; };
if ((M_said findIf { _x in ["Принял. Бронетехника с экипажем идёт к вашей точке. Прикройте её от гранатомётчиков.", "Принял. Выделил машину с экипажем, работать будут по вашей точке."] }) < 0) then { ["line", M_said] call A38T_fail; };
`);
});

test('mock: aircraft stay in the air budget, cover the point and leave on time', () => {
 runMock('air', `
[] call A38_fnc_supportTick;
private _foe = ["Heli", [9800, 21500, 300], east, ["Air"]] call M_new;
[_me, "INTERCEPT", [9700, 21500, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_AIR != 1 || {count A38_WORLD_ASSETS != 1}) then { ["no interceptor", M_said] call A38T_fail; };
if (count (A38_WORLD_ASSETS select 0) != 8 || {!((A38_WORLD_ASSETS select 0) select 7)}) then { ["asset flag", A38_WORLD_ASSETS] call A38T_fail; };
if (((A38_WORLD_ASSETS select 0) select 5) != M_tick + 340) then { ["the director must not beat the farewell", A38_WORLD_ASSETS] call A38T_fail; };
if (((["INTERCEPT"] call _row) select 1) != 1) then { "stock" call A38T_fail; };
if (count A38_SUPPORT_CAP != 2 || {(A38_SUPPORT_CAP select 1) != M_tick + 280}) then { ["cover", A38_SUPPORT_CAP] call A38T_fail; };
if ((missionNamespace getVariable ["M_revealed", 0]) != 1) then { "enemy aircraft revealed" call A38T_fail; };

(A38_SUPPORT_AIR select 0) params ["_key", "_jet"];
(A38_SUPPORT_AIR select 0) set [3, position _jet];
[] call A38_fnc_supportTick;
if !((A38_SUPPORT_AIR select 0) select 6) then { "on station" call A38T_fail; };
M_tick = M_tick + 280;
[] call A38_fnc_supportTick;
if (count A38_SUPPORT_AIR != 0 || {M_lastWaypoint != "MOVE"}) then { ["leaves", A38_SUPPORT_AIR, M_lastWaypoint] call A38T_fail; };

// strike aircraft: a full budget refuses without touching stock, the effect arrives through the queue
A38_WORLD_ASSETS = [];
M_tick = M_tick + 31;
("SOF_ACT" call M_ext) set [10, true];
private _stock = (["CAS"] call _row) select 1;
M_airFree = false;
[_me, "CAS", [10500, 21500, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (((["CAS"] call _row) select 1) != _stock || {count A38_SUPPORT_AIR != 0}) then { ["refused spawn spent stock", M_said] call A38T_fail; };
M_airFree = true;
M_jetGap = 1000;
M_tick = M_tick + 31;
private _f = (A38_FORMATIONS select { (_x select F_SIDE) == SIDE_E }) select 0;
_f set [F_POS, [10500, 21500, 0]];
_f set [F_STR, 100];
[_me, "CAS", [10500, 21500, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (((["CAS"] call _row) select 1) != _stock - 1) then { ["CAS stock", M_said] call A38T_fail; };
if ((_f select F_STR) != 100) then { "effect before the next pass" call A38T_fail; };
[] call A38_fnc_supportTick;
if ((_f select F_STR) != 95) then { ["CAS effect", _f select F_STR] call A38T_fail; };
`);
});

test('mock: the Ukrainian group stays out of NATO strikes until it is drawn in', () => {
 runMock('neutral', `
("SOF_ACT" call M_ext) set [0, 1];
_me setVariable ["A38_sofOrigin", "UA"];
[] call A38_fnc_supportTick;
[_me, "ARTY", [9900, 21700, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (!isNil "M_fired") then { "NATO fired for a neutral" call A38T_fail; };
("SOF_ACT" call M_ext) set [10, true];
M_tick = M_tick + 31;
[_me, "ARTY", [9900, 21700, 0], "", "TABLET"] call A38_fnc_supportRequest;
[] call A38_fnc_supportTick;
if (isNil "M_fired") then { ["engaged group gets fire", M_said] call A38T_fail; };
`);
});

test('mock: a point comes from text, the map or the look, in that order, and is checked', () => {
 runMock('point', `
private _ask = { params ["_text", "_point", "_via"]; [_me, _text, _point, _via] call A38_fnc_supportPoint };
private _src = { (_this call _ask) select 1 };
if ((["у леоноры", [100, 100], "TABLET"] call _src) != "SECTOR") then { "sector by stem" call A38T_fail; };
if ((((["в перте", [], "RADIO"] call _ask) select 0) distance2D [5445, 18695, 0]) > 1) then { "sector position" call A38T_fail; };
if ((["огонь ко мне", [100, 100], "TABLET"] call _src) != "SELF") then { "ко мне" call A38T_fail; };
if ((["идите сюда", [], "RADIO"] call _src) != "SELF") then { "сюда" call A38T_fail; };
if ((["", [100, 100], "TABLET"] call _src) != "MAP") then { "point" call A38T_fail; };
if ((["", [100, 100, 50, 7], "TABLET"] call _src) != "MAP") then { "extra elements of a point" call A38T_fail; };
{
    if ((["", _x, "TABLET"] call _src) != "NONE") then { ["bad point", _x] call A38T_fail; };
} forEach [[], [1], ["a", 2], [1, "b"], [-5, 10], [10, -5], [40961, 10], [10, 40961]];
M_water = true;
if ((["", [100, 100], "TABLET"] call _src) != "NONE") then { "water" call A38T_fail; };
M_water = false;

[_me, [9700, 21500, 0], 45, objNull] call A38_fnc_supportLook;
if ((["", [], "TABLET"] call _src) != "LOOK") then { "fresh look" call A38T_fail; };
M_tick = M_tick + 31;
if ((["", [], "TABLET"] call _src) != "NONE") then { "a look older than 30 s on the tablet" call A38T_fail; };
if ((["", [], "RADIO"] call _src) != "LOOK") then { "the radio keeps it longer" call A38T_fail; };
M_tick = M_tick + 150;
if ((["", [], "RADIO"] call _src) != "NONE") then { "a look older than 180 s" call A38T_fail; };
[_me, [14000, 21500, 0], 45, objNull] call A38_fnc_supportLook;
if ((["", [], "TABLET"] call _src) != "NONE") then { "a look farther than 3 km" call A38T_fail; };
[_me, ["x", 2], 999, objNull] call A38_fnc_supportLook;
if !(((_me getVariable "A38_supLook") select [0, 2]) isEqualTo [[], -1]) then { ["bad look kept", _me getVariable "A38_supLook"] call A38T_fail; };
`);
});

// Statics ----------------------------------------------------------------------------------------------------------

const supportDir = path.join(mission, 'functions', 'sofSupport');
const strip = src => src.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\r\n]*/g, '');
const codeLines = src => strip(src).split(/\r?\n/).map(l => l.trim()).filter(l => l !== '' && !l.startsWith('#include'));
const SERVER_LINE = 'if (!isServer || {isRemoteExecuted}) exitWith {};';
const ENTRY_LINE = 'if (isMultiplayer && {isRemoteExecuted} && {remoteExecutedOwner != owner _unit}) exitWith {};';
const PURE_SUPPORT = ['supportCaps', 'supportDecide', 'supportValue', 'supportParse', 'supportLine', 'supportBearing', 'supportFront', 'supportReact'];
const ENTRY = ['supportReport', 'supportRequest', 'supportLook'];

test('static: every file of sofSupport keeps its first line', () => {
 const names = fs.readdirSync(supportDir).map(f => f.replace(/^fn_|\.sqf$/g, ''));
 assert.equal(names.length, 19, names.join(' '));
 for (const name of names) {
  const lines = codeLines(fs.readFileSync(path.join(supportDir, `fn_${name}.sqf`), 'utf8'));
  if (PURE_SUPPORT.includes(name)) {
   assert.doesNotMatch(lines.join('\n'), /isServer|isRemoteExecuted|remoteExec/, `${name} is pure`);
  } else if (ENTRY.includes(name)) {
   assert.match(lines[0], /^params \[/, name);
   assert.equal(lines[1], ENTRY_LINE, name);
   assert.doesNotMatch(lines.join('\n'), /!isServer \|\| \{isRemoteExecuted\}/, `${name} would refuse the MACS path`);
  } else {
   assert.equal(lines[0], SERVER_LINE, name);
  }
 }
});

test('static: pure functions stay inside what SQF-VM and the save rules allow', () => {
 for (const name of PURE_SUPPORT) {
  const src = fs.readFileSync(path.join(supportDir, `fn_${name}.sqf`), 'utf8');
  assert.doesNotMatch(src, /getOrDefault|createHashMap|\bsort\b|parseSimpleArray|hashValue/, name);
  assert.doesNotMatch(src, /\bA38_(SECTORS|FORMATIONS|COMMANDS|POLITICS|NOW|PHYS)\b/, `${name} must take state as parameters`);
  assert.doesNotMatch(strip(src), /forEachReversed|regexFind|forceUnicode|\btrim\b|getDir|getPos|surfaceIsWater|mapGridPosition|selectRandomWeighted/, name);
 }
});

test('static: nothing in the server loop chain sleeps; the spawned salvo does not touch the war', () => {
 for (const file of fs.readdirSync(supportDir)) {
  if (file === 'fn_supportFire.sqf') continue;
  assert.doesNotMatch(strip(fs.readFileSync(path.join(supportDir, file), 'utf8')), /\b(sleep|uiSleep|waitUntil)\b/, file);
 }
 const fire = strip(read('functions/sofSupport/fn_supportFire.sqf'));
 assert.match(fire, /\bsleep\b/);
 assert.doesNotMatch(fire, /A38_(SECTORS|FORMATIONS|COMMANDS|POLITICS|OPS|EXT|WALLETS|WORLD_ASSETS)|\bF_STR\b|walletAdd|supportTrust|sofWorld/);
 assert.match(strip(read('functions/sofSupport/fn_supportTick.sqf')), /\bspawn A38_fnc_supportFire\b/);
});

test('static: the entry points only queue a row and call nothing guarded', () => {
 for (const name of ['supportReport', 'supportRequest']) {
  const src = strip(read(`functions/sofSupport/fn_${name}.sqf`));
  assert.match(src, /A38_SUPPORT_QUEUE pushBack \["(REPORT|REQUEST)"/, name);
  assert.doesNotMatch(src, /call A38_fnc_/, `${name}: a guarded function refuses a remote-exec context`);
 }
 const look = strip(read('functions/sofSupport/fn_supportLook.sqf'));
 assert.match(look, /setVariable \["A38_supLook"/);
 assert.doesNotMatch(look, /, true\]/, 'the look is not published');
});

test('static: time, shells, markers and keys follow the contract', () => {
 const tick = strip(read('functions/sofSupport/fn_supportTick.sqf'));
 assert.match(tick, /A38_NOW \+ _regen \* A38_TIMESCALE/);
 assert.match(tick, /A38_NOW \+ 600 \* A38_TIMESCALE/);
 assert.match(tick, /\/ A38_TIMESCALE/, 'the wait shown to players is real seconds');
 assert.match(tick, /\(45 \+ random 60\) \* _factor/);
 assert.match(tick, /createMarker \[/, 'confirmed targets are global markers');
 assert.doesNotMatch(tick, /createMarkerLocal|netId/);
 assert.match(tick, /lineIntersectsSurfaces \[_a, _b, vehicle _watcher, _target, true, 1, "VIEW", "GEOM"\]/);
 assert.match(tick, /_budget = 24/);
 const fire = strip(read('functions/sofSupport/fn_supportFire.sqf'));
 assert.match(fire, /"R_230mm_fly"/);
 assert.doesNotMatch(fire, /R_230mm_HE/);
 assert.match(fire, /setVectorUp \[0, 0, -1\]/);
 assert.match(fire, /setVelocity \[0, 0, -150\]/);
 const init = strip(read('functions/sofSupport/fn_supportInit.sqf'));
 assert.match(init, /"CfgAmmo"/);
 assert.match(init, /A38_REP_SEQ = 0/);
});

test('static: the world director respects support aircraft, cover and the new operation kinds', () => {
 const world = strip(read('functions/sofWorld/fn_sofWorldTick.sqf'));
 assert.match(world, /\["_support", false\]/);
 assert.match(world, /private _far = !_support && /);
 assert.match(world, /A38_SUPPORT_CAP/);
 assert.match(world, /"SOF_EVAC", "SOF_CORRIDOR"\]/);
 assert.match(world, /\[7, 8\] select \(_kind == "SOF_CORRIDOR"\)/);
 const air = strip(read('functions/sofSupport/fn_supportAir.sqf'));
 assert.match(air, /\["DOGFIGHT", SIDE_W, _pos, random 360, selectRandom _classes\] call A38_fnc_sofWorldSpawn/);
 assert.match(air, /set \[7, true\]/);
 assert.match(air, /A38_SUPPORT_CAP = \[\+_pos, diag_tickTime \+ 280\]/);
});

test('static: a player service is paid by a donor formation, not by the command reserve', () => {
 const service = strip(read('functions/players/fn_playerService.sqf'));
 assert.doesNotMatch(service, /C_RESERVE/);
 assert.match(service, /\(_f select F_TYPE\) in \["INF", "MOT", "GAR"\]/);
 assert.match(service, /\(_f select F_STR\) >= 12/);
 assert.match(service, /\(\(A38_SECTORS select _j\) select S_THREAT\) < 60/);
 assert.match(service, /_donor set \[F_STR, \(_donor select F_STR\) - _cost\]/);
});

test('static: nobody draws men from the instructors held in Perth or takes them over', () => {
 for (const file of ['functions/sofSupport/fn_supportGround.sqf', 'functions/players/fn_playerService.sqf']) {
  assert.match(strip(read(file)), /\(_f select F_CMD\) != "UA_HOLD"/, file);
 }
 assert.match(strip(read('functions/players/fn_playerCommand.sqf')), /\(_f select F_CMD\) in \["LEAVING", "UA_HOLD"\]/);
});

test('static: the deputy of the GUR group keeps his name on the server and on the machine of the player', () => {
 const team = strip(read('functions/sofStory/fn_sofTeam.sqf'));
 assert.match(team, /\(_row select 1\) == "UA" && \{_role == "Заместитель командира"\}/);
 assert.match(team, /_member setName \["Андрей Кравец", "Андрей", "Кравец"\]/);
 assert.match(team, /_member setVariable \["A38_sofName", "Андрей Кравец", true\]/);
 assert.match(strip(read('functions/sofAct/fn_sofActClient.sqf')), /_x getVariable \["A38_sofName", ""\]/);
});

test('static: orders over MACS do not reach the people the group evacuates', () => {
 const lines = strip(read('functions/sofRadio/fn_sofRadioResolve.sqf')).split(/\r?\n/).map(l => l.trim()).filter(Boolean);
 const at = lines.findIndex(l => l.startsWith('params ['));
 assert.ok(at >= 0);
 assert.match(lines[at + 1], /^_members = _members select \{!\(_x getVariable \["A38_sofEvac", false\]\)\};$/);
});

const allSqf = () => {
 const out = [];
 (function walk(dir) {
  for (const e of fs.readdirSync(dir, {withFileTypes: true})) {
   const p = path.join(dir, e.name);
   if (e.isDirectory()) walk(p);
   else if (/\.sqf$/.test(e.name)) out.push(p);
  }
 })(mission);
 return out;
};

test('static: what runs the war, the wallets and the campaign refuses a call from a client', () => {
 for (const name of ['serverInit', 'serverLoop', 'operationsTick', 'strategicTick', 'macsRp', 'macsEvent', 'macsDirective', 'playerReward']) {
  const file = functionFiles().get(name);
  assert.equal(codeLines(fs.readFileSync(file, 'utf8'))[0], SERVER_LINE, name);
 }
 const wallet = strip(read('functions/players/fn_walletAdd.sqf'));
 assert.match(wallet, /isRemoteExecuted\} && \{_credits >= 0 \|\| \{\(allPlayers findIf \{ getPlayerUID _x == _uid && \{owner _x == remoteExecutedOwner\} \}\) < 0\}\}/,
  'a remote call may only take from the wallet of the caller: fn_playerBuy and fn_sofLogisticsBuild debit inside one');
});

test('static: the save takes a copy of the extension and the load says why it refuses one', () => {
 const save = strip(read('functions/persistence/fn_save.sqf'));
 assert.match(save, /\[_x, if \(_value isEqualType \[\]\) then \{ \+_value \} else \{ _value \}\]/);
 assert.doesNotMatch(save, /\[_x, _extensions get _x\]/);
 assert.match(strip(read('functions/core/fn_serverInit.sqf')), /"LOAD", \["%1_SOF rejected: %2/);
});

test('static: a respawned player gets his actions, his profile and his group back', () => {
 for (const [file, flag] of [['functions/sofStory/fn_sofClient.sqf', 'A38_sofClientBound'], ['functions/sofRadio/fn_sofRadioClient.sqf', 'A38_radioActionsLocal'],
  ['functions/sofLogistics/fn_sofLogisticsClient.sqf', 'A38_fieldMenuAdded']]) {
  const src = strip(read(file));
  assert.match(src, new RegExp(String.raw`getVariable \["${flag}", objNull\]\) isEqualTo`), `${flag}: a true on the old body must not stop the new one`);
  assert.match(src, new RegExp(String.raw`setVariable \["${flag}", _?(unit|player)\]`));
 }
 assert.match(strip(read('functions/core/fn_serverInit.sqf')), /"EntityRespawned"[\s\S]*_new setVariable \["A38_sofOrigin", _origin, true\]/);
 assert.match(strip(read('initPlayerLocal.sqf')), /"Respawn"[\s\S]*_class, true, _mine\] call A38_fnc_sofApply/);
});

test('static: limits of a text count letters, a slice never cuts one', () => {
 const radio = strip(read('functions/sofRadio/fn_sofRadioAction.sqf')) + strip(read('functions/sofRadio/fn_sofRadioPanel.sqf'));
 assert.doesNotMatch(radio, /count _text > 180|count ctrlText/);
 assert.equal((radio.match(/count \(toArray [^)]*\) > 180/g) || []).length, 4);
 for (const file of ['functions/sofSupport/fn_supportReport.sqf', 'functions/sofSupport/fn_supportRequest.sqf', 'functions/macs/fn_macsRp.sqf']) {
  assert.doesNotMatch(strip(read(file)), /_text select \[0,/, file);
 }
});

test('static: a separator of splitString is plain ASCII, a multi-byte one cuts words by its bytes', () => {
 for (const file of allSqf()) {
  for (const m of strip(fs.readFileSync(file, 'utf8')).matchAll(/splitString\s+"([^"]*)"/g)) {
   // Between digits only: the regular expression lets nothing else through.
   if (m[1] === ' ,и') continue;
   assert.match(m[1], /^[\x20-\x7e]*$/, `${path.basename(file)}: ${m[1]}`);
  }
 }
});

test('static: the radio mode of a request never reaches the report queue', () => {
 const action = strip(read('functions/sofRadio/fn_sofRadioAction.sqf'));
 assert.match(action, /\[_text, _mode == "SUPPORT"\] call A38_fnc_supportParse/);
 assert.equal((action.match(/A38_fnc_supportReport/g) || []).length, 1, 'only the REPORT mode reports');
 const report = action.indexOf('if (_mode == "REPORT") exitWith {');
 assert.ok(report > 0 && action.indexOf('A38_fnc_supportReport') > report && action.indexOf('A38_fnc_supportReport') < action.indexOf('_parsed == "REPORT"'));
});

test('static: the client hands over the look as it is, the tablet sends only a mark as a point', () => {
 for (const file of ['interface/fn_terminal.sqf', 'sofRadio/fn_sofRadioClient.sqf', 'sofRadio/fn_sofRadioOpen.sqf']) {
  assert.doesNotMatch(strip(read(`functions/${file}`)), /2900/, file);
 }
 assert.doesNotMatch(strip(read('functions/interface/fn_terminalButton.sqf')), /A38_TERM_LOOK/);
 assert.match(strip(read('functions/sofSupport/fn_supportTick.sqf')), /_real - \(_look select 3\) <= \(\[30, 180\] select \(_via == "RADIO"\)\)/);
 const dialog = read('config/dialogs.hpp');
 assert.match(dialog, /'A38_TERM_GRID', ctrlText \(_this select 0\)\]; \[\] call A38_fnc_terminalSelect;\}/, 'the detail follows the field');
});

test('static: a second radio, tasks of a later player and small rules of the interface', () => {
 assert.match(strip(read('functions/sofRadio/fn_sofRadioClient.sqf')), /\{\[player\] call JLC_fnc_radioHas\}\) then \{/);
 assert.match(strip(read('functions/interface/fn_opTask.sqf')), /if \(_desc != ""\) then \{ \[_id, \[_desc, _title, ""\]\] call BIS_fnc_taskSetDescription; \};/);
 assert.match(strip(read('functions/missions/fn_opAction.sqf')), /\{\(_op select OP_KIND\) == "SOF_EVAC"\}\) && \{count \(_data param \[2, \[\]\]\) == 3\}/);
 assert.match(strip(read('functions/players/fn_playerJoin.sqf')), /\{\(_x select OP_KIND\) == "SOF_EVAC"\}\) && \{count \(_data param \[2, \[\]\]\) == 3\}/);
 assert.match(strip(read('functions/sofLogistics/fn_sofLogisticsTravel.sqf')), /_squad findIf \{ _x getVariable \["A38_sofEvac", false\] \}/);
 const briefing = read('functions/interface/fn_briefing.sqf');
 assert.doesNotMatch(briefing, /«Поговорить»/);
 assert.match(strip(read('functions/interface/fn_showReport.sqf')), /\[_text\] call A38_fnc_textEscape/);
 assert.match(strip(read('functions/macs/fn_radioSay.sqf')), /\[_text, 220\] call A38_fnc_radioChunks/);
});

test('SQF-VM: every line of Act I reaches the radio whole, in parts of at most 220 bytes', () => {
 runSqf('radio-chunks', `
private _texts = [];
{
    private _beat = _x;
    {
        private _line = _x;
        {
            { _texts pushBack (_x select 2); } forEach ([_beat, _line, _x] call A38_fnc_sofActLines);
        } forEach [[0, 3, [], []], [1, 3, ["NORTHSHORE"], ["A38-ACT-SHARDS", "A38-ACT-MAST"]], [0, 1, ["NORTHSHORE_2", "REPORTER_3"], []], [0, 2, ["REPORTER_3"], []]];
    } forEach ["GUR", ""];
} forEach ["INTRO", "S1_DONE", "S2_START", "S2_ENGAGED", "S2_DONE", "S3_DONE", "S4_START", "ACT_END", "LANDING", "HOLD_RELEASE", "FIRST_SHOT", "REPORTER_EVIDENCE"];
private _split = 0;
{
    private _text = _x;
    private _parts = [_text, 220] call A38_fnc_radioChunks;
    if (count _parts > 1) then { _split = _split + 1; };
    if ((_parts joinString " ") != _text) then { ["words lost", _text] call A38T_fail; };
    { if (count _x > 220 || {count _x == 0}) then { ["size of a part", _x] call A38T_fail; }; } forEach _parts;
} forEach _texts;
if (_split == 0) then { "the long lines of the story are not split" call A38T_fail; };
if !((["коротко", 220] call A38_fnc_radioChunks) isEqualTo ["коротко"]) then { "a short line stays one" call A38T_fail; };
private _one = ["один два три четыре пять шесть семь", 20] call A38_fnc_radioChunks;
if (({ count _x > 20 } count _one) != 0 || {(_one joinString " ") != "один два три четыре пять шесть семь"}) then { ["a sentence over the limit", _one] call A38T_fail; };
if (([["Первая фраза. Вторая фраза."] select 0, 26] call A38_fnc_radioChunks) select 0 != "Первая фраза.") then { "a part ends on a sentence" call A38T_fail; };
`);
});

test('SQF-VM: text from outside the mission cannot break the markup', () => {
 runSqf('escape', `
private _got = ["ОРА & ОСПД <5 км>"] call A38_fnc_textEscape;
if !(_got isEqualTo "ОРА &amp; ОСПД &lt;5 км&gt;") then { ["escape", _got] call A38T_fail; };
if !((["плавный текст"] call A38_fnc_textEscape) isEqualTo "плавный текст") then { "plain text changed" call A38T_fail; };
`);
});

// Everything above is dead code in the game until CfgFunctions can find it.
test('static: CfgFunctions points at the new folders', () => {
 const hpp = read('config/functions.hpp');
 for (const name of ['sofAct', 'sofSupport', 'sofOps']) {
  assert.match(hpp, new RegExp(String.raw`class ${name}\s*\{\s*file = "functions\\${name}";`), name);
 }
});
