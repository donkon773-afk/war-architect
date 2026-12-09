/*
    A38_fnc_playerReward — service points for an operation; a new rank widens the player's authority.
    Params: 0 ARRAY uids, 1 NUMBER points, 2 STRING operation title
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_uids", "_points", "_title"];

{
    private _uid = _x;
    private _i = A38_PLAYERS findIf { (_x select PL_UID) == _uid };
    if (_i >= 0) then {
        private _rec = A38_PLAYERS select _i;
        private _old = _rec select PL_RANK;
        _rec set [PL_POINTS, (_rec select PL_POINTS) + _points];
        _rec set [PL_RANK, [_rec select PL_POINTS] call A38_fnc_rankOf];
        private _credits = _points * (missionNamespace getVariable ["A38_REWARD_RATE", 5]);
        [_uid, _credits, false] call A38_fnc_walletAdd;
        private _unit = allPlayers select { (getPlayerUID _x == _uid) || {_uid == "_SP_PLAYER_" && {getPlayerUID _x == ""}} };
        if (count _unit > 0) then {
            private _text = format ["«%1» выполнена: +%2 очков службы, +%3 снабжения.", _title, _points, _credits];
            if ((_rec select PL_RANK) > _old) then { _text = _text + format [" Новое назначение: %1.", RANK_NAMES select (_rec select PL_RANK)]; };
            [_text, _rec select PL_POINTS, _rec select PL_RANK] remoteExec ["A38_fnc_playerNotify", _unit select 0];
        };
        ["PLAYER", ["%1 +%2 points for %3, rank %4", _uid, _points, _title, _rec select PL_RANK]] call A38_fnc_log;
    };
} forEach _uids;
[] call A38_fnc_playersPublish;
[] call A38_fnc_walletPublish;
