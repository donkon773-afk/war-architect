/*
    Validate a typed LOA intent envelope against trusted server-side context.
    Model text is data only: no model-supplied SQF or function names are evaluated.

    Envelope:
      ["A3UE_AI_INTENT", 1, requestId, missionEpochNumber, commandEpoch, side, tier,
       stateRevision, snapshotServerTime, expiresAtServerTime, actions, summary]

    Action:
      [actionEnum, targetId, priority, ttlSeconds]

    Trusted context hashmap:
      missionEpoch, commandEpoch, side, stateRevision, snapshotServerTime,
      nowServerTime, humanOverride, commandOwner, knownMarkers, knownTargets,
      fireAvailability

    knownTargets rows:
      ["WA_A3UE_CONTACT_V3", targetId, targetSide, perceivedClass, perceivedPosition3D,
       positionErrorMeters, positionFrame, observationAgeSecondsAtSnapshot,
       friendlyRisk, civilianRisk, protectedArea]

    fireAvailability rows:
      [capability, assetAvailable, ammoAvailable, resourceAvailable]

    Return: [isValid, reason, sanitizedEnvelope]
*/
params [
    ["_intent", [], [[]]],
    ["_context", createHashMap, [createHashMap]]
];

private _reject = {params ["_reason"]; [false, _reason, []]};
if (count _intent != 12) exitWith {["BAD_ENVELOPE_LENGTH"] call _reject};

_intent params [
    ["_magic", "", [""]],
    ["_version", -1, [0]],
    ["_requestId", "", [""]],
    ["_epoch", -1, [0]],
    ["_commandEpoch", -1, [0]],
    ["_side", "", [""]],
    ["_tier", "", [""]],
    ["_revision", -1, [0]],
    ["_snapshotAt", -1, [0]],
    ["_expiresAt", -1, [0]],
    ["_actions", [], [[]]],
    ["_summary", "", [""]]
];

if (_magic != "A3UE_AI_INTENT" || {_version != 1}) exitWith {["BAD_PROTOCOL_VERSION"] call _reject};
if (_requestId == "" || {count _requestId > 96}) exitWith {["BAD_REQUEST_ID"] call _reject};
if !(_side in ["WEST", "EAST", "INDEPENDENT"]) exitWith {["BAD_SIDE"] call _reject};
if !(_tier in ["strategic", "tactical", "reactive"]) exitWith {["BAD_TIER"] call _reject};
if (count _summary > 200) exitWith {["BAD_SUMMARY"] call _reject};
if (count _actions > 4) exitWith {["TOO_MANY_ACTIONS"] call _reject};

private _required = [
    "missionEpoch", "commandEpoch", "side", "stateRevision", "snapshotServerTime",
    "nowServerTime", "humanOverride", "commandOwner", "knownMarkers",
    "knownTargets", "fireAvailability"
];
if ((_required findIf {isNil {_context get _x}}) >= 0) exitWith {["INCOMPLETE_TRUSTED_CONTEXT"] call _reject};

private _currentEpoch = _context get "missionEpoch";
private _currentCommandEpoch = _context get "commandEpoch";
private _currentSide = _context get "side";
private _currentRevision = _context get "stateRevision";
private _currentSnapshotAt = _context get "snapshotServerTime";
private _now = _context get "nowServerTime";
private _humanOverride = _context get "humanOverride";
private _owner = _context get "commandOwner";
private _knownMarkers = _context get "knownMarkers";
private _knownTargets = _context get "knownTargets";
private _fireAvailability = _context get "fireAvailability";

if !(
    _currentEpoch isEqualType 0 && {finite _currentEpoch} && {_currentEpoch >= 0} && {_currentEpoch == floor _currentEpoch} &&
    {_currentCommandEpoch isEqualType 0} &&
    {_currentSide isEqualType ""} &&
    {_currentRevision isEqualType 0} &&
    {_currentSnapshotAt isEqualType 0} &&
    {_now isEqualType 0} &&
    {_humanOverride isEqualType false} &&
    {_owner isEqualType ""} &&
    {_knownMarkers isEqualType []} &&
    {_knownTargets isEqualType []} &&
    {_fireAvailability isEqualType []}
) exitWith {["BAD_TRUSTED_CONTEXT_TYPES"] call _reject};

