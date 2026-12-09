/* Server-only response/delivery endpoint. A3U retains native Start/Confirm -> A3A_fnc_startGame authority. */
params [["_status", "", [""]], ["_payload", [], [[]]], ["_expectedTarget", objNull]];
if (!hasInterface || {!isRemoteExecuted} || {remoteExecutedOwner != 2} || {isRemoteExecutedJIP}) exitWith {false};
private _authorizedTarget = if (_status == "PACKAGE_READY") then {
    _expectedTarget isEqualType objNull
        && {!isNull _expectedTarget}
        && {_expectedTarget isEqualTo player}
        && {owner _expectedTarget == clientOwner}
} else {
    _expectedTarget isEqualType 0
        && {_expectedTarget == clientOwner}
        && {owner player == _expectedTarget}
};
if (!_authorizedTarget) exitWith {false};
private _display = findDisplay 6000;
if (isNull _display) exitWith {false};
private _button = _display getVariable ["WA_A3UE_setupImportButton", controlNull];
if (isNull _button) exitWith {false};

private _setFailure = {
    params ["_reason"];
    _display setVariable ["WA_A3UE_setupImportPending", false];
    _button ctrlEnable true;
    _button ctrlSetText "Импорт не выполнен";
    _button ctrlSetTooltip _reason;
};
if (_status != "PACKAGE_READY") exitWith {
    [_status] call _setFailure;
    false
};
if !(missionNamespace getVariable ["WA_A3UE_setupPackageImportEnabled", false]) exitWith {
    ["IMPORT_DISABLED"] call _setFailure;
    ["APPLY_REJECTED", "IMPORT_DISABLED", _payload param [1, ""]] remoteExecCall ["WA_A3UE_Integration_fnc_setupImporterAckServer", 2];
    false
};
if (_display getVariable ["WA_A3UE_setupImportApplied", ""] != "") exitWith {["PACKAGE_ALREADY_APPLIED_TO_DIALOG"] call _setFailure; false};

