/*
    Owner-local contact sampler. It exports the reported Position3D and
    positionAccuracy from nearTargets without changing the position frame.
    The target object is used only for local targetKnowledge freshness; no
    object or target NetID leaves this function.

    Params: [server-issued nonce, GROUP, mission epoch]
    Response is sent to the fixed server receiver with bounded primitives.
*/
params [
    ["_nonce", "", [""]],
    ["_group", grpNull, [grpNull]],
    ["_epoch", -1, [0]]
];
private _deny = {
    params ["_reason"];
    // Denials can otherwise look like an unexplained expired server nonce.
    // Throttle each fixed reason per machine; never log caller-supplied payload.
    private _logKey = format ["A3UE_AI_tacticalCollectorLastDeny_%1", _reason];
    private _lastLoggedAt = missionNamespace getVariable [_logKey, -1];
    if !(_lastLoggedAt isEqualType 0 && {finite _lastLoggedAt}) then {_lastLoggedAt = -1};
    if (_lastLoggedAt < 0 || {diag_tickTime - _lastLoggedAt >= 10}) then {
        missionNamespace setVariable [_logKey, diag_tickTime];
        private _requestOwner = if (isRemoteExecuted) then {remoteExecutedOwner} else {clientOwner};
        diag_log format ["[A3UE AI] tactical contact collector refused reason=%1 owner=%2", _reason, _requestOwner];
    };
    false
};

if (_nonce == "" || {count _nonce > 96}) exitWith {["BAD_NONCE"] call _deny};
if !(_epoch isEqualType 0 && {finite _epoch} && {_epoch >= 0}) exitWith {["BAD_EPOCH"] call _deny};
if (isNull _group) exitWith {["GROUP_NULL"] call _deny};
private _badRequestSource = if (isRemoteExecuted) then {remoteExecutedOwner != 2} else {!isServer};
if (_badRequestSource) exitWith {["REQUEST_NOT_FROM_SERVER"] call _deny};
if (!isServer && {hasInterface}) exitWith {["NOT_HEADLESS_CLIENT"] call _deny};
private _staleLocalEpoch = false;
if (isServer) then {
    private _localEpoch = missionNamespace getVariable ["A3UE_AI_missionEpoch", -2];
    _staleLocalEpoch = !(_localEpoch isEqualType 0 && {finite _localEpoch} && {_localEpoch == _epoch});
};
if (_staleLocalEpoch) exitWith {["STALE_MISSION_EPOCH"] call _deny};
// hcArray is server-only in A3U; registered-owner validation stays on the server.
if (isNil "Occupants" || {isNil "Invaders"}) exitWith {["A3U_OWNER_STATE_UNAVAILABLE"] call _deny};

private _ownerId = clientOwner;
// groupOwner is server-only and returns 0 on clients. Check locality here;
// the server already binds this request to the authoritative owner ID.
if !(local _group) exitWith {["GROUP_NOT_OWNED_HERE"] call _deny};
if !(local (leader _group)) exitWith {["LEADER_NOT_LOCAL"] call _deny};
private _side = side _group;
if !(_side in [Occupants, Invaders]) exitWith {["UNSUPPORTED_GROUP_SIDE"] call _deny};
if ({isPlayer _x} count units _group > 0) exitWith {["HUMAN_CONTROLLED_GROUP"] call _deny};
private _leader = leader _group;
if (isNull _leader || {!alive _leader}) exitWith {["GROUP_LEADER_UNAVAILABLE"] call _deny};

