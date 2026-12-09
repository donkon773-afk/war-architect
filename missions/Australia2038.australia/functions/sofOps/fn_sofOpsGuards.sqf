/*
    A38_fnc_sofOpsGuards — the guards of a SOF_DEMOLISH with params ["guards", n].

    The object itself and the action on it stay in the common branch of A38_fnc_sofSceneTick, this only puts
    men around the point when an accepted human comes close. They belong to the sector's enemy, the ORA where
    it holds the sector and the OSPD elsewhere. OP_DATA[8] counts the fallen, so a player who leaves and
    comes back does not meet them again.

    Params and returns: see A38_fnc_sofOpsEvac. Always "": the common branch ends the operation.
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_op", "_scene", "_cfg", "_players", "_dt", "_nearest", "_range"];
private _data = _op select OP_DATA;
private _men = _scene get "men";

if (count _men == 0) exitWith {
    private _count = (_cfg getOrDefault ["guards", 6]) - (_data select 8);
    if (_count > 0 && {!isNull _nearest} && {_range <= 1200}) then {
        private _centre = _op select OP_POS;
        private _sid = _op select OP_SECTOR;
        private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
        private _side = if (_j >= 0 && {((A38_SECTORS select _j) select S_OWNER) == SIDE_G}) then { SIDE_G } else { SIDE_E };
        private _grp = ["GROUP", _scene, _side, "", _count, _centre, "SAFE"] call A38_fnc_sofOpsSpawn;
        if (!isNull _grp) then {
            _scene set ["fallen", _data select 8];
            _grp setSpeedMode "LIMITED";
            for "_i" from 0 to 3 do {
                private _wp = _grp addWaypoint [_centre getPos [45, _i * 90], 5];
                _wp setWaypointType (["MOVE", "CYCLE"] select (_i == 3));
            };
        };
    };
    ""
};

_data set [8, (_scene getOrDefault ["fallen", 0]) + ({ !alive _x } count _men)];
""
