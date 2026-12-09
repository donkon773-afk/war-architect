/*
    Adapts the fixed Node bridge response to the AI validator contract.
    Model output is normalized to a small action tuple and retained as an
    accepted proposal. Only a sole, validated counterattack may reach its
    native adapter, and only when the separate CBA dispatch option is enabled.

    Response wire v2:
      [2, sessionId, requestId, missionEpoch, commandEpoch, side, tier,
       stateRevision, snapshotServerTime, expiresAtServerTime, actions, summary,
       counterAttackCapability]
      actions: [[bridgeActionType, exactTargetId], ...]
      counterAttackCapability: bridge-minted 32-byte hex token for a counterattack,
      otherwise the empty string.

    A3UE_AI_pendingRequests is server-owned and populated only after the server
    writes the matching request. Each row contains the exact envelope fields
    plus its trusted validator context.
*/
params [["_response", [], [[]]]];

private _deny = {
    params ["_code"];
    diag_log format ["[A3UE AI] bridge response rejected reason=%1", _code];
    [false, _code, []]
};
private _safeIdentifier = {
    params ["_value"];
    if !(_value isEqualType "" && {count _value >= 1} && {count _value <= 96}) exitWith {false};
    (toArray _value) findIf {!((_x >= 48 && {_x <= 57}) || {_x >= 65 && {_x <= 90}} || {_x >= 97 && {_x <= 122}} || {_x in [45, 46, 58, 95]})} < 0
};

if (!isServer) exitWith {["SERVER_ONLY"] call _deny};
if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_protocolEnabled", false]) exitWith {["RUNTIME_NOT_INITIALIZED"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_dryRunOnly", true]) exitWith {["DRY_RUN_GUARD_MISSING"] call _deny};
if !(_response isEqualType [] && {count _response == 13}) exitWith {["BAD_BRIDGE_RESPONSE_LENGTH"] call _deny};

_response params [
    ["_version", -1, [0]],
    ["_sessionId", "", [""]],
    ["_requestId", "", [""]],
    ["_missionEpoch", -1, [0]],
    ["_commandEpoch", -1, [0]],
    ["_side", "", [""]],
    ["_bridgeTier", "", [""]],
    ["_stateRevision", -1, [0]],
    ["_snapshotAt", -1, [0]],
    ["_expiresAt", -1, [0]],
    ["_bridgeActions", [], [[]]],
    ["_summary", "", [""]],
    ["_counterAttackCapability", "", [""]]
];

if (_version != 2) exitWith {["BRIDGE_PROTOCOL_VERSION_MISMATCH"] call _deny};
if !([_requestId] call _safeIdentifier && {[_sessionId] call _safeIdentifier}) exitWith {["BAD_BRIDGE_IDENTIFIERS"] call _deny};
if !(_missionEpoch >= 0 && {_missionEpoch == floor _missionEpoch} && {_commandEpoch >= 0} && {_commandEpoch == floor _commandEpoch} && {_stateRevision >= 0} && {_stateRevision == floor _stateRevision}) exitWith {["BAD_BRIDGE_EPOCHS"] call _deny};
if !(_side in ["WEST", "EAST", "INDEPENDENT"]) exitWith {["BAD_BRIDGE_SIDE"] call _deny};
private _tier = switch (_bridgeTier) do {
    case "STRATEGIC": {"strategic"};
    case "TACTICAL": {"tactical"};
    case "REACTIVE": {"reactive"};
    default {""};
};
if (_tier == "") exitWith {["BAD_BRIDGE_TIER"] call _deny};
if !(_snapshotAt >= 0 && {finite _snapshotAt} && {_expiresAt > _snapshotAt} && {finite _expiresAt}) exitWith {["BAD_BRIDGE_TIME"] call _deny};
if !(_bridgeActions isEqualType [] && {count _bridgeActions <= 4} && {_summary isEqualType ""} && {count _summary <= 200} && {_summary find "|" < 0} && {(toArray _summary) findIf {_x < 32 || {_x == 127}} < 0}) exitWith {["BAD_BRIDGE_CONTENT"] call _deny};
private _capabilityChars = toArray _counterAttackCapability;
private _capabilityValid = count _capabilityChars == 64 && {
    _capabilityChars findIf {!(_x in [48,49,50,51,52,53,54,55,56,57,97,98,99,100,101,102])} < 0
};

