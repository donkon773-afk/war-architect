/*
    AWX_fnc_buildLabel
    Russian name of a structure id (AWX_fnc_buildTypes).

    Arguments: 0 <STRING> structure id
    Return: <STRING>
*/
params [["_type", "", [""]]];
private _types = call AWX_fnc_buildTypes;
private _i = _types findIf { (_x select 0) == _type };
[_type, (_types select _i) select 1] select (_i >= 0)
