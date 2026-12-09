/*
    Passive A3U radar/SAM lifecycle observer. Runs only on server and HC.
    Registers verified AIVehInit and locationSpawned listeners and starts a
    bounded periodic reconciliation worker on each participating machine.
*/
if !(isServer || {!hasInterface}) exitWith {[false, "NOT_SERVER_OR_HC"]};
if (missionNamespace getVariable ["WA_A3UE_Air_RadarPairObserverRegistered", false]) exitWith {[true, "ALREADY_REGISTERED"]};
if (isNil "A3A_Events_fnc_addEventListener") exitWith {[false, "EVENT_API_MISSING"]};

private _vehicleEvent = configFile >> "A3A" >> "Events" >> "AIVehInit";
private _locationEvent = configFile >> "A3A" >> "Events" >> "locationSpawned";
if !(isClass _vehicleEvent && {isClass _locationEvent}) exitWith {[false, "EVENT_SCHEMA_MISSING"]};
private _vehicleParams = _vehicleEvent >> "params";
private _locationParams = _locationEvent >> "params";
if !(isClass (_vehicleParams >> "_0") && {isClass (_vehicleParams >> "_1")}) exitWith {[false, "AIVEHINIT_SCHEMA_INCOMPLETE"]};
if !("OBJECT" in getArray ((_vehicleParams >> "_0") >> "types") && {"SIDE" in getArray ((_vehicleParams >> "_1") >> "types")}) exitWith {[false, "AIVEHINIT_SCHEMA_MISMATCH"]};
if !(isClass (_locationParams >> "_0") && {isClass (_locationParams >> "_1") && {isClass (_locationParams >> "_2")}}) exitWith {[false, "LOCATION_SCHEMA_INCOMPLETE"]};
if !("STRING" in getArray ((_locationParams >> "_0") >> "types") && {"STRING" in getArray ((_locationParams >> "_1") >> "types") && {"BOOL" in getArray ((_locationParams >> "_2") >> "types")}}) exitWith {[false, "LOCATION_SCHEMA_MISMATCH"]};

missionNamespace setVariable ["WA_A3UE_Air_RadarPairCandidates", createHashMap];
missionNamespace setVariable ["WA_A3UE_Air_RadarPairLocations", createHashMap];
missionNamespace setVariable ["WA_A3UE_Air_RadarPairRecords", createHashMap];
missionNamespace setVariable ["WA_A3UE_Air_RadarPairActive", createHashMap];
missionNamespace setVariable ["WA_A3UE_Air_RadarPairLogCount", 0];
missionNamespace setVariable ["WA_A3UE_Air_RadarPairSensorLogCount", 0];
missionNamespace setVariable ["WA_A3UE_Air_RadarCoverageSampleTicks", createHashMap];

private _vehicleResult = ["AIVehInit", "WA_A3UE_Air_RadarPair_AIVehInit_v1", { _this call WA_A3UE_Air_fnc_onRadarPairAIVehInit }] call A3A_Events_fnc_addEventListener;
if !(_vehicleResult isEqualTo ["AIVehInit", "WA_A3UE_Air_RadarPair_AIVehInit_v1"]) exitWith {[false, "AIVEHINIT_LISTENER_FAILED"]};
private _locationResult = ["locationSpawned", "WA_A3UE_Air_RadarPair_Location_v1", { _this call WA_A3UE_Air_fnc_onRadarPairLocationSpawned }] call A3A_Events_fnc_addEventListener;
if !(_locationResult isEqualTo ["locationSpawned", "WA_A3UE_Air_RadarPair_Location_v1"]) exitWith {
	["AIVehInit", "WA_A3UE_Air_RadarPair_AIVehInit_v1"] call A3A_Events_fnc_removeEventListener;
	["locationSpawned", "WA_A3UE_Air_RadarPair_Location_v1"] call A3A_Events_fnc_removeEventListener;
	[false, "LOCATION_LISTENER_FAILED_AIVEHINIT_ROLLED_BACK"]
};
missionNamespace setVariable ["WA_A3UE_Air_RadarPairObserverRegistered", true];

diag_log format ["[WA_A3UE][AIR][RADAR_PAIR] observer_registered role=%1 machineOwner=%2 ttlSeconds=12 scanSeconds=4 logLimit=128", if (isServer) then {"server"} else {"headless-client"}, clientOwner];
[] spawn {
	while {missionNamespace getVariable ["WA_A3UE_Air_RadarPairObserverRegistered", false]} do {
		call WA_A3UE_Air_fnc_reconcileRadarPairs;
		sleep 4;
	};
};
[true, "PASSIVE_RADAR_PAIR_OBSERVER_REGISTERED"]
