/*
    A38_fnc_playerRecord — stores a player's position, direction and loadout under his UID (server).
    Params: 0: OBJECT player unit, 1: STRING UID from HandleDisconnect (optional)
    Returns: ARRAY player record [uid, state, points, rank]
*/
#include "..\..\a38_macros.hpp"
params ["_unit", ["_uid", ""]];

// Only local server code can supply the UID from the disconnect event.
if (!isServer || {_uid != "" && {isRemoteExecuted}}) exitWith { [] };
if (_uid == "") then { _uid = getPlayerUID _unit; };
if (_uid == "") then { _uid = "_SP_PLAYER_"; };
private _i = A38_PLAYERS findIf { (_x select PL_UID) == _uid };
if (_i < 0) then { _i = A38_PLAYERS pushBack [_uid, [], 0, 0]; };
private _rec = A38_PLAYERS select _i;
if (alive _unit) then { _rec set [PL_STATE, [getPosATL _unit, getDir _unit, getUnitLoadout _unit, _unit getVariable ["A38_sofOrigin", A38_ORIGIN]]]; };
_rec
