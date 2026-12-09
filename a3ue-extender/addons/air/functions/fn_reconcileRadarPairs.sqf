/*
    Reconcile owner-local observations of A3U radar/SAM assets.
    Writes only the extender's own missionNamespace diagnostic cache.
    No A3U object, crew, weapon, radar, target, or command state is changed.

    Optional cleanup input: [recordHashMap, cleanupReason].
*/
if (_this isEqualType [] && {count _this == 2} && {(_this select 0) isEqualType createHashMap}) exitWith {
	params ["_record", "_reason"];
	private _logs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairLogCount", 0];
	if !(_logs isEqualType 0 && {finite _logs} && {_logs >= 0}) then {_logs = 0};
	if (_logs < 128) then {
		missionNamespace setVariable ["WA_A3UE_Air_RadarPairLogCount", _logs + 1];
		diag_log format [
			"[WA_A3UE][AIR][RADAR_PAIR] event=OBJECT_CLEANUP reason=%1 owner=%2 netId=%3 class=%4 marker=%5 side=%6 expiresAtTick=%7 machineOwner=%8",
			_reason,
			_record getOrDefault ["owner", -1],
			_record getOrDefault ["netId", ""],
			_record getOrDefault ["class", ""],
			_record getOrDefault ["marker", ""],
			_record getOrDefault ["sideName", "unknown"],
			_record getOrDefault ["expiresAtTick", -1],
			clientOwner
		];
	};
	true
};

if !(isServer || {!hasInterface}) exitWith {false};
private _locations = missionNamespace getVariable ["WA_A3UE_Air_RadarPairLocations", createHashMap];
private _candidates = missionNamespace getVariable ["WA_A3UE_Air_RadarPairCandidates", createHashMap];
private _previous = missionNamespace getVariable ["WA_A3UE_Air_RadarPairRecords", createHashMap];
private _previousPairs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairActive", createHashMap];
if !(_candidates isEqualType createHashMap && {_locations isEqualType createHashMap} && {_previous isEqualType createHashMap} && {_previousPairs isEqualType createHashMap}) exitWith {false};

private _current = createHashMap;
private _groups = createHashMap;
private _now = diag_tickTime;
private _candidateTtlSeconds = 30;
private _occupantsSide = missionNamespace getVariable ["Occupants", west];
private _invadersSide = missionNamespace getVariable ["Invaders", east];
private _expireIfStale = {
	params ["_candidateId", "_candidateOwner", "_candidateClass", "_candidateObservedAt", "_cleanupReason"];
	if (_now - _candidateObservedAt <= _candidateTtlSeconds) exitWith {false};
	_candidates deleteAt _candidateId;
	private _logs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairLogCount", 0];
	if !(_logs isEqualType 0 && {finite _logs} && {_logs >= 0}) then {_logs = 0};
	if (_logs < 128) then {
		missionNamespace setVariable ["WA_A3UE_Air_RadarPairLogCount", _logs + 1];
		diag_log format ["[WA_A3UE][AIR][RADAR_PAIR] event=CANDIDATE_CLEANUP reason=%1 owner=%2 netId=%3 class=%4 observedAtTick=%5 machineOwner=%6", _cleanupReason, _candidateOwner, _candidateId, _candidateClass, _candidateObservedAt, clientOwner];
	};
	true
};