if (_epoch != _currentEpoch) exitWith {["MISSION_EPOCH_MISMATCH"] call _reject};
if (_commandEpoch != _currentCommandEpoch) exitWith {["COMMAND_EPOCH_MISMATCH"] call _reject};
if (_side != _currentSide) exitWith {["SIDE_MISMATCH"] call _reject};
if (
    _commandEpoch < 0 || {_revision < 0} || {_currentCommandEpoch < 0} || {_currentRevision < 0} ||
    {_commandEpoch != floor _commandEpoch} || {_revision != floor _revision} ||
    {_currentCommandEpoch != floor _currentCommandEpoch} || {_currentRevision != floor _currentRevision}
) exitWith {["BAD_EPOCH_OR_REVISION"] call _reject};
if ((_knownMarkers findIf {!(_x isEqualType "")}) >= 0) exitWith {["BAD_TRUSTED_MARKER_LIST"] call _reject};
if (_revision != _currentRevision || {_snapshotAt != _currentSnapshotAt}) exitWith {["STALE_SNAPSHOT_REVISION"] call _reject};
if (_humanOverride) exitWith {["HUMAN_OVERRIDE_ACTIVE"] call _reject};
if (_owner != "NATIVE_AI") exitWith {["NATIVE_AI_OWNS_EXECUTION"] call _reject};
if (_snapshotAt > _now || {_expiresAt <= _now} || {_expiresAt <= _snapshotAt}) exitWith {["REQUEST_EXPIRED_OR_FUTURE"] call _reject};

private _maxSnapshotAge = if (_tier in ["tactical", "reactive"]) then {15} else {180};
private _maxRequestLifetime = if (_tier in ["tactical", "reactive"]) then {60} else {300};
if ((_now - _snapshotAt) > _maxSnapshotAge) exitWith {["SNAPSHOT_TOO_OLD"] call _reject};
if ((_expiresAt - _snapshotAt) > _maxRequestLifetime) exitWith {["REQUEST_LIFETIME_TOO_LONG"] call _reject};

private _strategicActions = [
    "PRIORITIZE_MARKER", "AVOID_MARKER",
    "CRUISE_MISSILE_REQUEST", "AIR_SORTIE_REQUEST", "BALLISTIC_MISSILE_REQUEST",
    "COUNTERATTACK_REQUEST"
];
private _tacticalActions = [
    "PRIORITIZE_MARKER", "AVOID_MARKER", "PROPOSE_REINFORCEMENT", "PROPOSE_HOLD",
    "ARTILLERY_REQUEST", "CRUISE_MISSILE_REQUEST", "SAM_INTERCEPT_REQUEST"
];
private _reactiveActions = ["PROPOSE_REINFORCEMENT", "PROPOSE_HOLD", "ARTILLERY_REQUEST", "SAM_INTERCEPT_REQUEST"];
private _allowed = switch (_tier) do {
    case "strategic": {_strategicActions};
    case "tactical": {_tacticalActions};
    default {_reactiveActions};
};
private _fireActions = ["ARTILLERY_REQUEST", "CRUISE_MISSILE_REQUEST", "BALLISTIC_MISSILE_REQUEST", "SAM_INTERCEPT_REQUEST"];
private _knownCapabilities = ["ARTILLERY", "CRUISE_MISSILE", "BALLISTIC_MISSILE", "SAM_INTERCEPT"];

