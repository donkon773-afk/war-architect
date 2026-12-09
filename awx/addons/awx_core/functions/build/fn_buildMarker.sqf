/*
    AWX_fnc_buildMarker  (server)
    Creates or updates the map marker of a structure (NATO icon of the player side,
    half transparent while under construction) and stores its name in the site record.

    Arguments: 0 <ARRAY> site record (AWX_buildSites entry)
*/
params ["_site"];
_site params ["_id", "_type", "_pos", "", "_state"];
private _marker = format ["AWX_build_%1", _id];
if !(_marker in allMapMarkers) then { createMarker [_marker, _pos] };
_site set [8, _marker];
private _west = (call AWX_fnc_playerSideValue) == west;
private _icon = (createHashMapFromArray [["fob", "hq"], ["barracks", "inf"], ["lightDepot", "motor_inf"], ["heavyDepot", "armor"], ["hangar", "plane"],
    ["helipad", "air"], ["radar", "uav"], ["airDefense", "antiair"], ["observation", "recon"], ["checkpoint", "installation"]]) getOrDefault [_type, "unknown"];
_marker setMarkerType ((["o_", "b_"] select _west) + _icon);
_marker setMarkerColor (["ColorEAST", "ColorWEST"] select _west);
private _label = [_type] call AWX_fnc_buildLabel;
_marker setMarkerText ([format ["Стройка: %1", _label], _label] select (_state == "done"));
_marker setMarkerAlpha ([0.55, 1] select (_state == "done"));