private _candidateKeys = keys _candidates;
{
	private _id = _x;
	private _candidate = _candidates get _id;
	if !(_candidate isEqualType [] && {count _candidate == 5} && {(_candidate#0) isEqualType objNull} && {(_candidate#1) isEqualType sideUnknown} && {(_candidate#2) isEqualType ""} && {(_candidate#3) isEqualType 0} && {(_candidate#4) isEqualType 0}) then {
		_candidates deleteAt _id;
		continue;
	};
	_candidate params ["_vehicle", "_eventSide", "_eventClass", "_eventOwner", "_observedAt"];
	if !(finite _observedAt && {_observedAt >= 0} && {_observedAt <= _now}) then {
		_candidates deleteAt _id;
		private _logs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairLogCount", 0];
		if !(_logs isEqualType 0 && {finite _logs} && {_logs >= 0}) then {_logs = 0};
		if (_logs < 128) then {
			missionNamespace setVariable ["WA_A3UE_Air_RadarPairLogCount", _logs + 1];
			diag_log format ["[WA_A3UE][AIR][RADAR_PAIR] event=CANDIDATE_CLEANUP reason=INVALID_TIMESTAMP owner=%1 netId=%2 class=%3 observedAtTick=%4 machineOwner=%5", _eventOwner, _id, _eventClass, _observedAt, clientOwner];
		};
		continue;
	};
	if (isNull _vehicle || {!alive _vehicle} || {!local _vehicle} || {owner _vehicle != clientOwner} || {_eventOwner != clientOwner}) then {
		_candidates deleteAt _id;
		continue;
	};
	if (netId _vehicle != _id || {typeOf _vehicle != _eventClass}) then {
		_candidates deleteAt _id;
		continue;
	};
	private _side = _vehicle getVariable ["ownerSide", sideUnknown];
	if (_side != _eventSide) then {_candidates deleteAt _id; continue};
	private _faction = switch (_side) do {
		case _occupantsSide: {missionNamespace getVariable ["A3A_faction_occ", createHashMap]};
		case _invadersSide: {missionNamespace getVariable ["A3A_faction_inv", createHashMap]};
		default {createHashMap};
	};
	if !(_faction isEqualType createHashMap) then {
		[_id, _eventOwner, _eventClass, _observedAt, "FACTION_MAP_UNRESOLVED_TTL"] call _expireIfStale;
		continue;
	};
	private _radarResult = [(_faction getOrDefault ["vehicleRadar", ""])] call WA_A3UE_Air_fnc_getRadarTemplateClasses;
	private _samResult = [(_faction getOrDefault ["vehicleSam", ""])] call WA_A3UE_Air_fnc_getRadarTemplateClasses;
	if !((_radarResult select 0) && {_samResult select 0}) then {
		[_id, _eventOwner, _eventClass, _observedAt, "TEMPLATE_ROLE_UNRESOLVED_TTL"] call _expireIfStale;
		continue;
	};
	private _class = typeOf _vehicle;
	private _roleResult = [_class, _radarResult select 1, _samResult select 1] call WA_A3UE_Air_fnc_resolveRadarTemplateRole;
	if !(_roleResult isEqualType [] && {count _roleResult == 3} && {_roleResult#0}) then {
		private _roleReason = if (_roleResult isEqualType [] && {count _roleResult > 2}) then {_roleResult#2} else {"TEMPLATE_ROLE_INVALID"};
		[_id, _eventOwner, _eventClass, _observedAt, _roleReason] call _expireIfStale;
		continue;
	};
	private _role = _roleResult select 1;
	private _roleReason = _roleResult select 2;
	private _isRadar = _role isEqualTo "RADAR";
	private _isSam = _role isEqualTo "SAM";
	private _marker = _vehicle getVariable ["A3A_samMarker", ""];
	private _locationActive = _marker isEqualType "" && {_marker isNotEqualTo ""} && {_marker in _locations};
	if (_locationActive) then {
		// Active candidates are refreshed every pass. Only unresolved candidates
		// use the 30-second discovery TTL.
		_observedAt = _now;
		_candidates set [_id, [_vehicle, _eventSide, _eventClass, _eventOwner, _observedAt]];
	} else {
		[_id, _eventOwner, _eventClass, _observedAt, "UNRESOLVED_LOCATION_TTL"] call _expireIfStale;
		continue;
	};
	if !(_id in _previous) then {if (count _current >= 256) then {continue}};
	private _owner = owner _vehicle;
	private _expiresAt = _now + 12;
	private _record = createHashMapFromArray [
		["object", _vehicle], ["role", _role], ["owner", _owner],
		["netId", _id], ["class", _class], ["marker", _marker],
		["side", _side], ["sideName", str _side], ["lastSeenTick", _now],
		["expiresAtTick", _expiresAt]
	];
	_current set [_id, _record];

	private _pairKey = format ["%1|%2", _marker, str _side];
	private _pair = _groups getOrDefault [_pairKey, createHashMapFromArray [["marker", _marker], ["side", _side], ["radarIds", []], ["samIds", []]]];
	if (_isRadar) then {_pair set ["radarIds", (_pair get "radarIds") + [_id]]} else {_pair set ["samIds", (_pair get "samIds") + [_id]]};
	_groups set [_pairKey, _pair];

	private _old = _previous getOrDefault [_id, createHashMap];
	if (count _old == 0) then {
		private _logs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairLogCount", 0];
		if !(_logs isEqualType 0 && {finite _logs} && {_logs >= 0}) then {_logs = 0};
		if (_logs < 128) then {
			missionNamespace setVariable ["WA_A3UE_Air_RadarPairLogCount", _logs + 1];
			diag_log format ["[WA_A3UE][AIR][RADAR_PAIR] event=OBJECT_OBSERVED role=%1 roleSource=%2 owner=%3 netId=%4 class=%5 marker=%6 side=%7 expiresAtTick=%8 machineOwner=%9", _role, _roleReason, _owner, _id, _class, _marker, str _side, _expiresAt, clientOwner];
		};
	};
} forEach _candidateKeys;

// Drop prior entries as soon as a lifecycle, locality, identity, or class gate fails.
{
	private _id = _x;
	private _record = _y;
	if !(_id in _current) then {
		private _object = _record getOrDefault ["object", objNull];
		private _reason = "NO_LONGER_IN_ACTIVE_PAIR";
		if (isNull _object) then {_reason = "OBJECT_DELETED"} else {
			if !(alive _object) then {_reason = "OBJECT_DEAD"} else {
				if (!(local _object) || {owner _object != clientOwner}) then {_reason = "LOCALITY_LOST"} else {
					if !((_record getOrDefault ["marker", ""]) in _locations) then {_reason = "LOCATION_INACTIVE"} else {
						if (_now >= (_record getOrDefault ["expiresAtTick", 0])) then {_reason = "OBSERVATION_EXPIRED"};
					};
				};
			};
		};
		[_record, _reason] call WA_A3UE_Air_fnc_reconcileRadarPairs;
	};
} forEach _previous;

private _activePairs = createHashMap;
private _sensorSampleBudget = 8;
{
	private _pairKey = _x;
	private _pair = _y;
	private _radarIds = _pair getOrDefault ["radarIds", []];
	private _samIds = _pair getOrDefault ["samIds", []];
	if (count _radarIds != 1 || {count _samIds != 1}) then {continue};
	private _radar = _current getOrDefault [_radarIds select 0, createHashMap];
	private _sam = _current getOrDefault [_samIds select 0, createHashMap];
	if (count _radar == 0 || {count _sam == 0}) then {continue};
	if ((_radar get "owner") != (_sam get "owner") || {(_radar get "owner") != clientOwner}) then {continue};
	private _oldPair = _previousPairs getOrDefault [_pairKey, createHashMap];
	private _pairChanged = count _oldPair == 0 || {
		(_oldPair getOrDefault ["radarNetId", ""]) != (_radar get "netId") ||
		{(_oldPair getOrDefault ["samNetId", ""]) != (_sam get "netId")}
	};
	private _pairRecord = createHashMapFromArray [
		["marker", _pair get "marker"], ["side", _pair get "side"],
		["radarNetId", _radar get "netId"], ["samNetId", _sam get "netId"],
		["expiresAtTick", (_radar get "expiresAtTick") min (_sam get "expiresAtTick")]
	];
	private _pairSensorLogs = if (_pairChanged) then {0} else {_oldPair getOrDefault ["sensorLogCount", 0]};
	if !(_pairSensorLogs isEqualType 0 && {finite _pairSensorLogs} && {_pairSensorLogs >= 0}) then {_pairSensorLogs = 0};
	private _nextSensorLogTick = if (_pairChanged) then {0} else {_oldPair getOrDefault ["nextSensorLogTick", 0]};
	if !(_nextSensorLogTick isEqualType 0 && {finite _nextSensorLogTick} && {_nextSensorLogTick >= 0}) then {_nextSensorLogTick = 0};
	private _lastLoggedSummary = if (_pairChanged) then {[]} else {_oldPair getOrDefault ["lastLoggedSensorSummary", []]};
	if !(_lastLoggedSummary isEqualType []) then {_lastLoggedSummary = []};
	_pairRecord set ["sensorLogCount", _pairSensorLogs];
	_pairRecord set ["nextSensorLogTick", _nextSensorLogTick];
	_pairRecord set ["lastLoggedSensorSummary", _lastLoggedSummary];
	private _nextSensorSampleTick = _oldPair getOrDefault ["nextSensorSampleTick", 0];
	if (_pairChanged) then {_nextSensorSampleTick = 0};
	if (_sensorSampleBudget > 0 && {_now >= _nextSensorSampleTick}) then {
		_sensorSampleBudget = _sensorSampleBudget - 1;
		private _sensorSample = [_radar get "object", _sam get "object"] call WA_A3UE_Air_fnc_sampleRadarPairSensors;
		_pairRecord set ["nextSensorSampleTick", _now + 20];
		if (_sensorSample select 0) then {
			private _summary = _sensorSample select 2;
			_pairRecord set ["sensorSummary", _summary];
			_pairRecord set ["sensorSummaryTick", _now];
			private _sensorLogs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairSensorLogCount", 0];
			if !(_sensorLogs isEqualType 0 && {finite _sensorLogs} && {_sensorLogs >= 0}) then {_sensorLogs = 0};
			private _logDecision = [_summary, _lastLoggedSummary, _now, _nextSensorLogTick, _pairSensorLogs, _sensorLogs] call WA_A3UE_Air_fnc_shouldLogSensorSummary;
			if (_logDecision select 0) then {
				_pairSensorLogs = _logDecision select 2;
				_nextSensorLogTick = _logDecision select 3;
				_sensorLogs = _logDecision select 4;
				_lastLoggedSummary = _logDecision select 5;
				missionNamespace setVariable ["WA_A3UE_Air_RadarPairSensorLogCount", _sensorLogs];
				_pairRecord set ["sensorLogCount", _pairSensorLogs];
				_pairRecord set ["nextSensorLogTick", _nextSensorLogTick];
				_pairRecord set ["lastLoggedSensorSummary", _lastLoggedSummary];
				diag_log format ["[WA_A3UE][AIR][RADAR_PAIR] event=SENSOR_SUMMARY marker=%1 side=%2 radarNetId=%3 samNetId=%4 radarTargets=%5 samTargets=%6 radarDataLinkTargets=%7 samDataLinkTargets=%8 sharedDataLinkTargets=%9 sharedNetIds=%10 sampleTick=%11 machineOwner=%12 radarSource=radar radarContacts=%13 samSource=SAM samContacts=%14 sharedRangeCount=%15 sharedRangeSamples=%16", _pairRecord get "marker", str (_pairRecord get "side"), _radar get "netId", _sam get "netId", _summary select 0, _summary select 1, _summary select 2, _summary select 3, _summary select 4, _summary select 5, _now, clientOwner, _summary select 6, _summary select 7, _summary select 9, _summary select 8];
			};
		} else {
			private _sampleError = _sensorSample select 1;
			_pairRecord set ["sensorError", _sampleError];
			if (!_pairChanged) then {
				private _lastGoodSummary = _oldPair getOrDefault ["sensorSummary", []];
				if (_lastGoodSummary isEqualType [] && {_lastGoodSummary isNotEqualTo []}) then {
					_pairRecord set ["sensorSummary", _lastGoodSummary];
					_pairRecord set ["sensorSummaryTick", _oldPair getOrDefault ["sensorSummaryTick", -1]];
				};
			};
			private _previousError = if (_pairChanged) then {""} else {_oldPair getOrDefault ["sensorError", ""]};
			if !(_sampleError isEqualTo _previousError) then {
				private _sensorLogs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairSensorLogCount", 0];
				if !(_sensorLogs isEqualType 0 && {finite _sensorLogs} && {_sensorLogs >= 0}) then {_sensorLogs = 0};
				if (_sensorLogs < 64) then {
					missionNamespace setVariable ["WA_A3UE_Air_RadarPairSensorLogCount", _sensorLogs + 1];
					diag_log format ["[WA_A3UE][AIR][RADAR_PAIR] event=SENSOR_SAMPLE_REJECTED marker=%1 radarNetId=%2 samNetId=%3 reason=%4 sampleTick=%5 machineOwner=%6", _pairRecord get "marker", _radar get "netId", _sam get "netId", _sampleError, _now, clientOwner];
				};
			};
		};
	} else {
		_pairRecord set ["nextSensorSampleTick", _nextSensorSampleTick];
		if (!_pairChanged) then {
			private _previousSummary = _oldPair getOrDefault ["sensorSummary", []];
			if !(_previousSummary isEqualTo []) then {
				_pairRecord set ["sensorSummary", _previousSummary];
				_pairRecord set ["sensorSummaryTick", _oldPair getOrDefault ["sensorSummaryTick", -1]];
			};
			private _previousError = _oldPair getOrDefault ["sensorError", ""];
			if !(_previousError isEqualTo "") then {_pairRecord set ["sensorError", _previousError]};
		};
	};
	_activePairs set [_pairKey, _pairRecord];
	if (_pairChanged) then {
		private _logs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairLogCount", 0];
		if !(_logs isEqualType 0 && {finite _logs} && {_logs >= 0}) then {_logs = 0};
		if (_logs < 128) then {
			missionNamespace setVariable ["WA_A3UE_Air_RadarPairLogCount", _logs + 1];
			diag_log format ["[WA_A3UE][AIR][RADAR_PAIR] event=PAIR_OBSERVED owner=%1 marker=%2 side=%3 radarNetId=%4 radarClass=%5 samNetId=%6 samClass=%7 expiresAtTick=%8 machineOwner=%9", clientOwner, _pairRecord get "marker", str (_pairRecord get "side"), _radar get "netId", _radar get "class", _sam get "netId", _sam get "class", _pairRecord get "expiresAtTick", clientOwner];
		};
	};
} forEach _groups;

{
	if !(_x in _activePairs) then {
		private _oldPair = _y;
		private _logs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairLogCount", 0];
		if !(_logs isEqualType 0 && {finite _logs} && {_logs >= 0}) then {_logs = 0};
		if (_logs < 128) then {
			missionNamespace setVariable ["WA_A3UE_Air_RadarPairLogCount", _logs + 1];
			diag_log format ["[WA_A3UE][AIR][RADAR_PAIR] event=PAIR_CLEANUP reason=COMPONENT_MISSING_OR_EXPIRED marker=%1 side=%2 owner=%3 expiresAtTick=%4 machineOwner=%5", _oldPair get "marker", str (_oldPair get "side"), clientOwner, _oldPair get "expiresAtTick", clientOwner];
		};
	};
} forEach _previousPairs;

missionNamespace setVariable ["WA_A3UE_Air_RadarPairRecords", _current];
missionNamespace setVariable ["WA_A3UE_Air_RadarPairActive", _activePairs];
missionNamespace setVariable ["WA_A3UE_Air_RadarPairCandidates", _candidates];
true
