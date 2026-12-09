/*
    AWX_fnc_cmdRegister  (server)
    Hands a rebel AI squad to the three-tier command: Jev-Luna Commander (Luna plans per side,
    Jev picks the squad action; Overlord sits above them). The squad is not ordered by
    AWX_fnc_rebelAILoop any more.

    Arguments: 0 <GROUP>
    Return: <BOOL> true when registered
*/
params [["_group", grpNull, [grpNull]]];
if (!isServer || {isNull _group} || {isNil "JLC_fnc_registerGroup"}) exitWith { false };
[_group, "INFANTRY"] call JLC_fnc_registerGroup;
_group setVariable ["AWX_cmd", true];
true
