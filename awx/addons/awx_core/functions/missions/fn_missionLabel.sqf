/*
    AWX_fnc_missionLabel
    Readable name of a zone: its kind and the A3U map name ("Аэродром Dum…"), else the marker.

    Arguments: 0 <STRING> zone marker
    Return: <STRING>
*/
params [["_marker", "", [""]]];
private _kind = "Зона";
{
    _x params ["_var", "_text"];
    if (_marker in (missionNamespace getVariable [_var, []])) exitWith { _kind = _text };
} forEach [["airportsX", "Аэродром"], ["milbases", "Военная база"], ["outposts", "Аванпост"], ["seaports", "Порт"], ["factories", "Завод"], ["resourcesX", "Ресурсный объект"]];
private _name = markerText ("Dum" + _marker);
if (_name == "") then { _name = markerText _marker };
if (_name == "") then { _name = _marker };
format ["%1 %2", _kind, _name]
