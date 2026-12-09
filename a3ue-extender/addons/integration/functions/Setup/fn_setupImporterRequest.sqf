/* Client click handler. The server does all authority checks and consumes the package. */
if (!hasInterface) exitWith {false};
if !(missionNamespace getVariable ["WA_A3UE_setupPackageImportEnabled", false]) exitWith {false};
if (call WA_A3UE_Integration_fnc_setupGetTransportDbName == "") exitWith {false};
private _display = findDisplay 6000;
if (isNull _display) exitWith {false};
private _button = _display getVariable ["WA_A3UE_setupImportButton", controlNull];
if (isNull _button) exitWith {false};
if (_display getVariable ["WA_A3UE_setupImportPending", false]) exitWith {false};

_display setVariable ["WA_A3UE_setupImportPending", true];
_button ctrlEnable false;
_button ctrlSetText "Проверка пакета…";
[] remoteExecCall ["WA_A3UE_Integration_fnc_setupImporterRequestServer", 2];
true
