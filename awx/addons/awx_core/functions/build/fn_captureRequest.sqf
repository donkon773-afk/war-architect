/*
    AWX_fnc_captureRequest  (server; remoteExecCall from AWX_fnc_buildCaptureDo)
    Flag capture of a zone by a player of the scenario side, the A3U rules of
    fn_mrkWIN.sqf re-checked on the server: the player is at the zone, counts in the
    extended capture area (A3A_fnc_zoneCountUnits with A3A_diameterExtendedCaptureArea,
    hostile sides only, allies ignored) pass AWX_fnc_captureGate, then the zone changes
    owner through A3A_fnc_markerChange like any A3U capture.

    Arguments: 0 <STRING> zone marker, 1 <OBJECT> player
*/
params [["_marker", "", [""]], ["_caller", objNull, [objNull]]];
if (!isServer) exitWith {};
private _reply = { params ["_text"]; if (!isNull _caller) then { ["Захват флага", _text] remoteExecCall ["A3A_fnc_customHint", _caller] } };
if (isNull _caller || {!([_caller] call AWX_fnc_isPlayerFactionUnit)} || {!alive _caller}) exitWith {};
private _zones = [];
{ _zones append (missionNamespace getVariable [_x, []]) } forEach ["airportsX", "resourcesX", "factories", "outposts", "seaports", "milbases"];
if !(_marker in _zones) exitWith {};
private _radius = 60 max ((selectMax getMarkerSize _marker) * 1.2);
if ((_caller distance2D getMarkerPos _marker) > _radius) exitWith { ["Отказ: вы вне зоны."] call _reply };

private _side = call AWX_fnc_playerSideValue;
private _counts = [_marker, missionNamespace getVariable ["A3A_diameterExtendedCaptureArea", 0]] call A3A_fnc_zoneCountUnits;
private _friendly = _counts getOrDefault [_side, 0];
private _enemy = 0;
{ if (_x != _side && {_x != civilian} && {(_side getFriend _x) < 0.6}) then { _enemy = _enemy + (_counts getOrDefault [_x, 0]) } } forEach [teamPlayer, Occupants, Invaders];
private _big = _marker in ((missionNamespace getVariable ["airportsX", []]) + (missionNamespace getVariable ["milbases", []]));
private _gate = [(sidesX getVariable [_marker, sideUnknown]) == _side, false, _big, missionNamespace getVariable ["tierWar", 1], _friendly max 1, _enemy] call AWX_fnc_captureGate;
if !(_gate select 0) exitWith { [format ["Отказ: %1.", [_gate select 1] call AWX_fnc_buildReason]] call _reply };

[_side, _marker] remoteExec ["A3A_fnc_markerChange", 2];
private _name = markerText ("Dum" + _marker);
if (_name == "") then { _name = _marker };
["build: %1 captured %2 for %3 (friendly %4, hostile %5)", name _caller, _marker, _side, _friendly, _enemy] call AWX_fnc_log;
["Захват флага", format ["Зона «%1» захвачена для своей стороны.", _name]] remoteExecCall ["A3A_fnc_customHint", _side];
