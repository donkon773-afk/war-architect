[] spawn {
    disableSerialization;
    private _end = diag_tickTime + 45;
    waitUntil {uiSleep 0.2; !isNull findDisplay 0 || diag_tickTime > _end};
    if (isNull findDisplay 0) exitWith {diag_log "[ACW][MENUQA] FAIL MAIN_DISPLAY";};
    diag_log "[ACW][MENUQA] PASS MAIN_DISPLAY";
    private _main = findDisplay 0;
    (_main displayCtrl 1001) ctrlShow true;
    (_main displayCtrl 103) ctrlActivate true;
    _end = diag_tickTime + 30;
    waitUntil {uiSleep 0.2; !isNull findDisplay 2 || diag_tickTime > _end};
    if (isNull findDisplay 2) exitWith {diag_log format ["[ACW][MENUQA] FAIL SCENARIOS_DISPLAY displays=%1", allDisplays apply {ctrlIDD _x}];};
    diag_log "[ACW][MENUQA] PASS SCENARIOS_DISPLAY";
    private _display = findDisplay 2;
    private _tree = _display displayCtrl 101;
    private _found = [];
    private _walk = {
        params ["_path"];
        for "_i" from 0 to ((_tree tvCount _path) - 1) do {
            private _next = _path + [_i];
            private _text = _tree tvText _next;
            private _data = _tree tvData _next;
            if ((_text find "Южный крест") >= 0 || {(toLower _data find "australia_civilwar_2035") >= 0}) then {_found = +_next;};
            [_next] call _walk;
        };
    };
    _end = diag_tickTime + 35;
    waitUntil {uiSleep 0.5; [[]] call _walk; count _found > 0 || diag_tickTime > _end};
    if (count _found == 0) exitWith {
        diag_log format ["[ACW][MENUQA] FAIL MISSION_FOUND roots=%1", (allControls _display) apply {[ctrlIDC _x,ctrlType _x,ctrlText _x]}];
    };
    diag_log format ["[ACW][MENUQA] PASS MISSION_FOUND path=%1 text=%2 data=%3",_found,_tree tvText _found,_tree tvData _found];
    _tree tvSetCurSel _found;
    uiSleep 3;
    private _play = _display displayCtrl 1;
    diag_log format ["[ACW][MENUQA] %1 PLAY_VISIBLE_ENABLED shown=%2 enabled=%3 text=%4 selected=%5",if (ctrlShown _play && ctrlEnabled _play) then {"PASS"} else {"FAIL"},ctrlShown _play,ctrlEnabled _play,ctrlText _play,ctrlText (_display displayCtrl 110)];
    if (!ctrlShown _play || !ctrlEnabled _play) exitWith {};
    diag_log "[ACW][MENUQA] ACTIVATE_NATIVE_PLAY";
    _play ctrlActivate true;
};
