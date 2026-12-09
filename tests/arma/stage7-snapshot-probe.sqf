/*
    Stage 7 read-only Antistasi snapshot probe.

    This file is a manual, disposable diagnostic only. It is not referenced by
    an addon config, PBO, campaign mission, or startup hook. It writes bounded
    observations to the local RPT and does not create a snapshot for the AI.
*/

if !(missionNamespace getVariable ["WA_A3UE_PROBE_OPT_IN", false]) exitWith {
    diag_log "[WA_A3UE_SNAPSHOT_PROBE][SKIP] explicit opt-in missing";
    false
};
if ((missionNamespace getVariable ["WA_A3UE_PROBE_CONFIRMATION", ""]) isNotEqualTo "READ_ONLY_STAGE7") exitWith {
    diag_log "[WA_A3UE_SNAPSHOT_PROBE][SKIP] confirmation token missing";
    false
};

private _isHC = !isServer && {!hasInterface} && {!isNil "hcArray"} && {clientOwner in hcArray};
if (!isServer && {!_isHC}) exitWith {
    diag_log "[WA_A3UE_SNAPSHOT_PROBE][SKIP] caller is neither server nor registered HC";
    false
};
if !(isClass (configFile >> "A3A" >> "Events" >> "AIVehInit")) exitWith {
    diag_log "[WA_A3UE_SNAPSHOT_PROBE][SKIP] Antistasi event config missing";
    false
};
if (isNil "airportsX" || {isNil "sidesX"} || {isNil "spawner"} || {isNil "garrison"}) exitWith {
    diag_log "[WA_A3UE_SNAPSHOT_PROBE][SKIP] mission marker state is not initialized";
    false
};
if (isNil "Occupants" || {isNil "Invaders"} || {isNil "teamPlayer"} || {isNil "gameMode"}) exitWith {
    diag_log "[WA_A3UE_SNAPSHOT_PROBE][SKIP] A3U side constants are unavailable";
    false
};

private _sessionLabel = missionNamespace getVariable ["WA_A3UE_PROBE_SESSION_LABEL", "UNLABELLED_DISPOSABLE_SESSION"];
if !(_sessionLabel isEqualType "") then {_sessionLabel = "INVALID_SESSION_LABEL"};
private _range = missionNamespace getVariable ["WA_A3UE_PROBE_RANGE_M", 1500];
if !(_range isEqualType 0) then {_range = 1500};
_range = (_range max 100) min 5000;
private _groupLimit = missionNamespace getVariable ["WA_A3UE_PROBE_MAX_GROUPS", 8];
if !(_groupLimit isEqualType 0) then {_groupLimit = 8};
_groupLimit = floor ((_groupLimit max 1) min 12);
private _contactLimit = missionNamespace getVariable ["WA_A3UE_PROBE_MAX_CONTACTS_PER_GROUP", 12];
if !(_contactLimit isEqualType 0) then {_contactLimit = 12};
_contactLimit = floor ((_contactLimit max 1) min 24);
private _unitLimit = missionNamespace getVariable ["WA_A3UE_PROBE_MAX_UNITS", 160];
if !(_unitLimit isEqualType 0) then {_unitLimit = 160};
_unitLimit = floor ((_unitLimit max 1) min 240);
private _vehicleLimit = missionNamespace getVariable ["WA_A3UE_PROBE_MAX_VEHICLES", 80];
if !(_vehicleLimit isEqualType 0) then {_vehicleLimit = 80};
_vehicleLimit = floor ((_vehicleLimit max 1) min 120);

private _clip = {
    params ["_value", ["_maxChars", 600, [0]]];
    private _text = str _value;
    if (count _text > _maxChars) then {_text = _text select [0, _maxChars]};
    _text
};
private _sideLabel = {
    params ["_side"];
    switch (_side) do {
        case Occupants: {"OCCUPANTS"};
        case Invaders: {"INVADERS"};
        case teamPlayer: {"PLAYER_SIDE"};
        case civilian: {"CIVILIAN"};
        default {str _side};
    }
};
private _enemySidesForProbe = {
    params ["_side"];
    if (gameMode isEqualTo 2) exitWith {
        if (_side isEqualTo teamPlayer) then {[Occupants, Invaders, sideEnemy]} else {[teamPlayer, sideEnemy]}
    };
    switch (_side) do {
        case teamPlayer: {[Occupants, Invaders, sideEnemy]};
        case Occupants: {[teamPlayer, Invaders, sideEnemy]};
        case Invaders: {[teamPlayer, Occupants, sideEnemy]};
        default {[]};
    }
};

