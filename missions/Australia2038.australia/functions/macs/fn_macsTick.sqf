/*
    A38_fnc_macsTick — keeps MACS in step with the war (server, every 10 s of real time).

      1. sector owners -> MACS objective owners;
      2. engine groups near the players -> MACS (garrisons and logistics stay with the mission;
         a formation under a player's command is left to him);
      3. aggression floor of every side: a side at war with the players (WEST) is aggressive;
         the theatre report for the campaign agent: the whole virtual war in a few lines;
      4. scenario beat of every side: the players' area (sectors within 8 km of a player) is
         the only ground its engine groups are sent to, and the beat says how to fight there.
*/
#include "..\..\a38_macros.hpp"
if (isNil "A38_MACS_ON" || {!A38_MACS_ON}) exitWith {};

// 1. Owners
{
    private _key = [_x select S_OWNER] call A38_MACS_KEY;
    if !((A38_MACS_OWNERS getOrDefault [_x select S_ID, ""]) isEqualTo _key) then {
        [_x select S_ID, _key] call JLC_fnc_setObjectiveOwner;
        A38_MACS_OWNERS set [_x select S_ID, _key];
    };
} forEach A38_SECTORS;

// 2. Engine groups
private _roles = createHashMapFromArray [["INF", "INFANTRY"], ["MOT", "MOTORIZED"], ["MECH", "MECHANIZED"], ["ARM", "ARMOR"], ["AIR", "AIR"]];
{
    _x params ["_fid", "_groups"];
    private _i = A38_FORMATIONS findIf { (_x select F_ID) == _fid };
    if (_i >= 0) then {
        private _f = A38_FORMATIONS select _i;
        private _type = _f select F_TYPE;
        private _byPlayer = (_f select F_CMD) == "PLAYER";
        {
            private _grp = _x;
            if (!isNull _grp) then {
                if (_byPlayer) then {
                    if (_grp getVariable ["A38_macs", false]) then { [_grp] call JLC_fnc_unregisterGroup; _grp setVariable ["A38_macs", false]; };
                } else {
                    if ((_type in _roles) && {!(_grp getVariable ["A38_macs", false])}) then {
                        [_grp, _roles get _type] call JLC_fnc_registerGroup;
                        _grp setVariable ["A38_macs", true];
                    };
                };
            };
        } forEach _groups;
    };
} forEach A38_PHYS;

// 3. Aggression floors
private _rels = A38_POLITICS select P_RELATIONS;
{
    _x params ["_side", "_idx"];
    private _level = [1, 2] select (_idx != SIDE_W && {REL(_rels, SIDE_W, _idx) < 0});
    if !((A38_MACS_AGGR getOrDefault [_idx, -1]) isEqualTo _level) then {
        [_side, _level] call JLC_fnc_setAggression;
        A38_MACS_AGGR set [_idx, _level];
    };
} forEach [[west, SIDE_W], [east, SIDE_E], [independent, SIDE_G]];

// 3b. Theatre report (MACS overlordBriefing): the campaign agent sees the whole war, not only the units near the players
private _brief = [];
{
    _x params ["_idx", "_key"];
    private _forms = A38_FORMATIONS select { (_x select F_ALIVE) && {(_x select F_SIDE) == _idx} };
    private _men = 0;
    private _types = createHashMap;
    private _attacking = [];
    {
        _men = _men + (_x select F_STR);
        _types set [_x select F_TYPE, (_types getOrDefault [_x select F_TYPE, 0]) + 1];
        if ((_x select F_ORDER) == "ATTACK" && {(_x select F_DEST) != ""}) then { _attacking pushBackUnique (_x select F_DEST); };
    } forEach _forms;
    private _held = (A38_SECTORS select { (_x select S_OWNER) == _idx }) apply { _x select S_ID };
    _brief pushBack format ["%1: %2 formations, %3 men (%4); holds %5; attacking %6", _key, count _forms, round _men,
        ((keys _types) apply { format ["%1 %2", _x, _types get _x] }) joinString ", ", [_held joinString ",", "nothing"] select (count _held == 0), [_attacking joinString ",", "nothing"] select (count _attacking == 0)];
} forEach [[SIDE_W, "WEST"], [SIDE_E, "EAST"], [SIDE_G, "GUER"]];
_brief pushBack format ["War: intensity %1 of 4, escalation %2 of 100; relations W-E %3, W-G %4, E-G %5 (below 0 = at war)",
    A38_POLITICS select P_INTENSITY, round (A38_POLITICS select P_ESCAL), REL(_rels, SIDE_W, SIDE_E), REL(_rels, SIDE_W, SIDE_G), REL(_rels, SIDE_E, SIDE_G)];
