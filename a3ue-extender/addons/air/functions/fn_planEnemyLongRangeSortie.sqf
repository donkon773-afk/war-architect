/*
    Pure dry-run planner for one OCC/INV long-range aircraft sortie.

    This function only validates caller-supplied data and returns a plan.
    It does not query configFile, inspect game objects, spawn anything, issue
    waypoints, change A3U state, fire weapons, or spend campaign resources.

    Call contract:
      [_request, _snapshot, _allowlist] call WA_A3UE_Air_fnc_planEnemyLongRangeSortie

    _request hashmap (all fields required):
      schemaVersion, requestId, missionEpoch, issuedAtServerTime,
      expiresAtServerTime, side ("OCCUPANTS" or "INVADERS"),
      aircraftClass, loadoutId, weaponClass, magazineClass,
      weaponFamily (must be "CRUISE_MISSILE"), targetId, airbaseId,
      routeASL (ordered [x,y,z] points; last point is the release point).

    _snapshot hashmap (built from trusted authoritative server state):
      missionEpoch, revision, snapshotServerTime, nowServerTime,
      worldBoundsASL [minX,minY,maxX,maxY,minZ,maxZ],
      provenance hashmap: producerId, contractVersion, authoritativeServer,
                          publisherOwnerId (must be Arma server owner 2),
      targetRecords [hashmaps: id, side, positionASL, observedAtServerTime,
                     alive, known, hostile, observationSource,
                     sourceGroupId, observedByOwnerId],
      Hostility is taken from the authoritative hostile flag, not inferred from
      side inequality because A3U alliances can vary.
      airbases [hashmaps: id, side, positionASL, available, spawnReady].

    _allowlist: array of verified aircraft/loadout profiles. Each hashmap:
      aircraftClass, side, loadoutId, weaponClass, magazineClass,
      weaponFamily="CRUISE_MISSILE", trajectory="nativeCruise",
      profileStatus="verified", minRangeM, maxRangeM, classPresent, loadoutPresent,
      weaponPresent, magazinePresent, compatible, enabled.
      This must be derived from the installed modset and exact aircraft config;
      unverified profile estimates must not be placed in this list.

    Return: [BOOL candidate, STRING reasonCode, HASHMAP dryRunPlan]
    A positive result is a candidate only; plan.authorized and
    plan.spawnAuthorized are explicitly false. No flight or launch is authorized.
    No ballistic profile or ballistic behavior is accepted by this contract.
*/
params [
    ["_request", createHashMap, [createHashMap]],
    ["_snapshot", createHashMap, [createHashMap]],
    ["_allowlist", [], [[]]]
];

private _reject = {
    params ["_code"];
    [false, _code, createHashMapFromArray [["mode", "DRY_RUN"], ["candidate", false]]]
};

private _requestRequired = [
    "schemaVersion", "requestId", "missionEpoch", "issuedAtServerTime",
    "expiresAtServerTime", "side", "aircraftClass", "loadoutId",
    "weaponClass", "magazineClass", "weaponFamily", "targetId",
    "airbaseId", "routeASL"
];
if ((_requestRequired findIf {isNil {_request get _x}}) >= 0) exitWith {["REQUEST_FIELD_MISSING"] call _reject};

private _snapshotRequired = [
    "missionEpoch", "revision", "snapshotServerTime", "nowServerTime",
    "worldBoundsASL", "targetRecords", "airbases", "provenance"
];
if ((_snapshotRequired findIf {isNil {_snapshot get _x}}) >= 0) exitWith {["SNAPSHOT_FIELD_MISSING"] call _reject};
if ((_allowlist findIf {!(_x isEqualType createHashMap)}) >= 0) exitWith {["ALLOWLIST_ROW_TYPE_INVALID"] call _reject};
if (count _allowlist > 128) exitWith {["ALLOWLIST_TOO_LARGE"] call _reject};

