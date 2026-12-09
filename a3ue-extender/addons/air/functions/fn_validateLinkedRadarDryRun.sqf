/*
    Pure, fail-closed dry-run validator for local SAM or linked-radar range.

    Positional input (_this), exactly 14 entries:
      0 nowSeconds              SCALAR, same time base as timestamps
      1 targetRecord            [targetId STRING, targetSide SIDE,
                                 targetPosASL ARRAY [x,y,z], observedAt SCALAR,
                                 isPresent BOOL, isHostile BOOL]
                                 Caller supplies a sanitized snapshot; shape and
                                 primitive types are still checked here.
                                 isHostile must come from a trusted IFF /
                                 diplomacy producer, never inferred here from
                                 targetSide versus samSide.
      2 radarFrame              [sourceRadarId STRING, frameSide SIDE,
                                 frameObservedAt SCALAR, tracks ARRAY]
                                 Track row: [targetId STRING, observedAt SCALAR,
                                             losClear BOOL]
                                 LOS is trusted caller-supplied evidence; this
                                 function performs no engine/world LOS query.
      3 samPosASL                ARRAY [x,y,z]
      4 radarPosASL              ARRAY [x,y,z]
      5 samSide                  SIDE
      6 radarSide                SIDE
      7 samLocalRangeMeters      SCALAR, non-negative
      8 radarRangeMeters         SCALAR, strictly positive for linked path
      9 expectedRadarId          non-empty STRING for linked path
     10 radarLive                BOOL evidence supplied by caller
     11 radarEnabled             BOOL evidence supplied by caller
    12 samStationary             BOOL evidence supplied by caller
    13 samHasMissile             BOOL evidence supplied by caller

    Output: [BOOL allowed, STRING reason]. LOCAL_RANGE needs a present, fresh,
    explicitly hostile combat-side target within the SAM's own range. It does not depend
    on radar frame, track, link, or radar live/enabled fields. Otherwise the
    linked path requires a frame whose non-empty sourceRadarId matches the
    caller's non-empty expectedRadarId, fresh matching target and frame records,
    clear LOS, same known combat side, live/enabled radar evidence, a SAM-radar
    link no longer than 3000m, a stationary SAM with missile ammunition, and
    target within radar range measured from both radar and SAM. Distances use
    3D Euclidean distance over the supplied ASL XYZ positions, matching the
    Architect War SQF source's `_v distance _t` metric.

    No A3U dependency. No writes, AI/ammo/asset changes, event registration,
    spawning, remote execution, world queries, or firing. Its CfgFunctions
    declaration only exposes the pure predicate; it is not an integration hook.
*/

if !(_this isEqualType []) exitWith {[false, "INVALID_INPUT"]};
if ((count _this) != 14) exitWith {[false, "INVALID_INPUT_COUNT"]};

private _now = _this select 0;
private _target = _this select 1;
private _frame = _this select 2;
private _samPos = _this select 3;
private _radarPos = _this select 4;
private _samSide = _this select 5;
private _radarSide = _this select 6;
private _localRange = _this select 7;
private _radarRange = _this select 8;
private _expectedRadarId = _this select 9;
private _radarLive = _this select 10;
private _radarEnabled = _this select 11;
private _samStationary = _this select 12;
private _samHasMissile = _this select 13;

private _isFiniteScalar = {
	params ["_value"];
	typeName _value == "SCALAR" && {finite _value}
};
private _isCombatSide = {
	params ["_value"];
	(_value isEqualType sideUnknown) && {_value in [west, east, resistance]}
};
private _isPosition = {
	params ["_value"];
	if !(_value isEqualType []) exitWith {false};
	if ((count _value) != 3) exitWith {false};
	(_value findIf {typeName _x != "SCALAR" || {!finite _x}}) < 0
};
private _distance3D = {
	params ["_left", "_right"];
	private _dx = (_left select 0) - (_right select 0);
	private _dy = (_left select 1) - (_right select 1);
	private _dz = (_left select 2) - (_right select 2);
	sqrt (_dx * _dx + _dy * _dy + _dz * _dz)
};

if !([_now] call _isFiniteScalar) exitWith {[false, "INVALID_NOW"]};
if !(_target isEqualType []) exitWith {[false, "INVALID_TARGET_RECORD"]};
if ((count _target) != 6) exitWith {[false, "INVALID_TARGET_RECORD"]};

private _targetId = _target select 0;
private _targetSide = _target select 1;
private _targetPos = _target select 2;
private _targetObservedAt = _target select 3;
private _targetPresent = _target select 4;
private _targetHostile = _target select 5;

if !(_targetId isEqualType "") exitWith {[false, "INVALID_TARGET_ID"]};
if (_targetId isEqualTo "") exitWith {[false, "INVALID_TARGET_ID"]};
if !(_targetPresent isEqualType false) exitWith {[false, "INVALID_TARGET_PRESENCE"]};
if (!_targetPresent) exitWith {[false, "TARGET_NOT_PRESENT"]};
if !(_targetHostile isEqualType false) exitWith {[false, "INVALID_TARGET_HOSTILITY_EVIDENCE"]};
if (!_targetHostile) exitWith {[false, "TARGET_NOT_HOSTILE"]};
if !([_targetSide] call _isCombatSide) exitWith {[false, "UNKNOWN_TARGET_SIDE"]};
if !([_samSide] call _isCombatSide) exitWith {[false, "UNKNOWN_SAM_SIDE"]};
if !([_targetPos] call _isPosition) exitWith {[false, "INVALID_TARGET_POSITION"]};
if !([_targetObservedAt] call _isFiniteScalar) exitWith {[false, "INVALID_TARGET_TIME"]};
private _targetAge = _now - _targetObservedAt;
if (_targetAge < 0 || {_targetAge > 2}) exitWith {[false, "STALE_TARGET_RECORD"]};

