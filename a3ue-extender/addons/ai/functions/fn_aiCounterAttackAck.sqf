/*
    Accept one transition from a capability-bearing counterattack runner.
    remoteExecutedOwner=0 is recorded only as unattributable (HC contexts may
    return zero); the exact, one-time server pending token is authoritative.

    Params: [magic, version, missionEpoch, requestId, token, targetId, side,
             vehicleCount, reveal, deadline, eventServerTime, status, reason]
*/
params [
    ["_magic", "", [""]], ["_version", -1, [0]],
    ["_missionEpoch", -1, [0]], ["_requestId", "", [""]],
    ["_capabilityToken", "", [""]], ["_targetId", "", [""]],
    ["_side", sideUnknown, [sideUnknown]], ["_vehicleCount", -1, [0]],
    ["_reveal", -1, [0]], ["_deadline", -1, [0]],
    ["_eventServerTime", -1, [0]], ["_status", "", [""]],
    ["_reason", "", [""]]
];

if (!isServer || {!isRemoteExecuted} || {isRemoteExecutedJIP}) exitWith {false};
private _ackOwner = remoteExecutedOwner;
if !(_ackOwner in [0, 2]) exitWith {false};
if (_magic != "A3UE_COUNTERATTACK_ACK" || {_version != 1}) exitWith {false};
if !(_missionEpoch >= 0 && {_missionEpoch == floor _missionEpoch} && {_requestId isEqualType ""} && {count _requestId >= 1} && {count _requestId <= 96} && {_targetId isEqualType ""} && {count _targetId >= 1} && {count _targetId <= 96}) exitWith {false};
private _tokenChars = toArray _capabilityToken;
if !(count _tokenChars == 64 && {_tokenChars findIf {!(_x in [48,49,50,51,52,53,54,55,56,57,97,98,99,100,101,102])} < 0}) exitWith {false};
if !(_vehicleCount >= 1 && {_vehicleCount <= 8} && {_vehicleCount == floor _vehicleCount} && {_reveal >= 0} && {_reveal <= 1} && {finite _reveal} && {finite _deadline} && {finite _eventServerTime}) exitWith {false};
if !(_status in ["HANDLER_SPAWNED", "REFUSED_PRE_SPAWN", "NATIVE_RETURNED"]) exitWith {false};

private _pending = missionNamespace getVariable ["A3UE_AI_counterAttackDispatchPending", createHashMap];
if !(_pending isEqualType createHashMap && {_requestId in (keys _pending)}) exitWith {false};
private _record = _pending get _requestId;
if !(_record isEqualType createHashMap && {count _record > 0}) exitWith {false};
if (
    (_record getOrDefault ["requestId", ""]) != _requestId ||
    {(_record getOrDefault ["missionEpoch", -1]) != _missionEpoch} ||
    {(_record getOrDefault ["targetId", ""]) != _targetId} ||
    {(_record getOrDefault ["side", sideUnknown]) isNotEqualTo _side} ||
    {(_record getOrDefault ["vehicleCount", -1]) != _vehicleCount} ||
    {(_record getOrDefault ["reveal", -1]) != _reveal} ||
    {(_record getOrDefault ["deadlineServerTime", -1]) != _deadline} ||
    {(_record getOrDefault ["capabilityToken", ""]) isNotEqualTo _capabilityToken}
) exitWith {false};
if (_eventServerTime < (_record getOrDefault ["createdAtServerTime", _eventServerTime]) || {_eventServerTime > serverTime + 1}) exitWith {false};

private _currentStatus = _record getOrDefault ["status", ""];
if (_status isEqualTo "HANDLER_SPAWNED") exitWith {
    if !(_currentStatus in ["PENDING", "UNCONFIRMED_EXPIRED"] && {_eventServerTime < _deadline}) exitWith {false};
    _record set ["status", "HANDLER_SPAWNED"];
    _record set ["handlerSpawnedAtServerTime", _eventServerTime];
    _record set ["ackRemoteOwnerObserved", _ackOwner];
    _pending set [_requestId, _record];
    missionNamespace setVariable ["A3UE_AI_counterAttackDispatchPending", _pending];
    diag_log format ["[A3UE AI] counterattack handoff acknowledged id=%1 status=HANDLER_SPAWNED remoteOwnerObserved=%2", _requestId, _ackOwner];
    true
};

if (_status isEqualTo "REFUSED_PRE_SPAWN") exitWith {
    if !(_currentStatus in ["PENDING", "UNCONFIRMED_EXPIRED"] && {_reason isNotEqualTo ""} && {!(_reason in ["HANDLER_SPAWNED", "NATIVE_RETURNED"])}) exitWith {false};
    if !(_reason in ["A3U_FACTIONS_MISSING", "SIDE_NOT_A3U_FACTION", "BAD_DEADLINE", "RUNNER_LEDGER_FULL", "DEADLINE_EXPIRED", "NATIVE_HANDLER_MISSING", "SPAWN_FAILED"]) exitWith {false};
    private _isDeadlineRefusal = _reason isEqualTo "DEADLINE_EXPIRED";
    if ((!_isDeadlineRefusal && {_eventServerTime >= _deadline}) || {_isDeadlineRefusal && {_eventServerTime < _deadline}}) exitWith {false};
    missionNamespace setVariable ["A3UE_AI_counterAttackRollbackAuthorization", createHashMapFromArray [
        ["requestId", _requestId], ["capabilityToken", _capabilityToken], ["reason", _reason]
    ]];
    [_requestId, _capabilityToken, _reason] call A3UE_fnc_aiRollbackCounterAttack
};

private _ackOwnerKnown = !isNil {_record get "ackRemoteOwnerObserved"};
private _handlerTimeKnown = !isNil {_record get "handlerSpawnedAtServerTime"};
if !(
    _currentStatus in ["PENDING", "UNCONFIRMED_EXPIRED", "HANDLER_SPAWNED", "UNCONFIRMED_NATIVE_RUNNING"] &&
    {_reason isEqualTo ""} &&
    {!_ackOwnerKnown || {_ackOwner == (_record get "ackRemoteOwnerObserved")}} &&
    {!_handlerTimeKnown || {_eventServerTime >= (_record get "handlerSpawnedAtServerTime")}}
) exitWith {false};
_record set ["status", "NATIVE_RETURNED"];
_record set ["capabilityToken", ""];
private _active = missionNamespace getVariable ["A3UE_AI_counterAttackInProgress", createHashMap];
if (_active isEqualType createHashMap) then {
    _active deleteAt _requestId;
    missionNamespace setVariable ["A3UE_AI_counterAttackInProgress", _active];
};
_pending deleteAt _requestId;
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchPending", _pending];
private _history = missionNamespace getVariable ["A3UE_AI_counterAttackDispatchHistory", createHashMap];
if (_history isEqualType createHashMap) then {
    _history set [_requestId, ["NATIVE_RETURNED", _eventServerTime, _ackOwner]];
    missionNamespace setVariable ["A3UE_AI_counterAttackDispatchHistory", _history];
};
diag_log format ["[A3UE AI] native counterattack routine returned id=%1; this is not attack completion", _requestId];
true