// reports players sent the supreme command over the radio (CMD_FORWARD), read at its next decision
{ _brief pushBack format ["Field report at minute %1 from %2: %3", _x select 0, _x select 1, _x select 2]; } forEach A38_MACS_REQUESTS;
missionNamespace setVariable ["JLC_overlordBriefing", _brief];

// 4. Scenario beats for the players' area
private _players = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };
if (count _players == 0) exitWith {};
private _near = A38_SECTORS select { private _p = _x select S_POS; (_players findIf { (_x distance2D _p) < 8000 }) >= 0 };
if (count _near == 0) then {
    private _ranked = A38_SECTORS apply { private _p = _x select S_POS; [selectMin (_players apply { _x distance2D _p }), _x] };
    _ranked sort true;
    _near = (_ranked select [0, 2]) apply { _x select 1 };
};
private _ids = _near apply { _x select S_ID };
private _signature = format ["%1|%2", _ids, [SIDE_E, SIDE_G] apply { A38_MACS_AGGR getOrDefault [_x, 1] }];
if (_signature isEqualTo A38_MACS_BEAT || {(diag_tickTime - A38_MACS_BEAT_AT) < 60}) exitWith {};
A38_MACS_BEAT = _signature;
A38_MACS_BEAT_AT = diag_tickTime;
private _names = (_near apply { _x select S_NAME }) joinString ", ";
private _beat = format ["a38_area_%1", round A38_NOW];
{
    _x params ["_side", "_idx"];
    switch (true) do {
        case (_idx == SIDE_W): {
            [_beat, format ["Вы — союзники игроков, силы НАТО в районе: %1. Прикрывайте игроков, удерживайте районы рядом с ними, отражайте атаки и контратакуйте туда, откуда пришёл враг.", _names],
                ["Держаться в 1-2 км от игроков и их целей", "Не уводить группы на дальние цели", "Поддерживать атаку игроков на ту же цель"], _ids, [], "", _side] call JLC_fnc_setStoryBeat;
        };
        case (REL(_rels, SIDE_W, _idx) < 0): {
            [_beat, format ["Открытая война за Австралию. Ваши живые отряды действуют там, где стоят силы НАТО (игроки): %1. Вы — агрессивная, но профессиональная армия: держите инициативу, давите на позиции НАТО волнами, обходите с флангов, бронетехнику ведите вместе с пехотой. Стоять без дела нельзя.", _names],
                ["Главная цель - позиции игроков и их союзников", "Атаковать сосредоточенно, не по одной группе", "Отводить только обескровленные группы"], _ids, [], "", _side] call JLC_fnc_setStoryBeat;
        };
        default {
            [_beat, format ["Ваша сторона сейчас не воюет с силами НАТО (игроками). Ваши отряды в районе: %1 держат свои позиции и бьют только общего врага.", _names],
                ["Не атаковать силы НАТО", "Удерживать свои районы"], _ids, [], "", _side] call JLC_fnc_setStoryBeat;
        };
    };
} forEach [[west, SIDE_W], [east, SIDE_E], [independent, SIDE_G]];
["MACS", ["players' area for the agents: %1", _ids]] call A38_fnc_log;