private _hostRole = if (isServer) then {"SERVER"} else {"HC"};
private _sampleStarted = serverTime;
private _charactersPatchLoaded = isClass (configFile >> "CfgPatches" >> "A3_Characters_F");
diag_log format [
    "[WA_A3UE_SNAPSHOT_PROBE][PATCH_CHECK] class=A3_Characters_F visibleInCfgPatches=%1",
    _charactersPatchLoaded
];
diag_log format [
    "[WA_A3UE_SNAPSHOT_PROBE][BEGIN] session=%1 role=%2 clientOwner=%3 isServer=%4 hasInterface=%5 serverTime=%6 localTime=%7 tick=%8 gameMode=%9 rangeM=%10",
    _sessionLabel, _hostRole, clientOwner, isServer, hasInterface, serverTime, time, diag_tickTime, gameMode, _range
];

// Pool values and lock status are observed only on the authoritative server.
if (isServer) then {
    private _occPool = if (isNil "A3A_resourcesDefenceOcc") then {"UNAVAILABLE"} else {str A3A_resourcesDefenceOcc};
    private _invPool = if (isNil "A3A_resourcesDefenceInv") then {"UNAVAILABLE"} else {str A3A_resourcesDefenceInv};
    diag_log format [
        "[WA_A3UE_SNAPSHOT_PROBE][RESOURCES] occ=%1 inv=%2 supportCallInProgress=%3 savingServer=%4 garrisonIsChanging=%5",
        _occPool, _invPool, !(isNil "A3A_supportCallInProgress"), missionNamespace getVariable ["savingServer", "UNAVAILABLE"], missionNamespace getVariable ["garrisonIsChanging", "UNAVAILABLE"]
    ];
} else {
    diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][RESOURCES] role=HC occPresent=%1 invPresent=%2", !(isNil "A3A_resourcesDefenceOcc"), !(isNil "A3A_resourcesDefenceInv")];
};

// Airbase markers describe strategic locations and spawn state, not live aircraft inventory.
private _baseCount = count airportsX;
diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][BASES] count=%1", _baseCount];
{
    if (_forEachIndex >= 96) exitWith {};
    private _marker = _x;
    private _ownerSide = sidesX getVariable [_marker, sideUnknown];
    private _spawnState = spawner getVariable [_marker, -1];
    private _templateGarrison = garrison getVariable [_marker, []];
    private _cooldown = if (isNil "server") then {"UNAVAILABLE"} else {str (server getVariable [_marker, -1])};
    private _forced = if (isNil "forcedSpawn") then {"UNAVAILABLE"} else {str (_marker in forcedSpawn)};
    diag_log format [
        "[WA_A3UE_SNAPSHOT_PROBE][BASE] marker=%1 owner=%2 positionATL=%3 spawnStateRaw=%4 templateGarrisonCount=%5 cooldownRaw=%6 forcedSpawn=%7",
        _marker, [_ownerSide] call _sideLabel, markerPos _marker, _spawnState, count _templateGarrison, _cooldown, _forced
    ];
} forEach airportsX;
if (_baseCount > 96) then {diag_log "[WA_A3UE_SNAPSHOT_PROBE][BASES] truncated=true cap=96"};

