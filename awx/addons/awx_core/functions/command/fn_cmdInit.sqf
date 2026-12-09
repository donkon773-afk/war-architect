/*
    AWX_fnc_cmdInit  (server; from AWX_fnc_serverStart, player-as-faction only)
    Three-tier command of the rebel AI (CfgWarArchitectAWX >> ThreeTier, doc section 5g), on top of
    the mod Jev-Luna Commander in STORY mode (CfgJevLuna, written by the generator):

      3  Overlord  Claude, once per ~10 min: phase of the war, priorities, what to avoid
      2  Luna      once per ~2 min: plan of the rebel side with the directive from above
      1  Jev       every ~20 s: action of each squad (attack, advance, recon, defend, ...)

    Without the mod the rebel AI keeps working by the AWX rules (AWX_fnc_rebelAILoop). With it,
    AWX_cmdActive = true: new rebel squads are registered with Jev-Luna (AWX_fnc_cmdRegister),
    the objectives follow the map (AWX_fnc_cmdObjectives) and a story beat gives Luna the
    insurgents' situation. Strategy, tactic and directive events are logged as "cmd:" lines.
*/
if (!isServer) exitWith {};
if (!isNil "AWX_cmdInitDone") exitWith {};
AWX_cmdInitDone = true;
AWX_cmdActive = false;
if (([["ThreeTier", "enabled"], 0] call AWX_fnc_cfg) != 1) exitWith {};
if ((call AWX_fnc_playerSideValue) == teamPlayer) exitWith {};
if (isNil "JLC_fnc_registerGroup" || {isNil "JLC_fnc_addObjective"} || {isNil "JLC_fnc_setStoryBeat"}) exitWith {
    ["cmd: Jev-Luna Commander is not loaded, the rebel AI works by the AWX rules"] call AWX_fnc_log;
};
AWX_cmdActive = true;
publicVariable "AWX_cmdActive";
AWX_cmdStats = createHashMap;

["insurgency",
    "Вы — повстанцы Antistasi против двух армий: оккупантов и захватчиков. Сил мало: не идите в лоб на превосходящего врага, бейте слабые гарнизоны, держите захваченные зоны и не оставляйте их пустыми. Разведка перед атакой.",
    ["Разведка перед штурмом", "Аэродромы и военные базы — только при явном перевесе", "Захваченные зоны не оставлять без прикрытия"],
    [], [], "", resistance] call JLC_fnc_setStoryBeat;

[missionNamespace, "JLC_strategy", {
    params ["_side", "_posture", "_objectiveId", "_roe", "_purchase", "_assignments", "_summary", "_radio", "_source"];
    private _key = [_side] call JLC_fnc_sideKey;
    AWX_cmdStats set ["strategy", (AWX_cmdStats getOrDefault ["strategy", 0]) + 1];
    ["cmd: Luna %1 posture=%2 objective=%3 roe=%4 source=%5 | %6", _key, _posture, _objectiveId, _roe, _source, _summary select [0, 160]] call AWX_fnc_log;
}] call BIS_fnc_addScriptedEventHandler;

[missionNamespace, "JLC_tactic", {
    params ["_group", "_action", "_pos", "_roe", "_behaviour", "_speed", "_confidence", "_source"];
    AWX_cmdStats set [_source, (AWX_cmdStats getOrDefault [_source, 0]) + 1];
    ["cmd: Jev %1 action=%2 roe=%3 behaviour=%4 confidence=%5 source=%6", groupId _group, _action, _roe, _behaviour, _confidence, _source] call AWX_fnc_log;
}] call BIS_fnc_addScriptedEventHandler;

[missionNamespace, "JLO_directive", {
    params ["_side", "_id", "_phase", "_priority", "_avoid", "_aggression", "_reserve", "_guidance", "_headline", "_source"];
    AWX_cmdStats set ["overlord", (AWX_cmdStats getOrDefault ["overlord", 0]) + 1];
    ["cmd: Overlord %1 phase=%2 priority=%3 avoid=%4 aggression=%5 source=%6 | %7", [_side] call JLC_fnc_sideKey, _phase, _priority, _avoid, _aggression, _source, _headline select [0, 160]] call AWX_fnc_log;
}] call BIS_fnc_addScriptedEventHandler;

[] spawn AWX_fnc_cmdObjectives;
[] spawn {
    private _until = diag_tickTime + 180;
    waitUntil { sleep 2; (missionNamespace getVariable ["JLC_ready", false]) || {diag_tickTime > _until} };
    if (missionNamespace getVariable ["JLC_ready", false]) then {
        ["cmd: Jev-Luna is ready (mode %1); Overlord %2", missionNamespace getVariable ["JLC_mode", "?"], ["off", "on"] select (!isNil "JLO_fnc_requestNow" && {([["ThreeTier", "overlord"], 0] call AWX_fnc_cfg) == 1})] call AWX_fnc_log;
    } else {
        ["cmd: Jev-Luna did not start within 3 min (INIDBI2 loaded? CfgJevLuna enabled?); the rebel squads stay without orders"] call AWX_fnc_log;
    };
};
["cmd: three-tier command on, rebel squads go to Jev-Luna, max %1 objectives", [["ThreeTier", "maxObjectives"], 18] call AWX_fnc_cfg] call AWX_fnc_log;
