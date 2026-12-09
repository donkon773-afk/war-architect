/*
    AWX_fnc_buildJump  (client; remoteExecCall from AWX_fnc_dropUse)
    Paradrop of the local player over a drop point: a steerable parachute at
    Build.dropAltitude within 30 m of the point.

    Arguments: 0 <ARRAY> drop point position
*/
params [["_pos", [], [[]]]];
if (!hasInterface || {count _pos < 2} || {!alive player}) exitWith {};
private _alt = [["Build", "dropAltitude"], 350] call AWX_fnc_cfg;
private _p = [(_pos select 0) + random 60 - 30, (_pos select 1) + random 60 - 30, _alt];
cutText ["", "BLACK OUT", 0.5];
private _chute = createVehicle ["Steerable_Parachute_F", _p, [], 0, "FLY"];
_chute setPosATL _p;
_chute setDir random 360;
player moveInDriver _chute;
cutText ["", "BLACK IN", 2];
["Точка сброса", format ["Прыжок над квадратом %1.", mapGridPosition _pos]] call A3A_fnc_customHint;
