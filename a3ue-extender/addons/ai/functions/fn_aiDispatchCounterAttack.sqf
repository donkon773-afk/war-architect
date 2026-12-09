/*
    Reserve and hand one validated strategic counterattack to the pinned A3U
    scheduler through a request-bound runner capability. This remains disabled
    by default; queue/handler ACKs are not proof that an attack completed.
*/
params [["_intent", [], [[]]], ["_context", createHashMap, [createHashMap]]];

if (!isServer) exitWith {[false, "SERVER_ONLY", []]};
if (isRemoteExecuted) exitWith {[false, "REMOTE_CALL_FORBIDDEN", []]};
if !(missionNamespace getVariable ["A3UE_AI_protocolEnabled", false]) exitWith {[false, "RUNTIME_NOT_INITIALIZED", []]};
if !(missionNamespace getVariable ["A3UE_AI_counterAttackDispatchEnabled", false]) exitWith {[false, "DISPATCH_DISABLED", []]};

if (
    isNil "A3UE_fnc_aiValidateIntent" || {isNil "A3UE_fnc_aiRollbackCounterAttack"} ||
    {isNil "A3UE_fnc_aiTrimCounterAttackHistory"} ||
    {isNil "A3A_fnc_scheduler"} || {isNil "A3A_fnc_maxDefenceSpend"} ||
    {isNil "A3A_fnc_calculateSupportCallReveal"} || {isNil "A3A_fnc_useRadioKey"}
) exitWith {[false, "REQUIRED_FUNCTIONS_MISSING", []]};
if (
    isNil "Occupants" || {isNil "Invaders"} || {isNil "teamPlayer"} ||
    {isNil "areOccupantsDefeated"} || {isNil "areInvadersDefeated"} ||
    {isNil "sidesX"} || {isNil "A3A_supportMarkerTypes"} ||
    {isNil "A3A_supportStrikes"} || {isNil "A3A_supportSpends"} ||
    {isNil "A3A_balanceResourceRate"} || {isNil "A3A_balanceVehicleCost"} ||
    {isNil "occupantsRadioKeys"} || {isNil "invaderRadioKeys"} || {isNil "hcArray"}
) exitWith {[false, "A3U_STATE_NOT_READY", []]};
if !(hcArray isEqualType []) exitWith {[false, "A3U_SCHEDULER_STATE_UNAVAILABLE", []]};