private _pending = missionNamespace getVariable ["A3UE_AI_pendingRequests", createHashMap];
if !(_pending isEqualType createHashMap) exitWith {["PENDING_LEDGER_CORRUPT"] call _deny};
private _request = _pending getOrDefault [_requestId, createHashMap];
if !(_request isEqualType createHashMap && {count _request > 0}) exitWith {["UNKNOWN_OR_DUPLICATE_REQUEST"] call _deny};
private _expected = [
    ["sessionId", _sessionId], ["missionEpoch", _missionEpoch], ["commandEpoch", _commandEpoch],
    ["side", _side], ["tier", _bridgeTier], ["stateRevision", _stateRevision],
    ["snapshotServerTime", _snapshotAt], ["expiresAtServerTime", _expiresAt]
];
private _mismatch = _expected findIf {
    isNil {_request get (_x#0)} || {(_request get (_x#0)) isNotEqualTo (_x#1)}
};
if (_mismatch >= 0) exitWith {
    private _field = (_expected#_mismatch)#0;
    [format ["BRIDGE_%1_MISMATCH", toUpper _field]] call _deny
};

private _now = serverTime;
if (_now >= _expiresAt || {_snapshotAt > _now}) exitWith {
    _pending deleteAt _requestId;
    missionNamespace setVariable ["A3UE_AI_pendingRequests", _pending];
    ["BRIDGE_RESPONSE_EXPIRED"] call _deny
};

private _kindMap = createHashMapFromArray [
    ["PRIORITIZE_TARGET", "PRIORITIZE_MARKER"],
    ["AVOID_TARGET", "AVOID_MARKER"],
    ["PROPOSE_COUNTERATTACK", "COUNTERATTACK_REQUEST"],
    ["PROPOSE_AIR_SORTIE", "AIR_SORTIE_REQUEST"],
    ["PROPOSE_ARTILLERY", "ARTILLERY_REQUEST"],
    ["PROPOSE_CRUISE_MISSILE", "CRUISE_MISSILE_REQUEST"],
    ["PROPOSE_SAM_INTERCEPT", "SAM_INTERCEPT_REQUEST"],
    ["PROPOSE_REINFORCEMENT", "PROPOSE_REINFORCEMENT"],
    ["PROPOSE_HOLD", "PROPOSE_HOLD"]
];
private _allowed = switch (_bridgeTier) do {
    case "STRATEGIC": {["PRIORITIZE_TARGET", "AVOID_TARGET", "PROPOSE_CRUISE_MISSILE", "PROPOSE_AIR_SORTIE", "PROPOSE_COUNTERATTACK"]};
    case "TACTICAL": {["PRIORITIZE_TARGET", "AVOID_TARGET", "PROPOSE_ARTILLERY", "PROPOSE_CRUISE_MISSILE", "PROPOSE_SAM_INTERCEPT", "PROPOSE_REINFORCEMENT", "PROPOSE_HOLD"]};
    case "REACTIVE": {["PROPOSE_ARTILLERY", "PROPOSE_SAM_INTERCEPT", "PROPOSE_REINFORCEMENT", "PROPOSE_HOLD"]};
    default {[]};
};
private _targetIds = _request getOrDefault ["targetIds", []];
if !(_targetIds isEqualType [] && {_targetIds findIf {!([_x] call _safeIdentifier)} < 0}) exitWith {["TRUSTED_TARGET_LEDGER_INVALID"] call _deny};

private _actions = [];
private _seen = [];
private _error = "";
private _ttl = floor ((_expiresAt - _now) min (if (_tier in ["tactical", "reactive"]) then {60} else {300}));
{
    if !(_x isEqualType [] && {count _x == 2} && {(_x#0) isEqualType ""} && {[_x#1] call _safeIdentifier}) exitWith {_error = "BAD_BRIDGE_ACTION"};
    _x params ["_bridgeKind", "_targetId"];
    if !(_bridgeKind in _allowed && {_bridgeKind in _kindMap}) exitWith {_error = "BRIDGE_ACTION_NOT_ALLOWED"};
    if !(_targetId in _targetIds) exitWith {_error = "BRIDGE_TARGET_NOT_IN_SERVER_SNAPSHOT"};
    private _dedupe = format ["%1|%2", _bridgeKind, _targetId];
    if (_dedupe in _seen) exitWith {_error = "DUPLICATE_BRIDGE_ACTION"};
    _seen pushBack _dedupe;
    private _kind = _kindMap get _bridgeKind;
    private _priority = if (_kind in ["PRIORITIZE_MARKER", "COUNTERATTACK_REQUEST", "PROPOSE_REINFORCEMENT", "ARTILLERY_REQUEST", "CRUISE_MISSILE_REQUEST", "SAM_INTERCEPT_REQUEST"]) then {1} else {0};
    _actions pushBack [_kind, _targetId, _priority, _ttl];
} forEach _bridgeActions;
if (_error != "") exitWith {[_error] call _deny};

private _context = _request getOrDefault ["trustedContext", createHashMap];
if !(_context isEqualType createHashMap && {count _context > 0}) exitWith {["TRUSTED_CONTEXT_MISSING"] call _deny};
private _counterAttackActionIndex = _actions findIf {(_x#0) isEqualTo "COUNTERATTACK_REQUEST"};
if (_counterAttackActionIndex >= 0 && {!_capabilityValid}) exitWith {["COUNTERATTACK_CAPABILITY_MISSING_OR_INVALID"] call _deny};
if (_counterAttackActionIndex < 0 && {_counterAttackCapability isNotEqualTo ""}) exitWith {["UNEXPECTED_COUNTERATTACK_CAPABILITY"] call _deny};
if (_counterAttackActionIndex >= 0) then {
    _context set ["counterAttackCapability", createHashMapFromArray [
        ["token", _counterAttackCapability],
        ["missionEpoch", _missionEpoch],
        ["requestId", _requestId],
        ["targetId", ((_actions#_counterAttackActionIndex)#1)]
    ]];
};
_context set ["nowServerTime", _now];
private _intent = [
    "A3UE_AI_INTENT", 1, _requestId, _missionEpoch, _commandEpoch, _side, _tier,
    _stateRevision, _snapshotAt, _expiresAt, _actions, _summary
];
private _accepted = [_intent, _context] call A3UE_fnc_aiAcceptIntent;
if (
    _accepted isEqualType [] && {count _accepted >= 1} && {_accepted#0} &&
    {_counterAttackActionIndex >= 0} &&
    {missionNamespace getVariable ["A3UE_AI_counterAttackDispatchEnabled", false]}
) then {
    private _dispatchResult = [_intent, _context] call A3UE_fnc_aiDispatchCounterAttack;
    if (_dispatchResult isEqualType [] && {count _dispatchResult >= 2}) then {
        diag_log format ["[A3UE AI] opted-in counterattack dispatch result=%1", _dispatchResult#1];
    } else {
        diag_log "[A3UE AI] opted-in counterattack dispatcher returned malformed result";
    };
};
_pending deleteAt _requestId;
missionNamespace setVariable ["A3UE_AI_pendingRequests", _pending];
_accepted
