/*
    Server-only, on-demand read of the native A3U radar -> SAM Data Link path.
    This is the nearest supported A3U mission hook for Neuroradar: it exposes
    current engine-reported shared tracks to server-side planners without
    changing sensor radius, relaying tracks, assigning targets, or firing.

    Input: [A3A_samMarker STRING, A3U combat SIDE]
    Output: [valid, reason, detached observation]
*/
if (!isServer || {clientOwner != 2}) exitWith {[false, "SERVER_LOCAL_ONLY", createHashMap]};
if (isRemoteExecuted) exitWith {[false, "REMOTE_CALL_FORBIDDEN", createHashMap]};
if !(_this isEqualType [] && {count _this == 2}) exitWith {[false, "INVALID_INPUT", createHashMap]};
params ["_marker", "_side"];
if !(_marker isEqualType "" && {_marker != ""} && {count _marker <= 128}) exitWith {[false, "INVALID_MARKER", createHashMap]};
if !(_side isEqualType sideUnknown && {_side in [west, east, resistance]}) exitWith {[false, "INVALID_SIDE", createHashMap]};

private _locations = missionNamespace getVariable ["WA_A3UE_Air_RadarPairLocations", createHashMap];
private _activePairs = missionNamespace getVariable ["WA_A3UE_Air_RadarPairActive", createHashMap];
private _records = missionNamespace getVariable ["WA_A3UE_Air_RadarPairRecords", createHashMap];
if !(_locations isEqualType createHashMap && {_activePairs isEqualType createHashMap} && {_records isEqualType createHashMap}) exitWith {
	[false, "OBSERVER_STATE_INVALID", createHashMap]
};
if !(_marker in _locations) exitWith {[false, "LOCATION_NOT_ACTIVE", createHashMap]};

private _pairKey = format ["%1|%2", _marker, str _side];
private _pair = _activePairs getOrDefault [_pairKey, createHashMap];
if !(_pair isEqualType createHashMap && {count _pair > 0}) exitWith {[false, "PAIR_NOT_OBSERVED", createHashMap]};
if !((_pair getOrDefault ["marker", ""]) isEqualTo _marker && {(_pair getOrDefault ["side", sideUnknown]) isEqualTo _side}) exitWith {
	[false, "PAIR_IDENTITY_MISMATCH", createHashMap]
};
private _nowTick = diag_tickTime;
private _expiresAtTick = _pair getOrDefault ["expiresAtTick", -1];
if !(_expiresAtTick isEqualType 0 && {_expiresAtTick >= _nowTick}) exitWith {[false, "PAIR_OBSERVATION_EXPIRED", createHashMap]};

private _radarNetId = _pair getOrDefault ["radarNetId", ""];
private _samNetId = _pair getOrDefault ["samNetId", ""];
if !(_radarNetId isEqualType "" && {_radarNetId != ""} && {_samNetId isEqualType ""} && {_samNetId != ""} && {_radarNetId != _samNetId}) exitWith {
	[false, "PAIR_ASSET_ID_INVALID", createHashMap]
};
private _radarRecord = _records getOrDefault [_radarNetId, createHashMap];
private _samRecord = _records getOrDefault [_samNetId, createHashMap];
if !(_radarRecord isEqualType createHashMap && {_samRecord isEqualType createHashMap}) exitWith {[false, "PAIR_ASSET_RECORD_MISSING", createHashMap]};
if !((_radarRecord getOrDefault ["role", ""]) isEqualTo "RADAR" && {(_samRecord getOrDefault ["role", ""]) isEqualTo "SAM"}) exitWith {
	[false, "PAIR_ROLE_MISMATCH", createHashMap]
};
private _radar = _radarRecord getOrDefault ["object", objNull];
private _sam = _samRecord getOrDefault ["object", objNull];
if (isNull _radar || {isNull _sam}) exitWith {[false, "PAIR_OBJECT_MISSING", createHashMap]};
if !(alive _radar && {alive _sam}) exitWith {[false, "PAIR_OBJECT_DEAD", createHashMap]};
if !(local _radar && {local _sam} && {owner _radar == 2} && {owner _sam == 2}) exitWith {
	[false, "PAIR_NOT_SERVER_OWNED", createHashMap]
};
if !(
	(netId _radar) isEqualTo _radarNetId && {(netId _sam) isEqualTo _samNetId} &&
	{(_radar getVariable ["A3A_samMarker", ""]) isEqualTo _marker} &&
	{(_sam getVariable ["A3A_samMarker", ""]) isEqualTo _marker} &&
	{(_radar getVariable ["ownerSide", sideUnknown]) isEqualTo _side} &&
	{(_sam getVariable ["ownerSide", sideUnknown]) isEqualTo _side}
) exitWith {[false, "PAIR_OBJECT_CONTEXT_MISMATCH", createHashMap]};

private _sampleTicks = missionNamespace getVariable ["WA_A3UE_Air_RadarCoverageSampleTicks", createHashMap];
if !(_sampleTicks isEqualType createHashMap) exitWith {[false, "SAMPLE_LEDGER_INVALID", createHashMap]};
private _prunedTicks = [_sampleTicks, _activePairs] call WA_A3UE_Air_fnc_pruneRadarCoverageSampleTicks;
if !(_prunedTicks isEqualType [] && {count _prunedTicks == 3} && {_prunedTicks#0 isEqualType true}) exitWith {
	[false, "SAMPLE_LEDGER_PRUNE_RESULT_INVALID", createHashMap]
};
if !(_prunedTicks#0) exitWith {[false, _prunedTicks#1, createHashMap]};
_sampleTicks = _prunedTicks#2;
missionNamespace setVariable ["WA_A3UE_Air_RadarCoverageSampleTicks", _sampleTicks];
private _lastSampleTick = _sampleTicks getOrDefault [_pairKey, -1];
private _rate = [_nowTick, _lastSampleTick, !(_pairKey in _sampleTicks), count _sampleTicks] call WA_A3UE_Air_fnc_checkRadarCoverageSampleRate;
if !(_rate isEqualType [] && {count _rate == 2} && {_rate#0 isEqualType true} && {_rate#1 isEqualType ""}) exitWith {[false, "SAMPLE_RATE_RESULT_INVALID", createHashMap]};
if !(_rate#0) exitWith {[false, _rate#1, createHashMap]};
_sampleTicks set [_pairKey, _nowTick];
missionNamespace setVariable ["WA_A3UE_Air_RadarCoverageSampleTicks", _sampleTicks];

private _sample = [_radar, _sam] call WA_A3UE_Air_fnc_sampleRadarPairSensors;
if !(_sample isEqualType [] && {count _sample == 3} && {_sample#0 isEqualType true}) exitWith {
	[false, "SENSOR_SAMPLE_RESULT_INVALID", createHashMap]
};
if !(_sample#0) exitWith {[false, format ["SENSOR_SAMPLE_%1", _sample#1], createHashMap]};
[_pair, _sample#2, serverTime, clientOwner] call WA_A3UE_Air_fnc_buildRadarCoverageObservation
