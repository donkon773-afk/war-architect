/*
    A38_fnc_opAction — a player's answer to an operation (server).

    ACCEPT      join the operation (task on the map; convoys get a supply truck at the base)
    DECLINE     the operation continues without this player
    LEAVE       leave an accepted operation; it continues
    JOIN        join the operation's physical formation as an ordinary member (within 400 m)
    LEAVEGROUP  leave that formation
    Nothing here cancels an operation: AI formations assigned to it carry on regardless.

    Params: 0 OBJECT player, 1 STRING operation id, 2 STRING action
*/
#include "..\..\a38_macros.hpp"
params [["_unit", objNull, [objNull]], ["_opId", "", [""]], ["_action", "", [""]], ["_cargo", "", [""]], ["_route", "", [""]]];
if (!isServer || {isNull _unit} || {!alive _unit} || {!isPlayer _unit}) exitWith {};
if (isMultiplayer && {remoteExecutedOwner != owner _unit}) exitWith {};

private _reply = { params ["_text"]; [_text] remoteExec ["A38_fnc_playerMessage", _unit]; };
private _uid = getPlayerUID _unit;
if (_uid == "") then { _uid = "_SP_PLAYER_"; };

if (_action == "LEAVEGROUP") exitWith {
    if (count units group _unit > 1 && {leader group _unit != _unit}) then {
        [_unit] joinSilent (createGroup [side group _unit, true]);
        ["Вы покинули подразделение."] call _reply;
    };
};

private _i = A38_OPS findIf { (_x select OP_ID) == _opId };
if (_i < 0) exitWith { ["Операция не найдена."] call _reply; };
private _op = A38_OPS select _i;
if ((_op select OP_STATE) != "ACTIVE") exitWith { ["Операция уже завершена."] call _reply; };
private _rec = [_unit] call A38_fnc_playerRecord;
private _players = _op select OP_PLAYERS;
private _k = _players findIf { (_x select 0) == _uid };
private _setStatus = { params ["_s"]; if (_k >= 0) then { (_players select _k) set [1, _s]; } else { _players pushBack [_uid, _s]; }; };
private _acceptAction = {
    if ((_rec select PL_RANK) < (_op select OP_RANK)) exitWith { [format ["Для этой операции нужно назначение «%1».", RANK_NAMES select (_op select OP_RANK)]] call _reply; };
    if ((_op select OP_CAT) in ["MAIN", "SOF"] && {(_unit getVariable ["A38_sofOrigin", ""]) == ""}) exitWith {
        ["Сначала выберите своё подразделение ССО в меню действий."] call _reply;
    };
    if ((_op select OP_KIND) == "CONVOY" && {_action != "ACCEPT_CONVOY"}) exitWith { ["Для конвоя выберите груз и маршрут в терминале операций."] call _reply; };
    if (_action == "ACCEPT_CONVOY" && {(_op select OP_KIND) != "CONVOY"}) exitWith { ["Выбранная операция не является конвоем."] call _reply; };
    if (_action == "ACCEPT_CONVOY" && {!(_cargo in ["MEDICAL", "FOOD", "AMMO"] && {_route in ["FAST", "SAFE"]})}) exitWith { ["Выбор груза или маршрута недопустим."] call _reply; };
    if (_action == "ACCEPT_CONVOY" && {(_op select OP_DATA) param [3, false]}) exitWith { ["Груз уже доставлен. Штаб подводит итоги операции."] call _reply; };
    private _alreadyAccepted = [_uid, "ACCEPTED"] in _players;
    ["ACCEPTED"] call _setStatus;
    if ((_op select OP_KIND) == "SOF_INTERCEPT" && {!_alreadyAccepted}) then {
        private _sid = _op select OP_SECTOR;
        A38_RADIO_CAPTURES = (missionNamespace getVariable ["A38_RADIO_CAPTURES", []]) select {
            !((_x select 0) == _uid && {(_x select 1) == _sid})
        };
    };
    if (_action == "ACCEPT_CONVOY") then {
        private _data = _op select OP_DATA;
        while {count _data < 4} do { _data pushBack ""; };
        _data set [1, _cargo];
        _data set [2, _route];
        _data set [3, false];
        _op set [OP_DATA, _data];
    };
    private _pos = _op select OP_POS;
    if ((_op select OP_CAT) in ["MAIN", "SOF"]) then {
        private _data = _op select OP_DATA;
        if (((_data param [3, ""]) == _uid || {(_op select OP_KIND) == "SOF_EVAC"}) && {count (_data param [2, []]) == 3}) then { _pos = _data select 2; };
    };
    [_op select OP_ID, _op select OP_TITLE, _op select OP_DESC, _pos, "ASSIGNED"] remoteExec ["A38_fnc_opTask", _unit];
    if ((_op select OP_KIND) == "CONVOY") then { [_unit, _op, _cargo, _route] call A38_fnc_convoyTruck; };
};

switch (_action) do {
    case "ACCEPT": { call _acceptAction; };
    case "ACCEPT_CONVOY": { call _acceptAction; };
    case "DECLINE": {
        ["DECLINED"] call _setStatus;
        [_opId, "", "", [], "CANCELED"] remoteExec ["A38_fnc_opTask", _unit];
        ["Отказ принят. Операция продолжится без вас."] call _reply;
    };
    case "LEAVE": {
        ["LEFT"] call _setStatus;
        [_op select OP_ID, "", "", [], "CANCELED"] remoteExec ["A38_fnc_opTask", _unit];
        ["Вы вышли из операции. Подразделения продолжают её выполнение."] call _reply;
    };
    case "JOIN": {
        private _grp = grpNull;
        {
            private _fid = _x;
            private _r = A38_PHYS findIf { (_x select PH_FID) == _fid };
            if (isNull _grp && {_r >= 0}) then {
                {
                    if (isNull _grp && {({ alive _x } count units _x) > 0} && {((leader _x) distance _unit) < 400} && {vehicle leader _x == leader _x}) then { _grp = _x; };
                } forEach ((A38_PHYS select _r) select PH_GROUPS);
            };
        } forEach (_op select OP_UNITS);
        if (isNull _grp) exitWith { ["Рядом (400 м) нет пехотного подразделения этой операции."] call _reply; };
        private _leader = leader _grp;
        [_unit] joinSilent _grp;
        _grp selectLeader _leader;
        ["ACCEPTED"] call _setStatus;
        [_opId, _op select OP_TITLE, _op select OP_DESC, _op select OP_POS, "ASSIGNED"] remoteExec ["A38_fnc_opTask", _unit];
        ["Вы вошли в состав подразделения. Командует его командир."] call _reply;
    };
};
publicVariable "A38_OPS";
