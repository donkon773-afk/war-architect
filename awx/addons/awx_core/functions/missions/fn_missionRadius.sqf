/*
    AWX_fnc_missionRadius
    Working radius of a mission: recon - Missions.reconRadius, hunt - 700 m plus the zone size,
    delivery - Missions.deliveryRadius, capture - 0.

    Arguments: 0 <STRING> kind, 1 <STRING> zone marker
    Return: <NUMBER> metres
*/
params [["_type", "", [""]], ["_marker", "", [""]]];
call {
    if (_type == "recon") exitWith { [["Missions", "reconRadius"], 250] call AWX_fnc_cfg };
    if (_type == "hunt") exitWith { 700 + (if (_marker != "" && {_marker in allMapMarkers}) then { (selectMax (markerSize _marker)) min 400 } else { 0 }) };
    if (_type == "delivery") exitWith { [["Missions", "deliveryRadius"], 40] call AWX_fnc_cfg };
    0
}
