/*
    Read-only, intentionally incomplete fire-source snapshot.

    Params: ["OCCUPANTS"|"INVADERS"]
    Returns: [BOOL sourceRead, STRING status, HASHMAP partialSnapshot]

    This function exposes diagnostics only. It never calls the fire planner,
    requests A3U support, reserves resources, or turns UNKNOWN-frame contacts
    into target records. Incomplete safety evidence keeps downstream planning
    fail-closed by design.
*/
params [["_factionRole", "", [""]]];
private _refuse = {params ["_reason"]; [false, _reason, createHashMap]};

if (!isServer) exitWith {["SERVER_ONLY"] call _refuse};
if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _refuse};
if !(missionNamespace getVariable ["A3UE_AI_protocolEnabled", false]) exitWith {["RUNTIME_NOT_INITIALIZED"] call _refuse};
if !(missionNamespace getVariable ["A3UE_AI_dryRunOnly", true]) exitWith {["DRY_RUN_GUARD_MISSING"] call _refuse};
if !(_factionRole in ["OCCUPANTS", "INVADERS"]) exitWith {["BAD_A3U_FACTION_ROLE"] call _refuse};
if (isNil "Occupants" || {isNil "Invaders"}) exitWith {["A3U_SIDE_STATE_UNAVAILABLE"] call _refuse};

private _factionSide = if (_factionRole == "OCCUPANTS") then {Occupants} else {Invaders};
if !(_factionSide isEqualType sideUnknown && {_factionSide in [west, east, resistance]}) exitWith {["UNSUPPORTED_A3U_SIDE"] call _refuse};
private _epoch = missionNamespace getVariable ["A3UE_AI_missionEpoch", -1];
private _sessionId = missionNamespace getVariable ["A3UE_AI_sessionId", ""];
if !(_epoch isEqualType 0 && {finite _epoch} && {_epoch >= 0} && {_sessionId isEqualType ""} && {_sessionId != ""}) exitWith {["RUNTIME_IDENTITY_UNAVAILABLE"] call _refuse};

