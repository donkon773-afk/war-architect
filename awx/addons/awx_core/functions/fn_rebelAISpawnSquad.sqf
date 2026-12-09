/*
    AWX_fnc_rebelAISpawnSquad  (server, scheduled)
    Recruits one rebel squad without any UI: unit types from the rebel template
    (A3A_faction_reb "groupSquad", fn_compileGroups.sqf:400), cut or repeated to
    RebelAI.squadSize with the squad leader first. Cost = A3U unit prices
    (server getVariable <unitType>, as fn_spawnHCGroup.sqf:34-37) and 1 HR per unit,
    paid through A3A_fnc_resourcesFIA. Spawned with A3A_fnc_spawnGroup
    [position, side, types] (fn_spawnGroup.sqf:4) and initialised with A3A_fnc_FIAinit
    (fn_FIAinit.sqf, also sets "spawner"); no hcSetGroup / hints (fn_spawnHCGroup is UI).

    Arguments: 0: <STRING> rebel marker to spawn at
    Return: <GROUP> grpNull when not affordable
*/
params [["_marker", "Synd_HQ", [""]]];

private _squadSize = (round ([["RebelAI", "squadSize"], 8] call AWX_fnc_cfg)) max 1;
private _base = +(A3A_faction_reb getOrDefault ["groupSquad", []]);
if (_base isEqualTo []) exitWith { ["rebelAI: rebel template has no groupSquad"] call AWX_fnc_log; grpNull };

private _types = [];
while { count _types < _squadSize } do { _types append _base };
_types resize _squadSize;

private _money = 0;
{ _money = _money + (server getVariable [_x, 0]) } forEach _types;
private _hr = count _types;
if ((server getVariable ["hr", 0]) < _hr || {(server getVariable ["resourcesFIA", 0]) < _money}) exitWith { grpNull };

[-_hr, -_money] call A3A_fnc_resourcesFIA;

private _pos = [_marker] call A3A_fnc_findAiSpawnPosition;
if (isNil "_pos" || {!(_pos isEqualType [])} || {count _pos < 2}) then { _pos = getMarkerPos _marker };
private _group = [_pos, teamPlayer, _types] call A3A_fnc_spawnGroup;
{ [_x] call A3A_fnc_FIAinit } forEach units _group;
_group setVariable ["AWX_rebelAI", true, true];
_group setGroupIdGlobal [format ["AWX-%1", round (random 9000) + 1000]];
_group setBehaviourStrong "AWARE";
_group setCombatMode "RED";

["rebelAI: squad %1 (%2 units, %3 HR, %4 money) at %5", groupId _group, count units _group, _hr, _money, _marker] call AWX_fnc_log;
_group
