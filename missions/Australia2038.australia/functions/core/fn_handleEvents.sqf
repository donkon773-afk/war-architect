/*
    A38_fnc_handleEvents — turns simulation events into the RPT log and the player's reports.

    Reliability for the West (player) side: 0 confirmed (own side or own sector),
    1 intelligence (sector known at 40+), 2 unconfirmed (15..39); below 15 the
    player does not hear about the event at all.

    Params: 0: ARRAY events [[time, type, sectorId, arg, side], ...]
              SYSTEM events: [time, "SYSTEM", "", text, reliability]
*/
#include "..\..\a38_macros.hpp"
params ["_events"];

if (A38_QA && {isNil "A38_QA_STATE" || {!(A38_QA_STATE select 7)}}) then {
    if (isNil "A38_QA_EVENTS") then { A38_QA_EVENTS = []; };
    A38_QA_EVENTS append _events;
};

private _ids = A38_SECTORS apply { _x select S_ID };
private _sideNames = ["НАТО", "ОСПД", "ОРА"];
private _sectorName = { params ["_sid"]; private _j = _ids find _sid; if (_j < 0) then { _sid } else { (A38_SECTORS select _j) select S_NAME } };
private _formName = {
    params ["_fid"];
    private _i = A38_FORMATIONS findIf { (_x select F_ID) == _fid };
    if (_i < 0) exitWith { _fid };
    private _f = A38_FORMATIONS select _i;
    private _armies = createHashMapFromArray [["AUS", "австралийцы"], ["US", "армия США"], ["USMC", "морпехи США"], ["UK", "британцы"], ["CA", "канадцы"], ["FR", "французы"], ["DE", "бундесвер"], ["UA", "ГУР и инструкторы ВСУ"],
        ["PLA", "НОАК"], ["RU", "РФ"], ["IR", "Иран"], ["TK", "Такистан"], ["ARD", "Ардистан"], ["SEP", "ОРА"], ["SEPMIL", "ополченцы ОРА"]];
    private _kinds = createHashMapFromArray [["INF", "пехота"], ["MOT", "мотопехота"], ["MECH", "механизированная часть"], ["ARM", "танки"], ["GAR", "гарнизон"], ["LOG", "тыловая часть"], ["AIR", "авиация"]];
    format ["%1, %2 (%3)", _armies getOrDefault [_f select F_FACTION, _f select F_FACTION], _kinds getOrDefault [_f select F_TYPE, _f select F_TYPE], _fid]
};

