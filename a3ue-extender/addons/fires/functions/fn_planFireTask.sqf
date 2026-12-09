/*
    Deterministic dry-run planner. Never creates, fires, remoteExecs, reserves,
    saves, or mutates a mission object. All world/policy data must be supplied
    as a bounded snapshot; this function calls no Antistasi API.

    Params:
      0 HASHMAP task; contract documented in README.md
      1 HASHMAP snapshot; trusted caller-supplied data
    Returns:
      [BOOL wouldAccept, STRING reasonCode, HASHMAP auditRecord, HASHMAP plan]
*/
params [
	["_task", createHashMap, [createHashMap]],
	["_snapshot", createHashMap, [createHashMap]]
];

private _validation = [_task, _snapshot] call WA_A3UE_Fires_fnc_validateFireTask;
private _requestId = _task getOrDefault ["requestId", ""];
private _sessionId = _snapshot getOrDefault ["sessionId", ""];
private _now = _snapshot getOrDefault ["now", -1];
private _audit = {
	params ["_phase", "_reason", ["_details", []]];
	createHashMapFromArray [
		["phase", _phase],
		["requestId", _requestId],
		["sessionId", _sessionId],
		["at", _now],
		["reasonCode", _reason],
		["details", _details]
	]
};
private _deny = {
	params ["_phase", "_reason", ["_details", []]];
	[false, _reason, [_phase, _reason, _details] call _audit, createHashMapFromArray [["mode", "DRY_RUN"], ["wouldFire", false], ["dispatchAuthorized", false]]]
};

