/* Server-owned population and event director. Only trust deltas survive a save. */
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};

A38_WORLD_TOWNS = createHashMapFromArray [
    ["W_PERTH", 72], ["W_LEONORA", 42], ["W_NULLARBOR", 10], ["NW_WILLARE", -22],
    ["N_DARWIN", 49], ["C_ALICE", -38], ["C_PINEGAP", 3], ["C_COOBER", -64],
    ["S_PORTLINCOLN", 34], ["S_ADELAIDE", 12], ["S_TAILEM", -59], ["SE_MILDURA", -43],
    ["SE_MELBOURNE", 21], ["E_BROKENHILL", -70], ["E_BATHURST", -51], ["E_SYDNEY", -18],
    ["NE_TOOWOOMBA", -41], ["NE_BRISBANE", -7], ["NE_MOUNTISA", 2],
    ["NE_CAIRNS", -32], ["T_HOBART", 53]
];
private _ids = A38_SECTORS apply { _x select S_ID };
private _validDeltas = {
    params ["_rows"];
    if !(_rows isEqualType []) exitWith { [] };
    (_rows select {
        _x isEqualType [] && {count _x == 2} && {(_x select 0) in _ids}
        && {(_x select 1) isEqualType 0} && {abs (_x select 1) <= 100}
    }) select [0, count _ids]
};
private _stored = A38_EXT getOrDefault ["WORLD", []];
if !(_stored isEqualType []) then { _stored = []; };
private _towns = [_stored param [0, []]] call _validDeltas;
private _people = [];
{
    if (_x isEqualType [] && {count _x == 2} && {(_x select 0) isEqualType ""}
        && {count (_x select 0) <= 32} && {(_x select 0) != ""}) then {
        _people pushBack [_x select 0, [_x select 1] call _validDeltas];
    };
} forEach ((_stored param [1, [], [[]]]) select [0, 128]);
private _seen = (_stored param [2, [], [[]]]) select { _x isEqualType "" && {count _x <= 64} };
A38_EXT set ["WORLD", [_towns, _people, _seen select [0, 120]]];

