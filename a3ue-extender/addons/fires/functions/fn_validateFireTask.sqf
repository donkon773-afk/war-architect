/*
    Pure validation for a typed indirect-fire request.
    Reads only caller-supplied SQF hash maps/arrays; no engine objects, globals,
    A3U functions, remote execution, file I/O, ammo or mission mutation.

    Params:
      0 HASHMAP task
      1 HASHMAP trusted snapshot/policy (read-only)
    Returns:
      [BOOL valid, STRING reasonCode, HASHMAP auditRecord]
*/
params [
	["_task", createHashMap, [createHashMap]],
	["_snapshot", createHashMap, [createHashMap]]
];

private _requestId = _task getOrDefault ["requestId", ""];
private _sessionId = _task getOrDefault ["sessionId", ""];
private _now = _snapshot getOrDefault ["now", -1];
private _result = {
	params ["_valid", "_reason"];
	[
		_valid,
		_reason,
		createHashMapFromArray [
			["phase", "VALIDATE"],
			["requestId", _requestId],
			["sessionId", _sessionId],
			["at", _now],
			["reasonCode", _reason]
		]
	]
};

private _required = [
	"schemaVersion", "requestId", "sessionId", "missionEpoch", "issuerSide",
	"targetId", "weaponFamily", "ammoClass",
	"shots", "effectRadiusM", "issuedAt", "expiresAt", "authority", "roe"
];
if ((_required findIf {isNil {_task get _x}}) >= 0) exitWith {[false, "TASK_FIELD_MISSING"] call _result};

private _allowed = _required;
if ((keys _task) findIf {!(_x in _allowed)} >= 0) exitWith {[false, "TASK_FIELD_UNKNOWN"] call _result};
if ((_task get "schemaVersion") isNotEqualTo 1) exitWith {[false, "SCHEMA_VERSION"] call _result};
if !(_requestId isEqualType "" && {_requestId != ""} && {count _requestId <= 80} && {_requestId find " " < 0}) exitWith {[false, "REQUEST_ID"] call _result};
if !(_sessionId isEqualType "" && {_sessionId != ""} && {count _sessionId <= 80}) exitWith {[false, "SESSION_ID"] call _result};
if (_sessionId != (_snapshot getOrDefault ["sessionId", ""])) exitWith {[false, "SESSION_MISMATCH"] call _result};
private _missionEpoch = _task get "missionEpoch";
private _snapshotEpoch = _snapshot getOrDefault ["missionEpoch", ""];
if !(_missionEpoch isEqualType "" && {_missionEpoch != ""} && {count _missionEpoch <= 80} && {_snapshotEpoch isEqualType ""} && {_snapshotEpoch != ""}) exitWith {[false, "MISSION_EPOCH"] call _result};
if (_missionEpoch isNotEqualTo _snapshotEpoch) exitWith {[false, "EPOCH_MISMATCH"] call _result};
private _journalRecovered = _snapshot getOrDefault ["journalRecovered", false];
if !(_journalRecovered isEqualType true && {_journalRecovered}) exitWith {[false, "JOURNAL_NOT_RECOVERED"] call _result};
private _authoritative = _snapshot getOrDefault ["authoritativeServer", false];
if !(_authoritative isEqualType true && {_authoritative}) exitWith {[false, "NOT_AUTHORITATIVE"] call _result};

private _issuerSide = _task get "issuerSide";
if !(_issuerSide isEqualType sideUnknown && {_issuerSide in [west, east, resistance]}) exitWith {[false, "SIDE_TYPE"] call _result};

private _family = _task get "weaponFamily";
if !(_family isEqualType "" && {_family in ["ARTILLERY", "CRUISE", "BALLISTIC"]}) exitWith {[false, "WEAPON_FAMILY"] call _result};
private _ammoClass = _task get "ammoClass";
if !(_ammoClass isEqualType "" && {_ammoClass != ""} && {count _ammoClass <= 128}) exitWith {[false, "AMMO_CLASS"] call _result};
private _targetId = _task get "targetId";
if !(_targetId isEqualType "" && {_targetId != ""} && {count _targetId <= 128}) exitWith {[false, "TARGET_ID"] call _result};

