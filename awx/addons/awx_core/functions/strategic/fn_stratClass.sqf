/*
    AWX_fnc_stratClass
    First vehicle class of a scenario list that exists in the loaded mods.

    Arguments: 0: <ARRAY> class names in order of preference
    Return: <STRING> class name, "" when none is loaded
*/
params [["_list", [], [[]]]];
private _found = "";
{
    if (_x isEqualType "" && {isClass (configFile >> "CfgVehicles" >> _x)} && {getNumber (configFile >> "CfgVehicles" >> _x >> "scope") >= 1}) exitWith { _found = _x };
} forEach _list;
_found
