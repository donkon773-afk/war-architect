/*
    Bounded server-side tactical sampling and bridge-request scheduler.
    Samples at most one eligible group per call, round-robin, and expires old
    request/cache entries before considering new work.

    Returns: [BOOL, STRING, STRING] with the sample/request result.
*/
if (!isServer) exitWith {[false, "SERVER_ONLY", ""]};
if (isRemoteExecuted) exitWith {[false, "REMOTE_CALL_FORBIDDEN", ""]};
if !(canSuspend) exitWith {[false, "SCHEDULED_CONTEXT_REQUIRED", ""]};
if !(missionNamespace getVariable ["A3UE_AI_protocolEnabled", false]) exitWith {[false, "RUNTIME_NOT_INITIALIZED", ""]};
if !(missionNamespace getVariable ["A3UE_AI_dryRunOnly", true]) exitWith {[false, "DRY_RUN_GUARD_MISSING", ""]};
if !(missionNamespace getVariable ["A3UE_AI_modelProposalsEnabled", false]) exitWith {[false, "MODEL_PROPOSALS_DISABLED", ""]};
if (isNil "OO_INIDBI") exitWith {[false, "INIDBI2_UNAVAILABLE", ""]};
if (isNil "Occupants" || {isNil "Invaders"} || {isNil "hcArray"}) exitWith {[false, "A3U_OWNER_STATE_UNAVAILABLE", ""]};

private _pending = missionNamespace getVariable ["A3UE_AI_tacticalPending", createHashMap];
if !(_pending isEqualType createHashMap) exitWith {[false, "PENDING_LEDGER_CORRUPT", ""]};
{
    private _entry = _pending get _x;
    private _expiry = if (_entry isEqualType createHashMap) then {_entry getOrDefault ["expiresAtServerTime", -1]} else {-1};
    if !(_expiry isEqualType 0 && {finite _expiry} && {_expiry > serverTime}) then {_pending deleteAt _x};
} forEach (keys _pending);
missionNamespace setVariable ["A3UE_AI_tacticalPending", _pending];

private _snapshots = missionNamespace getVariable ["A3UE_AI_tacticalContactSnapshots", createHashMap];
if !(_snapshots isEqualType createHashMap) exitWith {[false, "SNAPSHOT_LEDGER_CORRUPT", ""]};
{
    private _entry = _snapshots get _x;
    private _received = if (_entry isEqualType createHashMap) then {_entry getOrDefault ["receivedAtServerTime", -1]} else {-1};
    if !(_received isEqualType 0 && {finite _received} && {_received <= serverTime} && {(serverTime - _received) <= 15}) then {
        _snapshots deleteAt _x;
    };
} forEach (keys _snapshots);
missionNamespace setVariable ["A3UE_AI_tacticalContactSnapshots", _snapshots];

private _groups = allGroups;
private _groupCount = count _groups;
if (_groupCount == 0) exitWith {[false, "NO_GROUPS", ""]};
if (_groupCount > 4096) then {
    diag_log format ["[A3UE AI] tactical scheduler group list capped from %1 to 4096", _groupCount];
    _groups resize 4096;
    _groupCount = 4096;
};
private _cursor = missionNamespace getVariable ["A3UE_AI_tacticalGroupCursor", 0];
if !(_cursor isEqualType 0 && {finite _cursor}) then {_cursor = 0};
_cursor = (floor _cursor) mod _groupCount;
private _startCursor = _cursor;
private _nextFaction = missionNamespace getVariable ["A3UE_AI_nextTacticalFaction", "OCCUPANTS"];
if !(_nextFaction in ["OCCUPANTS", "INVADERS"]) then {_nextFaction = "OCCUPANTS"};
private _requestedSide = if (_nextFaction == "OCCUPANTS") then {Occupants} else {Invaders};
private _sampleResult = [false, "NO_ELIGIBLE_GROUP", ""];
private _sentRequests = 0;
for "_offset" from 0 to (_groupCount - 1) do {
    if (_sentRequests >= 3) exitWith {};
    private _index = (_startCursor + _offset) mod _groupCount;
    private _group = _groups#_index;
    if (isNull _group) then {continue};
    private _side = side _group;
    if (_side != _requestedSide) then {continue};
    if ({isPlayer _x} count units _group > 0) then {continue};
    private _leader = leader _group;
    if (isNull _leader || {!alive _leader}) then {continue};
    private _ownerId = groupOwner _group;
    if !(_ownerId == 2 || {_ownerId in hcArray}) then {continue};
    private _key = format ["%1:%2", _ownerId, netId _leader];
    private _cooldowns = missionNamespace getVariable ["A3UE_AI_tacticalRequestCooldowns", createHashMap];
    if (_cooldowns isEqualType createHashMap && {serverTime < (_cooldowns getOrDefault [_key, 0])}) then {continue};
    _sampleResult = [_group] call A3UE_fnc_aiRequestTacticalContacts;
    if (_sampleResult#0) then {
        _sentRequests = _sentRequests + 1;
        missionNamespace setVariable ["A3UE_AI_tacticalGroupCursor", (_index + 1) mod _groupCount];
        _cursor = (_index + 1) mod _groupCount;
    };
};

private _nextBuild = missionNamespace getVariable ["A3UE_AI_nextTacticalSnapshotAt", 0];
if !(_nextBuild isEqualType 0 && {finite _nextBuild}) then {_nextBuild = 0};
if (serverTime >= _nextBuild) then {
    private _snapshotResult = [_nextFaction] call A3UE_fnc_aiBuildTacticalSnapshot;
    private _otherFaction = if (_nextFaction == "OCCUPANTS") then {"INVADERS"} else {"OCCUPANTS"};
    missionNamespace setVariable ["A3UE_AI_nextTacticalFaction", _otherFaction];
    if (_snapshotResult#0) then {
        missionNamespace setVariable ["A3UE_AI_nextTacticalSnapshotAt", serverTime + 15];
        _sampleResult = _snapshotResult;
    } else {
        // Rotate even after an empty faction so it cannot starve the other.
        missionNamespace setVariable ["A3UE_AI_nextTacticalSnapshotAt", serverTime + 5];
    };
};

_sampleResult
