/*
    AWX_fnc_zoneType
    Scenario type name of an A3U marker, from the A3U marker arrays.

    Arguments: 0: <STRING> marker
    Return: <STRING> airport | milbase | outpost | seaport | resource | factory |
            control | city | hq | "" (unknown)
*/
params [["_marker", "", [""]]];
call {
    if (_marker == "Synd_HQ") exitWith { "hq" };
    if (!isNil "airportsX" && {_marker in airportsX}) exitWith { "airport" };
    if (!isNil "milbases" && {_marker in milbases}) exitWith { "milbase" };
    if (!isNil "outposts" && {_marker in outposts}) exitWith { "outpost" };
    if (!isNil "seaports" && {_marker in seaports}) exitWith { "seaport" };
    if (!isNil "resourcesX" && {_marker in resourcesX}) exitWith { "resource" };
    if (!isNil "factories" && {_marker in factories}) exitWith { "factory" };
    if (!isNil "controlsX" && {_marker in controlsX}) exitWith { "control" };
    if (!isNil "citiesX" && {_marker in citiesX}) exitWith { "city" };
    ""
}
