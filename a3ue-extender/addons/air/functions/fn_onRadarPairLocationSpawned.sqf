/*
    A3U location lifecycle callback. The event identifies a location, not its
    objects; it only scopes later reconciliation or expires that marker's
    locally observed radar/SAM records.
*/
if !(isServer || {!hasInterface}) exitWith {[false, "NOT_SERVER_OR_HC"]};
if !(_this isEqualType [] && {count _this == 3}) exitWith {[false, "INVALID_EVENT_PAYLOAD"]};

_this params ["_marker", "_locationType", "_isSpawning"];
if !(_marker isEqualType "" && {_locationType isEqualType ""} && {_isSpawning isEqualType true}) exitWith {[false, "INVALID_EVENT_TYPES"]};
if (_marker isEqualTo "" || {!(_locationType in ["Milbase", "Airport"])}) exitWith {[false, "UNSUPPORTED_LOCATION"]};

private _locations = missionNamespace getVariable ["WA_A3UE_Air_RadarPairLocations", createHashMap];
if !(_locations isEqualType createHashMap) exitWith {[false, "OBSERVER_STATE_INVALID"]};
private _records = missionNamespace getVariable ["WA_A3UE_Air_RadarPairRecords", createHashMap];
private _pairs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairActive", createHashMap];
private _candidates = missionNamespace getVariable ["WA_A3UE_Air_RadarPairCandidates", createHashMap];
if !(_records isEqualType createHashMap && {_pairs isEqualType createHashMap} && {_candidates isEqualType createHashMap}) exitWith {[false, "OBSERVER_STATE_INVALID"]};

if (_isSpawning) exitWith {
	if !(_marker in _locations) then {
		if (count _locations >= 512) exitWith {[false, "LOCATION_CACHE_LIMIT"]};
	};
	_locations set [_marker, _locationType];
	[true, "LOCATION_TRACKED"]
};

_locations deleteAt _marker;
private _coverageSampleTicks = missionNamespace getVariable ["WA_A3UE_Air_RadarCoverageSampleTicks", createHashMap];
if (_coverageSampleTicks isEqualType createHashMap) then {
	private _sampleKeys = keys _coverageSampleTicks;
	private _pairPrefix = format ["%1|", _marker];
	{
		if (_x isEqualType "" && {count _x >= count _pairPrefix} && {(_x select [0, count _pairPrefix]) isEqualTo _pairPrefix}) then {
			_coverageSampleTicks deleteAt _x
		};
	} forEach _sampleKeys;
	missionNamespace setVariable ["WA_A3UE_Air_RadarCoverageSampleTicks", _coverageSampleTicks];
};
private _candidateKeys = keys _candidates;
{
	private _candidate = _candidates get _x;
	if (_candidate isEqualType [] && {count _candidate == 5} && {(_candidate#0) isEqualType objNull}) then {
		private _vehicle = _candidate#0;
		if (!isNull _vehicle && {(_vehicle getVariable ["A3A_samMarker", ""]) isEqualTo _marker}) then {_candidates deleteAt _x};
	};
} forEach _candidateKeys;
private _removed = 0;
private _recordKeys = keys _records;
{
	private _record = _records get _x;
	if ((_record getOrDefault ["marker", ""]) isEqualTo _marker) then {
		[_record, "LOCATION_DESPAWNED"] call WA_A3UE_Air_fnc_reconcileRadarPairs;
		_records deleteAt _x;
		_removed = _removed + 1;
	};
} forEach _recordKeys;
private _pairKeys = keys _pairs;
{
	private _pairRecord = _pairs get _x;
	if ((_pairRecord getOrDefault ["marker", ""]) isEqualTo _marker) then {
		private _logs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairLogCount", 0];
		if !(_logs isEqualType 0 && {finite _logs} && {_logs >= 0}) then {_logs = 0};
		if (_logs < 128) then {
			missionNamespace setVariable ["WA_A3UE_Air_RadarPairLogCount", _logs + 1];
			diag_log format ["[WA_A3UE][AIR][RADAR_PAIR] event=PAIR_CLEANUP reason=LOCATION_DESPAWNED owner=%1 marker=%2 side=%3 radarNetId=%4 samNetId=%5 expiresAtTick=%6 machineOwner=%7", clientOwner, _marker, str (_pairRecord getOrDefault ["side", sideUnknown]), _pairRecord getOrDefault ["radarNetId", ""], _pairRecord getOrDefault ["samNetId", ""], _pairRecord getOrDefault ["expiresAtTick", -1], clientOwner];
		};
		_pairs deleteAt _x;
	};
} forEach _pairKeys;
missionNamespace setVariable ["WA_A3UE_Air_RadarPairRecords", _records];
missionNamespace setVariable ["WA_A3UE_Air_RadarPairActive", _pairs];
missionNamespace setVariable ["WA_A3UE_Air_RadarPairCandidates", _candidates];
[true, format ["LOCATION_CLEANED_%1", _removed]]
