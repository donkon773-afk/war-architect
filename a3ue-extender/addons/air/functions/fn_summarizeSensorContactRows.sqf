/*
    Pure, bounded summary of normalized getSensorTargets rows.
    Input shape: [radarRows, samRows], each row [netId, type, relationship, sensors,
    targetClass, targetSideString, distanceASLMetres]. Legacy four- and six-field rows remain accepted.
    Output: [valid, reason, [radarCount, samCount, radarDataLinkCount,
             samDataLinkCount, sharedDataLinkCount, sharedNetIds,
             radarDiagnosticRows, samDiagnosticRows, sharedRangeRows, sharedRangeCount]].
    Diagnostic rows are capped at eight per source; matching range rows are capped at 16.
    Net IDs are retained only for bounded overlap diagnostics; no positions or
    target state are emitted. This does not attribute a shared contact to one
    specific reporting radar when multiple friendly sources are present.
*/
if !(_this isEqualType [] && {count _this == 2}) exitWith {[false, "INVALID_INPUT", []]};
params ["_radarRows", "_samRows"];
if !(_radarRows isEqualType [] && {_samRows isEqualType []}) exitWith {[false, "INVALID_ROWS_TYPE", []]};
if (count _radarRows > 512 || {count _samRows > 512}) exitWith {[false, "TOO_MANY_ROWS", []]};

private _valid = true;
private _reason = "OK";
private _radarIds = [];
private _radarDataLinkIds = [];
private _samDataLinkIds = [];
private _radarDiagnosticRows = [];
private _samDiagnosticRows = [];
private _sharedRangeRows = [];
private _readRows = {
	params ["_rows", "_allIds", "_dataLinkIds", "_diagnosticRows"];
	{
		if !(_x isEqualType [] && {(count _x == 4) || {count _x == 6} || {count _x == 7}}) exitWith {_valid = false; _reason = "ROW_SCHEMA_INVALID"};
		_x params ["_netId", "_type", "_relationship", "_sensors", ["_targetClass", ""], ["_targetSide", ""], ["_distance3D", -1]];
		if !(_netId isEqualType "" && {_type isEqualType ""} && {_relationship isEqualType ""} && {_sensors isEqualType []}) exitWith {_valid = false; _reason = "ROW_FIELD_TYPE_INVALID"};
		if (count _netId > 128 || {count _type > 64} || {count _relationship > 32} || {count _sensors > 16}) exitWith {_valid = false; _reason = "ROW_FIELD_LIMIT_EXCEEDED"};
		if ((_sensors findIf {!(_x isEqualType "") || {count _x > 64}}) >= 0) exitWith {_valid = false; _reason = "SENSOR_NAME_INVALID"};
		if (count _x == 6) then {
			if !(_targetClass isEqualType "" && {_targetSide isEqualType ""}) exitWith {_valid = false; _reason = "DIAGNOSTIC_FIELD_TYPE_INVALID"};
			if (count _targetClass > 128 || {count _targetSide > 32}) exitWith {_valid = false; _reason = "DIAGNOSTIC_FIELD_LIMIT_EXCEEDED"};
		};
		if (count _x == 7 && {!(_distance3D isEqualType 0) || {!(_distance3D >= 0 && {_distance3D <= 1000000})}}) exitWith {_valid = false; _reason = "DISTANCE_FIELD_INVALID"};
		if !(_netId isEqualTo "") then {
			_allIds pushBackUnique _netId;
			if ("datalink" in _sensors) then {_dataLinkIds pushBackUnique _netId};
			if (count _x >= 6 && {count _diagnosticRows < 8}) then {
				private _diagnosticRow = [_netId, _type, _relationship, _sensors, _targetClass, _targetSide];
				if (count _x == 7) then {_diagnosticRow pushBack _distance3D};
				_diagnosticRows pushBack _diagnosticRow;
			};
		};
	} forEach _rows;
};
[_radarRows, _radarIds, _radarDataLinkIds, _radarDiagnosticRows] call _readRows;
if (!_valid) exitWith {[false, _reason, []]};
private _samIds = [];
[_samRows, _samIds, _samDataLinkIds, _samDiagnosticRows] call _readRows;
if (!_valid) exitWith {[false, _reason, []]};

private _sharedIds = _radarIds select {_x in _samDataLinkIds};
_sharedIds sort true;
if (count _sharedIds > 16) then {_sharedIds resize 16};
{
	private _netId = _x;
	private _radarDistance = 1000001;
	private _samDistance = 1000001;
	{
		if (_x isEqualType [] && {count _x == 7} && {(_x select 0) isEqualTo _netId}) then {
			_radarDistance = _radarDistance min (_x select 6);
		};
	} forEach _radarRows;
	{
		if (_x isEqualType [] && {count _x == 7} && {(_x select 0) isEqualTo _netId} && {"datalink" in (_x select 3)}) then {
			_samDistance = _samDistance min (_x select 6);
		};
	} forEach _samRows;
	if (_radarDistance <= 1000000 && {_samDistance <= 1000000}) then {
		_sharedRangeRows pushBack [_netId, _radarDistance, _samDistance];
	};
} forEach _sharedIds;
[true, "OK", [count _radarIds, count _samIds, count _radarDataLinkIds, count _samDataLinkIds, count (_radarIds select {_x in _samDataLinkIds}), _sharedIds, _radarDiagnosticRows, _samDiagnosticRows, _sharedRangeRows, count _sharedRangeRows]]
