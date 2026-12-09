/*
    Isolated engine QA only. Copy into the QA mission and execVM after the main UI checks.
    Runs in its execVM scheduled context, waits for ACW_ready, never ends the mission.
    Signals ACW_zeusQADone even on an ordinary failed prerequisite.
    UI opening and edit confirmation use production functions / native button events.
    Physical mouse clicks, remote control and save/reload are separate acceptance checks.
*/
disableSerialization;
ACW_zeusQADone = false;
ACW_zeusQAResults = [];
private _assert = {
    params ["_label", "_ok", ["_details", ""]];
    ACW_zeusQAResults pushBack [_label, _ok, _details];
    diag_log format ["[ACW][QA] %1 %2 %3", ["FAIL", "PASS"] select _ok, _label, _details];
};
private _finish = {
    ACW_zeusQADone = true;
    diag_log format ["[ACW][QA] ZEUS_DONE checks=%1 failed=%2", count ACW_zeusQAResults, { !(_x select 1) } count ACW_zeusQAResults];
};
if (!hasInterface || {!isServer}) exitWith {
    ["ZEUS_QA_HOST", false, "Run this SP/host QA on the player machine"] call _assert;
    call _finish;
};
private _deadline = diag_tickTime + 90;
waitUntil {
    uiSleep 0.2;
    diag_tickTime > _deadline || {missionNamespace getVariable ["ACW_ready", false] && {!isNull player} && {!isNull findDisplay 46}}
};
private _ready = missionNamespace getVariable ["ACW_ready", false] && {!isNull player} && {!isNull findDisplay 46};
["ZEUS_QA_READY", _ready] call _assert;
if (!_ready) exitWith {call _finish;};
_deadline = diag_tickTime + 15;
waitUntil {uiSleep 0.2; diag_tickTime > _deadline || {!isNull getAssignedCuratorLogic player}};
private _curator = getAssignedCuratorLogic player;
private _expected = missionNamespace getVariable ["ACW_curator", objNull];
private _assigned = !isNull _curator && {_curator == _expected} && {getAssignedCuratorUnit _curator == player};
["ZEUS_ASSIGNED", _assigned, [_curator, _expected]] call _assert;
if (!_assigned) exitWith {call _finish;};

["ZEUS_FREE_ACTIONS", ({(_curator curatorCoef _x) == 0} count ["place", "edit", "delete", "destroy", "group", "synchronize"]) == 6 && {curatorWaypointCost _curator == 0}] call _assert;
["ZEUS_ADDONS", count curatorAddons _curator > 20, count curatorAddons _curator] call _assert;
["ZEUS_KEY_HANDLER", count actionKeys "CuratorInterface">0 && {getAssignedCuratorLogic player==_curator}] call _assert;

// The fixtures exist before synchronisation; this catches the old 'only newly placed Zeus objects' failure.
private _origin = player getPos [25, 90];
private _vehiclePos = _origin findEmptyPosition [0, 50, "B_MRAP_01_F"];
if (_vehiclePos isEqualTo []) then {_vehiclePos = _origin;};
private _vehicle = createVehicle ["B_MRAP_01_F", _vehiclePos, [], 0, "NONE"];
_vehicle enableSimulation false;
private _prop = createVehicle ["Land_CargoBox_V1_F", player getPos [12, 220], [], 0, "NONE"];
_prop enableSimulation false;
private _group = createGroup [west, true];
private _unit = _group createUnit ["B_Soldier_F", player getPos [8, 240], [], 0, "NONE"];
_unit disableAI "ALL";
[] call ACW_fnc_zeusSync;
private _editable = curatorEditableObjects _curator;
["ZEUS_EXISTING_VEHICLE", !isNull _vehicle && {_vehicle in _editable}] call _assert;
["ZEUS_EXISTING_PROP", !isNull _prop && {_prop in _editable}] call _assert;
["ZEUS_EXISTING_UNIT", !isNull _unit && {_unit in _editable}] call _assert;

