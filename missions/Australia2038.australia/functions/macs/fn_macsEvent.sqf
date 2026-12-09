/*
    A38_fnc_macsEvent — carries out a scenario event of the campaign agent (MACS JLO_event, server).

    Types (the menu A38_fnc_macsInit offers): ASSAULT, REINFORCE, INTEL, SABOTAGE, UNREST,
    DEFECTORS, NEWS. The mission's own limits, whatever the agent asks: one event of a type per
    15 minutes and at most three events per 10 minutes. The news line reaches the WEST players
    and the operations journal.

    Params: _this = [type, side or sideUnknown, sector id or "", news, source]
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_type", "_side", "_sid", "_news", "_source"];
if (isNil "A38_MACS_ON" || {!A38_MACS_ON}) exitWith {};
private _now = diag_tickTime;
A38_MACS_EVENTS = A38_MACS_EVENTS select { (_now - (_x select 1)) < 900 };
if ((A38_MACS_EVENTS findIf { (_x select 0) == _type }) >= 0 || {({ (_now - (_x select 1)) < 600 } count A38_MACS_EVENTS) >= 3}) exitWith {
    ["MACS", ["event %1 skipped: the mission's limit", _type]] call A38_fnc_log;
};
private _idx = [west, east, independent] find _side;
private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
private _sec = if (_j >= 0) then { A38_SECTORS select _j } else { [] };
private _done = false;

switch (_type) do {
    case "ASSAULT": {
        if (_idx < 0 || {_j < 0}) exitWith {};
        _done = count ([_idx, _sid, 2, "ATTACK"] call A38_fnc_macsDispatch) > 0;
    };
    case "REINFORCE": {
        if (_idx < 0 || {_j < 0} || {(_sec select S_OWNER) != _idx}) exitWith {};
        {
            if ((_x select F_ALIVE) && {(_x select F_SIDE) == _idx} && {(_x select F_SECTOR) == _sid} && {!(_x select F_PHYS)}) then {
                _x set [F_STR, ((_x select F_STR) + 0.35 * (_x select F_MAX)) min (_x select F_MAX)];
                _x set [F_MORALE, ((_x select F_MORALE) + 15) min 100];
                _x set [F_AMMO, 100];
                _done = true;
            };
        } forEach A38_FORMATIONS;
    };
    case "INTEL": {
        if (_idx < 0 || {_j < 0}) exitWith {};
        private _intel = _sec select S_INTEL;
        _intel set [_idx, (_intel select _idx) max 70];
        _done = true;
    };
    case "SABOTAGE": {
        if (_j < 0) exitWith {};
        _sec set [S_SUPPLY, ((_sec select S_SUPPLY) - 35) max 0];
        _sec set [S_INFRA, ((_sec select S_INFRA) - 20) max 0];
        _done = true;
    };
    case "UNREST": {
        if (_j < 0) exitWith {};
        _sec set [S_CIVGOV, ((_sec select S_CIVGOV) - 20) max 0];
        _done = true;
    };
    case "DEFECTORS": {
        if (_idx < 0 || {_j < 0}) exitWith {};
        A38_RP_STORY = A38_RP_STORY select { (_x select 2) > _now };
        A38_RP_STORY pushBack [_idx, _sid, _now + 1200];
        _done = true;
    };
    case "NEWS": { _done = true; };
};

if (!_done) exitWith { ["MACS", ["event %1 (side %2, sector %3) did not apply", _type, _idx, _sid]] call A38_fnc_log; };
A38_MACS_EVENTS pushBack [_type, _now];
private _news = [_news, "обстановка меняется"] select (_news == "");
private _text = "Сводка: " + _news;
["NEWS", "Сводка", _news, allPlayers select { side group _x == west }, true] call A38_fnc_radioSay;
[[[A38_NOW, "SYSTEM", "", _text, 1]]] call A38_fnc_handleEvents;
["MACS", ["event %1 side %2 sector %3 by %4: %5", _type, _idx, _sid, _source, _news]] call A38_fnc_log;
