/*
    A38_fnc_terminalFill — fills the terminal list and buttons for the current mode.
    The list data of every row is the id the buttons act on.
    HQ rows carry a prefix: INFO: stage and NATO capabilities, REP:<kind> reports,
    SUP:<key> support, SVC:<id> the HQ resources by rank. The state of the support rows
    is kept in A38_TERM_SUPPORT for A38_fnc_terminalSelect.
*/
#include "..\..\a38_macros.hpp"
private _d = findDisplay 38000;
if (isNull _d) exitWith {};
private _mode = uiNamespace getVariable ["A38_TERM_MODE", "OPS"];
private _stage = uiNamespace getVariable ["A38_TERM_STAGE", 0];
private _query = uiNamespace getVariable ["A38_TERM_SEARCH", ""];
private _filter = uiNamespace getVariable ["A38_TERM_FILTER", 0];
(_d displayCtrl 38006) ctrlShow (_mode == "OPS" && {_stage == 0});
(_d displayCtrl 38008) ctrlSetText (["Поиск", "Квадрат"] select (_mode == "HQ"));
(_d displayCtrl 38004) ctrlSetTooltip (["Поиск задания или модели техники; пустая строка — весь список", "Квадрат шестью цифрами или название района. Пустое поле: отметка на карте или точка, куда вы смотрели"] select (_mode == "HQ"));
(_d displayCtrl 38005) ctrlSetText format ["%1 ОС", round ([] call A38_fnc_myFunds)];
{
    (_d displayCtrl (38021 + _forEachIndex)) ctrlSetTextColor (if (_mode == _x) then {[0.64,0.88,0.75,1]} else {[0.85,0.88,0.9,1]});
} forEach ["OPS","BUY","BUILD","TRAVEL","HQ"];
private _ops = missionNamespace getVariable ["A38_OPS", []];
(missionNamespace getVariable ["A38_ACT_PUBLIC", []]) params [["_actStage", 0], ["_actTitle", ""], ["_stageDone", 0], ["_stageNeed", 0], "", "", ["_line", ""], "", ["_engaged", false]];
if (_mode == "OPS" && {_stage > 0}) then {
    private _opId = uiNamespace getVariable ["A38_TERM_OP_ID", ""];
    if ((_ops findIf { (_x select OP_ID) == _opId && {(_x select OP_KIND) == "CONVOY"} && {(_x select OP_STATE) == "ACTIVE"} }) < 0) then {
        _stage = 0;
        uiNamespace setVariable ["A38_TERM_STAGE", 0];
        uiNamespace setVariable ["A38_TERM_OP_ID", ""];
    };
};
private _list = _d displayCtrl 38002;
lbClear _list;
private _rank = [] call A38_fnc_myRank;
private _buttons = ["", "", "", "", ""];
private _title = "";
private _cats = createHashMapFromArray [["MAIN", "Сюжет"], ["SOF", "Задача ССО"], ["INTEL", "Радиоразведка"], ["INTERCEPT", "Перехват"],
    ["DEF", "Оборона"], ["OFF", "Наступление"], ["RECON", "Разведка"], ["AIR", "Авиация"], ["LOG", "Логистика"], ["HUM", "Гуманитарная"], ["SPEC", "Особая"]];

