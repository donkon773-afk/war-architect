/*
    AWX_fnc_stratCfg
    Reads one field of CfgWarArchitectAWX >> Strategic (doc section 5b).

    Arguments:
    0: <SIDE> Occupants | Invaders (any other side reads only the shared Strategic level)
    1: <STRING> field name, e.g. "visualRange"
    2: <ANY> default; its type selects the reader (see AWX_fnc_cfg)

    Lookup order: Strategic >> <Occupants|Invaders> >> field, Strategic >> field, default.
    Without class Strategic the default is returned.
*/
params [["_side", sideUnknown, [sideUnknown]], ["_field", "", [""]], "_default"];
private _base = missionConfigFile >> "CfgWarArchitectAWX" >> "Strategic";
if !(isClass _base) exitWith { _default };
private _class = call {
    if (!isNil "Invaders" && {_side == Invaders}) exitWith { "Invaders" };
    if (!isNil "Occupants" && {_side == Occupants}) exitWith { "Occupants" };
    ""
};
if (_class != "" && {isClass (_base >> _class)} && {!isNull (_base >> _class >> _field)}) exitWith {
    [[_field], _default, _base >> _class] call AWX_fnc_cfg
};
if (isNull (_base >> _field)) exitWith { _default };
[[_field], _default, _base] call AWX_fnc_cfg