closeDialog 0;
[] call ACW_fnc_zeusOpen;
_deadline = diag_tickTime + 10;
waitUntil {uiSleep 0.1; diag_tickTime > _deadline || {!isNull findDisplay 312}};
private _opened = !isNull findDisplay 312;
["ZEUS_OPEN_INTERFACE", _opened] call _assert;
if (_opened) then {
    private _excluded = uiNamespace getVariable ["ACW_zeusInventoryExcluded",[]];
    private _allCBAAddons = call (uiNamespace getVariable ["cba_common_addons",{[]}]);
    ["ZEUS_INVENTORY_CACHE",count (uiNamespace getVariable ["cba_ui_curatorItemCache",[]]) > 0 && {(_excluded findIf {!(_x in _allCBAAddons)}) < 0},_excluded] call _assert;
    private _lateProp = createVehicle ["Land_Pallet_F", player getPos [14, 240], [], 0, "NONE"];
    _deadline = diag_tickTime + 6;
    waitUntil {uiSleep 0.2; diag_tickTime > _deadline || {_lateProp in curatorEditableObjects _curator}};
    ["ZEUS_LATE_SPAWN_EDITABLE", !isNull _lateProp && {_lateProp in curatorEditableObjects _curator}] call _assert;
    deleteVehicle _lateProp;

    {
        _x params ["_label", "_entity"];
        private _infoKey = if (isNull group _entity && {side _entity != sideLogic}) then {"curatorInfoTypeEmpty"} else {"curatorInfoType"};
        private _info = getText (configFile >> "CfgVehicles" >> typeOf _entity >> _infoKey);
        private _fallback = _info == "" || {!isClass (configFile >> _info)};
        private _idd = if (_fallback) then {8950} else {getNumber (configFile >> _info >> "idd")};
        private _handler = _entity spawn ACW_fnc_zeusAttributes;
        _deadline = diag_tickTime + 5;
        waitUntil {uiSleep 0.1; diag_tickTime > _deadline || {!isNull findDisplay _idd}};
        private _dialog = findDisplay _idd;
        private _hasDialog = !isNull _dialog && {if (_fallback) then {_dialog getVariable ["ACW_entity",objNull] == _entity} else {missionNamespace getVariable ["BIS_fnc_initCuratorAttributes_target", objNull] == _entity}};
        ["ZEUS_ATTRIBUTES_" + _label, _hasDialog, [typeOf _entity, _info, _idd]] call _assert;
        if (_hasDialog) then {
            if (_label == "VEHICLE") then {
                // IDs read from the installed UI PBO's defineResinclDesign.inc.
                private _damageSlider = _dialog displayCtrl 17402;
                private _fuelSlider = _dialog displayCtrl 14374;
                private _okButton = _dialog displayCtrl 1;
                private _controlsReady = !isNull _damageSlider && {!isNull _fuelSlider} && {!isNull _okButton} && {ctrlEnabled _damageSlider} && {ctrlEnabled _fuelSlider};
                ["ZEUS_VEHICLE_EDIT_CONTROLS", _controlsReady] call _assert;
                if (_controlsReady) then {
                    _damageSlider sliderSetPosition 7.5;
                    _fuelSlider sliderSetPosition 6;
                    // Binary syntax fires the actual native ButtonClick handlers, including attribute commit.
                    _okButton ctrlActivate true;
                    uiSleep 0.5;
                    ["ZEUS_UI_DAMAGE_EDIT", abs (damage _vehicle - 0.25) < 0.02, damage _vehicle] call _assert;
                    ["ZEUS_UI_FUEL_EDIT", abs (fuel _vehicle - 0.6) < 0.02, fuel _vehicle] call _assert;
                } else {
                    ["ZEUS_UI_DAMAGE_EDIT", false, "Missing native slider/button"] call _assert;
                    ["ZEUS_UI_FUEL_EDIT", false, "Missing native slider/button"] call _assert;
                };
            };
            if (_label == "PROP" && {_fallback}) then {
                private _originalPosition = getPosATL _entity;
                (_dialog displayCtrl 8951) ctrlSetText "12oops";
                (_dialog displayCtrl 8958) ctrlActivate true;
                uiSleep 0.1;
                private _invalidDelta = (getPosATL _entity) distance _originalPosition;
                private _invalidStatus = ctrlText (_dialog displayCtrl 8959);
                ["ZEUS_PROP_INVALID_REJECTED",!isNull findDisplay 8950 && {_invalidDelta < 0.05} && {_invalidStatus find "Введите обычные числа" == 0},[_invalidDelta,_invalidStatus]] call _assert;
                private _expectedPosition = [(_originalPosition select 0)+3,(_originalPosition select 1)+2,(_originalPosition select 2)+1.5];
                {(_dialog displayCtrl (8951+_forEachIndex)) ctrlSetText str _x;} forEach _expectedPosition;
                (_dialog displayCtrl 8954) ctrlSetText "123";
                (_dialog displayCtrl 8955) ctrlSetText "0.25";
                (_dialog displayCtrl 8957) ctrlActivate true;
                (_dialog displayCtrl 8958) ctrlActivate true;
                uiSleep 0.3;
                ["ZEUS_PROP_UI_POSITION",(getPosATL _entity) distance _expectedPosition < 0.05,[getPosATL _entity,_expectedPosition]] call _assert;
                ["ZEUS_PROP_UI_DIRECTION",abs (getDir _entity-123) < 0.1,getDir _entity] call _assert;
                ["ZEUS_PROP_UI_DAMAGE",abs (damage _entity-0.25) < 0.02,damage _entity] call _assert;
                ["ZEUS_PROP_UI_FLAGS",!simulationEnabled _entity && {!isDamageAllowed _entity}] call _assert;
            };
            if (dialog) then {closeDialog 2;};
        };
        uiSleep 0.15;
    } forEach [["VEHICLE", _vehicle], ["PROP", _prop], ["UNIT", _unit]];
    private _closeDeadline = diag_tickTime + 3;
    waitUntil {uiSleep 0.1;if (dialog) then {closeDialog 2;};!dialog || {diag_tickTime > _closeDeadline}};
    if (!isNull findDisplay 312) then {(findDisplay 312) closeDisplay 2;};
    uiSleep 0.3;
    [] call ACW_fnc_zeusOpen;
    _deadline = diag_tickTime + 5;
    waitUntil {uiSleep 0.1; diag_tickTime > _deadline || {!isNull findDisplay 312}};
    ["ZEUS_REOPEN", !isNull findDisplay 312] call _assert;
    if (!isNull findDisplay 312) then {(findDisplay 312) closeDisplay 2;};
};
// Use wall-clock waits: Zeus or a modal can pause simulation and otherwise strand the aggregate suite.
private _closeDeadline = diag_tickTime + 5;
waitUntil {
    uiSleep 0.1;
    if (dialog) then {closeDialog 2;} else {if (!isNull findDisplay 312) then {(findDisplay 312) closeDisplay 2;};};
    (!dialog && {isNull findDisplay 312} && {!isGamePaused}) || {diag_tickTime > _closeDeadline}
};
["ZEUS_UI_CLOSED",!dialog && {isNull findDisplay 312} && {!isGamePaused},allDisplays apply {ctrlIDD _x}] call _assert;
{if (!isNull _x) then {deleteVehicle _x;};} forEach [_vehicle, _prop, _unit];
deleteGroup _group;
uiSleep 0.2;
call _finish;