private _sampleTime = serverTime;
private _maxContactAge = 15; // Matches the owner-local collector and server receiver contract.
private _maxContacts = 64;
private _snapshots = missionNamespace getVariable ["A3UE_AI_tacticalContactSnapshots", createHashMap];
if !(_snapshots isEqualType createHashMap) exitWith {["CONTACT_LEDGER_CORRUPT"] call _refuse};
private _contactKeys = keys _snapshots;
_contactKeys sort true;
private _contacts = [];
private _omittedContactCount = 0;
{
    if (count _contacts >= _maxContacts) exitWith {};
    private _entry = _snapshots get _x;
    if !(_entry isEqualType createHashMap) then {_omittedContactCount = _omittedContactCount + 1; continue};
    if ((_entry getOrDefault ["faction", ""]) != _factionRole) then {continue};
    if ((_entry getOrDefault ["missionEpoch", -1]) != floor _epoch) then {continue};
    private _receivedAt = _entry getOrDefault ["receivedAtServerTime", -1];
    private _ownerId = _entry getOrDefault ["ownerId", -1];
    private _groupId = _entry getOrDefault ["groupId", ""];
    private _rows = _entry getOrDefault ["contacts", []];
    if !(
        _receivedAt isEqualType 0 && {finite _receivedAt} && {_receivedAt >= 0} && {_receivedAt <= _sampleTime + 0.25} &&
        {_ownerId isEqualType 0} && {finite _ownerId} && {_ownerId >= 2} && {_ownerId <= 65535} &&
        {_groupId isEqualType ""} && {count _groupId <= 128} &&
        {_rows isEqualType []} && {count _rows <= 16}
    ) then {_omittedContactCount = _omittedContactCount + 1; continue};
    private _elapsedSinceReceipt = (_sampleTime - _receivedAt) max 0;
    if (_elapsedSinceReceipt > _maxContactAge) then {continue};
    {
        if (count _contacts >= _maxContacts) exitWith {};
        if !(_x isEqualType [] && {count _x == 7}) then {_omittedContactCount = _omittedContactCount + 1; continue};
        _x params ["_contactId", "_className", "_sideLabel", "_position3D", "_errorMeters", "_positionFrame", "_ageAtReceipt"];
        if !(
            _contactId isEqualType "" && {count _contactId <= 128} &&
            {_className isEqualType ""} && {count _className <= 64} &&
            {_sideLabel isEqualType ""} && {_sideLabel in ["WEST", "EAST", "INDEPENDENT", "CIVILIAN"]} &&
            {_position3D isEqualType []} && {count _position3D == 3} &&
            {(_position3D#0) isEqualType 0} && {finite (_position3D#0)} && {(_position3D#0) >= 0} && {(_position3D#0) <= worldSize} &&
            {(_position3D#1) isEqualType 0} && {finite (_position3D#1)} && {(_position3D#1) >= 0} && {(_position3D#1) <= worldSize} &&
            {(_position3D#2) isEqualType 0} && {finite (_position3D#2)} && {abs (_position3D#2) <= 100000} &&
            {_errorMeters isEqualType 0} && {finite _errorMeters} && {_errorMeters >= 0} && {_errorMeters <= 100000} &&
            {_positionFrame isEqualType ""} && {_positionFrame isEqualTo "UNKNOWN"} &&
            {_ageAtReceipt isEqualType 0} && {finite _ageAtReceipt} && {_ageAtReceipt >= 0} && {_ageAtReceipt <= _maxContactAge}
        ) then {_omittedContactCount = _omittedContactCount + 1; continue};
        private _ageAtSnapshot = _ageAtReceipt + _elapsedSinceReceipt;
        if (_ageAtSnapshot > _maxContactAge) then {continue};
        _contacts pushBack (createHashMapFromArray [
            ["contactId", _contactId],
            ["reportedClass", _className],
            ["reportedSide", _sideLabel],
            ["reportedPosition3D", +_position3D],
            ["positionFrame", "UNKNOWN"],
            ["positionErrorMeters", _errorMeters],
            ["ageAtSnapshotSeconds", _ageAtSnapshot],
            ["receivedAtServerTime", _receivedAt],
            ["sourceOwnerId", _ownerId],
            ["sourceGroupId", _groupId],
            ["source", "A3UE_AI_ACCEPTED_OWNER_LOCAL_CONTACT_LEDGER"]
        ]);
    } forEach _rows;
} forEach _contactKeys;

private _resourceObserved = false;
private _resourceValue = -1;
private _resourceSource = "UNAVAILABLE";
if (_factionRole == "OCCUPANTS") then {
    if !(isNil "A3A_resourcesDefenceOcc") then {
        if (A3A_resourcesDefenceOcc isEqualType 0 && {finite A3A_resourcesDefenceOcc} && {A3A_resourcesDefenceOcc >= 0}) then {
            _resourceObserved = true;
            _resourceValue = A3A_resourcesDefenceOcc;
            _resourceSource = "A3A_resourcesDefenceOcc";
        };
    };
} else {
    if !(isNil "A3A_resourcesDefenceInv") then {
        if (A3A_resourcesDefenceInv isEqualType 0 && {finite A3A_resourcesDefenceInv} && {A3A_resourcesDefenceInv >= 0}) then {
            _resourceObserved = true;
            _resourceValue = A3A_resourcesDefenceInv;
            _resourceSource = "A3A_resourcesDefenceInv";
        };
    };
};
private _supportLockPresent = !(isNil "A3A_supportCallInProgress");

private _snapshot = createHashMapFromArray [
    ["schema", "WA_A3UE_FIRE_SOURCE_SNAPSHOT_V1"],
    ["providerStatus", "PARTIAL_FAIL_CLOSED"],
    ["dryRunOnly", true],
    ["dispatchEligible", false],
    ["dispatchAuthorized", false],
    ["sessionId", _sessionId],
    ["missionEpoch", str (floor _epoch)],
    ["world", worldName],
    ["factionRole", _factionRole],
    ["factionSide", _factionSide],
    ["now", _sampleTime],
    ["sampledAtServerTime", _sampleTime],
    ["provenance", createHashMapFromArray [
        ["provider", "WA_A3UE_Fires_fnc_buildServerSnapshot"],
        ["contactSource", "A3UE_AI_tacticalContactSnapshots"],
        ["resourceSource", _resourceSource],
        ["sourceSnapshotAtServerTime", _sampleTime]
    ]],
    ["freshness", createHashMapFromArray [
        ["contactMaxAgeSeconds", _maxContactAge],
        ["resourceAgeAtSampleSeconds", 0],
        ["resourceMaxAgeSeconds", 0]
    ]],
    ["contactObservations", _contacts],
    ["omittedMalformedContactCount", _omittedContactCount],
    ["targetRecords", []],
    ["assets", []],
    ["friendlies", []],
    ["friendlySides", []],
    ["noFireZones", []],
    ["noFireZonesComplete", false],
    ["noFireZonesMeasuredAt", _sampleTime],
    ["recentFireLog", []],
    ["recentFireLogComplete", false],
    ["resourceObservation", createHashMapFromArray [
        ["valueAtSample", _resourceValue],
        ["availableForDispatch", false],
        ["observed", _resourceObserved],
        ["measuredAtServerTime", _sampleTime],
        ["supportLockPresent", _supportLockPresent],
        ["source", _resourceSource]
    ]]
];
[true, "PARTIAL_FAIL_CLOSED", _snapshot]