if ((_knownTargets findIf {
    !(_x isEqualType [] && {count _x == 11} &&
      {(_x#0) isEqualTo "WA_A3UE_CONTACT_V3"} &&
      {(_x#1) isEqualType ""} && {(_x#2) isEqualType ""} &&
      {(_x#3) isEqualType ""} && {count (_x#3) > 0} && {count (_x#3) <= 64} &&
      {(_x#4) isEqualType []} && {count (_x#4) == 3} && {(_x#4) findIf {!(_x isEqualType 0) || {!finite _x}} < 0} &&
      {(_x#5) isEqualType 0} && {finite (_x#5)} && {(_x#5) >= 0} && {(_x#5) <= 100000} &&
      {(_x#6) isEqualTo "UNKNOWN"} &&
      {(_x#7) isEqualType 0} && {finite (_x#7)} && {(_x#7) >= 0} && {(_x#7) <= 15} &&
      {(_x#8) isEqualType false} && {(_x#9) isEqualType false} && {(_x#10) isEqualType false})
}) >= 0) exitWith {["BAD_TRUSTED_TARGET_LIST"] call _reject};
if ((_fireAvailability findIf {
    !(_x isEqualType [] && {count _x == 4} &&
      {(_x#0) isEqualType ""} && {(_x#1) isEqualType false} &&
      {(_x#2) isEqualType false} && {(_x#3) isEqualType false}) ||
    {!((_x#0) in _knownCapabilities)}
}) >= 0) exitWith {["BAD_TRUSTED_FIRE_AVAILABILITY"] call _reject};
private _trustedTargetIds = [];
private _trustedTargetError = "";
{
    private _targetId = _x#1;
    if (_targetId in _trustedTargetIds) then {
        _trustedTargetError = "DUPLICATE_TRUSTED_TARGET_ID";
    } else {
        _trustedTargetIds pushBack _targetId;
    };
} forEach _knownTargets;
if (_trustedTargetError != "") exitWith {[_trustedTargetError] call _reject};
private _trustedCapabilities = [];
private _trustedCapabilityError = "";
{
    private _capability = _x#0;
    if (_capability in _trustedCapabilities) then {
        _trustedCapabilityError = "DUPLICATE_TRUSTED_CAPABILITY";
    } else {
        _trustedCapabilities pushBack _capability;
    };
} forEach _fireAvailability;
if (_trustedCapabilityError != "") exitWith {[_trustedCapabilityError] call _reject};

private _sanitizedActions = [];
private _seen = [];
private _reason = "";

{
    if !(_x isEqualType [] && {count _x == 4}) exitWith {_reason = "BAD_ACTION_RECORD";};
    _x params [
        ["_kind", "", [""]],
        ["_targetId", "", [""]],
        ["_priority", -1, [0]],
        ["_ttl", -1, [0]]
    ];
    if !(_kind in _allowed) exitWith {_reason = "ACTION_NOT_ALLOWED_FOR_TIER";};
    if (_targetId == "" || {count _targetId > 96}) exitWith {_reason = "BAD_TARGET_ID";};

    private _isFireAction = _kind in _fireActions;
    if (_isFireAction) then {
        private _targetIndex = _knownTargets findIf {(_x#1) == _targetId};
        if (_targetIndex < 0) then {
            _reason = "UNKNOWN_FIRE_TARGET";
        } else {
            private _target = _knownTargets#_targetIndex;
            _target params ["_targetSchema", "_knownId", "_targetSide", "_perceivedClass", "_perceivedPosition3D", "_positionErrorMeters", "_positionFrame", "_ageAtSnapshot", "_friendlyRisk", "_civilianRisk", "_protectedArea"];
            if !(_targetSide in ["WEST", "EAST", "INDEPENDENT"] && {_targetSide != _side}) then {
                _reason = "TARGET_SIDE_NOT_HOSTILE";
            };
            private _targetAgeAtNow = _ageAtSnapshot + (_now - _snapshotAt);
            if (_reason == "" && {_targetSchema != "WA_A3UE_CONTACT_V3" || {_targetAgeAtNow < 0} || {_targetAgeAtNow > 15}}) then {
                _reason = "FIRE_TARGET_STALE";
            };
            if (_reason == "" && {_friendlyRisk || {_civilianRisk} || {_protectedArea}}) then {
                _reason = "FIRE_TARGET_SAFETY_GATE";
            };
            if (_reason == "") then {
                private _capability = switch (_kind) do {
                    case "ARTILLERY_REQUEST": {"ARTILLERY"};
                    case "CRUISE_MISSILE_REQUEST": {"CRUISE_MISSILE"};
                    case "BALLISTIC_MISSILE_REQUEST": {"BALLISTIC_MISSILE"};
                    case "SAM_INTERCEPT_REQUEST": {"SAM_INTERCEPT"};
                    default {""};
                };
                private _availabilityIndex = _fireAvailability findIf {(_x#0) == _capability};
                if (_availabilityIndex < 0) then {
                    _reason = "FIRE_CAPABILITY_UNKNOWN";
                } else {
                    private _availability = _fireAvailability#_availabilityIndex;
                    if !((_availability#1) && {_availability#2} && {_availability#3}) then {
                        _reason = "FIRE_RESOURCE_OR_AMMO_UNAVAILABLE";
                    };
                };
            };
        };
    } else {
        private _knownAsMarker = _targetId in _knownMarkers;
        private _knownAsContact = (_knownTargets findIf {(_x#1) == _targetId}) >= 0;
        if !(_knownAsMarker || {_knownAsContact}) then {_reason = "UNKNOWN_TARGET_MARKER_OR_CONTACT";};
    };

    private _priorityValid = if (_kind in ["PRIORITIZE_MARKER", "PROPOSE_REINFORCEMENT", "COUNTERATTACK_REQUEST"] || {_isFireAction}) then {_priority >= 1 && {_priority <= 3}} else {_priority == 0};
    if (_reason == "" && {!_priorityValid || {_ttl < 1} || {_ttl > _maxRequestLifetime} || {_priority != floor _priority} || {_ttl != floor _ttl} || {_ttl > (_expiresAt - _now)}}) then {
        _reason = "ACTION_VALUE_OUT_OF_RANGE";
    };
    if (_reason == "") then {
        private _key = format ["%1|%2", _kind, _targetId];
        if (_key in _seen) then {
            _reason = "DUPLICATE_ACTION";
        } else {
            _seen pushBack _key;
            _sanitizedActions pushBack [_kind, _targetId, round _priority, round _ttl];
        };
    };
} forEach _actions;

if (_reason != "") exitWith {[_reason] call _reject};

private _clean = [
    _magic,
    _version,
    _requestId,
    _epoch,
    round _commandEpoch,
    _side,
    _tier,
    round _revision,
    _snapshotAt,
    _expiresAt,
    _sanitizedActions,
    _summary
];
[true, "VALID_DRY_RUN_PROPOSAL", _clean]
