/*
    AWX_fnc_doctrine
    Reads one doctrine field (doc section 6) for an enemy side.

    Arguments:
    0: <SIDE> Occupants or Invaders (anything else returns the default)
    1: <STRING> field name, e.g. "attackCost"
    2: <ANY> A3U default, returned when the field is missing
    Return: value
*/
params [["_side", sideUnknown, [sideUnknown]], ["_field", "", [""]], "_default"];
private _class = call {
    if (!isNil "Invaders" && {_side == Invaders}) exitWith { "Invaders" };
    if (!isNil "Occupants" && {_side == Occupants}) exitWith { "Occupants" };
    ""
};
if (_class == "") exitWith { _default };
[["Doctrine", _class, _field], _default] call AWX_fnc_cfg
