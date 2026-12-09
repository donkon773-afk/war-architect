/*
    Explicit admin click is the only entry point. The selected package is a
    single record in a dedicated external INIDBI2 transport database; it is
    deleted only after the persistent replay ledger is updated successfully.
*/
if (!isServer || {!isRemoteExecuted} || {isRemoteExecutedJIP}) exitWith {false};
private _sender = remoteExecutedOwner;
private _reply = {
    params ["_status", ["_package", [], [[]]]];
    missionNamespace setVariable ["WA_A3UE_setupImportBusy", false];
    [_status, _package, _sender] remoteExecCall ["WA_A3UE_Integration_fnc_setupImporterDeliver", _sender];
};

if !(missionNamespace getVariable ["WA_A3UE_setupPackageImportEnabled", false]) exitWith {["IMPORT_DISABLED"] call _reply};
if (missionNamespace getVariable ["WA_A3UE_setupImportBusy", false]) exitWith {["IMPORT_BUSY", [], _sender] remoteExecCall ["WA_A3UE_Integration_fnc_setupImporterDeliver", _sender]; false};
missionNamespace setVariable ["WA_A3UE_setupImportBusy", true];

private _setupPlayer = missionNamespace getVariable ["A3A_setupPlayer", objNull];
private _isSetupAdmin = !isNull _setupPlayer
    && {owner _setupPlayer == _sender}
    && {isPlayer _setupPlayer}
    && {(admin owner _setupPlayer == 2) || {_setupPlayer isEqualTo player && {hasInterface}}};
if (!_isSetupAdmin) exitWith {["NOT_CURRENT_SETUP_ADMIN"] call _reply};
if ((missionNamespace getVariable ["A3A_startupState", ""]) != "adminsetup") exitWith {["SETUP_NOT_ACTIVE"] call _reply};
if (isNil "OO_INIDBI") exitWith {["INIDBI2_UNAVAILABLE"] call _reply};
private _transportDbName = call WA_A3UE_Integration_fnc_setupGetTransportDbName;
if (_transportDbName == "") exitWith {["SETUP_SESSION_NOT_CONFIGURED"] call _reply};

private _inbox = ["new", _transportDbName] call OO_INIDBI;
private _inboxKeys = ["getKeys", "in"] call _inbox;
if !(_inboxKeys isEqualType [] && {count _inboxKeys == 1} && {(_inboxKeys#0) isEqualType ""} && {count (_inboxKeys#0) == 36}) exitWith {["NO_SINGLE_PENDING_PACKAGE"] call _reply};
private _packageKey = _inboxKeys#0;
private _packageEntry = ["read", ["in", _packageKey]] call _inbox;
if !(_packageEntry isEqualType [] && {count _packageEntry == 2} && {(_packageEntry#0) isEqualTo _packageKey} && {(_packageEntry#1) isEqualType ""}) exitWith {["NO_SELECTED_PACKAGE"] call _reply};
private _packageWire = _packageEntry#1;
if (count _packageWire > 8192 || {_packageWire find "|" >= 0}) exitWith {
    ["deleteKey", ["in", _packageKey]] call _inbox;
    ["PACKAGE_WIRE_INVALID"] call _reply
};
private _package = parseSimpleArray _packageWire;
if !(_package isEqualType []) exitWith {
    ["deleteKey", ["in", _packageKey]] call _inbox;
    ["PACKAGE_PARSE_FAILED"] call _reply
};
private _validated = [_package] call WA_A3UE_Integration_fnc_setupValidateCampaignPackage;
if !(_validated isEqualType [] && {count _validated == 3} && {_validated#0 isEqualTo true}) exitWith {
    ["deleteKey", ["in", _packageKey]] call _inbox;
    [if (_validated isEqualType [] && {count _validated > 1}) then {_validated#1} else {"PACKAGE_REJECTED"}] call _reply
};
private _normalized = _validated#2;
private _packageId = _normalized#1;
if (_packageKey != _packageId) exitWith {
    ["deleteKey", ["in", _packageKey]] call _inbox;
    ["PACKAGE_KEY_ID_MISMATCH"] call _reply
};

/* Persistent bounded replay ledger. Fail closed if the ledger is corrupt/full. */
private _stateDb = ["new", _transportDbName] call OO_INIDBI;
private _stateKeys = ["getKeys", "state"] call _stateDb;
if !(_stateKeys isEqualType []) exitWith {["SETUP_LEDGER_UNAVAILABLE"] call _reply};
private _consumed = [];
private _ledgerError = "";
if ("consumedPackageIds" in _stateKeys) then {
    private _ledgerEntry = ["read", ["state", "consumedPackageIds"]] call _stateDb;
    if !(_ledgerEntry isEqualType [] && {count _ledgerEntry == 2} && {(_ledgerEntry#0) isEqualTo "consumedPackageIds"} && {(_ledgerEntry#1) isEqualType ""}) then {
        _ledgerError = "SETUP_LEDGER_CORRUPT";
    } else {
        _consumed = parseSimpleArray (_ledgerEntry#1);
        if !(_consumed isEqualType [] && {count _consumed <= 512} && {_consumed findIf {!(_x isEqualType "" && {count _x >= 16} && {count _x <= 64})} < 0}) then {
            _ledgerError = "SETUP_LEDGER_CORRUPT";
        };
    };
};
if (_ledgerError != "") exitWith {[_ledgerError] call _reply};
if (_packageId in _consumed) exitWith {
    ["deleteKey", ["in", _packageKey]] call _inbox;
    ["PACKAGE_REPLAY"] call _reply
};
if (count _consumed >= 512) exitWith {["SETUP_LEDGER_FULL"] call _reply};
_consumed pushBack _packageId;
private _writeResult = ["write", ["state", "consumedPackageIds", str _consumed]] call _stateDb;
if (_writeResult isEqualType false && {!_writeResult}) exitWith {["SETUP_LEDGER_WRITE_FAILED"] call _reply};

/* Mark consumed before delivery; a disconnect loses the package, never replays it. */
["deleteKey", ["in", _packageKey]] call _inbox;
["PACKAGE_READY", _normalized, _setupPlayer] remoteExecCall ["WA_A3UE_Integration_fnc_setupImporterDeliver", _sender];
missionNamespace setVariable ["WA_A3UE_setupImportBusy", false];
true
