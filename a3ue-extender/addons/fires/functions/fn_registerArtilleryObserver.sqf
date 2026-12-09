/*
    Installs one passive mission-level ArtilleryShellFired observer per
    dedicated server or headless client. It only records shots from A3U
    support assets marked with the source-verified shellType variable.
    This is not an object Fired handler and does not issue operational orders.
*/
if !(isServer || {!hasInterface}) exitWith {[false, "not-server-or-headless-client"]};
if (missionNamespace getVariable ["WA_A3UE_Fires_ArtilleryObserverRegistered", false]) exitWith {[true, "already-registered"]};

private _handler = addMissionEventHandler ["ArtilleryShellFired", {
	if !(_this isEqualType [] && {count _this == 8}) exitWith {};
	_this params ["_vehicle", "_weapon", "_ammo", "_gunner", "_instigator", "_artilleryTarget", "_targetPosition", "_shell"];
	if !(_vehicle isEqualType objNull) exitWith {};
	if (isNull _vehicle || {!local _vehicle}) exitWith {};

	private _shellType = _vehicle getVariable ["shellType", ""];
	if !(_shellType isEqualType "" && {_shellType != ""}) exitWith {};

	private _count = missionNamespace getVariable ["WA_A3UE_Fires_ArtilleryShotLogCount", 0];
	if !(_count isEqualType 0 && {finite _count} && {_count >= 0}) then {_count = 0};
	_count = floor _count;
	if (_count >= 128) exitWith {};
	missionNamespace setVariable ["WA_A3UE_Fires_ArtilleryShotLogCount", _count + 1];

	private _targetNetId = if (_artilleryTarget isEqualType objNull && {!isNull _artilleryTarget}) then {netId _artilleryTarget} else {""};
	private _shellNetId = if (_shell isEqualType objNull && {!isNull _shell}) then {netId _shell} else {""};
	private _role = ["headless-client", "server"] select isServer;
	diag_log format [
		"[WA_A3UE][FIRES][ARTILLERY] shot_observed role=%1 machineOwner=%2 vehicleNetId=%3 vehicleClass=%4 vehicleOwner=%5 vehicleSide=%6 shellType=%7 weapon=%8 ammo=%9 gunnerNetId=%10 instigatorNetId=%11 targetNetId=%12 targetPosition=%13 shellNetId=%14 tick=%15",
		_role,
		clientOwner,
		netId _vehicle,
		typeOf _vehicle,
		owner _vehicle,
		side _vehicle,
		_shellType,
		_weapon,
		_ammo,
		if (_gunner isEqualType objNull && {!isNull _gunner}) then {netId _gunner} else {""},
		if (_instigator isEqualType objNull && {!isNull _instigator}) then {netId _instigator} else {""},
		_targetNetId,
		_targetPosition,
		_shellNetId,
		diag_tickTime
	];
}];

if !(_handler isEqualType 0 && {_handler >= 0}) exitWith {
	diag_log format ["[WA_A3UE][FIRES][ARTILLERY] observer_registration_failed role=%1 owner=%2 handler=%3", ["headless-client", "server"] select isServer, clientOwner, _handler];
	[false, "mission-handler-registration-failed"]
};

missionNamespace setVariable ["WA_A3UE_Fires_ArtilleryObserverRegistered", true];
diag_log format ["[WA_A3UE][FIRES][ARTILLERY] observer_registered role=%1 owner=%2 handler=%3", ["headless-client", "server"] select isServer, clientOwner, _handler];
[true, "read-only-observer-registered"]