switch (_mode) do {
    case "OPS": {
        if (_stage == 0) then {
            _title = switch (true) do {
                case (_actStage in [1, 2, 3, 4]): { format ["ОПЕРАЦИИ · ЭТАП %1 ИЗ 4 · %2 · %3 из %4", _actStage, _actTitle, _stageDone, _stageNeed] };
                case (_actStage >= 5): { format ["ОПЕРАЦИИ · %1", _actTitle] };
                default { "ВОЕННЫЕ ОПЕРАЦИИ" };
            };
            private _uid = getPlayerUID player;
            if (_uid == "") then { _uid = "_SP_PLAYER_"; };
            private _shown = _ops select {
                switch (_filter) do {
                    case 1: {((_x select OP_CAT) == "MAIN" || {((_x select OP_ID) find "A38-ACT-") == 0}) && {(_x select OP_STATE) == "ACTIVE"}};
                    case 2: {[_uid,"ACCEPTED"] in (_x select OP_PLAYERS) && {(_x select OP_STATE) == "ACTIVE"}};
                    case 3: {(_x select OP_STATE) != "ACTIVE"};
                    default {(_x select OP_STATE) == "ACTIVE"};
                }
            };
            // The story filter opens with the operations of the current stage.
            if (_filter == 1) then {
                _shown = (_shown select {((_x select OP_ID) find "A38-ACT-") == 0}) + (_shown select {((_x select OP_ID) find "A38-ACT-") != 0});
            };
            {
                private _status = (_x select OP_PLAYERS) findIf { (_x select 0) == _uid };
                private _mark = switch (true) do {
                    case ((_x select OP_STATE) != "ACTIVE"): { ["[ВЫП] ", "[ПРОВ] ", "[ИСТ] "] select (((["SUCCEEDED", "FAILED", "EXPIRED"] find (_x select OP_STATE)) max 0)) };
                    case (_status >= 0 && {(((_x select OP_PLAYERS) select _status) select 1) == "ACCEPTED"}): { "[ВЫ] " };
                    default { "" };
                };
                private _i = _list lbAdd format ["%1%2 · %3", _mark, _cats getOrDefault [_x select OP_CAT, _x select OP_CAT], _x select OP_TITLE];
                _list lbSetData [_i, _x select OP_ID];
                if ((_x select OP_STATE) != "ACTIVE") then { _list lbSetColor [_i, [0.6, 0.6, 0.6, 1]]; };
            } forEach _shown;
            _buttons = ["Принять", "Отказаться", "Выйти", "Вступить", "Из отряда"];
        } else {
            if (_stage == 1) then {
                _title = "ГУМАНИТАРНЫЙ КОНВОЙ — ВЫБЕРИТЕ ГРУЗ";
                { private _i = _list lbAdd (_x select 1); _list lbSetData [_i, _x select 0]; } forEach [["MEDICAL", "Медицинские наборы · помощь гражданским"], ["FOOD", "Продовольствие · баланс снабжения и помощи"], ["AMMO", "Боеприпасы · максимальный военный запас"]];
                _buttons = ["Далее", "Назад", "", "", ""];
            } else {
                _title = "ГУМАНИТАРНЫЙ КОНВОЙ — ВЫБЕРИТЕ МАРШРУТ";
                { private _i = _list lbAdd (_x select 1); _list lbSetData [_i, _x select 0]; } forEach [["FAST", "Прямой · быстрее, больше снабжения"], ["SAFE", "Защищённый · безопаснее для гражданских"]];
                _buttons = ["Принять", "Назад", "", "", ""];
            };
        };
    };
    case "HQ": {
        _title = "ШТАБ СИЛ НАТО · ПЕРТ";
        private _public = missionNamespace getVariable ["A38_SUPPORT_PUBLIC", []];
        // Only the Ukrainian group is held back, and only until it is drawn into the fighting.
        private _neutral = _line == "GUR" && {_actStage in [1, 2]} && {!_engaged} && {(missionNamespace getVariable ["A38_SOF_ORIGIN", ""]) == "UA"};
        private _reasons = createHashMapFromArray [["NO_RESERVE", "нет резерва"], ["NO_HEAVY", "нет брони"], ["NO_SUPPLY", "нет снабжения"], ["NO_AIRBASE", "нет аэродрома"]];
        private _support = [["SQUAD", "Отделение", "отделения"], ["ARMOR", "Бронетехника", "машины"], ["ARTY", "Артиллерия", "залпа"],
            ["MLRS", "РСЗО", "залпа"], ["CAS", "Штурмовик", "вылета"], ["INTERCEPT", "Перехватчик", "вылета"]] apply {
            _x params ["_key", "_name", "_portion"];
            private _row = _public select { (_x select 0) == _key };
            private _known = count _row > 0;
            (if (_known) then { _row select 0 } else { [] }) params ["", ["_stock", 0], ["_max", 0], ["_ready", 0], ["_code", ""]];
            private _blocked = _neutral && {_key in ["ARTY", "MLRS", "CAS"]};
            private _status = switch (true) do {
                case (!_known): { "нет данных" };
                case (_blocked): { "нейтралитет" };
                case (!(_code in ["", "OK"])): { _reasons getOrDefault [_code, "недоступно"] };
                case (_max <= 0): { "не на этом этапе" };
                case (_stock >= 2): { format ["%1 %2", _stock, _portion] };
                case (_stock == 1): { "готово" };
                case (_ready > 0): { format ["через %1 мин", ceil (_ready / 60)] };
                default { "запас выбран" };
            };
            private _open = _known && {!_blocked} && {_code in ["", "OK"]} && {_stock > 0};
            [_key, _name, _status, _stock, _max, _ready, _code, _blocked, _known, _open]
        };
        uiNamespace setVariable ["A38_TERM_SUPPORT", _support];
        private _info = {
            params ["_id", "_text"];
            private _i = _list lbAdd _text;
            _list lbSetData [_i, _id];
            _list lbSetColor [_i, [0.92, 0.8, 0.45, 1]];
        };
        ["INFO:ACT", switch (true) do {
            case (_actStage in [1, 2, 3, 4]): { format ["Этап %1 из 4 · %2 · %3 из %4", _actStage, _actTitle, _stageDone, _stageNeed] };
            case (_actStage >= 5): { _actTitle };
            default { "Этап уточняется" };
        }] call _info;
        ["INFO:CAPS", format ["Возможности НАТО · готово %1 из 6", {_x select 9} count _support]] call _info;
        {
            _x params ["_kind", "_name"];
            private _i = _list lbAdd format ["Донесение · %1", _name];
            _list lbSetData [_i, "REP:" + _kind];
        } forEach [["", "Противник"], ["ARM", "Бронетехника"], ["AIR", "Авиация"], ["AD", "ПВО"], ["ARTY", "Артиллерия"], ["LOG", "Снабжение"]];
        {
            private _i = _list lbAdd format ["Поддержка · %1 · %2", _x select 1, _x select 2];
            _list lbSetData [_i, "SUP:" + (_x select 0)];
            if !(_x select 9) then { _list lbSetColor [_i, [0.6, 0.6, 0.6, 1]]; };
        } forEach _support;
        {
            _x params ["_id", "_name", "_need"];
            private _i = _list lbAdd format ["Служба · %1 (%2)", _name, ["доступно", format ["нужно: %1", RANK_NAMES select _need]] select (_rank < _need)];
            _list lbSetData [_i, "SVC:" + _id];
            if (_rank < _need) then { _list lbSetColor [_i, [0.6, 0.6, 0.6, 1]]; };
        } forEach [["SQUAD", "Отделение (4 бойца)", 1], ["UAV", "Разведывательный БПЛА", 2], ["ARMOR", "Бронетехника", 3], ["HELI", "Вертолёт", 4]];
        _buttons = ["Запросить", "Точка на карте", "Сбросить точку", "", ""];
    };
    case "BUY": {
        private _funds = [] call A38_fnc_myFunds;
        private _catalog = call A38_fnc_buyCatalog;
        private _factions = missionNamespace getVariable ["A38_SHOP_FACTIONS", []];
        private _origin = uiNamespace getVariable ["A38_TERM_FACTION", ""];
        private _index = _factions findIf { (_x select 0) == _origin };
        private _label = if (_index >= 0) then { (_factions select _index) select 1 } else { "НАТО" };
        private _addAsset = {
            _x params ["_id", "_name", "_price"];
            if (_query != "") then {
                private _assetOrigin = _x select 7;
                private _fi = _factions findIf {(_x select 0) == _assetOrigin};
                if (_fi >= 0) then {_name = format ["%1 · %2",_name,(_factions select _fi) select 1];};
            };
            private _i = _list lbAdd format ["%1 — %2 ОС", _name, _price];
            _list lbSetData [_i, _id];
            if (_funds < _price) then { _list lbSetColor [_i, [0.6, 0.6, 0.6, 1]]; };
        };
        _title = format ["СНАБЖЕНИЕ · %1", _label];
        switch (if (_query != "") then {3} else {_stage}) do {
            case 0: {
                private _origins = _catalog apply { _x select 7 };
                {
                    _x params ["_id", "_name"];
                    private _available = _id in _origins;
                    private _i = _list lbAdd (_name + ([" · нет загруженных образцов", ""] select _available));
                    _list lbSetData [_i, "FAC:" + _id];
                    if (!_available) then {_list lbSetColor [_i,[0.6,0.6,0.6,1]];};
                } forEach _factions;
                _buttons = ["Выбрать", "", "", "", ""];
            };
            case 1: {
                private _categories = (_catalog select { (_x select 7) == _origin }) apply { _x select 3 };
                {
                    _x params ["_kind", "_name"];
                    private _count = { _x == _kind } count _categories;
                    if (_count > 0) then {
                        private _i = _list lbAdd format ["%1 (%2)", _name, _count];
                        _list lbSetData [_i, "CAT:" + _kind];
                    };
                } forEach [["INF", "Пехота и пополнение"], ["LIGHT", "Лёгкие машины"], ["SUPPORT", "Транспорт и обеспечение"], ["ARMOR", "Бронетехника"], ["MLRS", "РСЗО"], ["ARTILLERY", "Артиллерия и миномёты"], ["AA", "ПВО и радары"],
                    ["STATIC", "Стационарные вооружения"], ["HELI", "Вертолёты"], ["PLANE", "Самолёты"], ["UAV", "Беспилотники и наземные дроны"]];
                _buttons = ["Открыть", "Назад", "", "", ""];
            };
            case 3: {
                {call _addAsset;} forEach (_catalog select {(toLower ((_x select 1) + " " + (_x select 6) + " " + (_x select 5)) find _query) >= 0});
                _buttons = ["Купить", "", "", "", ""];
            };
            case 2: {
                private _kind = uiNamespace getVariable ["A38_TERM_ASSET_KIND", ""];
                { call _addAsset; } forEach (_catalog select { (_x select 7) == _origin && {(_x select 3) == _kind} });
                _buttons = ["Купить", "Назад", "", "", ""];
            };
        };
    };
    case "BUILD": {
        private _funds = [] call A38_fnc_myFunds;
        _title = format ["ПОЛЕВОЕ СНАБЖЕНИЕ · %1 ОС", round _funds];
        {
            _x params ["_id", "_label", "_price", "_class"];
            private _i = _list lbAdd format ["%1 — %2 ОС", _label, _price];
            _list lbSetData [_i, _id];
            if (_funds < _price || {!isClass (configFile >> "CfgVehicles" >> _class)}) then {
                _list lbSetColor [_i, [0.6, 0.6, 0.6, 1]];
            };
        } forEach (call A38_fnc_sofBuildCatalog);
        private _nodes = (missionNamespace getVariable ["A38_BUILT_PUBLIC", []]) select { (_x select 1) in ["BASE", "CAMP"] };
        private _nearTransit = count _nodes > 1 && {(_nodes findIf { player distance2D (_x select 2) <= 40 }) >= 0};
        private _nearBase = (_nodes findIf { (_x select 1) == "BASE" && {player distance2D (_x select 2) <= 25} }) >= 0;
        private _contact = _nearBase && {isClass (configFile >> "CfgWeapons" >> "hgun_esd_01_F")};
        _buttons = ["Построить", ["", "Переброска"] select _nearTransit, ["", "Арсенал"] select _nearBase, ["", "Перехватчик"] select _contact, ""];
    };
    case "TRAVEL": {
        _title = "ПЕРЕБРОСКА ПЕШЕГО ОТРЯДА";
        {
            _x params ["_id", "_kind", "_pos"];
            if (_kind in ["BASE", "CAMP"] && {player distance2D _pos > 40}) then {
                private _label = if (_id == "HQ") then { "Штаб: Перт" } else {
                    format ["%1 %2", ["Полевой штаб", "Лагерь"] select (_kind == "CAMP"), _id]
                };
                private _i = _list lbAdd format ["%1 · %2 км", _label, ((player distance2D _pos) / 1000) toFixed 1];
                _list lbSetData [_i, _id];
            };
        } forEach (missionNamespace getVariable ["A38_BUILT_PUBLIC", []]);
        _buttons = ["Перебросить", "Назад", "", "", ""];
    };
    case "COMMAND": {
        private _pub = missionNamespace getVariable ["A38_PUBLIC", []];
        if (_stage == 0) then {
            _title = "КОМАНДОВАНИЕ: выберите подразделение (до 3 км)";
            {
                _x params ["_fid", "_faction", "_type", "_pct", "_pos", "_order", "_dest", "_sector"];
                if ((player distance2D _pos) < 3000) then {
                    private _i = _list lbAdd format ["%1 %2 %3 · %4%5 · %6", _fid, _faction, _type, _pct, "%", _order];
                    _list lbSetData [_i, _fid];
                };
            } forEach (_pub param [4, []]);
            _buttons = ["Выбрать цель", "", "", "", ""];
        } else {
            _title = "КОМАНДОВАНИЕ: выберите район";
            private _fid = uiNamespace getVariable ["A38_TERM_FID", ""];
            private _own = (_pub param [4, []]) select { (_x select 0) == _fid };
            if (count _own > 0) then {
                private _sid = (_own select 0) select 7;
                private _sectors = _pub param [3, []];
                private _here = _sectors select { (_x select 0) == _sid };
                private _targets = [_sid] + (if (count _here > 0) then { (_here select 0) param [9, []] } else { [] });
                {
                    private _t = _x;
                    private _row = _sectors select { (_x select 0) == _t };
                    if (count _row > 0) then {
                        private _i = _list lbAdd format ["%1%2", (_row select 0) select 1, ["", " (удерживать)"] select (_t == _sid)];
                        _list lbSetData [_i, _t];
                    };
                } forEach _targets;
            };
            _buttons = ["Отдать приказ", "Назад", "", "", ""];
        };
    };
};

