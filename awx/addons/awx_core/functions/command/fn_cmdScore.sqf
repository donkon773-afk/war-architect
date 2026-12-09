/*
    AWX_fnc_cmdScore  (pure; executed by SQF-VM in tests/awx-missions-logic.sqf)
    How interesting a zone is for the three-tier command of the rebels (which zones become Jev-Luna
    objectives): value x 1000, minus a tenth of the distance to the nearest rebel position,
    plus 800 for a zone the rebels hold (it has to be defended).

    Arguments: 0 <NUMBER> zone value 1..3, 1 <NUMBER> distance to the nearest rebel zone or HQ (m), 2 <BOOL> held by the rebels
    Return: <NUMBER>
*/
params ["_value", "_distance", "_rebelHeld"];
(_value * 1000) - ((_distance max 0) / 10) + ([0, 800] select _rebelHeld)