{
    _x params ["_t", "_type", "_sid", ["_arg", ""], ["_side", -1]];
    private _text = "";
    private _rel = 2;
    if (_type == "SYSTEM") then {
        _text = _arg;
        _rel = _side max 0;
    } else {
        private _j = _ids find _sid;
        private _intel = if (_j >= 0) then { ((A38_SECTORS select _j) select S_INTEL) select SIDE_W } else { 0 };
        private _ownSector = _j >= 0 && {((A38_SECTORS select _j) select S_OWNER) == SIDE_W};
        _rel = switch (true) do {
            case (_side == SIDE_W || _ownSector): {0};
            case (_intel >= 40): {1};
            case (_intel >= 15): {2};
            default {-1};
        };
        private _name = [_sid] call _sectorName;
        _text = switch (_type) do {
            case "COMBAT": {
                private _k = A38_LASTCOMBAT findIf { (_x select 0) == _sid };
                if (_k >= 0 && {_t - ((A38_LASTCOMBAT select _k) select 1) < 600}) then { "" } else {
                    if (_k >= 0) then { A38_LASTCOMBAT deleteAt _k; };
                    A38_LASTCOMBAT pushBack [_sid, _t];
                    private _sides = (_arg apply { _sideNames select (_x select 0) }) joinString ", ";
                    if (_arg findIf { (_x select 0) == SIDE_W } >= 0) then { _rel = 0; };
                    format ["Бои в районе %1 (%2).", _name, _sides]
                };
            };
            case "CAPTURED": { if (_side == SIDE_W || {_arg == SIDE_W}) then { _rel = 0; }; format ["%1: контроль перешёл к стороне «%2».", _name, _sideNames select _side] };
            case "DESTROYED": { format ["Подразделение %1 уничтожено в районе %2.", [_arg] call _formName, _name] };
            case "BROKEN": { format ["Подразделение %1 потеряло боеспособность и отходит от %2.", [_arg] call _formName, _name] };
            case "OFFENSIVE_START": { format ["%1: начало наступления на %2 (подразделений: %3).", _sideNames select _side, _name, _arg] };
            case "OFFENSIVE_SUCCESS": { format ["%1: наступление на %2 завершилось успешно.", _sideNames select _side, _name] };
            case "OFFENSIVE_FAILED": { format ["%1: наступление на %2 остановлено, оперативная пауза.", _sideNames select _side, _name] };
            case "REINFORCE": { format ["%1 перебрасывает резерв в район %2.", _sideNames select _side, _name] };
            case "ARRIVAL": { format ["Прибыло подкрепление в район %1 (%2).", _name, [_arg] call _formName] };
            case "ARRIVAL_DELAYED": { format ["Переброска подкреплений в %1 задержана: пункт прибытия не удерживается.", _name] };
            case "OP_DONE": { _rel = 0; _arg params ["_opId", "_result", "_title", "_note"]; format ["Операция «%1»: %2 %3", _title, ["провалена.", "выполнена.", "прекращена."] select ((["FAILED", "SUCCEEDED", "EXPIRED"] find _result) max 0), _note] };
            case "POLITICAL": { _rel = 0; format ["%1. %2", _arg select 0, _arg select 1] };
            case "INTENSITY": { _rel = 0; format ["Интенсивность войны: %1.", ["перемирие", "низкая", "умеренная", "высокая", "критическая"] select ((_arg max 0) min 4)] };
            case "RELATIONS": { _rel = 0; format ["Отношения сторон «%1» и «%2»: %3.", _sideNames select (_arg select 0), _sideNames select (_arg select 1), ["вражда", "нейтралитет", "союз"] select (((_arg select 2) + 1) max 0 min 2)] };
            case "OUTCOME": {
                _rel = 0;
                private _names = createHashMapFromArray [
                    ["FED_VICTORY", "полная победа федерального правительства"], ["SEP_VICTORY", "победа ОРА при поддержке ОСПД"],
                    ["PARTITION", "длительный режим разделения страны"], ["SETTLEMENT", "политическое урегулирование"],
                    ["FRAGMENTATION", "распад страны на несколько государственных образований"], ["ESCALATION", "международная эскалация за пределы Австралии"]];
                format ["ИТОГ ВОЙНЫ: %1. Мир продолжает жить; завершить кампанию можно на ноутбуке штаба.", _names getOrDefault [_arg, _arg]]
            };
            case "EVIDENCE": { _rel = 1; format ["Прокуратура: в районе %1 могут находиться свидетельства об обстреле Порт-Линкольна.", _name] };
            case "NEUTRALIZED": { _rel = 0; format ["%1: гарнизон вышел из войны, район нейтрален.", _name] };
            case "DEFECTED": { _rel = 0; format ["Подразделение %1 у %2 перешло на сторону «%3».", [_arg] call _formName, _name, _sideNames select _side] };
            case "LEFT": { format ["Подразделение %1 покинуло театр военных действий.", [_arg] call _formName] };
            case "CIVKILL": { if (_arg == SIDE_W) then { _rel = 0; }; format ["Гибель мирных жителей в районе %1 (виновная сторона: %2).", _name, _sideNames select _arg] };
            default { "" };
        };
        if (_type == "ARRIVED") then { _text = ""; };
    };

    if (_text != "") then {
        ["EVENT", format ["%1 %2 rel=%3 %4", round _t, _type, _rel, _text]] call A38_fnc_log;
        if (_rel >= 0) then {
            A38_EVENTS pushBack [_t, _type, _sid, _text, _rel];
            if (count A38_EVENTS > 40) then { A38_EVENTS deleteAt 0; };
        };
    };
} forEach _events;
