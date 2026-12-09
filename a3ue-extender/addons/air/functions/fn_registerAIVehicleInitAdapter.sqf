/*
    Passive registration for the verified Antistasi 12.0.3 AIVehInit event.
    CfgFunctions invokes this once during postInit, after addon functions have
    loaded. It is restricted to the server and headless clients and installs a
    read-only diagnostic observer; it does not issue operational orders.

    Returns ARRAY [BOOL registered, STRING status]
*/
if !(isServer || {!hasInterface}) exitWith {[false, "not-server-or-headless-client"]};
if (missionNamespace getVariable ["WA_A3UE_Air_AIVehInitObserverRegistered", false]) exitWith {[true, "already-registered"]};
if (isNil "A3A_Events_fnc_addEventListener") exitWith {[false, "event-api-missing"]};

private _eventCfg = configFile >> "A3A" >> "Events" >> "AIVehInit";
if !(isClass _eventCfg) exitWith {[false, "AIVehInit-event-missing"]};

private _paramsCfg = _eventCfg >> "params";
if !(isClass (_paramsCfg >> "_0") && {isClass (_paramsCfg >> "_1")}) exitWith {[false, "event-contract-incomplete"]};
if !("OBJECT" in getArray (_paramsCfg >> "_0" >> "types") && {"SIDE" in getArray (_paramsCfg >> "_1" >> "types")}) exitWith {[false, "event-contract-mismatch"]};

// Use a diagnostic-specific ID so this observer cannot replace another adapter.
private _listenerResult = ["AIVehInit", "WA_A3UE_Diag_AIVehInit_v1", { _this call WA_A3UE_Air_fnc_onAIVehicleInit }] call A3A_Events_fnc_addEventListener;
if !(_listenerResult isEqualTo ["AIVehInit", "WA_A3UE_Diag_AIVehInit_v1"]) exitWith {
	diag_log format ["[WA_A3UE][AIR][AIVEHINIT] observer_registration_failed result=%1", _listenerResult];
	[false, "listener-registration-failed"]
};
missionNamespace setVariable ["WA_A3UE_Air_AIVehInitObserverRegistered", true];
diag_log format ["[WA_A3UE][AIR][AIVEHINIT] observer_registered role=%1 owner=%2", if (isServer) then {"server"} else {"headless-client"}, clientOwner];
[true, "read-only-observer-registered"]
