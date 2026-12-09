/*
    AWX_fnc_isPlayerFactionUnit
    True when the scenario uses playerSide occupants | invaders and the unit's group
    is on that side.

    Arguments: 0: <OBJECT> unit
*/
params [["_unit", objNull, [objNull]]];
if (isNull _unit) exitWith { false };
private _name = toLowerANSI (["playerSide", "rebels"] call AWX_fnc_cfg);
if !(_name in ["occupants", "invaders"]) exitWith { false };
side group _unit == ([_name] call AWX_fnc_sideFromName)
