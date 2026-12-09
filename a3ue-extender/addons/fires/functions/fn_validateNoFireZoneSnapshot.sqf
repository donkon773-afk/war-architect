/*
    Validate that the planner received an explicit, complete, fresh no-fire-zone snapshot.
    Params: [snapshot hashmap, now server seconds, trusted limits hashmap]
    Returns: [valid, reasonCode, bounded zone rows]
*/
if !(_this isEqualType [] && {count _this == 3}) exitWith {[false, "INVALID_INPUT", []]};
params ["_snapshot", "_now", "_limits"];
if !(_snapshot isEqualType createHashMap && {_limits isEqualType createHashMap}) exitWith {[false, "SNAPSHOT_TYPE_INVALID", []]};
if !(_now isEqualType 0 && {_now >= 0} && {_now <= 1e12}) exitWith {[false, "SNAPSHOT_TIME_INVALID", []]};
if (isNil {_snapshot get "noFireZones"}) exitWith {[false, "NO_FIRE_ZONE_SNAPSHOT_MISSING", []]};
private _complete = false;
if !(isNil {_snapshot get "noFireZonesComplete"}) then {_complete = _snapshot get "noFireZonesComplete"};
private _measuredAt = if (isNil {_snapshot get "noFireZonesMeasuredAt"}) then {-1} else {_snapshot get "noFireZonesMeasuredAt"};
private _maxAge = if (isNil {_limits get "noFireZoneSnapshotMaxAgeSeconds"}) then {-1} else {_limits get "noFireZoneSnapshotMaxAgeSeconds"};
if !(_complete isEqualType true && {_complete}) exitWith {[false, "NO_FIRE_ZONE_SNAPSHOT_INCOMPLETE", []]};
if !(_measuredAt isEqualType 0 && {_measuredAt >= 0} && {_measuredAt <= _now + 1} && {_maxAge isEqualType 0} && {_maxAge > 0} && {_maxAge <= 3600}) exitWith {[false, "NO_FIRE_ZONE_SNAPSHOT_TIME_INVALID", []]};
if (_now - _measuredAt > _maxAge) exitWith {[false, "NO_FIRE_ZONE_SNAPSHOT_STALE", []]};
private _zones = _snapshot get "noFireZones";
if !(_zones isEqualType [] && {count _zones <= 256} && {_zones findIf {!(_x isEqualType createHashMap)} < 0}) exitWith {[false, "NO_FIRE_ZONE_FORMAT", []]};
private _invalidZone = _zones findIf {
	private _zone = _x;
	if (isNil {_zone get "protectedSide"} || {isNil {_zone get "centerASL"}} || {isNil {_zone get "radiusM"}}) then {true} else {
		private _side = _zone get "protectedSide";
		private _center = _zone get "centerASL";
		private _radius = _zone get "radiusM";
		!(_side isEqualType sideUnknown && {_side in [sideUnknown, west, east, resistance, civilian]} && {_center isEqualType []} && {count _center == 3} && {_center findIf {!(_x isEqualType 0) || {!(_x == _x)} || {_x < -1000000} || {_x > 1000000}} < 0} && {_radius isEqualType 0} && {_radius == _radius} && {_radius >= 0} && {_radius <= 100000})
	}
};
if (_invalidZone >= 0) exitWith {[false, "NO_FIRE_ZONE_ROW_INVALID", []]};
[true, "OK", _zones]