private _validation = [_intent, _context] call A3UE_fnc_aiValidateIntent;
if !(_validation#0) exitWith {
    diag_log format ["[A3UE AI] counterattack rejected reason=%1", _validation#1];
    _validation
};
private _proposal = _validation#2;
private _actions = _proposal#10;
if (count _actions != 1) exitWith {[false, "COUNTERATTACK_MUST_BE_SOLE_ACTION", []]};
private _action = _actions#0;
if ((_action#0) != "COUNTERATTACK_REQUEST") exitWith {[false, "UNSUPPORTED_DISPATCH_ACTION", []]};
private _requestId = _proposal#2;
private _missionEpoch = _proposal#3;
private _requestSideText = _proposal#5;
private _targetId = _action#1;
private _capability = _context getOrDefault ["counterAttackCapability", createHashMap];
if !(_capability isEqualType createHashMap && {count _capability == 4}) exitWith {[false, "COUNTERATTACK_CAPABILITY_MISSING", []]};
private _capabilityToken = _capability getOrDefault ["token", ""];
private _capabilityChars = if (_capabilityToken isEqualType "") then {toArray _capabilityToken} else {[]};
if !(
    count _capabilityChars == 64 && {_capabilityChars findIf {!(_x in [48,49,50,51,52,53,54,55,56,57,97,98,99,100,101,102])} < 0} &&
    {(_capability getOrDefault ["missionEpoch", -1]) isEqualTo _missionEpoch} &&
    {(_capability getOrDefault ["requestId", ""]) isEqualTo _requestId} &&
    {(_capability getOrDefault ["targetId", ""]) isEqualTo _targetId}
) exitWith {[false, "COUNTERATTACK_CAPABILITY_BINDING_INVALID", []]};
private _accepted = missionNamespace getVariable ["A3UE_AI_acceptedIntents", createHashMap];
if !(_accepted isEqualType createHashMap && {_requestId in (keys _accepted)}) exitWith {[false, "ACCEPTED_DISPATCH_INTENT_REQUIRED", []]};
private _acceptedRow = _accepted get _requestId;
if !(
    _acceptedRow isEqualType createHashMap &&
    {(_acceptedRow getOrDefault ["requestId", ""]) isEqualTo _requestId} &&
    {(_acceptedRow getOrDefault ["intent", []]) isEqualTo _proposal} &&
    {(_acceptedRow getOrDefault ["expiresAtServerTime", -1]) > serverTime}
) exitWith {[false, "ACCEPTED_DISPATCH_INTENT_MISMATCH", []]};
if (_acceptedRow getOrDefault ["counterAttackDispatchClaimed", false]) exitWith {[false, "DUPLICATE_DISPATCH_REQUEST", []]};
private _acceptedContext = _acceptedRow getOrDefault ["trustedContext", createHashMap];
private _acceptedCapability = if (_acceptedContext isEqualType createHashMap) then {_acceptedContext getOrDefault ["counterAttackCapability", createHashMap]} else {createHashMap};
if !(_acceptedContext isEqualTo _context && {_acceptedCapability isEqualType createHashMap} && {(_acceptedCapability getOrDefault ["token", ""]) isEqualTo _capabilityToken}) exitWith {[false, "ACCEPTED_DISPATCH_CONTEXT_MISMATCH", []]};

private _controlledFaction = _context getOrDefault ["controlledFaction", ""];
if !(_controlledFaction isEqualType "" && {_controlledFaction in ["OCCUPANTS", "INVADERS"]}) exitWith {[false, "CONTROLLED_A3U_FACTION_MISSING", []]};
private _side = switch (_controlledFaction) do {
    case "OCCUPANTS": {Occupants};
    case "INVADERS": {Invaders};
    default {sideUnknown};
};
private _expectedSideName = switch (_side) do {
    case west: {"WEST"};
    case east: {"EAST"};
    case resistance: {"INDEPENDENT"};
    default {""};
};
if (_expectedSideName == "" || {_requestSideText isNotEqualTo _expectedSideName}) exitWith {[false, "ISSUING_SIDE_NOT_A3U_FACTION", []]};
if (_side isEqualTo Occupants && {areOccupantsDefeated}) exitWith {[false, "OCCUPANTS_DEFEATED", []]};
if (_side isEqualTo Invaders && {areInvadersDefeated}) exitWith {[false, "INVADERS_DEFEATED", []]};

private _knownMarkers = _context getOrDefault ["knownMarkers", []];
if !(_knownMarkers isEqualType [] && {_targetId in _knownMarkers}) exitWith {[false, "TARGET_NOT_IN_TRUSTED_SNAPSHOT", []]};
private _validLocationMarkers = A3A_supportMarkerTypes apply {_x#0};
if !(_targetId in _validLocationMarkers) exitWith {[false, "TARGET_NOT_A3U_LOCATION", []]};
if ((sidesX getVariable [_targetId, sideUnknown]) isNotEqualTo teamPlayer) exitWith {[false, "TARGET_NOT_PLAYER_CONTROLLED", []]};

private _ledger = missionNamespace getVariable ["A3UE_AI_counterAttackLedger", createHashMap];
private _active = missionNamespace getVariable ["A3UE_AI_counterAttackInProgress", createHashMap];
private _dispatchPending = missionNamespace getVariable ["A3UE_AI_counterAttackDispatchPending", createHashMap];
private _dispatchHistory = missionNamespace getVariable ["A3UE_AI_counterAttackDispatchHistory", createHashMap];
if !(_ledger isEqualType createHashMap && {_active isEqualType createHashMap} && {_dispatchPending isEqualType createHashMap} && {_dispatchHistory isEqualType createHashMap}) exitWith {[false, "DISPATCH_LEDGER_CORRUPT", []]};
if ((values _ledger findIf {!(_x isEqualType 0 && {finite _x})}) >= 0 || {(values _active findIf {!(_x isEqualType 0 && {finite _x})}) >= 0}) exitWith {[false, "DISPATCH_LEDGER_CORRUPT", []]};
/* Check the exact request before pruning so an old replay cannot evict itself. */
if (_requestId in (keys _dispatchPending) || {_requestId in (keys _dispatchHistory)}) exitWith {[false, "DUPLICATE_DISPATCH_REQUEST", []]};
private _trimmedHistory = [_dispatchHistory, _dispatchPending, _active, 256] call A3UE_fnc_aiTrimCounterAttackHistory;
if !(_trimmedHistory#0) exitWith {[false, "DISPATCH_HISTORY_LIMIT_REACHED", []]};
_dispatchHistory = _trimmedHistory#1;
if (count (keys _dispatchPending) >= 16) exitWith {[false, "DISPATCH_PENDING_LIMIT_REACHED", []]};

private _ledgerKey = format ["TARGET|%1|%2", _requestSideText, _targetId];
private _lastTime = _ledger getOrDefault [_ledgerKey, -1];
if !(_lastTime isEqualType 0 && {finite _lastTime}) exitWith {[false, "DISPATCH_LEDGER_CORRUPT", []]};
private _cooldown = missionNamespace getVariable ["A3UE_AI_counterAttackCooldown", 900];
private _maxConcurrent = missionNamespace getVariable ["A3UE_AI_counterAttackMaxConcurrent", 1];
if !(_cooldown isEqualType 0 && {_cooldown >= 60} && {_cooldown <= 3600}) exitWith {[false, "BAD_SERVER_COOLDOWN", []]};
if !(_maxConcurrent isEqualType 0 && {_maxConcurrent >= 1} && {_maxConcurrent <= 4} && {_maxConcurrent == floor _maxConcurrent}) exitWith {[false, "BAD_SERVER_CONCURRENCY_LIMIT", []]};
if (_lastTime >= 0 && {serverTime - _lastTime < _cooldown}) exitWith {[false, "TARGET_COOLDOWN_ACTIVE", []]};

/* Do not age out pending/spawned reservations; only legacy orphan rows expire. */
{
    if !(_x in (keys _dispatchPending)) then {
        if (serverTime - (_active get _x) >= 2700) then {_active deleteAt _x};
    };
} forEach (keys _active);
missionNamespace setVariable ["A3UE_AI_counterAttackInProgress", _active];
if (count (keys _active) >= _maxConcurrent) exitWith {[false, "CONCURRENCY_LIMIT_REACHED", []]};

if !(A3A_balanceResourceRate isEqualType 0 && {finite A3A_balanceResourceRate} && {A3A_balanceResourceRate > 0}) exitWith {[false, "BAD_A3U_RESOURCE_RATE", []]};
if !(A3A_balanceVehicleCost isEqualType 0 && {finite A3A_balanceVehicleCost} && {A3A_balanceVehicleCost > 0}) exitWith {[false, "BAD_A3U_VEHICLE_COST", []]};
private _spend = [_side, teamPlayer, _targetId, 0.6] call A3A_fnc_maxDefenceSpend;
if !(_spend isEqualType 0 && {finite _spend} && {_spend > 0}) exitWith {[false, "NO_DEFENCE_BUDGET", []]};
private _minimum = (1 + random 0.5) * A3A_balanceResourceRate;
if (_spend < _minimum) exitWith {[false, "BELOW_NATIVE_COUNTERATTACK_THRESHOLD", []]};
private _vehicleCount = 1 max ((round (random 0.5 + _spend / A3A_balanceVehicleCost)) min 8);
private _baseReveal = [markerPos _targetId] call A3A_fnc_calculateSupportCallReveal;
if !(_baseReveal isEqualType 0 && {finite _baseReveal} && {_baseReveal >= 0} && {_baseReveal <= 1}) exitWith {[false, "BAD_NATIVE_REVEAL_VALUE", []]};
private _radioBefore = if (_side isEqualTo Occupants) then {occupantsRadioKeys} else {invaderRadioKeys};
private _reveal = [_side, markerPos _targetId, _baseReveal] call A3A_fnc_useRadioKey;
private _radioAfter = if (_side isEqualTo Occupants) then {occupantsRadioKeys} else {invaderRadioKeys};
private _radioDelta = _radioBefore - _radioAfter;
if !(_reveal isEqualType 0 && {finite _reveal} && {_reveal >= 0} && {_reveal <= 1}) exitWith {
    if (_radioDelta > 0) then {if (_side isEqualTo Occupants) then {occupantsRadioKeys = occupantsRadioKeys + _radioDelta} else {invaderRadioKeys = invaderRadioKeys + _radioDelta}};
    [false, "BAD_NATIVE_REVEAL_VALUE", []]
};
if !(_radioDelta in [0, 1]) exitWith {
    if (_radioDelta > 0) then {if (_side isEqualTo Occupants) then {occupantsRadioKeys = occupantsRadioKeys + _radioDelta} else {invaderRadioKeys = invaderRadioKeys + _radioDelta}};
    [false, "RADIO_KEY_RESERVATION_INVALID", []]
};

private _now = time;
private _nowServer = serverTime;
private _deadline = (_nowServer + 10) min (_proposal#9);
if (_deadline <= _nowServer) exitWith {
    if (_radioDelta == 1) then {if (_side isEqualTo Occupants) then {occupantsRadioKeys = occupantsRadioKeys + 1} else {invaderRadioKeys = invaderRadioKeys + 1}};
    [false, "COUNTERATTACK_REQUEST_EXPIRED", []]
};
private _reservationId = format ["A3UE_CA|%1|%2", _missionEpoch, _requestId];
private _strikeReservation = [_side, "TROOPS", markerPos _targetId, _now + 2700, 2700, _spend, _reservationId];
private _spendReservation = [_side, markerPos _targetId, markerPos _targetId, _spend, _now, _reservationId];
private _pendingRecord = createHashMapFromArray [
    ["requestId", _requestId], ["missionEpoch", _missionEpoch], ["targetId", _targetId],
    ["side", _side], ["sideText", _requestSideText], ["vehicleCount", _vehicleCount], ["reveal", _reveal],
    ["capabilityToken", _capabilityToken], ["deadlineServerTime", _deadline], ["createdAtServerTime", _nowServer],
    ["status", "PENDING"], ["reservationId", _reservationId], ["ledgerKey", _ledgerKey],
    ["reservedAtServerTime", _nowServer], ["previousLedgerTime", _lastTime], ["radioKeySpent", _radioDelta == 1]
];

/* Commit every request-bound reservation before handing it to A3U. */
_acceptedRow set ["counterAttackDispatchClaimed", true];
_accepted set [_requestId, _acceptedRow];
missionNamespace setVariable ["A3UE_AI_acceptedIntents", _accepted];
_dispatchPending set [_requestId, _pendingRecord];
_dispatchHistory set [_requestId, ["PENDING", _nowServer]];
_ledger set [_ledgerKey, _nowServer];
_active set [_requestId, _nowServer];
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchPending", _dispatchPending];
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchHistory", _dispatchHistory];
missionNamespace setVariable ["A3UE_AI_counterAttackLedger", _ledger];
missionNamespace setVariable ["A3UE_AI_counterAttackInProgress", _active];
A3A_supportStrikes pushBack _strikeReservation;
A3A_supportSpends pushBack _spendReservation;

private _runnerPayload = ["A3UE_COUNTERATTACK_RUN", 1, _missionEpoch, _requestId, _capabilityToken, _targetId, _side, _vehicleCount, _reveal, _deadline];
private _scheduled = [_runnerPayload, "A3UE_fnc_aiRunCounterAttack"] call A3A_fnc_scheduler;
/* Scheduler/remoteExec return semantics are not a request-bound delivery ACK.
   Keep every ambiguous result reserved; only the runner's exact authenticated
   pre-spawn refusal is currently sufficient to roll back. */
diag_log format ["[A3UE AI] counterattack handoff pending id=%1 hcCount=%2 resultType=%3; no automatic rollback", _requestId, count hcArray, typeName _scheduled];
[false, "HANDOFF_PENDING_ACK", [_requestId]]