// Perception is sampled only from an observer group local to this machine.
private _enemyGroups = allGroups select {side _x in [Occupants, Invaders]};
private _sampledGroups = 0;
private _remoteGroupsSkipped = 0;
diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][GROUPS] a3uGroupCount=%1 cap=%2", count _enemyGroups, _groupLimit];
{
    if (_sampledGroups >= _groupLimit) exitWith {};
    private _group = _x;
    private _leader = leader _group;
    if (isNull _leader || {!alive _leader}) then {continue};
    private _groupSide = side _group;
    private _ownerId = groupOwner _group;
    private _leaderOwner = owner _leader;
    private _leaderLocal = local _leader;
    diag_log format [
        "[WA_A3UE_SNAPSHOT_PROBE][GROUP] side=%1 groupId=%2 owner=%3 leaderOwner=%4 leaderLocal=%5 leaderNetId=%6",
        [_groupSide] call _sideLabel, groupId _group, _ownerId, _leaderOwner, _leaderLocal, netId _leader
    ];
    if (!_leaderLocal) then {
        _remoteGroupsSkipped = _remoteGroupsSkipped + 1;
        diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][GROUP_SKIP] reason=leader_not_local groupId=%1 owner=%2", groupId _group, _ownerId];
        continue;
    };
    _sampledGroups = _sampledGroups + 1;

    private _enemySides = [_groupSide] call _enemySidesForProbe;
    private _nearContacts = _leader nearTargets _range;
    private _targets15 = _group targets [true, _range, _enemySides, 15];
    private _targets120 = _group targets [true, _range, _enemySides, 120];
    private _comparisonSides = if (_groupSide isEqualTo teamPlayer) then {[Occupants, Invaders, civilian]} else {[teamPlayer, civilian]};
    private _comparison15 = _group targets [true, _range, _comparisonSides, 15];
    private _comparison120 = _group targets [true, _range, _comparisonSides, 120];
    diag_log format [
        "[WA_A3UE_SNAPSHOT_PROBE][CONTACT_COUNTS] groupId=%1 enemySides=%2 nearTargets=%3 targetsEnemyAge15=%4 targetsEnemyAge120=%5 targetsComparisonSides=%6 targetsComparisonAge15=%7 targetsComparisonAge120=%8",
        groupId _group, _enemySides, count _nearContacts, count _targets15, count _targets120, _comparisonSides, count _comparison15, count _comparison120
    ];

    {
        if (_forEachIndex >= _contactLimit) exitWith {};
        private _record = _x;
        private _candidatePosition = _record param [0, []];
        private _perceivedSide = _record param [2, sideUnknown];
        private _subjectiveCost = _record param [3, -1];
        private _targetObject = _record param [4, objNull];
        private _positionAccuracy = _record param [5, -1];
        private _knowledge = if (isNull _targetObject) then {[]} else {_leader targetKnowledge _targetObject};
        private _knowledgeErrorMargin = _knowledge param [5, -1];
        private _knowledgePosition = _knowledge param [6, []];
        private _targetClass = if (isNull _targetObject) then {"NO_OBJECT_AT_FIELD_4"} else {typeOf _targetObject};
        private _targetNetId = if (isNull _targetObject) then {""} else {netId _targetObject};
        private _actualPositionProbeOnly = if (isNull _targetObject) then {""} else {format ["ATL=%1 ASL=%2", getPosATL _targetObject, getPosASL _targetObject]};
        private _targetOwner = if (isNull _targetObject) then {-1} else {owner _targetObject};
        private _targetLocal = if (isNull _targetObject) then {false} else {local _targetObject};
        diag_log format [
            "[WA_A3UE_SNAPSHOT_PROBE][NEAR_CONTACT] groupId=%1 index=%2 fields=%3 perceivedPositionField0=%4 perceivedSideField2=%5 subjectiveCostField3=%6 objectField4=%7 netId=%8 targetOwner=%9 targetLocal=%10 targetKnowledgeRaw=%11 currentPositionProbeOnly=%12 positionAccuracyField5=%13 knowledgeErrorMarginField5=%14 knowledgePositionField6=%15",
            groupId _group, _forEachIndex, count _record, _candidatePosition, [_perceivedSide] call _sideLabel,
            _subjectiveCost, _targetClass, _targetNetId, _targetOwner, _targetLocal, [_knowledge, 360] call _clip,
            _actualPositionProbeOnly, _positionAccuracy, _knowledgeErrorMargin, _knowledgePosition
        ];
    } forEach _nearContacts;
    if (count _nearContacts > _contactLimit) then {
        diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][NEAR_CONTACTS] groupId=%1 truncated=true cap=%2", groupId _group, _contactLimit];
    };
    diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][TARGETS_15S] groupId=%1 raw=%2", groupId _group, [_targets15, 700] call _clip];
    diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][TARGETS_120S] groupId=%1 raw=%2", groupId _group, [_targets120, 700] call _clip];
    diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][TARGETS_COMPARISON_15S] groupId=%1 queriedSides=%2 raw=%3", groupId _group, _comparisonSides, [_comparison15, 700] call _clip];
    diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][TARGETS_COMPARISON_120S] groupId=%1 queriedSides=%2 raw=%3", groupId _group, _comparisonSides, [_comparison120, 700] call _clip];
} forEach _enemyGroups;
diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][GROUP_SUMMARY] sampledLocal=%1 remoteSkipped=%2 capped=%3", _sampledGroups, _remoteGroupsSkipped, count _enemyGroups > _groupLimit];