private _validated = [_payload] call WA_A3UE_Integration_fnc_setupValidateCampaignPackage;
if !(_validated isEqualType [] && {count _validated == 3} && {_validated#0}) exitWith {
    [if (_validated isEqualType [] && {count _validated > 1}) then {_validated#1} else {"PACKAGE_REVALIDATION_FAILED"}] call _setFailure;
    ["APPLY_REJECTED", "PACKAGE_TARGET_MISMATCH", _payload param [1, ""]] remoteExecCall ["WA_A3UE_Integration_fnc_setupImporterAckServer", 2];
    false
};
private _package = _validated#2;

[ _display, _button, _package ] spawn {
    params ["_display", "_button", "_package"];
    private _packageId = _package#1;
    private _setupTouched = false;
    private _fail = {
        params ["_code"];
        if (!isNull _display && {!isNull _button}) then {
            _display setVariable ["WA_A3UE_setupImportPending", false];
            _button ctrlEnable true;
            _button ctrlSetText "Импорт не выполнен";
            if (_setupTouched) then {
                ["update"] call A3A_fnc_setupLoadgameTab;
                _button ctrlSetText "Проверьте поля";
                hint "Импорт не завершён. Некоторые поля могли измениться. Проверьте настройки кампании перед запуском.";
            };
            _button ctrlSetTooltip format ["%1. Некоторые поля могли измениться. Проверьте настройки вручную перед запуском.", _code];
        };
        ["APPLY_REJECTED", _code, _packageId] remoteExecCall ["WA_A3UE_Integration_fnc_setupImporterAckServer", 2];
        false
    };
    private _deadline = diag_tickTime + 10;
    waitUntil {
        uiSleep 0.1;
        if (!hasInterface || {isNull _display} || {isNull _button}) exitWith {true};
        private _allFactionIds = [6204, 6206, 6202, 6208, 6210];
        private _factionsReady = _allFactionIds findIf {
            private _ctrl = _display displayCtrl _x;
            isNull _ctrl || {lbSize _ctrl <= 0}
        } < 0;
        private _paramsTable = _display displayCtrl 6301;
        private _allParamPairs = if (isNull _paramsTable) then {[]} else {_paramsTable getVariable ["allValsCtrls", []]};
        _factionsReady && {_allParamPairs isEqualType []} && {count _allParamPairs > 0}
            || {diag_tickTime >= _deadline}
    };
    if (!hasInterface || {isNull _display} || {isNull _button}) exitWith {false};
    if (diag_tickTime >= _deadline) exitWith {["CONTROL_NOT_READY"] call _fail};
    if !(missionNamespace getVariable ["WA_A3UE_setupPackageImportEnabled", false]) exitWith {["IMPORT_DISABLED"] call _fail};
    private _recheck = [_package] call WA_A3UE_Integration_fnc_setupValidateCampaignPackage;
    if !(_recheck isEqualType [] && {count _recheck == 3} && {_recheck#0}) exitWith {["PACKAGE_TARGET_MISMATCH"] call _fail};

    private _factionIds = [6204, 6206, 6202, 6208, 6210];
    private _factionIndices = [];
    private _factionError = "";
    for "_i" from 0 to 4 do {
        private _ctrl = _display displayCtrl (_factionIds#_i);
        private _wanted = (_package#7)#_i;
        private _index = (lbSize _ctrl) - 1;
        while {_index >= 0 && {lbData [ctrlIDC _ctrl, _index] != _wanted}} do {_index = _index - 1};
        if (_index < 0 || {!ctrlEnabled _ctrl}) exitWith {_factionError = "FACTION_NOT_IN_NATIVE_LIST"};
        _factionIndices pushBack _index;
    };
    if (_factionError != "") exitWith {[_factionError] call _fail};

    private _paramsTable = _display displayCtrl 6301;
    private _allParamPairs = _paramsTable getVariable ["allValsCtrls", []];
    private _packageParams = _package#8;
    if !(count _packageParams == count _allParamPairs) exitWith {["PARAM_CONTROL_MISSING"] call _fail};
    private _paramPlan = [];
    private _paramError = "";
    {
        _x params ["_key", "_value"];
        private _pairIndex = _allParamPairs findIf {(_x#0) isEqualTo _key};
        if (_pairIndex < 0) exitWith {_paramError = "PARAM_CONTROL_MISSING"};
        private _ctrl = (_allParamPairs#_pairIndex)#1;
        if (isNull _ctrl) exitWith {_paramError = "PARAM_CONTROL_MISSING"};
        private _index = (lbSize _ctrl) - 1;
        while {_index >= 0 && {lbValue [_ctrl, _index] != _value}} do {_index = _index - 1};
        if (_index < 0) exitWith {_paramError = "PARAM_VALUE_NOT_IN_NATIVE_CONTROL"};
        _paramPlan pushBack [_ctrl, _index, _key, _value];
    } forEach _packageParams;
    if (_paramError != "") exitWith {[_paramError] call _fail};

    private _newGame = _display displayCtrl 6121;
    private _copyGame = _display displayCtrl 6122;
    private _oldParams = _display displayCtrl 6123;
    private _name = _display displayCtrl 6115;
    private _start = _display displayCtrl 6120;
    if (isNull _newGame || {isNull _copyGame} || {isNull _oldParams} || {isNull _name} || {isNull _start}) exitWith {["CONTROL_NOT_READY"] call _fail};

    _setupTouched = true;
    _start ctrlEnable false;
    _newGame cbSetChecked true;
    _copyGame cbSetChecked false;
    _oldParams cbSetChecked false;
    _name ctrlSetText (_package#6);
    ["newGameCheck"] call A3A_fnc_setupLoadgameTab;
    ["enableParamsTab"] call A3A_fnc_setupDialog;
    _start ctrlEnable false;

    private _factionFailed = false;
    for "_i" from 0 to 4 do {
        private _ctrl = _display displayCtrl (_factionIds#_i);
        _ctrl lbSetCurSel (_factionIndices#_i);
        if (lbData [ctrlIDC _ctrl, lbCurSel _ctrl] != ((_package#7)#_i)) then {_factionFailed = true};
    };
    if (_factionFailed) exitWith {["FACTION_NOT_IN_NATIVE_LIST"] call _fail};

    ["switchTab", ["params"]] call A3A_fnc_setupDialog;
    for "_pass" from 1 to 3 do {
        {
            _x params ["_ctrl", "_index"];
            _ctrl lbSetCurSel _index;
        } forEach _paramPlan;
    };
    private _paramFailed = _paramPlan findIf {
        private _ctrl = _x#0;
        private _want = _x#3;
        lbValue [_ctrl, lbCurSel _ctrl] != _want
    } >= 0;
    if (_paramFailed) exitWith {["PARAM_DEPENDENCY_MISMATCH"] call _fail};

    ["switchTab", ["loadgame"]] call A3A_fnc_setupDialog;
    _start ctrlEnable false;
    // A3UE derives startType at the native Start button from these controls.
    // Confirm the native callbacks have retained a fresh game selection before ACK.
    if (!(cbChecked _newGame) || {cbChecked _copyGame} || {cbChecked _oldParams}) exitWith {["NEW_GAME_SELECTION_NOT_RETAINED"] call _fail};
    // Native tab changes may rebuild controls: inspect the live controls again.
    private _finalFactionError = false;
    for "_i" from 0 to 4 do {
        private _ctrl = _display displayCtrl (_factionIds#_i);
        if (isNull _ctrl || {!ctrlEnabled _ctrl} || {lbCurSel _ctrl < 0} || {lbData [ctrlIDC _ctrl, lbCurSel _ctrl] != ((_package#7)#_i)}) exitWith {_finalFactionError = true};
    };
    if (_finalFactionError) exitWith {["FACTION_NOT_IN_NATIVE_LIST"] call _fail};
    private _finalTable = _display displayCtrl 6301;
    private _finalPairs = if (isNull _finalTable) then {[]} else {_finalTable getVariable ["allValsCtrls", []]};
    if !(_finalPairs isEqualType [] && {count _finalPairs == count _packageParams}) exitWith {["PARAM_CONTROL_MISSING"] call _fail};
    private _finalParamError = _packageParams findIf {
        _x params ["_key", "_want"];
        private _index = _finalPairs findIf {(_x#0) isEqualTo _key};
        if (_index < 0) exitWith {true};
        private _ctrl = (_finalPairs#_index)#1;
        isNull _ctrl || {lbCurSel _ctrl < 0} || {lbValue [_ctrl, lbCurSel _ctrl] != _want}
    } >= 0;
    if (_finalParamError) exitWith {["PARAM_DEPENDENCY_MISMATCH"] call _fail};
    _start ctrlEnable true;
    _display setVariable ["WA_A3UE_setupImportApplied", _packageId];
    _display setVariable ["WA_A3UE_setupImportPending", false];
    _button ctrlEnable false;
    _button ctrlSetText "Пакет применён";
    _button ctrlSetTooltip "Выбрана новая игра. Перед запуском проверьте, что она всё ещё выбрана, и используйте штатные кнопки Начать и Подтвердить.";
    ["APPLIED", "OK", _packageId] remoteExecCall ["WA_A3UE_Integration_fnc_setupImporterAckServer", 2];
    true
};
true