if !(_validation # 0) exitWith {
	[false, _validation # 1, [(_validation # 2) get "phase", _validation # 1, [_validation # 2]] call _audit, createHashMapFromArray [["mode", "DRY_RUN"], ["wouldFire", false], ["dispatchAuthorized", false]]]
};

private _limits = _snapshot get "limits";
private _issuerSide = _task get "issuerSide";
private _assets = _snapshot getOrDefault ["assets", []];
if !(_assets isEqualType [] && {_assets isNotEqualTo []} && {_assets findIf {!(_x isEqualType createHashMap)} < 0}) exitWith {["PLAN", "ASSET_SNAPSHOT_MISSING"] call _deny};

private _friendlies = _snapshot getOrDefault ["friendlies", []];
if !(_friendlies isEqualType [] && {_friendlies findIf {!(_x isEqualType createHashMap)} < 0}) exitWith {["SAFETY", "FRIENDLY_SNAPSHOT_FORMAT"] call _deny};
if (_friendlies isEqualTo [] && {!(_limits getOrDefault ["allowEmptyFriendlySnapshot", false])}) exitWith {["SAFETY", "FRIENDLY_SNAPSHOT_MISSING"] call _deny};
private _friendlySides = _snapshot getOrDefault ["friendlySides", []];
if !(_friendlySides isEqualType [] && {_friendlySides isNotEqualTo []} && {_friendlySides findIf {!(_x isEqualType sideUnknown) || {_x isEqualTo sideUnknown}} < 0} && {_issuerSide in _friendlySides}) exitWith {["SAFETY", "FRIENDLY_SIDES_MISSING"] call _deny};

private _trustedTarget = _validation # 2;
private _targetSide = _trustedTarget get "targetSide";
private _targetPos = _trustedTarget get "targetASL";
private _targetRadius = _task get "effectRadiusM";
private _baseSafe = _limits getOrDefault ["friendlySafetyRadiusM", 200];
private _playerSafe = _limits getOrDefault ["playerSafetyRadiusM", 300];
private _exposure = _limits getOrDefault ["exposureSeconds", 45];
private _freshness = _limits getOrDefault ["friendlySnapshotMaxAgeSeconds", 10];
if !(_baseSafe isEqualType 0 && {finite _baseSafe} && {_baseSafe >= 0} && {_playerSafe isEqualType 0} && {finite _playerSafe} && {_playerSafe >= _baseSafe} && {_exposure isEqualType 0} && {finite _exposure} && {_exposure >= 0} && {_freshness isEqualType 0} && {finite _freshness} && {_freshness >= 0}) exitWith {["SAFETY", "SAFETY_POLICY_INVALID"] call _deny};
private _noFireValidation = [_snapshot, _now, _limits] call WA_A3UE_Fires_fnc_validateNoFireZoneSnapshot;
if !(_noFireValidation # 0) exitWith {["SAFETY", _noFireValidation # 1] call _deny};

private _friendlyRows = [];
{
	private _row = _x;
	private _side = _row getOrDefault ["side", sideUnknown];
	private _pos = _row getOrDefault ["positionASL", []];
	private _measuredAt = _row getOrDefault ["measuredAt", -1];
	private _speed = _row getOrDefault ["speedMps", -1];
	private _isAlive = _row getOrDefault ["alive", false];
	private _isPlayer = _row getOrDefault ["isPlayer", false];
	if !(_side isEqualType sideUnknown && {_pos isEqualType []} && {count _pos == 3} && {_pos findIf {!(_x isEqualType 0) || {!finite _x}} < 0} && {_measuredAt isEqualType 0} && {finite _measuredAt} && {_speed isEqualType 0} && {finite _speed} && {_speed >= 0} && {_isAlive isEqualType true} && {_isPlayer isEqualType true}) exitWith {_friendlyRows pushBack [false, "FRIENDLY_ROW_INVALID"]};
	if (_side in _friendlySides && {_isAlive}) then {
		if ((_now - _measuredAt) > _freshness || {_measuredAt > _now + 1}) exitWith {_friendlyRows pushBack [false, "FRIENDLY_DATA_STALE"]};
		private _dx = (_pos # 0) - (_targetPos # 0);
		private _dy = (_pos # 1) - (_targetPos # 1);
		private _distance = sqrt (_dx * _dx + _dy * _dy);
		private _safe = (if (_isPlayer) then {_playerSafe} else {_baseSafe}) + _targetRadius + (_speed * _exposure);
		_friendlyRows pushBack [_distance >= _safe, if (_distance >= _safe) then {"FRIENDLY_CLEAR"} else {"FRIENDLY_DANGER_CLOSE"}, _distance, _safe];
	};
} forEach _friendlies;
if ((_friendlyRows findIf {!(_x # 0)}) >= 0) exitWith {["SAFETY", (_friendlyRows select { !(_x # 0) }) # 0 # 1, _friendlyRows] call _deny};

private _noFireZones = _noFireValidation # 2;
private _insideNoFireZone = _noFireZones findIf {
	private _zone = _x;
	private _side = _zone getOrDefault ["protectedSide", sideUnknown];
	private _center = _zone getOrDefault ["centerASL", []];
	private _radius = _zone getOrDefault ["radiusM", -1];
	if !(_side isEqualType sideUnknown) then {true} else {
		if (_side != sideUnknown && {_side != _issuerSide}) then {false} else {
		if !(_center isEqualType [] && {count _center == 3} && {_center findIf {!(_x isEqualType 0) || {!finite _x}} < 0} && {_radius isEqualType 0} && {finite _radius} && {_radius >= 0}) then {true} else {
			private _dx = (_center # 0) - (_targetPos # 0);
			private _dy = (_center # 1) - (_targetPos # 1);
			sqrt (_dx * _dx + _dy * _dy) <= (_radius + _targetRadius)
		}
		}
	}
};
if (_insideNoFireZone >= 0) exitWith {["SAFETY", "PROTECTED_ZONE"] call _deny};

private _targetKey = _task get "targetId";
private _recent = _snapshot getOrDefault ["recentFireLog", []];
if !(_recent isEqualType [] && {_recent findIf {!(_x isEqualType createHashMap)} < 0}) exitWith {["RATE_LIMIT", "FIRE_LOG_FORMAT"] call _deny};
private _sideLastAt = -1e12;
private _targetShots = 0;
private _sideShots = 0;
private _targetWindow = _limits getOrDefault ["targetWindowSeconds", 300];
private _sideWindow = _limits getOrDefault ["sideWindowSeconds", 300];
private _maxTargetShots = _limits getOrDefault ["maxShotsPerTargetWindow", 12];
private _maxSideShots = _limits getOrDefault ["maxShotsPerSideWindow", 24];
private _minTaskInterval = _limits getOrDefault ["minTaskIntervalSeconds", 20];
if !(_targetWindow isEqualType 0 && {finite _targetWindow} && {_targetWindow > 0} && {_sideWindow isEqualType 0} && {finite _sideWindow} && {_sideWindow > 0} && {_maxTargetShots isEqualType 0} && {_maxTargetShots >= 1} && {_maxSideShots isEqualType 0} && {_maxSideShots >= 1} && {_minTaskInterval isEqualType 0} && {finite _minTaskInterval} && {_minTaskInterval >= 0}) exitWith {["RATE_LIMIT", "RATE_POLICY_INVALID"] call _deny};
{
	private _entry = _x;
	private _at = _entry getOrDefault ["at", -1];
	private _entrySide = _entry getOrDefault ["side", sideUnknown];
	private _entryShots = _entry getOrDefault ["shots", -1];
	if !(_at isEqualType 0 && {finite _at} && {_entrySide isEqualType sideUnknown} && {_entryShots isEqualType 0} && {finite _entryShots} && {_entryShots >= 0}) exitWith {_sideShots = -1};
	if (_entrySide isEqualTo _issuerSide) then {
		_sideLastAt = _sideLastAt max _at;
		if (_now - _at <= _sideWindow) then {_sideShots = _sideShots + _entryShots};
		if ((_entry getOrDefault ["targetId", ""]) isEqualTo _targetKey && {_now - _at <= _targetWindow}) then {_targetShots = _targetShots + _entryShots};
	};
} forEach _recent;
if (_sideShots < 0) exitWith {["RATE_LIMIT", "FIRE_LOG_ROW_INVALID"] call _deny};
if (_now - _sideLastAt < _minTaskInterval) exitWith {["RATE_LIMIT", "SIDE_RATE_LIMIT"] call _deny};
if (_sideShots + (_task get "shots") > _maxSideShots) exitWith {["RATE_LIMIT", "SIDE_BUDGET", [_sideShots]] call _deny};
if (_targetShots + (_task get "shots") > _maxTargetShots) exitWith {["RATE_LIMIT", "TARGET_RATE_LIMIT", [_targetShots]] call _deny};

private _resourceRows = _snapshot getOrDefault ["factionResources", []];
if !(_resourceRows isEqualType [] && {_resourceRows findIf {!(_x isEqualType createHashMap)} < 0}) exitWith {["RESOURCE", "RESOURCE_SNAPSHOT_FORMAT"] call _deny};
private _resourceMatches = _resourceRows select {(_x getOrDefault ["side", sideUnknown]) isEqualTo _issuerSide};
if (count _resourceMatches != 1) exitWith {["RESOURCE", if (_resourceMatches isEqualTo []) then {"FACTION_RESOURCE_MISSING"} else {"FACTION_RESOURCE_AMBIGUOUS"}] call _deny};
private _resource = _resourceMatches # 0;
private _resourceAvailable = _resource getOrDefault ["available", -1];
private _resourceReserved = _resource getOrDefault ["reserved", -1];
private _resourceMeasuredAt = _resource getOrDefault ["measuredAt", -1];
private _resourceFreshness = _limits getOrDefault ["resourceSnapshotMaxAgeSeconds", 10];
private _costMap = _limits getOrDefault ["resourceCostPerShotByFamily", createHashMap];
if !(_resourceAvailable isEqualType 0 && {finite _resourceAvailable} && {_resourceAvailable >= 0} && {_resourceReserved isEqualType 0} && {finite _resourceReserved} && {_resourceReserved >= 0} && {_resourceMeasuredAt isEqualType 0} && {finite _resourceMeasuredAt} && {_resourceFreshness isEqualType 0} && {finite _resourceFreshness} && {_resourceFreshness >= 0} && {_costMap isEqualType createHashMap}) exitWith {["RESOURCE", "FACTION_RESOURCE_INVALID"] call _deny};
if (_resourceReserved > _resourceAvailable) exitWith {["RESOURCE", "RESOURCE_RESERVATIONS_EXCEED_BALANCE", [_resourceAvailable, _resourceReserved]] call _deny};
if (_resourceMeasuredAt > _now + 1 || {_now - _resourceMeasuredAt > _resourceFreshness}) exitWith {["RESOURCE", "FACTION_RESOURCE_STALE"] call _deny};
private _costPerShot = _costMap getOrDefault [_task get "weaponFamily", -1];
if !(_costPerShot isEqualType 0 && {finite _costPerShot} && {_costPerShot >= 0}) exitWith {["RESOURCE", "RESOURCE_COST_POLICY_INVALID"] call _deny};
private _resourceCost = _costPerShot * (_task get "shots");
private _resourceRemaining = _resourceAvailable - _resourceReserved;
if (_resourceRemaining < _resourceCost) exitWith {["RESOURCE", "INSUFFICIENT_FACTION_RESOURCE", [_resourceRemaining, _resourceCost]] call _deny};

private _assetSnapshotMaxAge = _limits getOrDefault ["assetSnapshotMaxAgeSeconds", -1];
if !(_assetSnapshotMaxAge isEqualType 0 && {finite _assetSnapshotMaxAge} && {_assetSnapshotMaxAge > 0} && {_assetSnapshotMaxAge <= 3600}) exitWith {
	["ASSET_SELECT", "ASSET_SNAPSHOT_FRESHNESS_POLICY_INVALID"] call _deny
};

private _reasons = [];
private _candidates = [];
{
	private _assetIndex = _forEachIndex;
	private _asset = _x;
	private _assetId = _asset getOrDefault ["assetId", ""];
	private _assetSide = _asset getOrDefault ["side", sideUnknown];
	private _family = _asset getOrDefault ["weaponFamily", ""];
	if (_assetSide != _issuerSide || {_family != (_task get "weaponFamily")}) then {continue};
	private _reject = "";
	private _assetMeasuredAt = _asset getOrDefault ["measuredAt", -1];
	if !(_assetMeasuredAt isEqualType 0 && {finite _assetMeasuredAt} && {_assetMeasuredAt >= 0}) then {
		_reject = "ASSET_SNAPSHOT_TIME_INVALID";
	} else {
		if (_assetMeasuredAt > _now + 1) then {
			_reject = "ASSET_SNAPSHOT_TIME_FUTURE";
		} else {
			if (_now - _assetMeasuredAt > _assetSnapshotMaxAge) then {_reject = "ASSET_SNAPSHOT_STALE"};
		};
	};
	private _enabled = _asset getOrDefault ["enabled", false];
	private _local = _asset getOrDefault ["local", false];
	private _playerControlled = _asset getOrDefault ["playerControlled", false];
	private _busy = _asset getOrDefault ["busy", false];
	private _ownerId = _asset getOrDefault ["ownerId", -1];
	private _executorOwnerId = _snapshot getOrDefault ["executorOwnerId", -2];
	if !(_assetSide isEqualType sideUnknown && {_family isEqualType ""} && {_assetId isEqualType ""} && {_assetId != ""}) then {_reject = "ASSET_IDENTITY_INVALID"};
	if (_reject isEqualTo "" && {!(_enabled isEqualType true)}) then {_reject = "ASSET_ENABLED_INVALID"};
	if (_reject isEqualTo "" && {!_enabled}) then {_reject = "ASSET_DISABLED"};
	if (_reject isEqualTo "" && {!(_local isEqualType true)}) then {_reject = "ASSET_LOCALITY_INVALID"};
	if (_reject isEqualTo "" && {!_local}) then {_reject = "ASSET_NOT_LOCAL"};
	if (_reject isEqualTo "" && {!(_ownerId isEqualType 0 && {finite _ownerId} && {_executorOwnerId isEqualType 0} && {finite _executorOwnerId})}) then {_reject = "ASSET_OWNER_INVALID"};
	if (_reject isEqualTo "" && {_ownerId != _executorOwnerId}) then {_reject = "ASSET_OWNER_MISMATCH"};
	if (_reject isEqualTo "" && {!(_playerControlled isEqualType true)}) then {_reject = "PLAYER_CONTROL_INVALID"};
	if (_reject isEqualTo "" && {_playerControlled}) then {_reject = "PLAYER_CONTROLLED"};
	if (_reject isEqualTo "" && {!(_busy isEqualType true)}) then {_reject = "ASSET_BUSY_INVALID"};
	if (_reject isEqualTo "" && {_busy}) then {_reject = "ASSET_BUSY"};
	private _reloadingUntil = _asset getOrDefault ["reloadingUntil", 0];
	private _readyAt = _asset getOrDefault ["readyAt", 0];
	if (_reject isEqualTo "" && {!(_reloadingUntil isEqualType 0 && {finite _reloadingUntil})}) then {_reject = "RELOAD_STATE_INVALID"};
	if (_reject isEqualTo "" && {_reloadingUntil > _now}) then {_reject = "RELOADING"};
	if (_reject isEqualTo "" && {!(_readyAt isEqualType 0 && {finite _readyAt})}) then {_reject = "COOLDOWN_STATE_INVALID"};
	if (_reject isEqualTo "" && {_readyAt > _now}) then {_reject = "COOLDOWN"};
private _assetPos = _asset getOrDefault ["positionASL", []];
if (_reject isEqualTo "" && {!(_assetPos isEqualType [] && {count _assetPos == 3} && {_assetPos findIf {!(_x isEqualType 0) || {!finite _x}} < 0})}) then {_reject = "ASSET_POSITION"};
private _distance = -1;
if (_reject isEqualTo "") then {
	private _dx = (_assetPos # 0) - (_targetPos # 0);
	private _dy = (_assetPos # 1) - (_targetPos # 1);
	_distance = sqrt (_dx * _dx + _dy * _dy);
	private _assetMinRange = _asset getOrDefault ["minimumRangeM", -1];
	private _assetMaxRange = _asset getOrDefault ["maximumRangeM", -1];
	private _policyMaxRange = _limits getOrDefault ["maximumRangeM", -1];
	if !(_assetMinRange isEqualType 0 && {finite _assetMinRange} && {_assetMinRange >= 0} && {_assetMaxRange isEqualType 0} && {finite _assetMaxRange} && {_assetMaxRange > _assetMinRange} && {_policyMaxRange isEqualType 0} && {finite _policyMaxRange} && {_policyMaxRange > 0}) then {
		_reject = "RANGE_POLICY_INVALID";
	} else {
		if (_distance < _assetMinRange || {_distance > (_assetMaxRange min _policyMaxRange)}) then {_reject = "OUT_OF_RANGE"};
	};
};
private _ammo = _asset getOrDefault ["ammoByClass", createHashMap];
private _stock = if (_ammo isEqualType createHashMap) then {_ammo getOrDefault [_task get "ammoClass", 0]} else {0};
if (_reject isEqualTo "" && {!(_stock isEqualType 0 && {finite _stock} && {_stock >= 0} && {_stock == floor _stock})}) then {_reject = "AMMO_STATE_INVALID"};
if (_reject isEqualTo "" && {_stock < (_task get "shots")}) then {_reject = "INSUFFICIENT_AMMO"};
if (_reject isEqualTo "") then {
		_candidates pushBack [_distance, _assetId, _assetIndex, _stock];
} else {
	_reasons pushBack createHashMapFromArray [["assetId", _assetId], ["reasonCode", _reject]];
};
} forEach _assets;

if (_candidates isEqualTo []) exitWith {
	private _reason = if (_reasons isEqualTo []) then {"NO_ASSET_FOR_SIDE_AND_FAMILY"} else {"NO_ASSET_READY"};
	["ASSET_SELECT", _reason, _reasons] call _deny
};

_candidates sort true;
private _selected = _candidates # 0;
_selected params ["_distance", "_assetId", "_assetIndex", "_stock"];
private _asset = _assets # _assetIndex;
private _plan = createHashMapFromArray [
	["mode", "DRY_RUN"],
	["wouldFire", true],
	["dispatchAuthorized", false],
	["action", "WOULD_FIRE"],
	["requestId", _requestId],
	["sessionId", _sessionId],
	["weaponFamily", _task get "weaponFamily"],
	["issuerSide", _issuerSide],
	["targetSide", _targetSide],
	["targetASL", +_targetPos],
	["targetId", _task get "targetId"],
	["targetKind", _trustedTarget get "targetKind"],
	["targetConfidence", _trustedTarget get "targetConfidence"],
	["targetObservedAt", _trustedTarget get "targetObservedAt"],
	["intelAgeSeconds", _trustedTarget get "intelAgeSeconds"],
	["effectRadiusM", _targetRadius],
	["assetId", _assetId],
	["ammoClass", _task get "ammoClass"],
	["availableAmmo", _stock],
	["shots", _task get "shots"],
	["factionResourceCost", _resourceCost],
	["factionResourceAvailable", _resourceAvailable],
	["factionResourceReserved", _resourceReserved],
	["factionResourceRemainingAfterPlan", _resourceRemaining - _resourceCost],
	["reservationMade", false],
	["rangeM", _distance],
	["effects", []]
];
[true, "DRY_RUN_ACCEPTED", ["PLAN", "DRY_RUN_ACCEPTED", [["candidateReasons", _reasons]]] call _audit, _plan]