private _schemaVersion = _request get "schemaVersion";
private _requestId = _request get "requestId";
private _requestEpoch = _request get "missionEpoch";
private _issuedAt = _request get "issuedAtServerTime";
private _expiresAt = _request get "expiresAtServerTime";
private _side = _request get "side";
private _aircraftClass = _request get "aircraftClass";
private _loadoutId = _request get "loadoutId";
private _weaponClass = _request get "weaponClass";
private _magazineClass = _request get "magazineClass";
private _weaponFamily = _request get "weaponFamily";
private _targetId = _request get "targetId";
private _airbaseId = _request get "airbaseId";
private _route = _request get "routeASL";

if !(_schemaVersion isEqualType 0 && {_schemaVersion == 1}) exitWith {["SCHEMA_VERSION_UNSUPPORTED"] call _reject};
if !(_requestId isEqualType "" && {!(_requestId isEqualTo "")} && {count _requestId <= 96}) exitWith {["REQUEST_ID_INVALID"] call _reject};
if !(_requestEpoch isEqualType "" && {!(_requestEpoch isEqualTo "")} && {count _requestEpoch <= 96}) exitWith {["MISSION_EPOCH_INVALID"] call _reject};
if !(_side isEqualType "" && {_side in ["OCCUPANTS", "INVADERS"]}) exitWith {["SORTIE_SIDE_UNSUPPORTED"] call _reject};
if !(_weaponFamily isEqualType "" && {_weaponFamily isEqualTo "CRUISE_MISSILE"}) exitWith {["WEAPON_FAMILY_UNSUPPORTED"] call _reject};
if !(_aircraftClass isEqualType "" && {!(_aircraftClass isEqualTo "")} && {count _aircraftClass <= 120}) exitWith {["AIRCRAFT_CLASS_INVALID"] call _reject};
if !(_loadoutId isEqualType "" && {!(_loadoutId isEqualTo "")} && {count _loadoutId <= 120}) exitWith {["LOADOUT_ID_INVALID"] call _reject};
if !(_weaponClass isEqualType "" && {!(_weaponClass isEqualTo "")} && {count _weaponClass <= 120}) exitWith {["WEAPON_CLASS_INVALID"] call _reject};
if !(_magazineClass isEqualType "" && {!(_magazineClass isEqualTo "")} && {count _magazineClass <= 120}) exitWith {["MAGAZINE_CLASS_INVALID"] call _reject};
if !(_targetId isEqualType "" && {!(_targetId isEqualTo "")} && {count _targetId <= 96}) exitWith {["TARGET_ID_INVALID"] call _reject};
if !(_airbaseId isEqualType "" && {!(_airbaseId isEqualTo "")} && {count _airbaseId <= 96}) exitWith {["AIRBASE_ID_INVALID"] call _reject};
if !(_issuedAt isEqualType 0 && {finite _issuedAt} && {_expiresAt isEqualType 0} && {finite _expiresAt}) exitWith {["REQUEST_TIME_INVALID"] call _reject};

