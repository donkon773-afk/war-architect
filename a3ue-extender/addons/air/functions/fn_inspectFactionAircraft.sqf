/* Server-local read-only bridge from current A3U faction template to live
   CfgVehicles. No INIDBI writes, remote access, flight or dispatch. */
if (!isServer || {clientOwner != 2}) exitWith {[false, "SERVER_LOCAL_ONLY", []]};
if (isRemoteExecuted) exitWith {[false, "REMOTE_CALL_FORBIDDEN", []]};
if !(_this isEqualType [] && {count _this == 1} && {(_this#0) in ["OCCUPANTS", "INVADERS"]}) exitWith {[false, "FACTION_ROLE_INVALID", []]};
private _role = _this#0;
private _variable = if (_role isEqualTo "OCCUPANTS") then {"A3A_faction_occ"} else {"A3A_faction_inv"};
private _faction = missionNamespace getVariable [_variable, createHashMap];
if !(_faction isEqualType createHashMap) exitWith {[false, "FACTION_NOT_READY", []]};
private _extracted = [_faction] call WA_A3UE_Air_fnc_extractFactionAircraft;
if !(_extracted#0) exitWith {_extracted};
private _observed = [_extracted#2] call WA_A3UE_Air_fnc_inspectAircraftClasses;
if !(_observed isEqualType [] && {count _observed == 3} && {(_observed#0) isEqualType true}) exitWith {[false, "CONFIG_OBSERVER_RESULT_INVALID", []]};
if !(_observed#0) exitWith {_observed};
[true, if ((_extracted#1) isEqualTo "FACTION_AIRCRAFT_CANDIDATES_COMPLETE") then {"COMPLETE_TEMPLATE_CONFIG_OBSERVATION"} else {"PARTIAL_TEMPLATE_CONFIG_OBSERVATION"}, _observed#2]
