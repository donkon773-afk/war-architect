/* Adds the explicit action in the empty part of the native setup dialog. */
params [["_display", displayNull, [displayNull]]];
if (!hasInterface || {isNull _display}) exitWith {false};
if !(missionNamespace getVariable ["WA_A3UE_setupPackageImportEnabled", false]) exitWith {false};
if (call WA_A3UE_Integration_fnc_setupGetTransportDbName == "") exitWith {false};
if (!isNil {_display getVariable "WA_A3UE_setupImportButton"}) exitWith {true};

private _loadTab = _display displayCtrl 6100;
private _deleteButton = _display displayCtrl 6130;
private _renameButton = _display displayCtrl 6131;
if (isNull _loadTab || {isNull _deleteButton} || {isNull _renameButton}) exitWith {false};

private _deletePos = ctrlPosition _deleteButton;
private _buttonHeight = _deletePos#3;
if (_buttonHeight <= 0) exitWith {false};
private _button = _display ctrlCreate ["RscButton", -1, _loadTab];
if (isNull _button) exitWith {false};
_button ctrlSetPosition [
    _deletePos#0,
    (_deletePos#1) - (2.1 * _buttonHeight),
    _deletePos#2,
    _buttonHeight
];
_button ctrlCommit 0;
_button ctrlSetText "Импорт WA";
_button ctrlSetTooltip "Загрузить выбранный в Control Center пакет кампании. Запускается только по нажатию текущего администратора A3U.";
_button ctrlAddEventHandler ["ButtonClick", {
    [] call WA_A3UE_Integration_fnc_setupImporterRequest;
}];
_display setVariable ["WA_A3UE_setupImportButton", _button];
true