if !([_samPos] call _isPosition) exitWith {[false, "INVALID_SAM_POSITION"]};
if !([_localRange] call _isFiniteScalar) exitWith {[false, "INVALID_LOCAL_RANGE"]};
// These are policy ceilings copied from radar-network.json reference values,
// not engine-measured detection ranges. A verified profile may tighten them,
// but this dry-run predicate never accepts caller-inflated radii.
if (_localRange < 0 || {_localRange > 4500}) exitWith {[false, "LOCAL_RANGE_OUT_OF_POLICY"]};
private _localTargetDistance = [_samPos, _targetPos] call _distance3D;
if (_localTargetDistance <= _localRange) exitWith {[true, "LOCAL_RANGE"]};

// Local eligibility is independent of radar state. Validate linked-path data
// only after the local branch has been ruled out.
if !(_samStationary isEqualType true) exitWith {[false, "INVALID_SAM_STATIONARY_EVIDENCE"]};
if (!_samStationary) exitWith {[false, "SAM_NOT_STATIONARY"]};
if !(_samHasMissile isEqualType true) exitWith {[false, "INVALID_SAM_MISSILE_EVIDENCE"]};
if (!_samHasMissile) exitWith {[false, "SAM_NO_MISSILE"]};
if !([_radarPos] call _isPosition) exitWith {[false, "INVALID_RADAR_POSITION"]};
if !([_radarSide] call _isCombatSide) exitWith {[false, "UNKNOWN_RADAR_SIDE"]};
if !(_radarSide isEqualTo _samSide) exitWith {[false, "SENSOR_SIDE_MISMATCH"]};
if !(_expectedRadarId isEqualType "") exitWith {[false, "INVALID_EXPECTED_RADAR_ID"]};
if (_expectedRadarId isEqualTo "") exitWith {[false, "INVALID_EXPECTED_RADAR_ID"]};
if !(_radarLive isEqualType true) exitWith {[false, "INVALID_RADAR_LIVE_EVIDENCE"]};
if (!_radarLive) exitWith {[false, "RADAR_NOT_LIVE"]};
if !(_radarEnabled isEqualType true) exitWith {[false, "INVALID_RADAR_ENABLED_EVIDENCE"]};
if (!_radarEnabled) exitWith {[false, "RADAR_NOT_ENABLED"]};
if !([_radarRange] call _isFiniteScalar) exitWith {[false, "INVALID_RADAR_RANGE"]};
if (_radarRange <= 0 || {_radarRange > 16000}) exitWith {[false, "RADAR_RANGE_OUT_OF_POLICY"]};
if !(_frame isEqualType []) exitWith {[false, "INVALID_RADAR_FRAME"]};
if ((count _frame) != 4) exitWith {[false, "INVALID_RADAR_FRAME"]};

private _sourceRadarId = _frame select 0;
private _frameSide = _frame select 1;
private _frameObservedAt = _frame select 2;
private _tracks = _frame select 3;
if !(_sourceRadarId isEqualType "") exitWith {[false, "INVALID_FRAME_RADAR_ID"]};
if (_sourceRadarId isEqualTo "") exitWith {[false, "INVALID_FRAME_RADAR_ID"]};
if !(_sourceRadarId isEqualTo _expectedRadarId) exitWith {[false, "RADAR_FRAME_ID_MISMATCH"]};
if !([_frameSide] call _isCombatSide) exitWith {[false, "UNKNOWN_FRAME_SIDE"]};
if !(_frameSide isEqualTo _radarSide) exitWith {[false, "SENSOR_SIDE_MISMATCH"]};
if !([_frameObservedAt] call _isFiniteScalar) exitWith {[false, "INVALID_FRAME_TIME"]};
if !(_tracks isEqualType []) exitWith {[false, "INVALID_FRAME_TRACKS"]};
private _frameAge = _now - _frameObservedAt;
if (_frameAge < 0 || {_frameAge > 2}) exitWith {[false, "STALE_RADAR_FRAME"]};

private _trackIndex = _tracks findIf {
	(_x isEqualType []) &&
	{(count _x) == 3} &&
	{(_x select 0) isEqualType ""} &&
	{(_x select 0) isEqualTo _targetId} &&
	{typeName (_x select 1) == "SCALAR"} &&
	{finite (_x select 1)} &&
	{(_now - (_x select 1)) >= 0} &&
	{(_now - (_x select 1)) <= 2} &&
	{(_x select 2) isEqualType true} &&
	{_x select 2}
};
if (_trackIndex < 0) exitWith {[false, "TRACK_MISSING_STALE_OR_NO_LOS"]};

private _linkDistance = [_samPos, _radarPos] call _distance3D;
if (_linkDistance > 3000) exitWith {[false, "RADAR_SAM_LINK_TOO_FAR"]};
private _samTargetDistance = [_samPos, _targetPos] call _distance3D;
private _radarTargetDistance = [_radarPos, _targetPos] call _distance3D;
if (_samTargetDistance > _radarRange || {_radarTargetDistance > _radarRange}) exitWith {[false, "TARGET_OUT_OF_RANGE"]};

[true, "LINKED_RADAR_RANGE"]
