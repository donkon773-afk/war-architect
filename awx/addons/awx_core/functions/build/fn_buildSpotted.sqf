/*
    AWX_fnc_buildSpotted  (client of the player side; remoteExecCall from AWX_fnc_buildLoop)
    Local map markers of the enemies the observation posts see (replaced every report).

    Arguments: 0 <ARRAY> of [position, name]
*/
params [["_list", [], [[]]]];
if (!hasInterface) exitWith {};
{ deleteMarkerLocal _x } forEach (missionNamespace getVariable ["AWX_spotMarkers", []]);
AWX_spotMarkers = [];
{
    _x params ["_pos", "_name"];
    private _m = createMarkerLocal [format ["AWX_spot_%1", _forEachIndex], _pos];
    _m setMarkerTypeLocal "mil_dot";
    _m setMarkerColorLocal "ColorRed";
    _m setMarkerTextLocal format ["ПН: %1", _name];
    AWX_spotMarkers pushBack _m;
} forEach _list;
