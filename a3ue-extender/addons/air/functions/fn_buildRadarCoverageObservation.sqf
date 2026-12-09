/*
    Pure validator for the server-local, on-demand A3U radar/SAM sensor sample.
    It describes native Data Link receipt only; it never claims or creates a
    larger radar/SAM acquisition radius.

    Input: [activePairRecord, normalizedSensorSummary, sampledAtServerTime, ownerId]
    Output: [valid, reason, detachedObservationHashMap]
*/
if !(_this isEqualType [] && {count _this == 4}) exitWith {[false, "INVALID_INPUT", createHashMap]};
params ["_pair", "_summary", "_sampledAt", "_ownerId"];
if !(_pair isEqualType createHashMap) exitWith {[false, "PAIR_RECORD_INVALID", createHashMap]};
if !(_summary isEqualType [] && {count _summary == 10}) exitWith {[false, "SENSOR_SUMMARY_INVALID", createHashMap]};
if !(_sampledAt isEqualType 0 && {_sampledAt >= 0} && {_sampledAt <= 1e12}) exitWith {[false, "SAMPLE_TIME_INVALID", createHashMap]};
if !(_ownerId isEqualType 0 && {_ownerId == 2}) exitWith {[false, "NOT_SERVER_OWNER", createHashMap]};

private _marker = _pair get "marker";
private _side = _pair get "side";
private _radarNetId = _pair get "radarNetId";
private _samNetId = _pair get "samNetId";
if !(_marker isEqualType "" && {_marker != ""} && {count _marker <= 128}) exitWith {[false, "PAIR_MARKER_INVALID", createHashMap]};
if !(_side isEqualType sideUnknown && {_side in [west, east, resistance]}) exitWith {[false, "PAIR_SIDE_INVALID", createHashMap]};
if !(_radarNetId isEqualType "" && {_radarNetId != ""} && {count _radarNetId <= 128}) exitWith {[false, "RADAR_ID_INVALID", createHashMap]};
if !(_samNetId isEqualType "" && {_samNetId != ""} && {count _samNetId <= 128} && {_samNetId != _radarNetId}) exitWith {[false, "SAM_ID_INVALID", createHashMap]};

private _radarCount = _summary#0;
private _samCount = _summary#1;
private _radarDataLinkCount = _summary#2;
private _samDataLinkCount = _summary#3;
private _sharedDataLinkCount = _summary#4;
private _sharedIds = _summary#5;
private _sharedRangeRows = _summary#8;
private _sharedRangeCount = _summary#9;
if !(
	_radarCount isEqualType 0 && {_radarCount >= 0} && {_radarCount <= 512} && {floor _radarCount == _radarCount} &&
	{_samCount isEqualType 0 && {_samCount >= 0} && {_samCount <= 512} && {floor _samCount == _samCount}} &&
	{_radarDataLinkCount isEqualType 0 && {_radarDataLinkCount >= 0} && {_radarDataLinkCount <= 512} && {floor _radarDataLinkCount == _radarDataLinkCount}} &&
	{_samDataLinkCount isEqualType 0 && {_samDataLinkCount >= 0} && {_samDataLinkCount <= 512} && {floor _samDataLinkCount == _samDataLinkCount}} &&
	{_sharedDataLinkCount isEqualType 0 && {_sharedDataLinkCount >= 0} && {_sharedDataLinkCount <= 512} && {floor _sharedDataLinkCount == _sharedDataLinkCount}} &&
	{_sharedIds isEqualType [] && {count _sharedIds <= 16}} &&
	{_sharedRangeRows isEqualType [] && {count _sharedRangeRows <= 16}} &&
	{_sharedRangeCount isEqualType 0 && {_sharedRangeCount == count _sharedRangeRows}}
) exitWith {[false, "SENSOR_SUMMARY_FIELDS_INVALID", createHashMap]};
if (_sharedRangeCount > _radarCount || {_sharedRangeCount > _samCount} || {_sharedRangeCount > _samDataLinkCount} || {_sharedRangeCount > _sharedDataLinkCount}) exitWith {
	[false, "SENSOR_SUMMARY_COUNTS_INCONSISTENT", createHashMap]
};

private _trackIds = [];
private _rowsValid = true;
{
	if !(_x isEqualType [] && {count _x == 3}) then {_rowsValid = false; continue};
	_x params ["_id", "_radarDistance", "_samDistance"];
	if !(
		_id isEqualType "" && {_id != ""} && {count _id <= 128} && {_id in _sharedIds} && {!(_id in _trackIds)} &&
		{_radarDistance isEqualType 0 && {_radarDistance >= 0} && {_radarDistance <= 1000000}} &&
		{_samDistance isEqualType 0 && {_samDistance >= 0} && {_samDistance <= 1000000}}
	) then {
		_rowsValid = false;
	} else {
		_trackIds pushBack _id;
	};
} forEach _sharedRangeRows;
if (!_rowsValid) exitWith {[false, "SHARED_TRACK_ROW_INVALID", createHashMap]};
if ((count _trackIds) != (count _sharedIds)) exitWith {[false, "SHARED_TRACK_SET_MISMATCH", createHashMap]};

private _observation = createHashMapFromArray [
	["schema", "WA_A3UE_RADAR_LINK_OBSERVATION_V1"],
	["pairId", format ["%1|%2", _marker, str _side]],
	["marker", _marker],
	["side", _side],
	["ownerId", 2],
	["radarNetId", _radarNetId],
	["samNetId", _samNetId],
	["sampledAtServerTime", _sampledAt],
	["radarTargetCount", _radarCount],
	["samTargetCount", _samCount],
	["samDataLinkTargetCount", _samDataLinkCount],
	["radarSamOverlapTrackIds", _trackIds],
	["sourceAttribution", "NOT_IDENTIFIABLE_FROM_SIDEWIDE_DATALINK"],
	["nativeRangeEffect", "NONE"]
];
[true, if (_trackIds isEqualTo []) then {"NO_RADAR_SAM_TRACK_OVERLAP"} else {"RADAR_SAM_OVERLAP_NO_SOURCE_ATTRIBUTION"}, _observation]
