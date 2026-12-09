/*
    Assemble a bounded tactical model request from fresh owner-local contacts.
    The request carries the engine-reported Position3D, its documented error
    radius and an explicit UNKNOWN frame. It does not convert position formats
    or export engine object references / true target positions.

    Params: ["OCCUPANTS"|"INVADERS"]
    Returns: [BOOL, STRING, STRING requestId]
*/
params [["_factionRole", "", [""]]];
private _deny = {params ["_code"]; [false, _code, ""]};

if (!isServer) exitWith {["SERVER_ONLY"] call _deny};
if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_protocolEnabled", false]) exitWith {["RUNTIME_NOT_INITIALIZED"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_dryRunOnly", true]) exitWith {["DRY_RUN_GUARD_MISSING"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_modelProposalsEnabled", false]) exitWith {["MODEL_PROPOSALS_DISABLED"] call _deny};
if (isNil "OO_INIDBI") exitWith {["INIDBI2_UNAVAILABLE"] call _deny};
if !(_factionRole in ["OCCUPANTS", "INVADERS"]) exitWith {["BAD_A3U_FACTION_ROLE"] call _deny};
if (isNil "Occupants" || {isNil "Invaders"}) exitWith {["A3U_SIDE_STATE_UNAVAILABLE"] call _deny};

private _factionSide = if (_factionRole == "OCCUPANTS") then {Occupants} else {Invaders};
private _sideName = switch (_factionSide) do {
    case west: {"WEST"};
    case east: {"EAST"};
    case resistance: {"INDEPENDENT"};
    default {""};
};
if (_sideName == "") exitWith {["UNSUPPORTED_A3U_SIDE"] call _deny};

private _snapshots = missionNamespace getVariable ["A3UE_AI_tacticalContactSnapshots", createHashMap];
if !(_snapshots isEqualType createHashMap) exitWith {["SNAPSHOT_LEDGER_CORRUPT"] call _deny};
// The transport normalizes envelope times to integer mission seconds before
// comparing them with the trusted context. Use that same value at the source.
private _snapshotAt = floor serverTime;
private _rows = [];
private _targets = [];
private _knownTargets = [];
private _invalidSnapshotCount = 0;
private _snapshotKeys = keys _snapshots;
_snapshotKeys sort true;
{
    private _entry = _snapshots get _x;
    if !(_entry isEqualType createHashMap) then {
        _invalidSnapshotCount = _invalidSnapshotCount + 1;
        continue;
    };
    if ((_entry getOrDefault ["faction", ""]) != _factionRole) then {continue};
    private _receivedAt = _entry getOrDefault ["receivedAtServerTime", -1];
    private _contactRows = _entry getOrDefault ["contacts", []];
    private _sourceGroupId = _entry getOrDefault ["groupId", ""];
    if !(
        _receivedAt isEqualType 0 && {finite _receivedAt} && {_receivedAt >= 0} && {_receivedAt <= serverTime} &&
        {_contactRows isEqualType []} && {count _contactRows <= 16} &&
        {_sourceGroupId isEqualType ""}
    ) then {
        _invalidSnapshotCount = _invalidSnapshotCount + 1;
        continue;
    };
    // The bridge envelope deliberately uses whole seconds for stable INIDBI2
    // round-trips. If floor(serverTime) predates a just-received batch by less
    // than one second, clamp the elapsed portion to zero; later age validation
    // remains conservative because it adds time from this floored snapshot.
    private _elapsedToSnapshot = (_snapshotAt - _receivedAt) max 0;
    if (_elapsedToSnapshot > 15) then {continue};
    {
        if (count _targets >= 32) exitWith {};
        if !(_x isEqualType [] && {count _x == 7}) then {
            _invalidSnapshotCount = _invalidSnapshotCount + 1;
            continue;
        };
        _x params ["_contactId", "_className", "_contactSide", "_position3D", "_positionErrorMeters", "_positionFrame", "_ageAtReceipt"];
        if !(
            _contactId isEqualType "" && {_contactId regexMatch "^TC_[A-Za-z0-9_]{1,90}$"} &&
            {_className isEqualType ""} && {_className regexMatch "^[A-Za-z0-9_]{1,64}$"} &&
            {_contactSide isEqualType ""} && {_contactSide in ["WEST", "EAST", "INDEPENDENT", "CIVILIAN"]} &&
            {_position3D isEqualType []} && {count _position3D == 3} &&
            {(_position3D#0) isEqualType 0} && {finite (_position3D#0)} && {(_position3D#0) >= 0} && {(_position3D#0) <= worldSize} &&
            {(_position3D#1) isEqualType 0} && {finite (_position3D#1)} && {(_position3D#1) >= 0} && {(_position3D#1) <= worldSize} &&
            {(_position3D#2) isEqualType 0} && {finite (_position3D#2)} && {abs (_position3D#2) <= 100000} &&
            {_positionErrorMeters isEqualType 0} && {finite _positionErrorMeters} && {_positionErrorMeters >= 0} && {_positionErrorMeters <= 100000} &&
            {_positionFrame isEqualType ""} && {_positionFrame isEqualTo "UNKNOWN"} &&
            {_ageAtReceipt isEqualType 0} && {finite _ageAtReceipt} && {_ageAtReceipt >= 0} && {_ageAtReceipt <= 15}
        ) then {
            _invalidSnapshotCount = _invalidSnapshotCount + 1;
            continue;
        };
        private _ageAtSnapshot = _ageAtReceipt + _elapsedToSnapshot;
        if (_ageAtSnapshot > 15) then {continue};
        private _safeSourceGroup = _sourceGroupId;
        if (count _safeSourceGroup > 48 || {_safeSourceGroup find "|" >= 0} || {(toArray _safeSourceGroup) findIf {_x < 32 || {_x == 127}} >= 0}) then {
            _safeSourceGroup = format ["OWNER_%1", _entry getOrDefault ["ownerId", -1]];
        };
        // Groups often report the same perceived unit. Merge same-side/class
        // observations within 30m, retaining the freshest bounded report.
        private _duplicateIndex = _rows findIf {
            (_x#1 isEqualTo _className) &&
            {_x#2 isEqualTo _contactSide} &&
            {((_x#3) distance2D _position3D) <= 30}
        };
        if (_duplicateIndex >= 0) then {
            private _existingRow = _rows#_duplicateIndex;
            if (_ageAtSnapshot < (_existingRow#6)) then {
                _existingRow set [3, +_position3D];
                _existingRow set [4, _positionErrorMeters];
                _existingRow set [5, _positionFrame];
                _existingRow set [6, _ageAtSnapshot];
                _existingRow set [7, _receivedAt];
                _existingRow set [8, _safeSourceGroup];
                _rows set [_duplicateIndex, _existingRow];
                private _existingTarget = _knownTargets#_duplicateIndex;
                _existingTarget set [4, +_position3D];
                _existingTarget set [5, _positionErrorMeters];
                _existingTarget set [6, _positionFrame];
                _existingTarget set [7, _ageAtSnapshot];
                _knownTargets set [_duplicateIndex, _existingTarget];
            };
            continue;
        };
        if (_contactId in _targets) then {continue};
        private _targetRow = ["WA_A3UE_CONTACT_V3", _contactId, _contactSide, _className, +_position3D, _positionErrorMeters, _positionFrame, _ageAtSnapshot, false, false, false];
        _targets pushBack _contactId;
        _knownTargets pushBack _targetRow;
        _rows pushBack [_contactId, _className, _contactSide, +_position3D, _positionErrorMeters, _positionFrame, _ageAtSnapshot, _receivedAt, _safeSourceGroup];
    } forEach _contactRows;
} forEach _snapshotKeys;
if (_invalidSnapshotCount > 0) then {
    diag_log format ["[A3UE AI] tactical snapshot omitted malformed cached rows=%1", _invalidSnapshotCount min 512];
};
if (_rows isEqualTo []) exitWith {["NO_FRESH_TACTICAL_CONTACTS"] call _deny};

private _revisionMap = missionNamespace getVariable ["A3UE_AI_stateRevisionByFaction", createHashMap];
if !(_revisionMap isEqualType createHashMap) exitWith {["STATE_REVISION_LEDGER_CORRUPT"] call _deny};
private _revisionKey = format ["TACTICAL_%1", _factionRole];
private _revision = (_revisionMap getOrDefault [_revisionKey, 0]) + 1;
if (_revision > 2000000000) then {_revision = 1};
_revisionMap set [_revisionKey, _revision];
missionNamespace setVariable ["A3UE_AI_stateRevisionByFaction", _revisionMap];

private _fireAvailability = [
    ["ARTILLERY", false, false, false],
    ["CRUISE_MISSILE", false, false, false],
    ["BALLISTIC_MISSILE", false, false, false],
    ["SAM_INTERCEPT", false, false, false]
];
private _snapshot = [
    "schema", "WA_A3UE_TACTICAL_V2",
    "world", worldName,
    "faction", _factionRole,
    "sampleTime", _snapshotAt,
    "contacts", _rows,
    "targets", _targets apply {[_x]}
];
private _context = createHashMapFromArray [
    ["missionEpoch", missionNamespace getVariable ["A3UE_AI_missionEpoch", -1]],
    ["commandEpoch", 0],
    ["side", _sideName],
    ["stateRevision", _revision],
    ["snapshotServerTime", _snapshotAt],
    ["nowServerTime", _snapshotAt],
    ["humanOverride", false],
    ["commandOwner", "NATIVE_AI"],
    ["knownMarkers", []],
    ["knownTargets", _knownTargets],
    ["fireAvailability", _fireAvailability],
    ["controlledFaction", _factionRole]
];
[
    "TACTICAL", _sideName, 0, _revision, _snapshotAt, _snapshotAt + 60,
    _snapshot, _targets, _context
] call A3UE_fnc_aiQueueBridgeRequest
