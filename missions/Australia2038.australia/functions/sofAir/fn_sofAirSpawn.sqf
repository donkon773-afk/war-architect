/*
    A38_fnc_sofAirSpawn — one crewed aircraft or ground vehicle of an air task (server).

    These stay outside the budget of A38_fnc_sofWorldSpawn on purpose: the director removes what no player is
    near, and a task has to exist before its pilot gets there.

    Params: 0 STRING class, 1 SIDE side, 2 ARRAY position, 3 NUMBER height, 0 on the ground, 4 NUMBER heading, 5 NUMBER speed m/s
    Returns: [vehicle, group], [objNull, grpNull] when it could not be made
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith { [objNull, grpNull] };
params ["_class", "_side", "_pos", ["_height", 0], ["_dir", 0], ["_speed", 0]];
if !(isClass (configFile >> "CfgVehicles" >> _class)) exitWith { [objNull, grpNull] };
private _air = _height > 0;
private _at = [_pos select 0, _pos select 1, _height];
if (!_air) then {
    _at = _pos findEmptyPosition [0, 150, _class];
};
if (count _at != 3 || {!_air && {surfaceIsWater _at}}) exitWith { [objNull, grpNull] };
private _veh = createVehicle [_class, _at, [], 0, ["NONE", "FLY"] select _air];
if (isNull _veh) exitWith { [objNull, grpNull] };
_veh setDir _dir;
if (_air) then {
    _veh setPosATL _at;
    _veh setVelocity [sin _dir * _speed, cos _dir * _speed, 0];
    _veh flyInHeight _height;
};
createVehicleCrew _veh;
private _men = crew _veh;
if (count _men == 0) exitWith {
    deleteVehicle _veh;
    [objNull, grpNull]
};
private _group = group (_men select 0);
if (side _group != _side) then {
    private _own = createGroup [_side, true];
    _men joinSilent _own;
    _group = _own;
};
{ _x setSkill A38_SKILL; } forEach _men;
[_veh, _group]
