/*
    A38_fnc_terminalButton — terminal buttons; every decision is executed and checked on the server.
    On the HQ tab: 1 sends the row (REP:, SUP:, SVC:), 2 picks a point on the map, 3 clears the point.
    The point goes to the server as text (the field) and as an explicit point (the mark). Without them the
    server takes the look it was given when the tablet opened.
    Params: 0 NUMBER button 1..5
*/
#include "..\..\a38_macros.hpp"
params ["_n"];
private _d = findDisplay 38000;
if (isNull _d) exitWith {};
private _list = _d displayCtrl 38002;
private _sel = lbCurSel _list;
private _id = if (_sel >= 0) then { _list lbData _sel } else { "" };
private _mode = uiNamespace getVariable ["A38_TERM_MODE", "OPS"];

switch (_mode) do {
    case "OPS": {
        private _stage = uiNamespace getVariable ["A38_TERM_STAGE", 0];
        if (_stage == 1) exitWith {
            if (_n == 1 && {_id in ["MEDICAL", "FOOD", "AMMO"]}) then {
                uiNamespace setVariable ["A38_TERM_CARGO", _id];
                uiNamespace setVariable ["A38_TERM_STAGE", 2];
                [] call A38_fnc_terminalFill;
            };
            if (_n == 2) then { uiNamespace setVariable ["A38_TERM_STAGE", 0]; uiNamespace setVariable ["A38_TERM_OP_ID", ""]; [] call A38_fnc_terminalFill; };
        };
        if (_stage == 2) exitWith {
            if (_n == 1 && {_id in ["FAST", "SAFE"]}) then {
                [player, uiNamespace getVariable ["A38_TERM_OP_ID", ""], "ACCEPT_CONVOY", uiNamespace getVariable ["A38_TERM_CARGO", "FOOD"], _id] remoteExec ["A38_fnc_opAction", 2];
                closeDialog 0;
            };
            if (_n == 2) then { uiNamespace setVariable ["A38_TERM_STAGE", 1]; [] call A38_fnc_terminalFill; };
        };
        if (_n == 1 && {_id != ""}) then {
            private _ops = (missionNamespace getVariable ["A38_OPS", []]) select { (_x select OP_ID) == _id };
            if (count _ops > 0 && {((_ops select 0) select OP_KIND) == "CONVOY"} && {((_ops select 0) select OP_STATE) == "ACTIVE"}) then {
                uiNamespace setVariable ["A38_TERM_OP_ID", _id];
                uiNamespace setVariable ["A38_TERM_CARGO", "FOOD"];
                uiNamespace setVariable ["A38_TERM_STAGE", 1];
                [] call A38_fnc_terminalFill;
            } else {
                [player, _id, "ACCEPT"] remoteExec ["A38_fnc_opAction", 2];
                [] spawn { sleep 1; [] call A38_fnc_terminalFill; };
            };
        } else {
            private _action = ["", "DECLINE", "LEAVE", "JOIN", "LEAVEGROUP"] select (_n - 1);
            if (_id != "" || {_action == "LEAVEGROUP"}) then { [player, _id, _action] remoteExec ["A38_fnc_opAction", 2]; };
            [] spawn { sleep 1; [] call A38_fnc_terminalFill; };
        };
    };
    case "HQ": {
        if (_n == 2) exitWith {
            closeDialog 0;
            [] spawn {
                waitUntil { uiSleep 0.05; isNull findDisplay 38000 };
                uiNamespace setVariable ["A38_TERM_PICKED", false];
                private _click = addMissionEventHandler ["MapSingleClick", {
                    params ["", "_pos"];
                    if (surfaceIsWater _pos) exitWith { hintSilent "Точка в море. Выберите сушу."; };
                    A38_SUPPORT_POINT = [_pos select 0, _pos select 1, 0];
                    uiNamespace setVariable ["A38_TERM_PICKED", true];
                }];
                hintSilent "Щёлкните по карте: один клик ставит точку. Закройте карту, чтобы вернуться без отметки.";
                openMap true;
                private _limit = diag_tickTime + 1;
                waitUntil { uiSleep 0.05; visibleMap || {diag_tickTime > _limit} };
                private _opened = visibleMap;
                waitUntil { uiSleep 0.05; !visibleMap || {uiNamespace getVariable ["A38_TERM_PICKED", false]} || {!alive player} };
                removeMissionEventHandler ["MapSingleClick", _click];
                if (visibleMap) then { openMap false; };
                hintSilent "";
                if (!_opened) then { ["Для отметки нужна карта в снаряжении.", false] call A38_fnc_playerMessage; };
                if (alive player) then { ["HQ", true] call A38_fnc_terminal; };
            };
        };
        if (_n == 3) exitWith {
            A38_SUPPORT_POINT = [];
            uiNamespace setVariable ["A38_TERM_GRID", ""];
            (_d displayCtrl 38004) ctrlSetText "";
            [] call A38_fnc_terminalSelect;
        };
        if (_n == 1) then {
            private _value = _id select [(_id find ":") + 1];
            private _point = missionNamespace getVariable ["A38_SUPPORT_POINT", []];
            private _grid = uiNamespace getVariable ["A38_TERM_GRID", ""];
            switch (_id select [0, 4]) do {
                case "REP:": { [player, _value, _point, _grid, "TABLET"] remoteExecCall ["A38_fnc_supportReport", 2]; closeDialog 0; };
                case "SUP:": { [player, _value, _point, _grid, "TABLET"] remoteExecCall ["A38_fnc_supportRequest", 2]; closeDialog 0; };
                case "SVC:": { [player, _value] remoteExec ["A38_fnc_playerService", 2]; closeDialog 0; };
            };
        };
    };
    case "BUY": {
        private _stage = uiNamespace getVariable ["A38_TERM_STAGE", 0];
        if (_n == 2 && {_stage > 0}) then {
            uiNamespace setVariable ["A38_TERM_STAGE", _stage - 1];
            if (_stage == 1) then { uiNamespace setVariable ["A38_TERM_FACTION", ""]; };
            [] call A38_fnc_terminalFill;
        };
        if (_n == 1 && {_id != ""}) then {
            if (_stage == 0 && {(_id select [0, 4]) == "FAC:"}) exitWith {
                uiNamespace setVariable ["A38_TERM_FACTION", _id select [4]];
                uiNamespace setVariable ["A38_TERM_STAGE", 1];
                [] call A38_fnc_terminalFill;
            };
            if (_stage == 1 && {(_id select [0, 4]) == "CAT:"}) exitWith {
                uiNamespace setVariable ["A38_TERM_ASSET_KIND", _id select [4]];
                uiNamespace setVariable ["A38_TERM_STAGE", 2];
                [] call A38_fnc_terminalFill;
            };
            [player, _id] remoteExecCall ["A38_fnc_playerBuy", 2];
            [_d, _stage, _sel] spawn {
                params ["_display", "_stage", "_keep"];
                sleep 1.5;
                if (isNull _display || {_display != findDisplay 38000} || {(uiNamespace getVariable ["A38_TERM_MODE", ""]) != "BUY"}
                    || {(uiNamespace getVariable ["A38_TERM_STAGE", -1]) != _stage}) exitWith {};
                [] call A38_fnc_terminalFill;
                (_display displayCtrl 38002) lbSetCurSel (_keep max 0);
            };
        };
    };
    case "BUILD": {
        if (_n == 1 && {_id != ""}) then {
            [player, _id] remoteExecCall ["A38_fnc_sofLogisticsBuild", 2];
            closeDialog 0;
        };
        if (_n == 2) then {
            uiNamespace setVariable ["A38_TERM_MODE", "TRAVEL"];
            [] call A38_fnc_terminalFill;
        };
        if (_n == 3) then {
            private _near = (missionNamespace getVariable ["A38_BUILT_PUBLIC", []]) findIf {
                (_x select 1) == "BASE" && {player distance2D (_x select 2) <= 25}
            };
            if (_near >= 0) then {
                closeDialog 0;
                ["Open", [true]] spawn BIS_fnc_arsenal;
            };
        };
        if (_n == 4) then {
            closeDialog 0;
            ["CONTACT_KIT", player] call A38_fnc_sofLogisticsEffect;
        };
    };
    case "TRAVEL": {
        if (_n == 1 && {_id != ""}) then {
            [player, _id] remoteExecCall ["A38_fnc_sofLogisticsTravel", 2];
            closeDialog 0;
        };
        if (_n == 2) then {
            uiNamespace setVariable ["A38_TERM_MODE", "BUILD"];
            [] call A38_fnc_terminalFill;
        };
    };
    case "COMMAND": {
        private _stage = uiNamespace getVariable ["A38_TERM_STAGE", 0];
        if (_stage == 0) then {
            if (_id != "") then { uiNamespace setVariable ["A38_TERM_FID", _id]; uiNamespace setVariable ["A38_TERM_STAGE", 1]; [] call A38_fnc_terminalFill; };
        } else {
            if (_n == 2) then { uiNamespace setVariable ["A38_TERM_STAGE", 0]; [] call A38_fnc_terminalFill; } else {
                if (_id != "") then { [player, uiNamespace getVariable ["A38_TERM_FID", ""], _id] remoteExec ["A38_fnc_playerCommand", 2]; closeDialog 0; };
            };
        };
    };
};
