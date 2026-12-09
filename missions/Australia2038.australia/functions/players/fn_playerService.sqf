/*
    A38_fnc_playerService — resources the HQ issues to a player of sufficient rank (server).

    SQUAD  rank 1+  four soldiers of the player's faction join his group      (donor -4)
    UAV    rank 2+  reconnaissance drone and terminal
    ARMOR  rank 3+  an armoured vehicle of the player's faction at the base   (donor -6)
    HELI   rank 4+  a helicopter at Perth airport, only while Perth is held   (donor -6)
    Men come from the nearest West formation that can spare them, the same rule as SQUAD support
    (A38_fnc_supportCaps): supply eats the command reserve in the first minutes. Each service has a
    30 minute cooldown per player.

    Params: 0 OBJECT player, 1 STRING service
*/
#include "..\..\a38_macros.hpp"
params [["_unit", objNull, [objNull]], ["_service", "", [""]]];
if (!isServer || {!alive _unit} || {!isPlayer _unit} || {side group _unit != west}) exitWith {};
if (isMultiplayer && {remoteExecutedOwner != owner _unit}) exitWith {};

private _reply = { params ["_text"]; [_text] remoteExec ["A38_fnc_playerMessage", _unit]; };
private _uid = getPlayerUID _unit;
if (_uid == "") then { _uid = "_SP_PLAYER_"; };
private _rec = [_unit] call A38_fnc_playerRecord;
private _rank = _rec select PL_RANK;
private _need = ["SQUAD", "UAV", "ARMOR", "HELI"] find _service;
if (_need < 0) exitWith {};
if (_rank < _need + 1) exitWith { [format ["Нужно назначение «%1».", RANK_NAMES select (_need + 1)]] call _reply; };

if (isNil "A38_COOLDOWNS") then { A38_COOLDOWNS = []; };
private _cd = A38_COOLDOWNS findIf { (_x select 0) == _uid && {(_x select 1) == _service} };
if (_cd >= 0 && {A38_NOW < ((A38_COOLDOWNS select _cd) select 2)}) exitWith {
    [format ["Штаб сможет выделить это через %1 мин.", ceil ((((A38_COOLDOWNS select _cd) select 2) - A38_NOW) / 60)]] call _reply;
};

private _cost = [4, 0, 6, 6] select _need;
private _donor = [];
if (_cost > 0) then {
    private _best = 1e9;
    {
        private _f = _x;
        if ((_f select F_ALIVE) && {(_f select F_SIDE) == SIDE_W} && {!(_f select F_PHYS)} && {(_f select F_CMD) != "UA_HOLD"} && {(_f select F_TYPE) in ["INF", "MOT", "GAR"]} && {(_f select F_STR) >= 12}) then {
            private _sid = _f select F_SECTOR;
            private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
            if (_j >= 0 && {((A38_SECTORS select _j) select S_THREAT) < 60} && {((_f select F_POS) distance2D _unit) < _best}) then {
                _best = (_f select F_POS) distance2D _unit;
                _donor = _f;
            };
        };
    } forEach A38_FORMATIONS;
};
if (_cost > 0 && {count _donor == 0}) exitWith { ["Штаб не может выделить людей: свободных подразделений в тылу нет."] call _reply; };

private _origin = _unit getVariable ["A38_sofOrigin", A38_ORIGIN];
private _poolIndex = A38_POOLS findIf { (_x select 0) == _origin && {(_x select 1) == SIDE_W} };
if (_poolIndex < 0) exitWith { ["Штаб не нашёл резерв вашей фракции."] call _reply; };
private _pool = A38_POOLS select _poolIndex;
private _base = getMarkerPos "A38_base";
private _perth = A38_SECTORS select (A38_SECTORS findIf { (_x select S_ID) == "W_PERTH" });
if (_service == "HELI" && {(_perth select S_OWNER) != SIDE_W}) exitWith { ["Аэропорт Перта не удерживается."] call _reply; };
private _done = false;
switch (_service) do {
    case "SQUAD": {
        private _inf = _pool select 3;
        if (count _inf > 0) then {
            _done = [_unit, _inf, 4] call A38_fnc_spawnPlayerSquad;
        };
    };
    case "UAV": {
        private _pos = (getPosATL _unit) findEmptyPosition [3, 30, "B_UAV_01_F"];
        if (count _pos > 0) then {
            private _uav = createVehicle ["B_UAV_01_F", _pos, [], 0, "NONE"];
            if (!isNull _uav) then {
                createVehicleCrew _uav;
                if ((crew _uav findIf { alive _x }) >= 0) then {
                    ["UAV_TERMINAL", _unit] remoteExecCall ["A38_fnc_sofLogisticsEffect", _unit];
                    _done = true;
                } else {
                    deleteVehicle _uav;
                };
            };
        };
    };
    case "ARMOR": {
        private _list = (_pool select 5) + (_pool select 6);
        if (count _list == 0) then { _list = _pool select 4; };
        if (count _list > 0) then {
            private _cls = selectRandom _list;
            private _pos = _base findEmptyPosition [15, 150, _cls];
            if (count _pos > 0) then { _done = !isNull (createVehicle [_cls, _pos, [], 0, "NONE"]); };
        };
    };
    case "HELI": {
        private _list = _pool select 7;
        if (count _list == 0) then { _list = (A38_POOLS select (A38_POOLS findIf { (_x select 0) == "US" })) select 7; };
        if (count _list > 0) then {
            private _cls = selectRandom _list;
            private _airport = (((_perth select S_OBJECTS) select { (_x select 0) == "airport" }) select 0) select 2;
            private _pos = _airport findEmptyPosition [20, 300, _cls];
            if (count _pos > 0) then { _done = !isNull (createVehicle [_cls, _pos, [], 0, "NONE"]); };
        };
    };
};

if (!_done) exitWith { ["Штаб не смог выполнить запрос: нет подходящей техники или места."] call _reply; };
if (_cost > 0) then { _donor set [F_STR, (_donor select F_STR) - _cost]; };
if (_cd >= 0) then { A38_COOLDOWNS deleteAt _cd; };
A38_COOLDOWNS pushBack [_uid, _service, A38_NOW + 1800];
[["Отделение прибыло.", "БПЛА и терминал выданы.", "Бронетехника ждёт на базе.", "Вертолёт ждёт в аэропорту Перта."] select _need] call _reply;
["PLAYER", ["%1 service %2 issued, donor %3", _uid, _service, _donor param [F_ID, ""]]] call A38_fnc_log;
