/* Appended only to initPlayerLocal.sqf in the isolated QA copy. */
#include "a38_macros.hpp"
[] spawn {
    private _log = {
        params ["_check", "_ok"];
        ["QA", format ["%1 %2", ["FAIL", "PASS"] select _ok, _check]] call A38_fnc_log;
    };
    waitUntil { uiSleep 0.25; !isNull findDisplay 46 && {alive player} };
    private _rosterDeadline = diag_tickTime + 35;
    private _sofReady = {
        rank player == "SERGEANT" && {leader group player == player}
            && {({alive _x && {!isPlayer _x} && {(_x getVariable ["A38_sofSlot", -1]) >= 0}} count units group player) == 9}
    };
    waitUntil {
        uiSleep 0.25;
        diag_tickTime > _rosterDeadline || {call _sofReady}
    };
    ["SOF_START", call _sofReady] call _log;
    private _catalog = call A38_fnc_buyCatalog;
    ["COALITION_CATALOG", ({(_x select 3) in ["LIGHT","SUPPORT","ARMOR","STATIC"]} count _catalog) > 0
        && {{(_x select 3) in ["PLANE","HELI"]} count _catalog > 0}
        && {{(_x select 3) == "UAV"} count _catalog > 0}
        && {(_catalog findIf {(_x select 3) != "INF" && {(_x select 0) != (_x select 6)}}) < 0}] call _log;
    private _deadline = diag_tickTime + 90;
    waitUntil {
        uiSleep 0.5;
        diag_tickTime >= _deadline || {(A38_OPS findIf { (_x select OP_KIND) == "CONVOY" && {(_x select OP_STATE) == "ACTIVE"} }) >= 0}
    };

    ["OPS"] call A38_fnc_terminal;
    private _list = (findDisplay 38000) displayCtrl 38002;
    private _convoy = A38_OPS findIf { (_x select OP_KIND) == "CONVOY" && {(_x select OP_STATE) == "ACTIVE"} };
    private _stageOk = false;
    private _convoyId = "";
    private _convoyTruck = objNull;
    if (!isNull _list && {_convoy >= 0}) then {
        private _id = (A38_OPS select _convoy) select OP_ID;
        for "_i" from 0 to (lbSize _list - 1) do {
            if ((_list lbData _i) == _id) exitWith { _list lbSetCurSel _i; };
        };
        [1] call A38_fnc_terminalButton;
        if ((uiNamespace getVariable ["A38_TERM_STAGE", -1]) == 1 && {(_list lbData 0) == "MEDICAL"}) then {
            _list lbSetCurSel 0;
            [1] call A38_fnc_terminalButton;
            if ((uiNamespace getVariable ["A38_TERM_STAGE", -1]) == 2 && {(_list lbData 1) == "SAFE"}) then {
                _list lbSetCurSel 1;
                [1] call A38_fnc_terminalButton;
                uiSleep 1;
                private _trucks = vehicles select {
                    (_x getVariable ["A38_convoyOp", ""]) == _id &&
                    {(_x getVariable ["A38_convoyCargo", ""]) == "MEDICAL"} &&
                    {(_x getVariable ["A38_convoyRoute", ""]) == "SAFE"}
                };
                _stageOk = ([_id] call BIS_fnc_taskExists) && {count _trucks == 1};
                if (_stageOk) then { _convoyId = _id; _convoyTruck = _trucks select 0; };
            };
        };
    };
    ["UI_CONVOY", _stageOk] call _log;
    closeDialog 0;

    ["BUY"] call A38_fnc_terminal;
    _list = (findDisplay 38000) displayCtrl 38002;
    private _funds = [] call A38_fnc_myFunds;
    private _buyOk = false;
    // The shop opens on the factions: the first faction, its infantry section, the squad row.
    [1] call A38_fnc_terminalButton;
    [1] call A38_fnc_terminalButton;
    private _squadRow = -1;
    if (!isNull _list) then {
        for "_i" from 0 to (lbSize _list - 1) do { if (((_list lbData _i) find "INF4") == 0) exitWith { _squadRow = _i; }; };
    };
    if (_squadRow >= 0) then {
        _list lbSetCurSel _squadRow;
        [1] call A38_fnc_terminalButton;
        uiSleep 2;
        _buyOk = (([] call A38_fnc_myFunds) == _funds - 200) &&
            {({ (_x getVariable ["A38_buyer", ""]) != "" } count units group player) == 4};
    };
    ["UI_BUY", _buyOk] call _log;
    closeDialog 0;

    // "SERVICES" is the old name of the HQ tab. The field there is a grid, not a search.
    ["SERVICES"] call A38_fnc_terminal;
    private _tablet = findDisplay 38000;
    _list = _tablet displayCtrl 38002;
    private _rows = [];
    for "_i" from 0 to (lbSize _list - 1) do { _rows pushBack (_list lbData _i); };
    private _rowCount = { params ["_prefix"]; { (_x find _prefix) == 0 } count _rows };
    ["UI_SERVICES", !isNull _list && {(uiNamespace getVariable ["A38_TERM_MODE", ""]) == "HQ"} && {(["INFO:"] call _rowCount) >= 1}
        && {(["REP:"] call _rowCount) == 6} && {(["SUP:"] call _rowCount) == 6} && {(["SVC:"] call _rowCount) == 4}] call _log;
    (_tablet displayCtrl 38004) ctrlSetText "054186";
    uiNamespace setVariable ["A38_TERM_GRID", "054186"];
    uiNamespace setVariable ["A38_TERM_SEARCH", "054186"];
    [] call A38_fnc_terminalFill;
    ["UI_HQ_GRID", ctrlText (_tablet displayCtrl 38008) == "Квадрат" && {ctrlText (_tablet displayCtrl 38012) == "Точка на карте"}
        && {ctrlText (_tablet displayCtrl 38013) == "Сбросить точку"} && {lbSize _list == count _rows}] call _log;
    [3] call A38_fnc_terminalButton;
    ["OPS"] call A38_fnc_terminalTab;
    private _stageShown = (missionNamespace getVariable ["A38_ACT_PUBLIC", []]) isEqualTo [] || {(ctrlText (_tablet displayCtrl 38001) find "ОПЕРАЦИИ ·") >= 0};
    ["UI_OPS_STAGE", ctrlText (_tablet displayCtrl 38008) == "Поиск" && {(uiNamespace getVariable ["A38_TERM_GRID", "x"]) == ""} && {_stageShown}] call _log;
    closeDialog 0;
    ["SUPPORT_PUBLIC", count (missionNamespace getVariable ["A38_SUPPORT_PUBLIC", []]) == 6] call _log;
    ["ZEUS_ASSIGNED", !isNull (getAssignedCuratorLogic player)] call _log;

    // Place the QA truck in the target area and let the normal server tick finish the operation.
    private _delivered = false;
    if (_stageOk && {alive _convoyTruck}) then {
        private _op = A38_OPS select (A38_OPS findIf { (_x select OP_ID) == _convoyId });
        private _pos = (_op select OP_POS) findEmptyPosition [0, 30, typeOf _convoyTruck];
        if (count _pos == 3) then {
            private _points = missionNamespace getVariable ["A38_MY_POINTS", 0];
            _convoyTruck setPosATL _pos;
            private _until = diag_tickTime + 45;
            waitUntil {
                uiSleep 0.5;
                _delivered = (([_convoyId] call BIS_fnc_taskState) == "SUCCEEDED")
                    && {(missionNamespace getVariable ["A38_MY_POINTS", 0]) > _points};
                _delivered || {diag_tickTime >= _until}
            };
        };
    };
    ["CONVOY_DELIVERY", _delivered] call _log;

    createDialog "A38_FieldRadio";
    uiSleep 0.3;
    private _radio = findDisplay 38100;
    ["RADIO_UI", !isNull _radio && {lbSize (_radio displayCtrl 38102) == 7}] call _log;
    closeDialog 0;
    [player, "ORDER", 78.6, "огонь не открывать"] remoteExecCall ["A38_fnc_sofRadioAction", 2];
    private _radioDeadline = diag_tickTime + 6;
    waitUntil { uiSleep 0.3; combatMode group player == "BLUE" || {diag_tickTime > _radioDeadline} };
    ["RADIO_ORDER", combatMode group player == "BLUE"] call _log;
    group player setCombatMode "YELLOW";
    uiSleep 3.1;
    [player, "LISTEN", 79.4] remoteExecCall ["A38_fnc_sofRadioAction", 2];
    private _scanDeadline = diag_tickTime + 5;
    waitUntil {
        uiSleep 0.3;
        diag_tickTime > _scanDeadline || {(A38_RADIO_CAPTURES findIf {(_x select 1) == "W_PERTH"}) >= 0}
    };
    ["RADIO_INTERCEPT", (A38_RADIO_CAPTURES findIf {(_x select 1) == "W_PERTH"}) >= 0] call _log;
    ["SOF_OPERATIONS", (A38_OPS findIf {(_x select OP_CAT) == "MAIN"}) >= 0
        && {(A38_OPS findIf {(_x select OP_CAT) == "SOF" && {(_x select OP_KIND) == "SOF_INTERCEPT"}}) >= 0}] call _log;
    private _vehicleIndex = _catalog findIf {(_x select 3) == "LIGHT" && {(_x select 2) <= ([] call A38_fnc_myFunds)}};
    private _exact = false;
    if (_vehicleIndex >= 0) then {
        (_catalog select _vehicleIndex) params ["_id", "", "_cost"];
        private _funds = [] call A38_fnc_myFunds;
        [player, _id] remoteExec ["A38_fnc_playerBuy", 2];
        private _buyDeadline = diag_tickTime + 7;
        waitUntil {
            uiSleep 0.3;
            _exact = (([] call A38_fnc_myFunds) == _funds - _cost)
                && {(vehicles findIf {typeOf _x == _id && {(_x getVariable ["A38_buyer", ""]) != ""}}) >= 0};
            _exact || {diag_tickTime > _buyDeadline}
        };
    };
    ["EXACT_PURCHASE", _exact] call _log;

    private _base = getMarkerPos "A38_base";
    private _field = [_base, 290, 440, 7, 0, 0.4, 0, [], [_base, _base]] call BIS_fnc_findSafePos;
    private _camp = [];
    private _travelled = false;
    if (_field distance2D _base > 240) then {
        player setPosATL [_field select 0, _field select 1, 0];
        for "_attempt" from 0 to 2 do {
            if !(_camp isEqualTo []) exitWith {};
            player setDir (90 * _attempt);
            [player, "CAMP"] remoteExec ["A38_fnc_sofLogisticsBuild", 2];
            uiSleep 0.7;
            _camp = (A38_BUILDINGS select {(_x select 1) == "CAMP"}) param [0, []];
        };
        if !(_camp isEqualTo []) then {
            private _rally = (_camp select 2) getPos [5, 180];
            private _members = (units group player - [player]) select {alive _x};
            {
                private _angle = 360 * _forEachIndex / (count _members max 1);
                private _spot = _rally getPos [7 + 3 * (_forEachIndex mod 2), _angle];
                doStop _x;
                _x setPosATL [_spot select 0, _spot select 1, 0];
            } forEach _members;
            player setPosATL [_rally select 0, _rally select 1, 0];
            [player, "HQ"] remoteExec ["A38_fnc_sofLogisticsTravel", 2];
            private _limit = diag_tickTime + 7;
            waitUntil {
                uiSleep 0.3;
                _travelled = (units group player findIf {alive _x && {_x distance2D _base > 40}}) < 0;
                _travelled || {diag_tickTime > _limit}
            };
            ["QA", ["transit player=%1 squad=%2", round (player distance2D _base), (units group player select {alive _x}) apply {round (_x distance2D _base)}]] call A38_fnc_log;
        };
    };
    ["CAMP_BUILD", !(_camp isEqualTo [])] call _log;
    ["CAMP_TRAVEL", _travelled] call _log;
    [] call A38_fnc_save;
    private _ext = profileNamespace getVariable [A38_KEY + "_SOF", []];
    private _savedKeys = if (count _ext == 2) then {((_ext select 0) select 2) apply {_x select 0}} else {[]};
    ["SOF_SAVE", "SOF" in _savedKeys && {"SOF_STORY" in _savedKeys} && {"PURCHASES" in _savedKeys} && {"BASES" in _savedKeys}] call _log;
    ["QA", "CLIENT_DONE"] call A38_fnc_log;
};
