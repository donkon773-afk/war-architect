/*
    A38_fnc_sofOpsHunt — one pass of an SOF_HUNT scene.

    params: ["team", 5, "seconds", 600, "side", "E"|"G"]
    The object appears at the operation point, the saboteurs at a road 1000-1400 m from it, out of sight and
    within reach of the nearest accepted human, and walk to it. Once on their way they do not wait for anyone.
    OP_DATA[8] is the time since they started. A man who has not reached the object when "seconds" run out
    counts as there, so a lost AI path cannot hold the scene forever. OP_DATA[10] is how many are out of it:
    after a load only the others come back, from far away, and their walk is timed from the start.
    Success: no living man who is not captive; an accepted player detains one with the task action
    (A38_fnc_sofInteract). Failure: living men at the object for 120 s.

    Params and returns: see A38_fnc_sofOpsEvac.
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_op", "_scene", "_cfg", "_players", "_dt", "_nearest", "_range"];
private _data = _op select OP_DATA;
private _id = _op select OP_ID;
private _east = (_cfg getOrDefault ["side", "E"]) != "G";
private _base = getMarkerPos "A38_base";

private _object = _scene getOrDefault ["object", objNull];
if (isNull _object && {!isNull _nearest} && {_range <= 1200}) then {
    private _class = ["Box_NATO_Equip_F", "Land_DataTerminal_01_F"] select _east;
    if !(isClass (configFile >> "CfgVehicles" >> _class)) then { _class = "Land_Laptop_unfolded_F"; };
    private _at = (_op select OP_POS) findEmptyPosition [0, 60, _class];
    if (count _at != 3) then { _at = +(_op select OP_POS); };
    _object = createVehicle [_class, _at, [], 0, "CAN_COLLIDE"];
    if (!isNull _object) then {
        _object allowDamage false;
        _scene set ["object", _object];
        _scene set ["pos", getPosATL _object];
        (_scene get "props") pushBack _object;
        A38_SOF_OBJECTS set [_id, [_object, grpNull, diag_tickTime]];
    };
};
if (isNull _object) exitWith { "" };

private _team = _scene getOrDefault ["team", []];
if (count _team == 0) exitWith {
    if (!isNull _nearest) then {
        private _at = ["PLACE", getPosATL _object, 1000, 1400, _base getDir _object, [getPosATL _nearest, 1200]] call A38_fnc_sofOpsSpawn;
        if (count _at == 3) then {
            private _out = _data param [10, 0];
            private _grp = ["GROUP", _scene, [SIDE_G, SIDE_E] select _east, "", ((_cfg getOrDefault ["team", 5]) - _out) max 1, _at, "AWARE"] call A38_fnc_sofOpsSpawn;
            if (!isNull _grp) then {
                { _x setVariable ["A38_sofOp", _id, true]; } forEach units _grp;
                (_grp addWaypoint [getPosATL _object, 6]) setWaypointType "MOVE";
                (_grp addWaypoint [getPosATL _object, 6]) setWaypointType "HOLD";
                _scene set ["team", units _grp];
                _scene set ["out", _out];
                _scene set ["sticky", true];
                _data set [8, 0];
                if ((_data select 1) == 0) then {
                    ["INTEL", "Дозор", "Вижу их, сошли с дороги. Идут к объекту, не спешат.", _players apply { _x select 1 }] call A38_fnc_radioSay;
                };
                _data set [1, 1];
            };
        };
    };
    ""
};

private _left = _team select { alive _x && {!captive _x} };
if (count _left == 0) exitWith { "DONE" };
_data set [10, (_scene getOrDefault ["out", 0]) + count _team - count _left];
// A reward goes to those near the last of them, not to those who stayed at the object.
_scene set ["pos", getPosATL (_left select 0)];
private _elapsed = (_data select 8) + _dt;
_data set [8, _elapsed];
private _there = _elapsed >= (_cfg getOrDefault ["seconds", 600]) || {(_left findIf { _x distance2D _object < 30 }) >= 0};
private _stay = [0, (_scene getOrDefault ["stay", 0]) + _dt] select _there;
if (_stay > 0 && {!(_scene getOrDefault ["warned", false])}) then {
    _scene set ["warned", true];
    ["INTEL", "Дозор", "Они у объекта. У вас две минуты.", _players apply { _x select 1 }] call A38_fnc_radioSay;
};
_scene set ["stay", _stay];
if (_stay >= 120) exitWith { "FAILED" };
""