private _enemySides = _side call BIS_fnc_enemySides;
if !(_enemySides isEqualType []) exitWith {["ENEMY_SIDE_QUERY_FAILED"] call _deny};
private _worldSize = worldSize;
if !(_worldSize isEqualType 0 && {finite _worldSize} && {_worldSize > 0}) exitWith {["WORLD_SIZE_UNAVAILABLE"] call _deny};
private _records = _leader nearTargets 500;
if !(_records isEqualType []) exitWith {["NEAR_TARGETS_INVALID"] call _deny};
// Filter friendly/civilian rows before applying the scan cap so a dense
// friendly area cannot crowd enemy contacts out of the bounded scan.
private _enemyRecords = _records select {
    _x isEqualType [] && {count _x >= 6} &&
    {(_x#2) isEqualType sideUnknown} && {(_x#2) in _enemySides}
};
if (count _enemyRecords > 128) then {
    diag_log format ["[A3UE AI] tactical enemy-contact scan truncated records=%1 cap=128", count _enemyRecords];
    _enemyRecords resize 128;
};

private _sideLabel = {
    params ["_contactSide"];
    switch (_contactSide) do {
        case west: {"WEST"};
        case east: {"EAST"};
        case resistance: {"INDEPENDENT"};
        case civilian: {"CIVILIAN"};
        default {""};
    }
};
private _contacts = [];
private _seenTargets = [];
private _invalidRecordCount = 0;
{
    if (count _contacts >= 16) exitWith {};
    if !(_x isEqualType [] && {count _x >= 6}) then {
        _invalidRecordCount = _invalidRecordCount + 1;
        continue;
    };
    private _perceivedPosition = _x#0;
    private _perceivedType = _x#1;
    private _perceivedSide = _x#2;
    private _target = _x#4;
    private _positionErrorMeters = _x#5;
    if !(
        _perceivedPosition isEqualType [] && {count _perceivedPosition == 3} &&
        {_perceivedType isEqualType ""} && {count _perceivedType > 0} && {count _perceivedType <= 64} &&
        {_perceivedSide isEqualType sideUnknown} && {_target isEqualType objNull} && {!isNull _target} &&
        {_positionErrorMeters isEqualType 0} && {finite _positionErrorMeters} && {_positionErrorMeters >= 0} && {_positionErrorMeters <= 100000}
    ) then {
        _invalidRecordCount = _invalidRecordCount + 1;
        continue;
    };
    if !(_perceivedSide in _enemySides) then {continue};
    if (_target in _seenTargets) then {continue};

    // Preserve the full engine-reported vector; do not infer or convert its frame.
    private _xPos = _perceivedPosition#0;
    private _yPos = _perceivedPosition#1;
    private _zPos = _perceivedPosition#2;
    if !(
        _xPos isEqualType 0 && {finite _xPos} && {_xPos >= 0} && {_xPos <= _worldSize} &&
        {_yPos isEqualType 0} && {finite _yPos} && {_yPos >= 0} && {_yPos <= _worldSize} &&
        {_zPos isEqualType 0} && {finite _zPos} && {abs _zPos <= 100000}
    ) then {
        _invalidRecordCount = _invalidRecordCount + 1;
        continue;
    };

    private _knowledge = _leader targetKnowledge _target;
    if !(_knowledge isEqualType [] && {count _knowledge >= 3}) then {
        _invalidRecordCount = _invalidRecordCount + 1;
        continue;
    };
    private _knownByGroup = _knowledge#0;
    private _lastSeen = _knowledge#2;
    if !(_knownByGroup isEqualType true && {_knownByGroup} && {_lastSeen isEqualType 0} && {finite _lastSeen}) then {continue};
    private _rawAge = time - _lastSeen;
    // targetKnowledge and time are sampled from the same local simulation
    // clock, but float rounding can put lastSeen a few milliseconds ahead.
    // Clamp only that tiny skew; a materially future or stale observation is
    // still rejected before it can enter the server snapshot.
    private _futureClockTolerance = 0.01;
    if !(_rawAge isEqualType 0 && {finite _rawAge} && {_rawAge >= -_futureClockTolerance} && {_rawAge <= 15}) then {continue};
    private _age = _rawAge max 0;

    private _sideName = [_perceivedSide] call _sideLabel;
    if (_sideName == "") then {
        _invalidRecordCount = _invalidRecordCount + 1;
        continue;
    };
    _seenTargets pushBack _target;
    // Row: [local ordinal, perceived class, side, reported Position3D,
    // positionErrorMeters from nearTargets#5, frame, last-seen age seconds].
    _contacts pushBack [_forEachIndex, _perceivedType, _sideName, +_perceivedPosition, _positionErrorMeters, "UNKNOWN", _age];
} forEach _enemyRecords;

if (_invalidRecordCount > 0) then {
    diag_log format ["[A3UE AI] tactical contact batch skipped invalid records=%1", _invalidRecordCount min 128];
};

private _payload = [_nonce, _epoch, _ownerId, _contacts];
if (isServer) then {
    [_payload] call A3UE_fnc_aiAcceptTacticalContacts;
} else {
    // remoteExecCall spreads its argument array into _this, so wrap the payload
    // to match the receiver's single-array parameter contract.
    [_payload] remoteExecCall ["A3UE_fnc_aiAcceptTacticalContacts", 2];
};
true