private _snapshotEpoch = _snapshot get "missionEpoch";
private _revision = _snapshot get "revision";
private _snapshotAt = _snapshot get "snapshotServerTime";
private _now = _snapshot get "nowServerTime";
private _worldBounds = _snapshot get "worldBoundsASL";
private _targets = _snapshot get "targetRecords";
private _airbases = _snapshot get "airbases";
private _provenance = _snapshot get "provenance";
if !(_provenance isEqualType createHashMap) exitWith {["SNAPSHOT_PROVENANCE_INVALID"] call _reject};
private _producerId = _provenance getOrDefault ["producerId", ""];
private _contractVersion = _provenance getOrDefault ["contractVersion", -1];
private _authoritativeServer = _provenance getOrDefault ["authoritativeServer", false];
private _publisherOwnerId = _provenance getOrDefault ["publisherOwnerId", -1];
if !(_producerId isEqualType "" && {_producerId isEqualTo "A3UE_SERVER_LOCAL_KNOWLEDGE"} && {_contractVersion isEqualType 0} && {_contractVersion == 1} && {_authoritativeServer isEqualType false} && {_authoritativeServer} && {_publisherOwnerId isEqualType 0} && {_publisherOwnerId == 2}) exitWith {["SNAPSHOT_PROVENANCE_REJECTED"] call _reject};
if !(_snapshotEpoch isEqualType "" && {!(_snapshotEpoch isEqualTo "")} && {_snapshotEpoch isEqualTo _requestEpoch}) exitWith {["MISSION_EPOCH_MISMATCH"] call _reject};
if !(_revision isEqualType 0 && {finite _revision} && {_revision >= 0} && {_revision == floor _revision}) exitWith {["SNAPSHOT_REVISION_INVALID"] call _reject};
if !(_snapshotAt isEqualType 0 && {finite _snapshotAt} && {_now isEqualType 0} && {finite _now}) exitWith {["SNAPSHOT_TIME_INVALID"] call _reject};
if (_snapshotAt > _now || {_now - _snapshotAt > 15}) exitWith {["SNAPSHOT_STALE"] call _reject};
if (_issuedAt > _now || {_issuedAt < 0} || {_now - _issuedAt > 300} || {_expiresAt <= _now} || {_expiresAt <= _issuedAt} || {_expiresAt - _issuedAt > 300}) exitWith {["REQUEST_EXPIRED_OR_INVALID_WINDOW"] call _reject};
if !(_worldBounds isEqualType [] && {count _worldBounds == 6} && {_worldBounds findIf {!(_x isEqualType 0) || {!finite _x}} < 0}) exitWith {["WORLD_BOUNDS_INVALID"] call _reject};
_worldBounds params ["_minX", "_minY", "_maxX", "_maxY", "_minZ", "_maxZ"];
if (_minX >= _maxX || {_minY >= _maxY} || {_minZ >= _maxZ}) exitWith {["WORLD_BOUNDS_INVALID"] call _reject};
if !(_targets isEqualType [] && {count _targets <= 1000} && {_airbases isEqualType []} && {count _airbases <= 256}) exitWith {["SNAPSHOT_LIST_INVALID"] call _reject};