private _targetRecords = _snapshot getOrDefault ["targetRecords", []];
if !(_targetRecords isEqualType [] && {_targetRecords findIf {!(_x isEqualType createHashMap)} < 0}) exitWith {[false, "TARGET_SNAPSHOT_FORMAT"] call _result};
private _matches = _targetRecords select {(_x getOrDefault ["recordId", ""]) isEqualTo _targetId};
if (count _matches != 1) exitWith {[false, if (_matches isEqualTo []) then {"TARGET_RECORD_MISSING"} else {"TARGET_RECORD_AMBIGUOUS"}] call _result};
private _targetRecord = _matches # 0;
private _targetSide = _targetRecord getOrDefault ["side", sideUnknown];
private _targetASL = _targetRecord getOrDefault ["positionASL", []];
private _targetKnown = _targetRecord getOrDefault ["known", false];
private _targetHostile = _targetRecord getOrDefault ["hostile", false];
private _confidence = _targetRecord getOrDefault ["confidence", -1];
private _observedAt = _targetRecord getOrDefault ["observedAt", -1];
private _targetKind = _targetRecord getOrDefault ["kind", ""];
if !(_targetSide isEqualType sideUnknown && {_targetSide in [west, east, resistance]} && {_targetSide != _issuerSide}) exitWith {[false, "TARGET_SIDE_INVALID"] call _result};
if !(_targetASL isEqualType [] && {count _targetASL == 3} && {_targetASL findIf {!(_x isEqualType 0) || {!finite _x}} < 0}) exitWith {[false, "TARGET_POSITION_INVALID"] call _result};
if !(_targetKnown isEqualType true && {_targetHostile isEqualType true} && {_confidence isEqualType 0} && {finite _confidence} && {_confidence >= 0} && {_confidence <= 1} && {_observedAt isEqualType 0} && {finite _observedAt} && {_observedAt >= 0} && {_targetKind in ["CONTACT", "DESIGNATED_AREA"]}) exitWith {[false, "TARGET_RECORD_INVALID"] call _result};

private _limits = _snapshot getOrDefault ["limits", createHashMap];
if !(_limits isEqualType createHashMap && {count _limits > 0}) exitWith {[false, "POLICY_MISSING"] call _result};
private _policyKeys = ["maxEffectRadiusM", "maxShotsPerTask", "maxFutureSkewSeconds", "maxTaskLifetimeSeconds", "minTargetConfidence", "maxIntelAgeSeconds", "allowPlayerDesignatedArea", "allowedAmmoByFamily"];
if ((_policyKeys findIf {isNil {_limits get _x}}) >= 0) exitWith {[false, "POLICY_FIELD_MISSING"] call _result};
private _maxFutureSkew = _limits get "maxFutureSkewSeconds";
private _maxLifetime = _limits get "maxTaskLifetimeSeconds";
private _minConfidence = _limits get "minTargetConfidence";
private _maxIntelAge = _limits get "maxIntelAgeSeconds";
private _allowPlayerArea = _limits get "allowPlayerDesignatedArea";
private _allowedAmmo = _limits get "allowedAmmoByFamily";
if !(_maxFutureSkew isEqualType 0 && {finite _maxFutureSkew} && {_maxFutureSkew >= 0} && {_maxLifetime isEqualType 0} && {finite _maxLifetime} && {_maxLifetime > 0} && {_minConfidence isEqualType 0} && {finite _minConfidence} && {_minConfidence >= 0} && {_minConfidence <= 1} && {_maxIntelAge isEqualType 0} && {finite _maxIntelAge} && {_maxIntelAge >= 0} && {_allowPlayerArea isEqualType true} && {_allowedAmmo isEqualType createHashMap}) exitWith {[false, "POLICY_FIELD_INVALID"] call _result};
private _familyAmmo = _allowedAmmo getOrDefault [_family, []];
if !(_familyAmmo isEqualType [] && {_familyAmmo findIf {!(_x isEqualType "")} < 0}) exitWith {[false, "AMMO_POLICY_MISSING"] call _result};
if !(_ammoClass in _familyAmmo) exitWith {[false, "AMMO_NOT_ALLOWED"] call _result};

