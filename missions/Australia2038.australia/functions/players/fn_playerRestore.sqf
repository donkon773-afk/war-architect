/*
    A38_fnc_playerRestore — client: puts the player where he left the war, or at the Perth base.
    Params: [stored state, service points, clearance, loadout class, local unit, selected origin, QA default origin]
*/
#include "..\..\a38_macros.hpp"
params ["_state", "_points", "_rank", "_class", ["_unit", objNull], ["_origin", ""], ["_autoOrigin", ""]];
if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
if (isNull player || {!local player} || {!isNull _unit && {player != _unit}}) exitWith {};

if (count _state == 4) then {
    player setPosATL (_state select 0);
    player setDir (_state select 1);
    player setUnitLoadout (_state select 2);
} else {
    private _base = getMarkerPos "A38_base";
    private _pos = [_base, 4, 30, 1, 0, 0.5, 0, [], [_base, _base]] call BIS_fnc_findSafePos;
    player setPos [_pos select 0, _pos select 1, 0];
    if (_class != "") then { player setUnitLoadout (configFile >> "CfgVehicles" >> _class); };
};
A38_MY_POINTS = _points;
A38_MY_RANK = _rank;
[player, _origin, _class, false] call A38_fnc_sofApply;
[player] call A38_fnc_sofClient;
if (_origin == "") then {
    [player, _autoOrigin] spawn {
        params ["_unit", "_autoOrigin"];
        private _until = diag_tickTime + 120;
        waitUntil { uiSleep 0.25; !alive _unit || {!isNull findDisplay 46} || {diag_tickTime >= _until} };
        if (!alive _unit || {player != _unit}) exitWith {};
        if (_autoOrigin != "") then { [_unit, _autoOrigin] remoteExecCall ["A38_fnc_sofSelect", 2]; } else { [] call A38_fnc_sofChoose; };
    };
};
