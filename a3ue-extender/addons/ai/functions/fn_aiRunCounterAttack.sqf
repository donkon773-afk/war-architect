/*
    Runs one pending, server-authorized counterattack on the A3U-selected
    server/HC machine. This is a bearer-capability dispatch; the token is never
    logged, and a failed sender check produces no ACK.

    Params: ["A3UE_COUNTERATTACK_RUN", 1, missionEpoch, requestId, token,
             targetId, side, vehicleCount, reveal, deadlineServerTime]
*/
if (!isServer && {hasInterface}) exitWith {false};
if !(isRemoteExecuted && {remoteExecutedOwner == 2} && {!isRemoteExecutedJIP}) exitWith {false};
if !canSuspend exitWith {false};
if !(_this isEqualType [] && {count _this == 10}) exitWith {false};

_this params [
    ["_magic", "", [""]],
    ["_version", -1, [0]],
    ["_missionEpoch", -1, [0]],
    ["_requestId", "", [""]],
    ["_capabilityToken", "", [""]],
    ["_targetId", "", [""]],
    ["_side", sideUnknown, [sideUnknown]],
    ["_vehicleCount", -1, [0]],
    ["_reveal", -1, [0]],
    ["_deadline", -1, [0]]
];

private _validIdentifier = {
    params ["_value"];
    if !(_value isEqualType "" && {count _value >= 1} && {count _value <= 96}) exitWith {false};
    (toArray _value) findIf {!((_x >= 48 && {_x <= 57}) || {_x >= 65 && {_x <= 90}} || {_x >= 97 && {_x <= 122}} || {_x in [45,46,58,95]})} < 0
};
private _validToken = {
    params ["_value"];
    if !(_value isEqualType "" && {count _value == 64}) exitWith {false};
    (toArray _value) findIf {!(_x in [48,49,50,51,52,53,54,55,56,57,97,98,99,100,101,102])} < 0
};
private _ack = {
    params ["_status", ["_reason", ""]];
    [
        "A3UE_COUNTERATTACK_ACK", 1, _missionEpoch, _requestId, _capabilityToken,
        _targetId, _side, _vehicleCount, _reveal, _deadline, serverTime,
        _status, _reason
    ] remoteExecCall ["A3UE_fnc_aiCounterAttackAck", 2];
};

if (_magic != "A3UE_COUNTERATTACK_RUN" || {_version != 1}) exitWith {false};
if !([_requestId] call _validIdentifier && {[_targetId] call _validIdentifier} && {[_capabilityToken] call _validToken}) exitWith {false};
if !(_missionEpoch >= 0 && {_missionEpoch == floor _missionEpoch} && {_vehicleCount >= 1} && {_vehicleCount <= 8} && {_vehicleCount == floor _vehicleCount} && {_reveal >= 0} && {_reveal <= 1} && {finite _reveal} && {finite _deadline}) exitWith {false};
if (isNil "Occupants" || {isNil "Invaders"}) exitWith {["REFUSED_PRE_SPAWN", "A3U_FACTIONS_MISSING"] call _ack; false};
if !(_side in [Occupants, Invaders]) exitWith {["REFUSED_PRE_SPAWN", "SIDE_NOT_A3U_FACTION"] call _ack; false};
if !(_deadline > 0 && {_deadline <= serverTime + 15}) exitWith {["REFUSED_PRE_SPAWN", "BAD_DEADLINE"] call _ack; false};

private _runnerSeen = missionNamespace getVariable ["A3UE_AI_counterAttackRunnerSeen", createHashMap];
if !(_runnerSeen isEqualType createHashMap) exitWith {false};
private _runnerKey = format ["%1|%2", _missionEpoch, _requestId];
// Keep the replay ledger non-secret; the bearer token is captured only by this
// invocation's ACK closure and scheduled execution data.
private _runnerPayload = [_targetId, _side, _vehicleCount, _reveal, _deadline];
if (_runnerKey in (keys _runnerSeen)) exitWith {false};
private _trimmedRunnerSeen = [_runnerSeen, 256] call A3UE_fnc_aiTrimCounterAttackRunnerLedger;
if !(_trimmedRunnerSeen#0) exitWith {["REFUSED_PRE_SPAWN", "RUNNER_LEDGER_FULL"] call _ack; false};
_runnerSeen = _trimmedRunnerSeen#1;
if (serverTime >= _deadline) exitWith {["REFUSED_PRE_SPAWN", "DEADLINE_EXPIRED"] call _ack; false};
if (isNil "A3A_fnc_singleAttack") exitWith {["REFUSED_PRE_SPAWN", "NATIVE_HANDLER_MISSING"] call _ack; false};

_runnerSeen set [_runnerKey, [_runnerPayload, "SPAWNING", serverTime]];
missionNamespace setVariable ["A3UE_AI_counterAttackRunnerSeen", _runnerSeen];
private _executionData = [
    _missionEpoch, _requestId, _capabilityToken, _targetId, _side,
    _vehicleCount, _reveal, _deadline
];
private _script = _executionData spawn {
    params ["_epoch", "_id", "_token", "_target", "_attackSide", "_count", "_information", "_startBy"];
    // Keep the parent runner's HANDLER_SPAWNED ACK ahead of any fast return ACK.
    uiSleep 0.05;
    [_target, _attackSide, _count, _information] call A3A_fnc_singleAttack;
    private _seen = missionNamespace getVariable ["A3UE_AI_counterAttackRunnerSeen", createHashMap];
    private _key = format ["%1|%2", _epoch, _id];
    if (_seen isEqualType createHashMap && {_key in (keys _seen)}) then {
        private _row = _seen get _key;
        if (_row isEqualType [] && {count _row == 3}) then {_row set [1, "NATIVE_RETURNED"]; _row set [2, serverTime]; _seen set [_key, _row]; missionNamespace setVariable ["A3UE_AI_counterAttackRunnerSeen", _seen]};
    };
    [
        "A3UE_COUNTERATTACK_ACK", 1, _epoch, _id, _token, _target, _attackSide,
        _count, _information, _startBy, serverTime, "NATIVE_RETURNED", ""
    ] remoteExecCall ["A3UE_fnc_aiCounterAttackAck", 2];
};

if !(typeName _script isEqualTo "SCRIPT") exitWith {
    _runnerSeen deleteAt _runnerKey;
    missionNamespace setVariable ["A3UE_AI_counterAttackRunnerSeen", _runnerSeen];
    ["REFUSED_PRE_SPAWN", "SPAWN_FAILED"] call _ack;
    false
};
private _runnerRow = _runnerSeen get _runnerKey;
_runnerRow set [1, "HANDLER_SPAWNED"];
_runnerSeen set [_runnerKey, _runnerRow];
missionNamespace setVariable ["A3UE_AI_counterAttackRunnerSeen", _runnerSeen];
["HANDLER_SPAWNED", ""] call _ack;
true