private _radius = _task get "effectRadiusM";
private _maxRadius = _limits getOrDefault ["maxEffectRadiusM", -1];
if !(_radius isEqualType 0 && {finite _radius} && {_radius >= 0} && {_maxRadius isEqualType 0} && {_maxRadius > 0} && {_radius <= _maxRadius}) exitWith {[false, "EFFECT_RADIUS"] call _result};

private _shots = _task get "shots";
private _maxShots = _limits getOrDefault ["maxShotsPerTask", 0];
if !(_shots isEqualType 0 && {finite _shots} && {_shots >= 1} && {_shots == floor _shots} && {_maxShots isEqualType 0} && {_maxShots >= 1} && {_shots <= _maxShots}) exitWith {[false, "SHOT_COUNT"] call _result};

private _issuedAt = _task get "issuedAt";
private _expiresAt = _task get "expiresAt";
if !(_now isEqualType 0 && {finite _now} && {_now >= 0} && {_issuedAt isEqualType 0} && {finite _issuedAt} && {_expiresAt isEqualType 0} && {finite _expiresAt} && {_issuedAt <= _now + _maxFutureSkew} && {_expiresAt > _now} && {_expiresAt > _issuedAt} && {(_expiresAt - _issuedAt) <= _maxLifetime}) exitWith {[false, "TASK_TIME"] call _result};

private _authority = _task get "authority";
private _roe = _task get "roe";
if !(_authority isEqualType "" && {_authority in ["AUTONOMY", "PLAYER_ORDER"]}) exitWith {[false, "AUTHORITY"] call _result};
if !(_roe isEqualType "" && {_roe in ["KNOWN_HOSTILE", "DESIGNATED_AREA"]}) exitWith {[false, "ROE"] call _result};
private _intelAge = _now - _observedAt;
if !(_now isEqualType 0 && {finite _now} && {_now >= 0} && {_intelAge >= 0}) exitWith {[false, "TARGET_OBSERVATION_TIME"] call _result};

if (_authority isEqualTo "AUTONOMY" && {_roe != "KNOWN_HOSTILE" || {!_targetKnown} || {!_targetHostile} || {_targetKind != "CONTACT"}}) exitWith {[false, "AUTONOMY_ROE"] call _result};
if (_roe isEqualTo "KNOWN_HOSTILE" && {!_targetKnown || {!_targetHostile} || {_targetKind != "CONTACT"}}) exitWith {[false, "TARGET_NOT_CONFIRMED_HOSTILE"] call _result};
if (_authority isEqualTo "AUTONOMY" && {_confidence < _minConfidence}) exitWith {[false, "TARGET_CONFIDENCE"] call _result};
if (_authority isEqualTo "AUTONOMY" && {_intelAge > _maxIntelAge}) exitWith {[false, "STALE_INTEL"] call _result};
if (_roe isEqualTo "DESIGNATED_AREA" && {_authority != "PLAYER_ORDER" || {!_allowPlayerArea} || {_targetKind != "DESIGNATED_AREA"}}) exitWith {[false, "AREA_ROE_DISABLED"] call _result};

private _seen = _snapshot getOrDefault ["seenRequestIds", []];
if !(_seen isEqualType [] && {_seen findIf {!(_x isEqualType "")} < 0}) exitWith {[false, "JOURNAL_FORMAT"] call _result};
if (_requestId in _seen) exitWith {[false, "DUPLICATE_REQUEST"] call _result};

private _validAudit = [true, "VALID"] call _result;
(_validAudit # 2) set ["targetSide", _targetSide];
(_validAudit # 2) set ["targetASL", +_targetASL];
(_validAudit # 2) set ["targetKind", _targetKind];
(_validAudit # 2) set ["targetConfidence", _confidence];
(_validAudit # 2) set ["targetObservedAt", _observedAt];
(_validAudit # 2) set ["intelAgeSeconds", _intelAge];
[true, "VALID", _validAudit # 2]
