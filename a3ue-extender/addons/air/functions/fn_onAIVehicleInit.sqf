/*
    Read-only diagnostic observer for the Antistasi v12.0.3 AIVehInit event.
    Logs a bounded record only for locally owned aircraft. Never mutates the
    vehicle or issues flight, weapon, radar, or AI orders.

    Event payload verified in AW_A3AU_v12.0.3:
        [OBJECT vehicle, SIDE owner]
*/
if !(_this isEqualType []) exitWith {[false, "payload-not-array"]};
if (count _this != 2) exitWith {[false, "payload-arity-mismatch"]};
private _vehicle = _this select 0;
private _side = _this select 1;
if !(_vehicle isEqualType objNull) exitWith {[false, "vehicle-not-object"]};
if !(_side isEqualType sideUnknown) exitWith {[false, "side-not-side"]};
if (isNull _vehicle) exitWith {[false, "null-vehicle"]};
if !(_vehicle isKindOf "Air") exitWith {[false, "not-air-vehicle"]};
if !(local _vehicle) exitWith {[false, "not-local"]};

private _count = missionNamespace getVariable ["WA_A3UE_Air_AIVehInitLogCount", 0];
if !(_count isEqualType 0 && {finite _count} && {_count >= 0}) then {_count = 0};
_count = floor _count;
if (_count >= 128) exitWith {[false, "diagnostic-log-cap-reached"]};
missionNamespace setVariable ["WA_A3UE_Air_AIVehInitLogCount", _count + 1];

private _role = if (isServer) then {"server"} else {"headless-client"};
diag_log format [
	"[WA_A3UE][AIR][AIVEHINIT] observed role=%1 machineOwner=%2 vehicleNetId=%3 class=%4 side=%5 vehicleOwner=%6 local=%7 tick=%8",
	_role,
	clientOwner,
	netId _vehicle,
	typeOf _vehicle,
	_side,
	owner _vehicle,
	local _vehicle,
	diag_tickTime
];
[true, "logged-read-only-observation"]