A38_WORLD_INTEL = createHashMap;
A38_WORLD_SPOTTED = createHashMap;
A38_WORLD_DWELL = createHashMap;
A38_WORLD_ASSETS = [];
A38_WORLD_NEXT_TICK = 0;
A38_WORLD_NEXT_DIAG = diag_tickTime + 60;
A38_WORLD_NEXT_EVENT = diag_tickTime + 60 + random 55;
A38_WORLD_NEXT_STRIKE = diag_tickTime + 180;
A38_WORLD_EVENT_SLOT = 0;
A38_WORLD_EVENT_TOWNS = createHashMap;
// Aircraft are those of the contingents, without vanilla, and the air forces of RHS, which are factions of their own.
private _planes = [[], []];
{ if ((_x select 1) in [SIDE_W, SIDE_E]) then { (_planes select (_x select 1)) append (_x select 8); }; } forEach A38_POOLS;
A38_tmpAir = ["rhs_faction_usaf", "rhs_faction_usn", "rhs_faction_vvs", "rhs_faction_vvs_c"];
{
    (_planes select ([SIDE_W, SIDE_E] select ((getText (_x >> "faction")) in ["rhs_faction_vvs", "rhs_faction_vvs_c"]))) pushBackUnique configName _x;
} forEach ("getNumber (_x >> 'scope') == 2 && {getText (_x >> 'faction') in A38_tmpAir} && {getNumber (_x >> 'isUav') != 1} && {(configName _x) isKindOf 'Plane'}" configClasses (configFile >> "CfgVehicles"));
A38_tmpAir = nil;
private _word = { ".*(?:^|[^a-z])(?:" + _this + ")(?![a-z]).*/" };
private _noCombat = "bomber|b[-_ ]?(?:1|2|52)[a-z0-9]*|tu[-_ ]?(?:22|95|160)[a-z0-9]*|h[-_ ]?6[a-z0-9]*|c[-_ ]?(?:47|130|160|295|400)[a-z0-9]*|ac[-_ ]?47|an[-_ ]?(?:2|12|26|72|124)[a-z0-9]*|antonov|il[-_ ]?76[a-z0-9]*|li[-_ ]?2|y[-_ ]?(?:8|9|20)[a-z0-9]*|blackfish|v[-_ ]?44|osprey|mv[-_ ]?22|cargo|transport|cessna|skymaster|caesar|dc[-_ ]?3";
private _striker = "a[-_ ]?10[a-z0-9]*|su[-_ ]?(?:24|25)[a-z0-9]*|wipeout|neophron|buzzard|l[-_ ]?159[a-z0-9]*|l[-_ ]?39[a-z0-9]*|tucano|cas|il[-_ ]?2|yak[-_ ]?130|ov[-_ ]?10|am[-_ ]?x|harrier|av[-_ ]?8[a-z0-9]*";
private _armed = {
    private _cfg = configFile >> "CfgVehicles" >> _this;
    private _weapons = getArray (_cfg >> "weapons");
    { _weapons append getArray (_x >> "weapons"); } forEach ("true" configClasses (_cfg >> "Turrets"));
    isClass (_cfg >> "Components" >> "TransportPylonsComponent")
        || {(_weapons findIf { private _w = toLower _x; (_w find "flare") < 0 && {(_w find "fake") < 0} && {(_w find "laser") < 0} && {(_w find "smoke") < 0} }) >= 0}
};
A38_WORLD_AIR = [[], []];
A38_WORLD_FIGHTERS = [[], []];
A38_WORLD_STRIKERS = [[], []];
{
    private _side = _forEachIndex;
    {
        private _name = toLower (_x + " " + getText (configFile >> "CfgVehicles" >> _x >> "displayName"));
        if !(_name regexMatch (_noCombat call _word)) then {
            if (_x call _armed) then {
                (A38_WORLD_AIR select _side) pushBackUnique _x;
                ([A38_WORLD_FIGHTERS, A38_WORLD_STRIKERS] select (_name regexMatch (_striker call _word)) select _side) pushBackUnique _x;
            };
        };
    } forEach _x;
    if (count (A38_WORLD_FIGHTERS select _side) == 0) then { A38_WORLD_FIGHTERS set [_side, +(A38_WORLD_STRIKERS select _side)]; };
    if (count (A38_WORLD_STRIKERS select _side) == 0) then { A38_WORLD_STRIKERS set [_side, +(A38_WORLD_FIGHTERS select _side)]; };
} forEach _planes;
// Air defence of an air task. A stationary vanilla launcher is the last resort, the only vanilla piece left.
A38_WORLD_AA = [];
{
    if ((_x select 1) == SIDE_E) then {
        A38_WORLD_AA append (((_x select 4) + (_x select 5) + (_x select 6) + (_x select 9)) select {
            (toLower _x) regexMatch ".*(?:tunguska|2s6|zsu|shilka|zu[-_ ]?23|pgz|strela|_aa(?:_|$)).*/"
        });
    };
} forEach A38_POOLS;
A38_WORLD_AA = A38_WORLD_AA arrayIntersect A38_WORLD_AA;
if (count A38_WORLD_AA == 0) then { A38_WORLD_AA = ["O_SAM_System_04_F"] select { isClass (configFile >> "CfgVehicles" >> _x) }; };
A38_WORLD_BOMBERS = [
    "RHS_TU95MS_vvs_tambov", "RHS_TU95MS_vvs_irkutsk", "RHS_TU95MS_vvs_dubna",
    "RHS_TU95MS_vvs_chelyabinsk", "RHS_TU95MS_vvs_old"
] select {isClass (configFile >> "CfgVehicles" >> _x) && {_x isKindOf "Plane"}};
["WORLD", ["population=%1 air=%2/%3 nativeTu95=%4 fighters=%5 strikers=%6 aa=%7",
    count A38_WORLD_TOWNS, count (A38_WORLD_AIR select 0), count (A38_WORLD_AIR select 1),
    count A38_WORLD_BOMBERS > 0 && {!isNil "rhs_fnc_tu95_AI_launch"}, A38_WORLD_FIGHTERS, A38_WORLD_STRIKERS, A38_WORLD_AA
]] call A38_fnc_log;
