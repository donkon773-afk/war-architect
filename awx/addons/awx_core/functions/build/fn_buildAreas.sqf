/*
    AWX_fnc_buildAreas  (any machine)
    Build areas of a side: the player base (PlayerFaction.baseMarker) while the side holds
    it, every completed forward base (FOB) and, with Build.zoneBuild = 1, the outposts,
    military bases and airports the side owns.

    Arguments: 0 <SIDE>
    Return: <ARRAY> of [position, radius, kind "base" | "fob" | "zone", marker or site id]
*/
params [["_side", sideUnknown, [sideUnknown]]];
private _radius = [["Build", "areaRadius"], 150] call AWX_fnc_cfg;
private _areas = [];
private _base = [["PlayerFaction", "baseMarker"], ""] call AWX_fnc_cfg;
if (_base != "" && {_base in allMapMarkers} && {(sidesX getVariable [_base, sideUnknown]) == _side}) then {
    _areas pushBack [getMarkerPos _base, _radius max ((selectMax getMarkerSize _base) * 1.2), "base", _base];
};
{
    _x params ["_id", "_type", "_pos", "", "_state", "_key"];
    if (_type == "fob" && {_state == "done"} && {alive _key}) then { _areas pushBack [_pos, _radius, "fob", _id] };
} forEach (missionNamespace getVariable ["AWX_buildPublic", []]);
if (([["Build", "zoneBuild"], 1] call AWX_fnc_cfg) == 1) then {
    private _zones = [];
    { _zones append (missionNamespace getVariable [_x, []]) } forEach ["outposts", "milbases", "airportsX"];
    {
        if (_x != _base && {(sidesX getVariable [_x, sideUnknown]) == _side}) then {
            _areas pushBack [getMarkerPos _x, 80 max ((selectMax getMarkerSize _x) * 1.2), "zone", _x];
        };
    } forEach _zones;
};
_areas
