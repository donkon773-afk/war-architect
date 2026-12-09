/*
    A38_fnc_macsInit — connects the war to the Multi-Agent Combat Simulator (server).

    Only with the MACS mod loaded and the A38_MACS parameter on; otherwise the mission runs
    exactly as before. The connector:
      - registers every sector as a MACS objective (owners kept in sync by A38_fnc_macsTick);
      - hands the engine groups near the players to the side agents (A38_fnc_macsTick): the
        headquarters and squads of the hostile sides and of the players' allies (WEST);
      - turns campaign directives into the commands' preferred offensives (A38_fnc_macsDirective);
      - carries out the campaign agent's scenario events (A38_fnc_macsEvent);
      - gives NPC conversations their context and permissions (A38_fnc_rpContext, A38_fnc_macsRp).
    Which agent holds which role is set in the MACS control center (rules for mission Australia2038).
*/
#include "..\..\a38_macros.hpp"
A38_MACS_ON = false;
if ((["A38_MACS", 1] call BIS_fnc_getParamValue) != 1) exitWith { ["MACS", "connector off (mission parameter)"] call A38_fnc_log; };
if (isNil "JLC_fnc_addObjective" || {isNil "JLC_storyObjectives"}) exitWith { ["MACS", "connector off: the Multi-Agent Combat Simulator mod is not loaded"] call A38_fnc_log; };

A38_MACS_KEY = { params ["_o"]; if (_o in [0, 1, 2]) then { ["WEST", "EAST", "GUER"] select _o } else { "NONE" } };
A38_MACS_OWNERS = createHashMap;   // sector id -> owner key last given to MACS
A38_MACS_AGGR = createHashMap;     // side index -> aggression floor last given to MACS
A38_MACS_BEAT = "";                // the players' area the scenario beats were written for
A38_MACS_BEAT_AT = -1e6;
A38_MACS_EVENTS = [];              // [type, real time] of scenario events carried out
A38_RP_STORY = [];                 // [side index, sector id, until (real time)]: defectors (DEFECTORS event)
A38_MACS_ORDERS = createHashMap;   // side index -> [phase, priority names, guidance, headline] of the last directive
A38_MACS_REQUESTS = [];            // [minute, player, words]: the last two reports to the supreme command (radio)
if (isNil "A38_LLM_PREF") then { A38_LLM_PREF = [["", 0], ["", 0], ["", 0]]; };

{
    private _value = switch (true) do { case ((_x select S_VALUE) >= 9): {3}; case ((_x select S_VALUE) >= 6): {2}; default {1}; };
    private _key = [_x select S_OWNER] call A38_MACS_KEY;
    [_x select S_ID, _x select S_NAME, _x select S_POS, _key, _value] call JLC_fnc_addObjective;
    A38_MACS_OWNERS set [_x select S_ID, _key];
} forEach A38_SECTORS;

// What the campaign agent may set off (MACS overlordEvents): [type, what it does, needs a side, needs an objective]
missionNamespace setVariable ["JLC_overlordEvents", [
    ["ASSAULT", "The side's nearest ready formations (up to two) attack the objective at once; near the players they arrive quickly", true, true],
    ["REINFORCE", "Fresh men, ammunition and morale for the side's formations standing in an objective the side holds", true, true],
    ["INTEL", "The side learns what stands in the objective (enemy forces there revealed)", true, true],
    ["SABOTAGE", "Saboteurs hit the objective: its supply and infrastructure drop", false, true],
    ["UNREST", "Civil unrest in the objective: the local administration weakens", false, true],
    ["DEFECTORS", "Soldiers of the side near the objective lose heart: for 20 minutes they may surrender when players talk to them", true, true],
    ["NEWS", "Only a news line for the players; nothing else changes", false, false]
]];
missionNamespace setVariable ["JLC_overlordEventBudget", 2];

[missionNamespace, "JLO_directive", { _this call A38_fnc_macsDirective; }] call BIS_fnc_addScriptedEventHandler;
[missionNamespace, "JLO_event", { _this call A38_fnc_macsEvent; }] call BIS_fnc_addScriptedEventHandler;
[missionNamespace, "JLC_rp", { _this call A38_fnc_macsRp; }] call BIS_fnc_addScriptedEventHandler;

A38_MACS_ON = true;
[] call A38_fnc_macsTick;
["MACS", ["connector on: %1 sectors as objectives, %2 scenario event types", count A38_SECTORS, count (missionNamespace getVariable ["JLC_overlordEvents", []])]] call A38_fnc_log;
