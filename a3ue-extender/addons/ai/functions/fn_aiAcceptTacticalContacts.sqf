/*
    Server-only receiver for one-shot, owner-local tactical contact batches.
    It verifies the server-issued nonce, sender owner, unchanged group owner and
    faction, then stores only bounded primitive contact records.

    Params: [nonce, epoch, reported ownerId, primitive contacts]
    Returns: [BOOL, STRING]
*/
params [["_payload", [], [[]]]];
private _deny = {
    params ["_reason"];
    // Diagnostics only: HC replies are remoteExecCall, so the return value is
    // discarded. Log the fixed reason code and numeric remote owner, at most
    // once per 10s per reason/owner, with a ledger capped at 64 entries.
    if (isServer && {_reason isEqualType ""}) then {
        private _owner = if (isRemoteExecuted) then {remoteExecutedOwner} else {2};
        private _now = diag_tickTime;
        private _ledger = missionNamespace getVariable ["A3UE_AI_tacticalRefusalLog", createHashMap];
        if !(_ledger isEqualType createHashMap) then {_ledger = createHashMap};
        private _key = format ["%1:%2", _reason, _owner];
        private _lastLoggedAt = _ledger getOrDefault [_key, -1e9];
        if (!(_lastLoggedAt isEqualType 0) || {_lastLoggedAt > _now}) then {_lastLoggedAt = -1e9};
        if (_now - _lastLoggedAt >= 10 && {count (keys _ledger) >= 64}) then {
            {
                private _at = _ledger get _x;
                if (!(_at isEqualType 0) || {_now - _at >= 10} || {_at > _now}) then {_ledger deleteAt _x};
            } forEach (keys _ledger);
        };
        if (_now - _lastLoggedAt >= 10 && {count (keys _ledger) < 64}) then {
            _ledger set [_key, _now];
            diag_log format ["[A3UE AI] tactical contact receiver refused reason=%1 owner=%2", _reason, _owner];
        };
        missionNamespace setVariable ["A3UE_AI_tacticalRefusalLog", _ledger];
    };
    [false, _reason]
};

if (!isServer) exitWith {["SERVER_ONLY"] call _deny};
// HC responses arrive through remoteExecCall. Their authority is checked
// below against the server-issued nonce, its bound owner ID, and A3U hcArray.
if !(_payload isEqualType [] && {count _payload == 4}) exitWith {["BAD_PAYLOAD_ARITY"] call _deny};
_payload params ["_nonce", "_epoch", "_reportedOwner", "_rows"];
if !(_nonce isEqualType "" && {_nonce != ""} && {count _nonce <= 96}) exitWith {["BAD_NONCE"] call _deny};

private _pending = missionNamespace getVariable ["A3UE_AI_tacticalPending", createHashMap];
if !(_pending isEqualType createHashMap && {_nonce in (keys _pending)}) exitWith {["NONCE_NOT_PENDING"] call _deny};
private _context = _pending get _nonce;
if !(_context isEqualType createHashMap) exitWith {
    _pending deleteAt _nonce;
    missionNamespace setVariable ["A3UE_AI_tacticalPending", _pending];
    ["PENDING_CONTEXT_CORRUPT"] call _deny
};

private _expectedOwner = _context getOrDefault ["ownerId", -1];
private _sender = if (isRemoteExecuted) then {remoteExecutedOwner} else {2};
if !(_expectedOwner isEqualType 0 && {_sender == _expectedOwner} && {_reportedOwner isEqualType 0} && {_reportedOwner == _expectedOwner}) exitWith {
    ["SENDER_OWNER_MISMATCH"] call _deny
};
if (isRemoteExecuted && {_sender == 2}) exitWith {["UNEXPECTED_REMOTE_SERVER_RESPONSE"] call _deny};

// Consume the matching nonce before further payload validation to make it one-shot.
_pending deleteAt _nonce;
missionNamespace setVariable ["A3UE_AI_tacticalPending", _pending];

