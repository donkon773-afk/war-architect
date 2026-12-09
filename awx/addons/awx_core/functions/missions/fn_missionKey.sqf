/*
    AWX_fnc_missionKey  (pure; executed by SQF-VM in tests/awx-missions-logic.sqf)
    Identity of a mission target: one active mission per kind and target. A target without a
    marker (a forward base) is identified by its position.

    Arguments: 0 <STRING> kind, 1 <STRING> zone marker ("" for a forward base), 2 <ARRAY> position
    Return: <STRING>
*/
params ["_type", "_marker", "_pos"];
format ["%1|%2", _type, if (_marker == "") then { str _pos } else { _marker }]
