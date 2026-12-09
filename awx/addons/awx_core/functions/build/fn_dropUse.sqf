/*
    AWX_fnc_dropUse  (server; clients remoteExecCall it from AWX_fnc_buildHub)
    A player jumps on a drop point: the player must stand in a hub (base or FOB) of the
    side, the point must be active with jumps left. One jump is used and the client gets
    AWX_fnc_buildJump with the point position.

    Arguments: 0 <NUMBER> drop point id, 1 <OBJECT> player
*/
params [["_id", -1, [0]], ["_caller", objNull, [objNull]]];
if (!isServer || {isNil "AWX_buildDrops"}) exitWith {};
if (isNull _caller || {!([_caller] call AWX_fnc_isPlayerFactionUnit)} || {vehicle _caller != _caller}) exitWith {};
private _side = call AWX_fnc_playerSideValue;
private _hub = ([_side] call AWX_fnc_buildAreas) findIf { (_x select 2) in ["base", "fob"] && {(_caller distance2D (_x select 0)) <= (_x select 1)} };
if (_hub < 0) exitWith { ["Точка сброса", "Прыжок только с базы или передовой базы."] remoteExecCall ["A3A_fnc_customHint", _caller] };
private _i = AWX_buildDrops findIf { (_x select 0) == _id && {(_x select 2) > serverTime} && {(_x select 3) > 0} };
if (_i < 0) exitWith { ["Точка сброса", format ["Отказ: %1.", ["noUses"] call AWX_fnc_buildReason]] remoteExecCall ["A3A_fnc_customHint", _caller] };
private _drop = AWX_buildDrops select _i;
_drop set [3, (_drop select 3) - 1];
[_drop] call AWX_fnc_dropMarker;
publicVariable "AWX_buildDrops";
[_drop select 1] remoteExecCall ["AWX_fnc_buildJump", _caller];
["build: %1 jumps on drop point %2 (%3 left)", name _caller, _id, _drop select 3] call AWX_fnc_log;
