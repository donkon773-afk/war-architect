/*
    Adds an explicit, optional campaign-package importer to the native A3U
    setup dialog. The native Start/Confirm -> A3A_fnc_startGame path is kept.
*/
if !(isClass (missionConfigFile >> "A3A")) exitWith {false};

if (isServer && {!isRemoteExecuted}) then {
    private _registered = false;
    if (!isNil "CBA_fnc_addSetting") then {
        _registered = [
            "WA_A3UE_setupPackageImportEnabled",
            "CHECKBOX",
            ["Enable War Architect campaign package import", "Allow the current A3U setup administrator to explicitly import one validated package from the server-configured session transport. Default off."],
            ["War Architect", "Antistasi Ultimate"],
            false,
            1,
            {},
            false
        ] call CBA_fnc_addSetting;
        private _sessionRegistered = [
            "WA_A3UE_setupPackageSessionId",
            "EDITBOX",
            ["Campaign package session ID", "Server-owned 32-hex session ID from the selected Control Center campaign runtime manifest. The transport database is derived as WA_A3UE_setup_<sessionId>. Empty disables import."],
            ["War Architect", "Antistasi Ultimate"],
            "",
            1,
            {},
            false
        ] call CBA_fnc_addSetting;
        if (!_sessionRegistered) then {missionNamespace setVariable ["WA_A3UE_setupPackageSessionId", ""]};
    };
    if (!_registered) then {
        missionNamespace setVariable ["WA_A3UE_setupPackageImportEnabled", false];
        diag_log "[A3UE Setup] CBA option unavailable; campaign package import remains disabled";
    } else {
        diag_log "[A3UE Setup] one-shot campaign package importer registered; default=disabled";
    };
};

if (hasInterface) then {
    [] spawn {
        while {hasInterface} do {
            private _display = findDisplay 6000;
            if (!isNull _display && {missionNamespace getVariable ["WA_A3UE_setupPackageImportEnabled", false]} && {call WA_A3UE_Integration_fnc_setupGetTransportDbName != ""}) then {
                [_display] call WA_A3UE_Integration_fnc_setupImporterAttachButton;
                waitUntil {
                    uiSleep 0.25;
                    !hasInterface || {isNull _display}
                        || {!(missionNamespace getVariable ["WA_A3UE_setupPackageImportEnabled", false])}
                        || {call WA_A3UE_Integration_fnc_setupGetTransportDbName == ""}
                };
                if (!isNull _display && {!(missionNamespace getVariable ["WA_A3UE_setupPackageImportEnabled", false] && {call WA_A3UE_Integration_fnc_setupGetTransportDbName != ""})}) then {
                    private _button = _display getVariable ["WA_A3UE_setupImportButton", controlNull];
                    if (!isNull _button) then {ctrlDelete _button};
                    _display setVariable ["WA_A3UE_setupImportButton", controlNull];
                };
            };
            uiSleep 0.5;
        };
    };
};

true