private _group = _context getOrDefault ["group", grpNull];
private _side = _context getOrDefault ["side", sideUnknown];
private _leaderId = _context getOrDefault ["leaderNetId", ""];
private _expectedEpoch = _context getOrDefault ["missionEpoch", -1];
private _issuedAt = _context getOrDefault ["issuedAtServerTime", -1];
private _expiresAt = _context getOrDefault ["expiresAtServerTime", -1];
if (isNull _group) exitWith {["GROUP_DISAPPEARED"] call _deny};
private _activeEpoch = missionNamespace getVariable ["A3UE_AI_missionEpoch", -2];
if !(_activeEpoch isEqualType 0 && {finite _activeEpoch} && {_epoch isEqualType 0} && {finite _epoch} && {_epoch == _expectedEpoch} && {_epoch == _activeEpoch}) exitWith {["STALE_EPOCH"] call _deny};
if !(_issuedAt isEqualType 0 && {finite _issuedAt} && {_expiresAt isEqualType 0} && {finite _expiresAt} && {serverTime >= _issuedAt} && {serverTime <= _expiresAt}) exitWith {["RESPONSE_EXPIRED"] call _deny};
if (groupOwner _group != _expectedOwner) exitWith {["GROUP_OWNER_CHANGED"] call _deny};
private _leader = leader _group;
if (isNull _leader || {!alive _leader} || {netId _leader != _leaderId}) exitWith {["GROUP_LEADER_CHANGED"] call _deny};
if (side _group != _side || {!(_side in [Occupants, Invaders])}) exitWith {["GROUP_FACTION_CHANGED"] call _deny};
if ({isPlayer _x} count units _group > 0) exitWith {["HUMAN_OVERRIDE_DETECTED"] call _deny};
if (_expectedOwner != 2 && {isNil "hcArray" || {!(_expectedOwner in hcArray)}}) exitWith {["HC_NO_LONGER_REGISTERED"] call _deny};
if !(_rows isEqualType [] && {count _rows <= 16}) exitWith {["CONTACT_BATCH_LIMIT_OR_TYPE"] call _deny};

