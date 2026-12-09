/*
    A38_fnc_showReport — operations summary on the HQ laptop.
    Confirmed reports, intelligence and unconfirmed reports are marked separately.
*/
#include "..\..\a38_macros.hpp"
if (!hasInterface) exitWith {};

private _pub = missionNamespace getVariable ["A38_PUBLIC", []];
if (count _pub == 0) exitWith { hint "Штаб ещё не получил сводку."; };
_pub params ["_t", "_date", "_intensity", "_sectors", "_own", "_enemy", "_events", ["_politics", [0, 0, 0, 0, 0, 0]], ["_outcome", ""]];

private _intensityNames = ["перемирие", "низкая", "умеренная", "высокая", "критическая"];
private _counts = [0, 0, 0, 0];
{ private _o = _x select 4; if (_o >= 0) then { _counts set [_o, (_counts select _o) + 1]; } else { _counts set [3, (_counts select 3) + 1]; }; } forEach _sectors;
private _strength = 0;
{ _strength = _strength + (_x select 3); } forEach _own;
private _avg = if (count _own > 0) then { round (_strength / count _own) } else { 0 };

private _tags = ["<t color='#7fd17f'>[ПОДТВ.]</t>", "<t color='#e0c060'>[РАЗВЕДКА]</t>", "<t color='#b0b0b0'>[НЕПОДТВ.]</t>"];
private _lines = [];
private _from = (count _events - 8) max 0;
for "_i" from (count _events - 1) to _from step -1 do {
    (_events select _i) params ["_et", "_type", "_sid", "_text", "_rel"];
    // A news line of the campaign agent is plain text from a model: «<5 км» must not break the markup.
    _lines pushBack format ["%1 %2", _tags select (_rel min 2), [_text] call A38_fnc_textEscape];
};

_politics params ["_gov", "_sep", "_wstab", "_civil", "_escal", "_negot"];
private _politicsText = format ["Поддержка правительства %1 · ОРА %2 · устойчивость НАТО %3<br/>Население %4 · эскалация %5 · готовность к переговорам %6<br/>%7Звание: %8<br/><br/>",
    _gov, _sep, _wstab, _civil, _escal, _negot,
    ["", "<t color='#7fd17f'>Итог войны достигнут — см. ноутбук штаба.</t><br/>"] select (_outcome != ""),
    RANK_NAMES select ([] call A38_fnc_myRank)];
_lines = [_politicsText] + _lines;
private _diag = missionNamespace getVariable ["A38_DIAG", []];
private _diagText = if (count _diag > 0) then { format ["<br/><t size='0.8' color='#909090'>FPS %1 · ИИ на карте %2 · активных формирований %3 · виртуальных %4</t>", _diag select 0, _diag select 1, _diag select 3, _diag select 4] } else { "" };

hint parseText format [
    "<t size='1.2' font='PuristaBold'>ОПЕРАТИВНАЯ СВОДКА</t><br/>%1.%2.%3 %4:%5<br/>Интенсивность войны: %6<br/><br/>
Секторов: НАТО %7 · ОСПД %8 · ОРА %9 · нет данных %10<br/>
Формирований НАТО: %11, средняя укомплектованность %12%13<br/><br/>%14%15",
    _date select 2, _date select 1, _date select 0, _date select 3, [str (_date select 4), "0" + str (_date select 4)] select ((_date select 4) < 10),
    _intensityNames select ((_intensity max 0) min 4),
    _counts select 0, _counts select 1, _counts select 2, _counts select 3,
    count _own, _avg, "%",
    _lines joinString "<br/>", _diagText
];
