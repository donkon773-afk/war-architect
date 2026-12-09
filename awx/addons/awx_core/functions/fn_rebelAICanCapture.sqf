/*
    AWX_fnc_rebelAICanCapture
    True when RebelAI.enabled = 1 and at least one alive unit of an AWX rebel AI group
    (group variable AWX_rebelAI) is inside the zone (1.2 x marker size).

    Arguments: 0: <STRING> marker
*/
params [["_marker", "", [""]]];
if (([["RebelAI", "enabled"], 0] call AWX_fnc_cfg) != 1) exitWith { false };
private _pos = getMarkerPos _marker;
private _radius = (([_marker] call A3A_fnc_sizeMarker) * 1.2) max 100;
(units teamPlayer) findIf {
    alive _x && {(group _x) getVariable ["AWX_rebelAI", false]} && {_x distance2D _pos <= _radius}
} != -1
