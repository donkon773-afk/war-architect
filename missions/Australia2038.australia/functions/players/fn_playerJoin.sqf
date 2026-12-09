/*
    A38_fnc_playerJoin — server side of a player's arrival (initPlayerServer.sqf), also for JIP.
    Sends the stored state of this UID (or a fresh one) to the client.
    Params: 0: OBJECT player unit
*/
#include "..\..\a38_macros.hpp"
params ["_unit"];
if (!isServer) exitWith {};
waitUntil { sleep 0.1; isNull _unit || {!isNil "A38_READY" && {A38_READY}} };
if (isNull _unit || {!isPlayer _unit} || {_unit isKindOf "HeadlessClient_F"}) exitWith {};

private _until = diag_tickTime + 30;
if (isMultiplayer) then {
    waitUntil { sleep 0.1; isNull _unit || {getPlayerUID _unit != ""} || {diag_tickTime >= _until} };
};
if (isNull _unit || {!isPlayer _unit}) exitWith {};
private _uid = getPlayerUID _unit;
if (isMultiplayer && {_uid == ""}) exitWith {};
if (_uid == "") then { _uid = "_SP_PLAYER_"; };
private _i = A38_PLAYERS findIf { (_x select PL_UID) == _uid };
private _rec = if (_i < 0) then { A38_PLAYERS select (A38_PLAYERS pushBack [_uid, [], RANK_POINTS select 1, 1]) } else { A38_PLAYERS select _i };
if ((_rec select PL_RANK) < 1) then {
    _rec set [PL_POINTS, (_rec select PL_POINTS) max (RANK_POINTS select 1)];
    _rec set [PL_RANK, 1];
};
private _profiles = A38_EXT getOrDefault ["SOF", []];
private _selected = _profiles findIf { (_x select 0) == _uid };
private _origin = "";
private _class = A38_PLAYER_CLASS;
if (_selected >= 0) then {
    private _profile = _profiles select _selected;
    _origin = _profile select 1;
    _class = _profile select 2;
    _unit setVariable ["A38_sofOrigin", _origin, true];
};
_unit setVariable ["A38_sofTeamAttached", false];
[_uid] call A38_fnc_walletGet;
[] call A38_fnc_walletPublish;
private _autoOrigin = if (A38_QA) then { A38_ORIGIN } else { "" };
[_rec select PL_STATE, _rec select PL_POINTS, _rec select PL_RANK, _class, _unit, _origin, _autoOrigin] remoteExec ["A38_fnc_playerRestore", _unit];
{
    if ((_x select OP_STATE) == "ACTIVE" && {[_uid, "ACCEPTED"] in (_x select OP_PLAYERS)}) then {
        private _pos = _x select OP_POS;
        if ((_x select OP_CAT) in ["MAIN", "SOF"]) then {
            private _data = _x select OP_DATA;
            if (((_data param [3, ""]) == _uid || {(_x select OP_KIND) == "SOF_EVAC"}) && {count (_data param [2, []]) == 3}) then { _pos = _data select 2; };
        };
        [_x select OP_ID, _x select OP_TITLE, _x select OP_DESC, _pos, "ASSIGNED"] remoteExec ["A38_fnc_opTask", _unit];
    };
} forEach A38_OPS;
[] call A38_fnc_playersPublish;
if (_selected >= 0) then {
    [_unit, _uid] spawn {
        params ["_unit", "_uid"];
        private _until = diag_tickTime + 90;
        waitUntil { sleep 0.2; isNull _unit || {_unit getVariable ["A38_sofReady", false]} || {diag_tickTime >= _until} };
        [_unit, _uid] call A38_fnc_sofTeam;
    };
};
["PLAYER", ["%1 joined: rank %2, points %3, stored state %4", _uid, _rec select PL_RANK, _rec select PL_POINTS, count (_rec select PL_STATE) == 4]] call A38_fnc_log;