private _validPosition = {
    params ["_position"];
    _position isEqualType [] && {count _position == 3} && {
        _position findIf {
            !(_x isEqualType 0) || {!finite _x}
        } < 0
    } && {
        (_position#0) >= _minX && {(_position#0) <= _maxX} &&
        {(_position#1) >= _minY} && {(_position#1) <= _maxY} &&
        {(_position#2) >= _minZ} && {(_position#2) <= _maxZ}
    }
};
private _distance2D = {
    params ["_a", "_b"];
    private _dx = (_a#0) - (_b#0);
    private _dy = (_a#1) - (_b#1);
    sqrt (_dx * _dx + _dy * _dy)
};

if !(_route isEqualType [] && {count _route >= 2} && {count _route <= 12}) exitWith {["ROUTE_LENGTH_INVALID"] call _reject};
if ((_route findIf {!([_x] call _validPosition)}) >= 0) exitWith {["ROUTE_POINT_INVALID"] call _reject};

private _targetIndexes = [];
private _targetRowError = "";
for "_i" from 0 to ((count _targets) - 1) do {
    private _row = _targets#_i;
    if !(_row isEqualType createHashMap) exitWith {_targetRowError = "TRUSTED_TARGET_ROW_INVALID"};
    private _rowId = _row getOrDefault ["id", ""];
    private _rowSide = _row getOrDefault ["side", ""];
    private _observationSource = _row getOrDefault ["observationSource", ""];
    private _sourceGroupId = _row getOrDefault ["sourceGroupId", ""];
    private _observedByOwnerId = _row getOrDefault ["observedByOwnerId", -1];
    if !(_rowId isEqualType "" && {!(_rowId isEqualTo "")} && {count _rowId <= 96}) exitWith {_targetRowError = "TRUSTED_TARGET_IDENTIFIER_INVALID"};
    if !(_rowSide isEqualType "" && {_rowSide in ["OCCUPANTS", "INVADERS", "REBELS"]}) exitWith {_targetRowError = "TRUSTED_TARGET_SIDE_INVALID"};
    if !(_observationSource isEqualType "" && {_observationSource isEqualTo "LOCAL_AI_GROUP_KNOWLEDGE"} && {_sourceGroupId isEqualType ""} && {!(_sourceGroupId isEqualTo "")} && {_observedByOwnerId isEqualType 0} && {_observedByOwnerId == _publisherOwnerId}) exitWith {_targetRowError = "TARGET_PROVENANCE_REJECTED"};
    if (isNil {_row get "hostile"}) exitWith {_targetRowError = "TRUSTED_TARGET_HOSTILE_FLAG_INVALID"};
    private _rowHostile = _row get "hostile";
    if !(_rowHostile isEqualType false) exitWith {_targetRowError = "TRUSTED_TARGET_HOSTILE_FLAG_INVALID"};
    if (_rowId isEqualTo _targetId) then {_targetIndexes pushBack _i};
};
if (_targetRowError != "") exitWith {[_targetRowError] call _reject};
if (count _targetIndexes != 1) exitWith {[if (_targetIndexes isEqualTo []) then {"TARGET_UNKNOWN"} else {"TARGET_AMBIGUOUS"}] call _reject};

private _target = _targets#(_targetIndexes#0);
private _targetSide = _target getOrDefault ["side", ""];
private _targetPos = _target getOrDefault ["positionASL", []];
private _targetObservedAt = _target getOrDefault ["observedAtServerTime", -1];
private _targetAlive = _target getOrDefault ["alive", false];
private _targetKnown = _target getOrDefault ["known", false];
private _targetHostile = _target getOrDefault ["hostile", false];
if !(_targetSide isEqualType "" && {_targetSide in ["OCCUPANTS", "INVADERS", "REBELS"]} && {_targetPos isEqualType []} && {_targetObservedAt isEqualType 0} && {finite _targetObservedAt} && {_targetAlive isEqualType false} && {_targetKnown isEqualType false} && {_targetHostile isEqualType false}) exitWith {["TRUSTED_TARGET_FIELDS_INVALID"] call _reject};
if !(_targetAlive && {_targetKnown} && {_targetHostile}) exitWith {["TARGET_NOT_LIVE_KNOWN_HOSTILE"] call _reject};
if (_targetObservedAt < 0 || {_targetObservedAt > _snapshotAt} || {_snapshotAt - _targetObservedAt > 15} || {_now - _targetObservedAt > 15}) exitWith {["TARGET_OBSERVATION_STALE"] call _reject};
if !([_targetPos] call _validPosition) exitWith {["TARGET_POSITION_INVALID"] call _reject};

private _airbaseIndexes = [];
private _airbaseRowError = "";
for "_i" from 0 to ((count _airbases) - 1) do {
    private _row = _airbases#_i;
    if !(_row isEqualType createHashMap) exitWith {_airbaseRowError = "TRUSTED_AIRBASE_ROW_INVALID"};
    private _rowId = _row getOrDefault ["id", ""];
    private _rowSide = _row getOrDefault ["side", ""];
    if !(_rowId isEqualType "" && {!(_rowId isEqualTo "")} && {count _rowId <= 96}) exitWith {_airbaseRowError = "TRUSTED_AIRBASE_IDENTIFIER_INVALID"};
    if !(_rowSide isEqualType "" && {_rowSide in ["OCCUPANTS", "INVADERS"]}) exitWith {_airbaseRowError = "TRUSTED_AIRBASE_SIDE_INVALID"};
    if (_rowId isEqualTo _airbaseId) then {_airbaseIndexes pushBack _i};
};
if (_airbaseRowError != "") exitWith {[_airbaseRowError] call _reject};
if (count _airbaseIndexes != 1) exitWith {[if (_airbaseIndexes isEqualTo []) then {"AIRBASE_UNKNOWN"} else {"AIRBASE_AMBIGUOUS"}] call _reject};

private _airbase = _airbases#(_airbaseIndexes#0);
private _airbaseSide = _airbase getOrDefault ["side", ""];
private _airbasePos = _airbase getOrDefault ["positionASL", []];
private _airbaseAvailable = _airbase getOrDefault ["available", false];
private _airbaseSpawnReady = _airbase getOrDefault ["spawnReady", false];
if !(_airbaseSide isEqualType "" && {_airbaseAvailable isEqualType false} && {_airbaseSpawnReady isEqualType false}) exitWith {["TRUSTED_AIRBASE_FIELDS_INVALID"] call _reject};
if !(_airbaseSide isEqualTo _side) exitWith {["AIRBASE_SIDE_MISMATCH"] call _reject};
if !(_airbaseAvailable && {_airbaseSpawnReady}) exitWith {["AIRBASE_UNAVAILABLE"] call _reject};
if !([_airbasePos] call _validPosition) exitWith {["AIRBASE_POSITION_INVALID"] call _reject};
if (([_airbasePos, _route#0] call _distance2D) > 500) exitWith {["ROUTE_START_NOT_AT_AIRBASE"] call _reject};

private _profileIndexes = [];
private _profileRowError = "";
for "_i" from 0 to ((count _allowlist) - 1) do {
    private _profile = _allowlist#_i;
    private _aircraftClassValue = _profile getOrDefault ["aircraftClass", ""];
    private _profileSide = _profile getOrDefault ["side", ""];
    private _loadoutIdValue = _profile getOrDefault ["loadoutId", ""];
    private _weaponClassValue = _profile getOrDefault ["weaponClass", ""];
    private _magazineClassValue = _profile getOrDefault ["magazineClass", ""];
    private _weaponFamilyValue = _profile getOrDefault ["weaponFamily", ""];
    if !(
        _aircraftClassValue isEqualType "" && {!(_aircraftClassValue isEqualTo "")} && {count _aircraftClassValue <= 120} &&
        {_profileSide isEqualType ""} && {_profileSide in ["OCCUPANTS", "INVADERS"]} &&
        {_loadoutIdValue isEqualType ""} && {!(_loadoutIdValue isEqualTo "")} && {count _loadoutIdValue <= 120} &&
        {_weaponClassValue isEqualType ""} && {!(_weaponClassValue isEqualTo "")} && {count _weaponClassValue <= 120} &&
        {_magazineClassValue isEqualType ""} && {!(_magazineClassValue isEqualTo "")} && {count _magazineClassValue <= 120} &&
        {_weaponFamilyValue isEqualType ""} && {!(_weaponFamilyValue isEqualTo "")} && {count _weaponFamilyValue <= 64}
    ) exitWith {_profileRowError = "ALLOWLIST_IDENTIFIER_INVALID"};
    if (
        _aircraftClassValue isEqualTo _aircraftClass &&
        {_profileSide isEqualTo _side} &&
        {_loadoutIdValue isEqualTo _loadoutId} &&
        {_weaponClassValue isEqualTo _weaponClass} &&
        {_magazineClassValue isEqualTo _magazineClass} &&
        {_weaponFamilyValue isEqualTo _weaponFamily}
    ) then {_profileIndexes pushBack _i};
};
if (_profileRowError != "") exitWith {[_profileRowError] call _reject};
if (count _profileIndexes != 1) exitWith {[if (_profileIndexes isEqualTo []) then {"PROFILE_NOT_ALLOWLISTED"} else {"PROFILE_AMBIGUOUS"}] call _reject};

private _profile = _allowlist#(_profileIndexes#0);
private _profileRequired = [
    "trajectory", "profileStatus", "minRangeM", "maxRangeM", "classPresent", "loadoutPresent",
    "weaponPresent", "magazinePresent", "compatible", "enabled"
];
if ((_profileRequired findIf {isNil {_profile get _x}}) >= 0) exitWith {["PROFILE_EVIDENCE_MISSING"] call _reject};
private _trajectory = _profile get "trajectory";
private _profileStatus = _profile get "profileStatus";
if !(_trajectory isEqualType "" && {_trajectory isEqualTo "nativeCruise"}) exitWith {["TRAJECTORY_UNSUPPORTED"] call _reject};
if !(_profileStatus isEqualType "" && {_profileStatus isEqualTo "verified"}) exitWith {["PROFILE_NOT_VERIFIED"] call _reject};
private _maxRangeM = _profile get "maxRangeM";
private _minRangeM = _profile get "minRangeM";
if !(_maxRangeM isEqualType 0 && {finite _maxRangeM} && {_maxRangeM > 0} && {_maxRangeM <= 1000000} && {_minRangeM isEqualType 0} && {finite _minRangeM} && {_minRangeM >= 0} && {_minRangeM <= _maxRangeM}) exitWith {["PROFILE_RANGE_INVALID"] call _reject};
if !(
    (_profile get "classPresent") isEqualType false &&
    {(_profile get "loadoutPresent") isEqualType false} &&
    {(_profile get "weaponPresent") isEqualType false} &&
    {(_profile get "magazinePresent") isEqualType false} &&
    {(_profile get "compatible") isEqualType false} &&
    {(_profile get "enabled") isEqualType false}
) exitWith {["PROFILE_EVIDENCE_TYPE_INVALID"] call _reject};
if !((_profile get "classPresent") && {(_profile get "loadoutPresent")} && {(_profile get "weaponPresent")} && {(_profile get "magazinePresent")}) exitWith {["CLASS_OR_LOADOUT_MISSING"] call _reject};
if !((_profile get "compatible") && {(_profile get "enabled")}) exitWith {["PROFILE_DISABLED_OR_INCOMPATIBLE"] call _reject};

private _releasePoint = _route#((count _route) - 1);
private _releaseDistanceM = [_releasePoint, _targetPos] call _distance2D;
if (_releaseDistanceM < _minRangeM) exitWith {["RELEASE_POINT_INSIDE_PROFILE_MIN_RANGE"] call _reject};
if (_releaseDistanceM > _maxRangeM) exitWith {["RELEASE_POINT_OUT_OF_PROFILE_RANGE"] call _reject};

private _routeDistanceM = 0;
for "_i" from 1 to ((count _route) - 1) do {
    _routeDistanceM = _routeDistanceM + ([_route#(_i - 1), _route#_i] call _distance2D);
};
if (_routeDistanceM > 1000000) exitWith {["ROUTE_DISTANCE_TOO_LARGE"] call _reject};

private _plan = createHashMapFromArray [
    ["mode", "DRY_RUN"],
    ["candidate", true],
    ["authorized", false],
    ["spawnAuthorized", false],
    ["requestId", _requestId],
    ["missionEpoch", _requestEpoch],
    ["snapshotRevision", _revision],
    ["snapshotProducerId", _producerId],
    ["snapshotPublisherOwnerId", _publisherOwnerId],
    ["side", _side],
    ["aircraftClass", _aircraftClass],
    ["loadoutId", _loadoutId],
    ["weaponClass", _weaponClass],
    ["magazineClass", _magazineClass],
    ["weaponFamily", "CRUISE_MISSILE"],
    ["targetId", _targetId],
    ["targetSide", _targetSide],
    ["airbaseId", _airbaseId],
    ["routeASL", +_route],
    ["releaseDistanceM", _releaseDistanceM],
    ["profileMaximumRangeM", _maxRangeM],
    ["routeDistanceM", _routeDistanceM],
    ["expiresAtServerTime", _expiresAt],
    ["effects", []],
    ["reason", "DRY_RUN_CANDIDATE_ONLY"]
];
[true, "DRY_RUN_CANDIDATE_ONLY", _plan]