// Bounded census lets the operator compare server and HC owner/locality views.
private _allUnitsProbe = allUnits;
private _unitRows = _allUnitsProbe select [0, _unitLimit min count _allUnitsProbe];
diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][UNIT_CENSUS] visibleCount=%1 loggedCount=%2 truncated=%3", count _allUnitsProbe, count _unitRows, count _allUnitsProbe > _unitLimit];
{
    private _unit = _x;
    diag_log format [
        "[WA_A3UE_SNAPSHOT_PROBE][UNIT] index=%1 netId=%2 side=%3 owner=%4 local=%5 alive=%6 type=%7 posATL=%8 posASL=%9 groupOwner=%10",
        _forEachIndex, netId _unit, [side _unit] call _sideLabel, owner _unit, local _unit, alive _unit,
        typeOf _unit, getPosATL _unit, getPosASL _unit, groupOwner group _unit
    ];
} forEach _unitRows;

// Bounded weapon inventory read. This records the returned shape without changing ammo or fire state.
private _allVehiclesProbe = allVehicles;
private _vehicleRows = _allVehiclesProbe select [0, _vehicleLimit min count _allVehiclesProbe];
diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][VEHICLE_CENSUS] visibleCount=%1 loggedCount=%2 truncated=%3", count _allVehiclesProbe, count _vehicleRows, count _allVehiclesProbe > _vehicleLimit];
{
    private _vehicle = _x;
    private _vehicleSide = side _vehicle;
    private _ownerSide = _vehicle getVariable ["ownerSide", sideUnknown];
    private _ammoRows = magazinesAllTurrets [_vehicle, true];
    private _driverUnit = driver _vehicle;
    private _driverGroupOwner = if (isNull _driverUnit) then {-1} else {groupOwner group _driverUnit};
    diag_log format [
        "[WA_A3UE_SNAPSHOT_PROBE][VEHICLE] index=%1 netId=%2 class=%3 side=%4 ownerSide=%5 owner=%6 local=%7 alive=%8 canFire=%9 driverNetId=%10 driverPlayer=%11 driverGroupOwner=%12 magazinesAllTurretsCount=%13 magazinesAllTurretsRaw=%14",
        _forEachIndex, netId _vehicle, typeOf _vehicle, [_vehicleSide] call _sideLabel, [_ownerSide] call _sideLabel,
        owner _vehicle, local _vehicle, alive _vehicle, canFire _vehicle,
        if (isNull _driverUnit) then {""} else {netId _driverUnit},
        if (isNull _driverUnit) then {false} else {isPlayer _driverUnit}, _driverGroupOwner,
        count _ammoRows, [_ammoRows, 700] call _clip
    ];
} forEach _vehicleRows;

// Marker names/text are only candidate safety-zone evidence, never a trusted no-fire policy.
private _zoneMarkerCount = 0;
{
    private _marker = _x;
    private _nameLower = toLowerANSI _marker;
    private _textLower = toLowerANSI markerText _marker;
    private _typeLower = toLowerANSI markerType _marker;
    private _candidate = (_nameLower find "safe") >= 0 || {(_nameLower find "protect") >= 0} || {(_nameLower find "nofire") >= 0} || {(_nameLower find "no_fire") >= 0} || {(_textLower find "safe") >= 0} || {(_textLower find "protect") >= 0} || {(_typeLower find "safe") >= 0} || {(_typeLower find "protect") >= 0};
    if (_candidate) then {
        _zoneMarkerCount = _zoneMarkerCount + 1;
        if (_zoneMarkerCount <= 48) then {
            diag_log format [
                "[WA_A3UE_SNAPSHOT_PROBE][ZONE_CANDIDATE] marker=%1 text=%2 type=%3 shape=%4 size=%5 position=%6",
                _marker, markerText _marker, markerType _marker, markerShape _marker, markerSize _marker, markerPos _marker
            ];
        };
    };
} forEach allMapMarkers;
diag_log format ["[WA_A3UE_SNAPSHOT_PROBE][ZONE_CANDIDATES] count=%1 logged=%2 complete=false semanticRegistryUnverified=true", _zoneMarkerCount, _zoneMarkerCount min 48];

diag_log format [
    "[WA_A3UE_SNAPSHOT_PROBE][END] session=%1 role=%2 durationServerTime=%3 result=OBSERVE_ONLY noModelInput=true noWorldChanges=true",
    _sessionLabel, _hostRole, serverTime - _sampleStarted
];
true
