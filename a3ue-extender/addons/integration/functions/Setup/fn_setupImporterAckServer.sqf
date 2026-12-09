/* Persist one terminal client receipt after server verifies current setup authority. */
params [
    ["_status", "", [""]],
    ["_reason", "", [""]],
    ["_packageId", "", [""]]
];
if (!isServer || {!isRemoteExecuted} || {isRemoteExecutedJIP}) exitWith {false};
if (!(missionNamespace getVariable ["WA_A3UE_setupPackageImportEnabled", false]) && {!(_status == "APPLY_REJECTED" && {_reason == "IMPORT_DISABLED"})}) exitWith {false};
private _player = missionNamespace getVariable ["A3A_setupPlayer", objNull];
if (isNull _player || {owner _player != remoteExecutedOwner} || {!isPlayer _player}) exitWith {false};
if !((admin owner _player == 2) || {_player isEqualTo player && {hasInterface}}) exitWith {false};
if !(_status in ["APPLIED", "APPLY_REJECTED"]) exitWith {false};
if !(_reason in ["OK", "PACKAGE_TARGET_MISMATCH", "CONTROL_NOT_READY", "FACTION_CONTROL_MISSING", "FACTION_NOT_IN_NATIVE_LIST", "PARAM_CONTROL_MISSING", "PARAM_VALUE_NOT_IN_NATIVE_CONTROL", "PARAM_DEPENDENCY_MISMATCH", "APPLY_ROLLBACK_FAILED", "IMPORT_DISABLED", "NEW_GAME_SELECTION_NOT_RETAINED"]) exitWith {false};
if ((_status == "APPLIED") != (_reason == "OK")) exitWith {false};
if !(_packageId isEqualType "" && {count _packageId >= 16} && {count _packageId <= 64}) exitWith {false};
if (isNil "OO_INIDBI") exitWith {false};
private _transportDbName = call WA_A3UE_Integration_fnc_setupGetTransportDbName;
if (_transportDbName == "") exitWith {false};

private _state = ["new", _transportDbName] call OO_INIDBI;
private _ledgerEntry = ["read", ["state", "consumedPackageIds"]] call _state;
if !(_ledgerEntry isEqualType [] && {count _ledgerEntry == 2} && {(_ledgerEntry#0) isEqualTo "consumedPackageIds"} && {(_ledgerEntry#1) isEqualType ""}) exitWith {false};
private _consumed = parseSimpleArray (_ledgerEntry#1);
if !(_consumed isEqualType [] && {_packageId in _consumed}) exitWith {false};

private _ackDb = ["new", _transportDbName] call OO_INIDBI;
private _keys = ["getKeys", "out"] call _ackDb;
if !(_keys isEqualType []) exitWith {false};
if (_packageId in _keys) exitWith {false};
private _ack = ["WA_A3UE_SETUP_ACK_V1", _packageId, _status, _reason, systemTimeUTC];
private _write = ["write", ["out", _packageId, str _ack]] call _ackDb;
if (_write isEqualType false && {!_write}) exitWith {false};
diag_log format ["[A3UE Setup] terminal package receipt stored id=%1 status=%2 reason=%3", _packageId, _status, _reason];
true
