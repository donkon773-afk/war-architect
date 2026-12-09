/*
    Owner-local, read-only sensor/data-link sample for one A3U radar/SAM pair.
    getSensorTargets is local-only. This function never changes sensors, targets,
    vehicle variables, crew behavior, or weapons.
    Input: [radarVehicle, samVehicle]
    Output: [valid, reason, contactSummary]
    Diagnostic contact rows append the measured 3D sensor-to-target distance in
    metres. Coordinates are never retained or logged.
*/
if !(isServer || {!hasInterface}) exitWith {[false, "NOT_SERVER_OR_HC", []]};
if !(_this isEqualType [] && {count _this == 2}) exitWith {[false, "INVALID_INPUT", []]};
params ["_radar", "_sam"];
if !(_radar isEqualType objNull && {_sam isEqualType objNull}) exitWith {[false, "INVALID_OBJECT_TYPE", []]};
if (isNull _radar || {isNull _sam}) exitWith {[false, "OBJECT_NULL", []]};
if !(alive _radar && {alive _sam}) exitWith {[false, "OBJECT_DEAD", []]};
if !(local _radar && {local _sam} && {owner _radar == clientOwner} && {owner _sam == clientOwner}) exitWith {[false, "NOT_LOCAL_OWNER", []]};

private _normalizeRows = {
	params ["_rawRows", "_sensor"];
	if !(_rawRows isEqualType [] && {count _rawRows <= 512}) exitWith {[false, "TARGET_ROWS_INVALID", []]};
	private _sensorPosition = getPosASL _sensor;
	if !(_sensorPosition isEqualType [] && {count _sensorPosition == 3} && {(_sensorPosition findIf {!(_x isEqualType 0) || {!(_x >= -1000000 && {_x <= 1000000})}}) < 0}) exitWith {[false, "SENSOR_POSITION_INVALID", []]};
	private _rows = [];
	private _valid = true;
	private _reason = "OK";
	{
		if !(_x isEqualType [] && {count _x == 4}) exitWith {_valid = false; _reason = "TARGET_ROW_SCHEMA_INVALID"};
		_x params ["_target", "_type", "_relationship", "_sensors"];
		if !(_target isEqualType objNull && {_type isEqualType ""} && {_relationship isEqualType ""} && {_sensors isEqualType []}) exitWith {_valid = false; _reason = "TARGET_ROW_FIELD_TYPE_INVALID"};
		if (isNull _target) then {continue};
		private _targetNetId = netId _target;
		private _targetClass = typeOf _target;
		private _targetSide = str (side _target);
		private _targetPosition = getPosASL _target;
		if !(_targetNetId isEqualType "" && {_targetClass isEqualType ""} && {_targetSide isEqualType ""} && {_targetPosition isEqualType []} && {count _targetPosition == 3} && {(_targetPosition findIf {!(_x isEqualType 0) || {!(_x >= -1000000 && {_x <= 1000000})}}) < 0}) exitWith {_valid = false; _reason = "TARGET_DIAGNOSTIC_TYPE_INVALID"};
		if (count _targetNetId > 128 || {count _type > 64} || {count _relationship > 32} || {count _sensors > 16} || {count _targetClass > 128} || {count _targetSide > 32}) exitWith {_valid = false; _reason = "TARGET_DIAGNOSTIC_LIMIT_EXCEEDED"};
		if ((_sensors findIf {!(_x isEqualType "") || {count _x > 64}}) >= 0) exitWith {_valid = false; _reason = "TARGET_SENSOR_NAME_INVALID"};
		private _distance3D = _sensorPosition vectorDistance _targetPosition;
		if !(_distance3D isEqualType 0 && {_distance3D >= 0} && {_distance3D <= 1000000}) exitWith {_valid = false; _reason = "TARGET_DISTANCE_INVALID"};
		_rows pushBack [_targetNetId, _type, _relationship, _sensors, _targetClass, _targetSide, round (_distance3D * 10) / 10];
	} forEach _rawRows;
	if (!_valid) exitWith {[false, _reason, []]};
	[true, "OK", _rows]
};

private _radarRows = [getSensorTargets _radar, _radar] call _normalizeRows;
if !(_radarRows select 0) exitWith {[false, format ["RADAR_%1", _radarRows select 1], []]};
private _samRows = [getSensorTargets _sam, _sam] call _normalizeRows;
if !(_samRows select 0) exitWith {[false, format ["SAM_%1", _samRows select 1], []]};
[_radarRows select 2, _samRows select 2] call WA_A3UE_Air_fnc_summarizeSensorContactRows
