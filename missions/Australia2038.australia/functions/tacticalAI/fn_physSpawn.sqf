/*
    A38_fnc_physSpawn — creates engine units for one virtual formation.

    Spawned men are a sample of the formation: at most A38_PROFILE#1 men plus
    vehicles by type. Their survival fraction is written back by A38_fnc_physSync.
    Units are always created in a group of the formation's side, whatever side
    their class config declares. The activation tick transfers the new groups to
    a headless client after issuing their first orders.

    Params: 0: NUMBER index in A38_FORMATIONS
*/
#include "..\..\a38_macros.hpp"
params ["_idx"];

private _f = A38_FORMATIONS select _idx;
private _poolIdx = A38_POOLS findIf { (_x select 0) == (_f select F_FACTION) };
if (_poolIdx < 0) exitWith { ["PHYS", ["no faction pool for %1", _f select F_ID]] call A38_fnc_log; };
private _pool = A38_POOLS select _poolIdx;
private _inf = _pool select 3;
if (count _inf == 0) exitWith { ["PHYS", ["faction %1 has no infantry classes, %2 stays virtual", _f select F_FACTION, _f select F_ID]] call A38_fnc_log; };

private _side = [west, east, independent] select (_f select F_SIDE);
private _type = _f select F_TYPE;
private _center = _f select F_POS;
private _safePos = {
    params ["_min", "_max"];
    private _p = [_center, _min, _max, 4, 0, 0.4, 0, [], [_center, _center]] call BIS_fnc_findSafePos;
    [_p select 0, _p select 1, 0]
};

private _vehPool = switch (_type) do {
    case "MOT": { _pool select 4 };
    case "MECH": { [_pool select 5, _pool select 4] select (count (_pool select 5) == 0) };
    case "ARM": { _pool select 6 };
    case "AIR": { _pool select 7 };
    case "LOG": { [_pool select 9, _pool select 4] select (count (_pool select 9) == 0) };
    default { [] };
};
private _men = (ceil ((_f select F_STR) min (A38_PROFILE select 1))) max 1;
private _vehCount = if (count _vehPool == 0) then { 0 } else {
    switch (_type) do {
        case "ARM": { ((round ((_f select F_STR) / 6)) max 1) min 3 };
        case "AIR": { 1 };
        default { ((floor (_men / 6)) max 1) min 3 };
    }
};
if (_type in ["ARM", "AIR"] && {_vehCount > 0}) then { _men = 0; };

private _groups = [];
private _vehicles = [];
for "_v" from 1 to _vehCount do {
    private _air = _type == "AIR";
    private _pos = if (_air) then { [_center select 0, _center select 1, 300] } else { [10, 250] call _safePos };
    private _veh = createVehicle [selectRandom _vehPool, _pos, [], 0, ["NONE", "FLY"] select _air];
    createVehicleCrew _veh;
    private _crewGroup = group effectiveCommander _veh;
    private _grp = createGroup [_side, true];
    (crew _veh) joinSilent _grp;
    if (!isNull _crewGroup && {_crewGroup != _grp}) then { deleteGroup _crewGroup; };
    { _x setVariable ["A38_fid", _f select F_ID]; _x setSkill A38_SKILL; } forEach units _grp;
    _veh setVariable ["A38_fid", _f select F_ID];
    _groups pushBack _grp;
    _vehicles pushBack _veh;
};

private _left = _men;
while {_left > 0} do {
    private _n = _left min 8;
    private _grp = createGroup [_side, true];
    private _pos = [0, 200] call _safePos;
    for "_u" from 1 to _n do {
        private _unit = _grp createUnit [selectRandom _inf, _pos, [], 10, "FORM"];
        _unit setVariable ["A38_fid", _f select F_ID];
        _unit setSkill A38_SKILL;
    };
    _groups pushBack _grp;
    _left = _left - _n;
};

private _spawned = 0;
{ _spawned = _spawned + count units _x; } forEach _groups;
if (_spawned == 0) exitWith {
    { deleteVehicle _x; } forEach _vehicles;
    ["PHYS", ["%1 produced no units", _f select F_ID]] call A38_fnc_log;
};

A38_PHYS pushBack [_f select F_ID, _groups, _vehicles, _spawned, _f select F_STR];
_f set [F_PHYS, true];
[_idx] call A38_fnc_physOrders;

if (A38_DEBUG) then { ["PHYS", ["spawned %1 (%2 %3): %4 men, %5 vehicles", _f select F_ID, _f select F_FACTION, _type, _spawned, count _vehicles]] call A38_fnc_log; };
