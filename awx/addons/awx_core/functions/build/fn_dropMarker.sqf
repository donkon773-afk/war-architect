/*
    AWX_fnc_dropMarker  (server)
    Creates or updates the map marker of a temporary drop point.

    Arguments: 0 <ARRAY> drop record [id, pos, expires, jumps left, marker]
*/
params ["_drop"];
_drop params ["_id", "_pos", "_expires", "_uses"];
private _marker = format ["AWX_drop_%1", _id];
if !(_marker in allMapMarkers) then { createMarker [_marker, _pos] };
_drop set [4, _marker];
_marker setMarkerType "mil_end";
_marker setMarkerColor (["ColorEAST", "ColorWEST"] select ((call AWX_fnc_playerSideValue) == west));
_marker setMarkerText format ["Точка сброса %1 · прыжков %2 · %3 мин", _id, _uses, ceil (((_expires - serverTime) max 0) / 60)];
