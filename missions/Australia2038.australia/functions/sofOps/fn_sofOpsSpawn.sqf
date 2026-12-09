/*
    A38_fnc_sofOpsSpawn — the spawn helper of the scripted scenes.

    ["PLACE", anchor, min, max, bearing, leash, clear] -> [x, y, 0] or []
        A land point min..max metres from the anchor around the bearing, on a road when one is close,
        at least clear metres (default 900) from every human. leash [pos, metres] keeps the first tries
        that close to pos, the last tries drop it and widen to the full circle.
    ["GROUP", scene, side, faction, count, pos, stance] -> group or grpNull
        One group of scene fighters, recorded in the scene. side: SIDE_W, SIDE_E, SIDE_G. faction: a pool id,
        "" takes any pool of the side. stance "COMBAT" is the hot one: A38_hostile, weapons free.
        Any other stance is a plain behaviour. grpNull postpones the wave to a later pass: one group per
        pass, 16 living AI per scene, 32/48/64 for all scenes by A38_Profile.

    Men always get a group of the requested side, whatever their class declares, as in A38_fnc_physSpawn.
    They stay local to the server: scene groups are not in A38_PHYS, so nothing hands them to a headless client.
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_mode"];

if (_mode == "PLACE") exitWith {
    params ["", "_anchor", "_min", "_max", "_bearing", ["_leash", []], ["_clear", 900]];
    private _humans = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };
    private _found = [];
    for "_try" from 0 to 15 do {
        private _spread = 60 + 12 * _try;
        private _p = _anchor getPos [_min + random (_max - _min), _bearing + random (2 * _spread) - _spread];
        private _roads = _p nearRoads 150;
        if (count _roads > 0) then { _p = getPosATL (_roads select 0); };
        private _inMap = (_p select 0) > 100 && {(_p select 1) > 100} && {(_p select 0) < worldSize - 100} && {(_p select 1) < worldSize - 100};
        private _leashed = _try >= 12 || {count _leash != 2} || {(_p distance2D (_leash select 0)) <= (_leash select 1)};
        if (_inMap && {_leashed} && {!surfaceIsWater _p} && {(_humans findIf { _x distance2D _p < _clear }) < 0}) exitWith {
            _found = [_p select 0, _p select 1, 0];
        };
    };
    _found
};

params ["", "_scene", "_side", "_faction", "_count", "_pos", ["_stance", "COMBAT"]];
private _cap = [32, 48, 64] select ((["A38_Profile", 1] call BIS_fnc_getParamValue) min 2);
private _here = { alive _x } count (_scene get "men");
private _all = 0;
{ _all = _all + ({ alive _x } count ((A38_SOFOPS_SCENES get _x) get "men")); } forEach (keys A38_SOFOPS_SCENES);
if (A38_SOFOPS_PASS >= 1 || {_here + _count > 16} || {_all + _count > _cap}) exitWith { grpNull };

private _pools = A38_POOLS select { (_x select 1) == _side && {count (_x select 3) > 0} };
private _named = _pools select { (_x select 0) == _faction };
if (count _named > 0) then { _pools = _named; };
if (count _pools == 0) exitWith { grpNull };
private _classes = (selectRandom _pools) select 3;

private _grp = createGroup [[west, east, independent] select _side, true];
if (isNull _grp) exitWith { grpNull };
private _men = [];
for "_i" from 1 to _count do {
    private _man = _grp createUnit [selectRandom _classes, _pos, [], 8, "FORM"];
    if (!isNull _man) then {
        _man setSkill A38_SKILL;
        _men pushBack _man;
    };
};
if (count _men == 0) exitWith {
    deleteGroup _grp;
    grpNull
};

_grp setBehaviour _stance;
if (_stance == "COMBAT") then {
    _grp setVariable ["A38_hostile", true, true];
    _grp setCombatMode "RED";
} else {
    _grp setCombatMode "YELLOW";
};
(_scene get "men") append _men;
(_scene get "groups") pushBack _grp;
A38_SOFOPS_PASS = A38_SOFOPS_PASS + 1;
_grp
