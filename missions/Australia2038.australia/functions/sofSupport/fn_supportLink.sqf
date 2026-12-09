/*
    A38_fnc_supportLink — can this player reach headquarters (server)?

    A radio or the spectrum analyser in hand is required. The signal comes from a live NATO relay, from a
    COMMS site within 8 km, or through the group's radio operator within 60 m, whose relay delays the answer.
    Called from A38_fnc_supportTick only: the guard below makes it useless inside a remote-exec call.

    Params: 0 OBJECT player
    Returns: [ok, delayFactor]
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params [["_unit", objNull, [objNull]]];
if (isNull _unit || {!alive _unit}) exitWith { [false, 1] };

([_unit] call A38_fnc_sofRadioKit) params ["_radio", "_spectrum"];
if (!_radio && {!_spectrum}) exitWith { [false, 1] };

private _relay = (A38_RADIO_PUBLIC findIf {
    (_x select 4) == SIDE_W && {_unit distance2D (_x select 3) < (_x select 2)}
}) >= 0;
if (_relay) exitWith { [true, 1] };
private _site = ((missionNamespace getVariable ["A38_BUILT_PUBLIC", []]) findIf {
    (_x select 1) == "COMMS" && {_unit distance2D (_x select 2) < 8000}
}) >= 0;
if (_site) exitWith { [true, 1] };

private _operator = ((units group _unit) findIf {
    _x != _unit && {alive _x} && {(_x getVariable ["A38_sofRole", ""]) == "Радист"} && {_x distance _unit < 60}
}) >= 0;
[_operator, [1, 1.4] select _operator]