private _worldSize = worldSize;
if !(_worldSize isEqualType 0 && {finite _worldSize} && {_worldSize > 0}) exitWith {["WORLD_SIZE_UNAVAILABLE"] call _deny};
private _enemySides = _side call BIS_fnc_enemySides;
if !(_enemySides isEqualType []) exitWith {["ENEMY_SIDE_QUERY_FAILED"] call _deny};
private _toSide = {
    params ["_name"];
    switch (_name) do {
        case "WEST": {west};
        case "EAST": {east};
        case "INDEPENDENT": {resistance};
        case "CIVILIAN": {civilian};
        default {sideUnknown};
    }
};
private _safeContacts = [];
private _invalidRows = 0;
private _validClassChars = toArray "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_";
{
    if !(_x isEqualType [] && {count _x == 7}) then {
        _invalidRows = _invalidRows + 1;
        continue;
    };
    _x params ["_ordinal", "_type", "_sideLabel", "_position3D", "_positionErrorMeters", "_positionFrame", "_age"];
    if !(
        _ordinal isEqualType 0 && {finite _ordinal} && {_ordinal >= 0} && {_ordinal < 128} && {floor _ordinal == _ordinal} &&
        {_type isEqualType ""} && {count _type > 0} && {count _type <= 64} && {(toArray _type) findIf {!(_x in _validClassChars)} < 0} &&
        {_sideLabel isEqualType ""} && {_sideLabel in ["WEST", "EAST", "INDEPENDENT", "CIVILIAN"]} &&
        {_position3D isEqualType []} && {count _position3D == 3} &&
        {(_position3D#0) isEqualType 0} && {finite (_position3D#0)} && {(_position3D#0) >= 0} && {(_position3D#0) <= _worldSize} &&
        {(_position3D#1) isEqualType 0} && {finite (_position3D#1)} && {(_position3D#1) >= 0} && {(_position3D#1) <= _worldSize} &&
        {(_position3D#2) isEqualType 0} && {finite (_position3D#2)} && {abs (_position3D#2) <= 100000} &&
        {_positionErrorMeters isEqualType 0} && {finite _positionErrorMeters} && {_positionErrorMeters >= 0} && {_positionErrorMeters <= 100000} &&
        {_positionFrame isEqualType ""} && {_positionFrame isEqualTo "UNKNOWN"} &&
        {_age isEqualType 0} && {finite _age} && {_age >= 0} && {_age <= 15}
    ) then {
        _invalidRows = _invalidRows + 1;
        continue;
    };
    private _contactSide = [_sideLabel] call _toSide;
    if (_contactSide isEqualTo sideUnknown || {!(_contactSide in _enemySides)}) then {
        _invalidRows = _invalidRows + 1;
        continue;
    };
    // Conservatively include elapsed server time since request issue. The
    // owner's local `time` origin is not compared with the server clock.
    private _ageAtReceipt = _age + (serverTime - _issuedAt);
    if !(_ageAtReceipt isEqualType 0 && {finite _ageAtReceipt} && {_ageAtReceipt >= 0} && {_ageAtReceipt <= 15}) then {
        _invalidRows = _invalidRows + 1;
        continue;
    };
    private _contactCounter = (missionNamespace getVariable ["A3UE_AI_tacticalContactCounter", 0]) + 1;
    if (_contactCounter > 999999) then {_contactCounter = 1};
    missionNamespace setVariable ["A3UE_AI_tacticalContactCounter", _contactCounter];
    private _contactId = format ["TC_%1_%2", floor _epoch, _contactCounter];
    _safeContacts pushBack [_contactId, _type, _sideLabel, +_position3D, _positionErrorMeters, _positionFrame, _ageAtReceipt];
} forEach _rows;
if (_invalidRows > 0) then {
    diag_log format ["[A3UE AI] tactical contact batch dropped invalid rows=%1", _invalidRows min 16];
};

private _snapshots = missionNamespace getVariable ["A3UE_AI_tacticalContactSnapshots", createHashMap];
if !(_snapshots isEqualType createHashMap) exitWith {["SNAPSHOT_LEDGER_CORRUPT"] call _deny};
if (count (keys _snapshots) >= 32) then {
    private _oldestKey = "";
    private _oldestTime = 1e12;
    {
        private _snapshot = _snapshots get _x;
        private _received = if (_snapshot isEqualType createHashMap) then {_snapshot getOrDefault ["receivedAtServerTime", 1e12]} else {0};
        if !(_received isEqualType 0 && {finite _received}) then {_received = 0};
        if (_received < _oldestTime) then {_oldestTime = _received; _oldestKey = _x};
    } forEach (keys _snapshots);
    if (_oldestKey != "") then {_snapshots deleteAt _oldestKey};
};
private _factionRole = if (_side isEqualTo Occupants) then {"OCCUPANTS"} else {"INVADERS"};
private _stored = createHashMapFromArray [
    ["missionEpoch", floor _epoch],
    ["faction", _factionRole],
    ["groupId", groupId _group],
    ["leaderNetId", _leaderId],
    ["ownerId", _expectedOwner],
    ["receivedAtServerTime", serverTime],
    ["contacts", _safeContacts]
];
_snapshots set [_nonce, _stored];
missionNamespace setVariable ["A3UE_AI_tacticalContactSnapshots", _snapshots];
diag_log format ["[A3UE AI] tactical contact batch accepted faction=%1 owner=%2 count=%3 invalid=%4", _factionRole, _expectedOwner, count _safeContacts, _invalidRows];
[true, "CONTACT_BATCH_ACCEPTED"]