(_d displayCtrl 38001) ctrlSetText _title;
{
    private _b = _d displayCtrl (38011 + _forEachIndex);
    _b ctrlSetText _x;
    _b ctrlShow (_x != "");
} forEach _buttons;
(_d displayCtrl 38003) ctrlSetStructuredText parseText (if (_mode == "OPS" && {_stage > 0}) then { if (_stage == 1) then { "От груза зависит, что получат войска, а что жители." } else { "От маршрута зависят риск и отношение жителей. Дорогу вы выбираете сами, когда ведёте конвой." } } else { "Выберите строку." });
if (_query != "" && {!(_mode in ["BUY", "HQ"])}) then {
    for "_i" from (lbSize _list - 1) to 0 step -1 do {
        if ((toLower (_list lbText _i) find _query) < 0) then {_list lbDelete _i;};
    };
};
(_d displayCtrl 38011) ctrlEnable (lbSize _list > 0);
if (lbSize _list > 0) then {
    private _row = 0;
    if (_mode == "HQ") then {
        private _keep = uiNamespace getVariable ["A38_TERM_HQ_ROW", ""];
        for "_i" from 0 to (lbSize _list - 1) do {
            if ((_list lbData _i) == _keep) exitWith { _row = _i; };
        };
    };
    _list lbSetCurSel _row;
} else {
    (_d displayCtrl 38003) ctrlSetStructuredText parseText (if (_query != "") then {
        "Ничего не найдено. Очистите строку поиска или смените раздел."
    } else {if (_mode == "OPS") then {"В этом фильтре пока нет заданий. Выберите «Все доступные операции». Штаб обновляет список по ходу кампании."} else {"В этом разделе пока нет доступных записей. Проверьте другие вкладки."}});
};
