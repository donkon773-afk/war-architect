/*
    A38_fnc_sofActRoe — the rule «first we do not fire» on the group of a UA player (client).

    Line GUR, stages 1-2, until S2_ENGAGED: the group holds fire (GREEN). After that it is an ordinary group (YELLOW).
    setCombatMode works where the group is local, so the machine of the group leader sets it.
    The client loop of A38_fnc_sofActClient runs this all the time, it also covers respawn and joining late.
*/
if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
if ((missionNamespace getVariable ["A38_SOF_ORIGIN", ""]) != "UA") exitWith {};
private _public = missionNamespace getVariable ["A38_ACT_PUBLIC", []];
if (count _public < 9) exitWith {};
private _group = group player;
if (isNull _group || {!local _group}) exitWith {};
private _hold = (_public select 6) == "GUR" && {(_public select 0) <= 2} && {!(_public select 8)};
private _mode = ["YELLOW", "GREEN"] select _hold;
if (combatMode _group != _mode) then { _group setCombatMode _mode; };
