/*
    AWX_fnc_missionAbandon  (server; clients remoteExec it from AWX_fnc_missionShow)
    A player of the side gives up an active mission: no reward, the task fails, the cargo truck stays.

    Arguments: 0 <NUMBER> mission id, 1 <OBJECT> player
*/
params [["_id", -1, [0]], ["_caller", objNull, [objNull]]];
if (!isServer || {isNil "AWX_missionList"}) exitWith {};
if (isNull _caller || {!([_caller] call AWX_fnc_isPlayerFactionUnit)}) exitWith {};
private _i = AWX_missionList findIf { (_x get "id") == _id };
if (_i < 0) exitWith {};
[AWX_missionList select _i, "fail:abandoned"] call AWX_fnc_missionFinish;
