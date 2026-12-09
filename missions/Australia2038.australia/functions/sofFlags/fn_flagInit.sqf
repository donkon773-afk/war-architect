/*
    A38_fnc_flagInit — a flag in the centre of every district (server).

    A district changes hands by its flag, as in Antistasi: clear the enemy out, walk up to the flag, hold the action
    until it reaches 100%. The flags are not saved: they follow the owner of the sector from A38_fnc_flagTick.

    A38_FLAGS     HASHMAP sector id -> flag
    A38_FLAG_LIST the flags, for the clients
    A38_FLAG_OPEN sector ids whose flag can be raised now, published by A38_fnc_flagTick
    A38_FLAG_QUEUE [[unit, sector id], ...] raised flags, the loop applies them
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
A38_FLAGS = createHashMap;
A38_FLAG_SHOWN = createHashMap;
A38_FLAG_OPEN = [];
A38_FLAG_QUEUE = [];
private _list = [];
{
    private _centre = _x select S_POS;
    private _spot = _centre findEmptyPosition [0, 60, "Flag_White_F"];
    if (count _spot != 3) then { _spot = +_centre; };
    private _flag = createVehicle ["Flag_White_F", _spot, [], 0, "CAN_COLLIDE"];
    if (!isNull _flag) then {
        _flag allowDamage false;
        _flag setVariable ["A38_sector", _x select S_ID, true];
        A38_FLAGS set [_x select S_ID, _flag];
        _list pushBack _flag;
    };
} forEach A38_SECTORS;
A38_FLAG_LIST = _list;
publicVariable "A38_FLAG_LIST";
publicVariable "A38_FLAG_OPEN";
["ACT", ["flags: %1 of %2 districts", count _list, count A38_SECTORS]] call A38_fnc_log;
