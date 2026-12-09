/*
    A38_fnc_terminalSelect — detail text for the selected terminal row.
    An HQ row shows the point that would be sent, the stock, the term and why it cannot be had.
*/
#include "..\..\a38_macros.hpp"
private _d = findDisplay 38000;
if (isNull _d) exitWith {};
private _list = _d displayCtrl 38002;
private _sel = lbCurSel _list;
if (_sel < 0) exitWith {};
private _id = _list lbData _sel;
private _mode = uiNamespace getVariable ["A38_TERM_MODE", "OPS"];
private _text = "";
(_d displayCtrl 38011) ctrlEnable true;
// Deadlines count simulated seconds; the player reads real minutes.
private _scale = [1, 2, 4, 8] select (((["A38_TimeScale", 0] call BIS_fnc_getParamValue) max 0) min 3);

switch (_mode) do {
    case "OPS": {
        private _stage = uiNamespace getVariable ["A38_TERM_STAGE", 0];
        if (_stage == 1) then {
            _text = switch (_id) do {
                case "MEDICAL": { "Медицинская поставка: меньше военного снабжения, больше гражданской поддержки и доверия." };
                case "FOOD": { "Продовольствие: средний объём снабжения и помощь населению." };
                case "AMMO": { "Боеприпасы: максимальный военный запас; гуманитарный эффект минимален." };
                default { "Выберите груз для конвоя." };
            };
        } else {
        if (_stage == 2) then {
            _text = switch (_id) do {
                case "FAST": { "Прямой маршрут: основной груз дойдёт быстрее, но при потере конвоя район не получит помощи." };
                case "SAFE": { "Защищённый маршрут: −5 снабжения от выбранного груза, +3 гражданского управления и +1 к гражданской поддержке." };
                default { "Выберите маршрут. Фактическую дорогу выбирает водитель по карте." };
            };
        } else {
        private _ops = (missionNamespace getVariable ["A38_OPS", []]) select { (_x select OP_ID) == _id };
        if (count _ops > 0) then {
            private _op = _ops select 0;
            private _now = (missionNamespace getVariable ["A38_PUBLIC", [0]]) select 0;
            private _left = ((_op select OP_DEADLINE) - _now) max 0;
            private _accepted = { (_x select 1) == "ACCEPTED" } count (_op select OP_PLAYERS);
            private _status = if ((_op select OP_STATE) != "ACTIVE") then {
                format ["Итог: %1", _op select OP_RESULT]
            } else {
                switch (_op select OP_KIND) do {
                    case "COALITION_HOLD": {
                        if ((_op select OP_DATA) param [4, false]) then {
                            "Перт потерян. Высадка отложена, пока город не вернут."
                        } else {
                            switch (true) do {
                                case ((_op select OP_DEADLINE) >= 1e8): { "Срок высадки неизвестен." };
                                case ((_op select OP_DEADLINE) >= 0): { format ["До ближайшей высадки: %1 мин", ceil (_left / 60 / _scale)] };
                                default { "Запланированных контингентов не осталось." };
                            }
                        }
                    };
                    case "COALITION_OBJECTIVE": { "Без срока. Требуется устойчивый контроль сектора." };
                    default {if (_left > 86400) then {"Без срока. Маршрут и время выхода выбираете вы."} else {format ["Осталось: %1 мин", round (_left / 60 / _scale)]}};
                }
            };
            _text = format [
                "<t size='1.1' color='#e0c060'>%1</t><br/><br/>%2<br/><br/>Передал: штаб сил НАТО в Перте<br/>Подразделений на задаче: %3<br/>Важность: %4/5 · Сложность: %5/5<br/>%6<br/>Приняли задачу: %7<br/>Допуск: %8<br/><br/><t color='#b0b0b0'>%9</t>",
                _op select OP_TITLE, _op select OP_DESC, count (_op select OP_UNITS), _op select OP_IMPORTANCE, _op select OP_DIFFICULTY,
                _status,
                _accepted, RANK_NAMES select (_op select OP_RANK),
                format ["Награда участнику за успех: %1 ОС. Отказ освобождает вас от задачи; война продолжается.", (20 * (_op select OP_IMPORTANCE) + 10 * (_op select OP_DIFFICULTY)) * (missionNamespace getVariable ["A38_REWARD_RATE", 5])]
            ];
            private _uid = getPlayerUID player;
            if (_uid == "") then {_uid = "_SP_PLAYER_";};
            private _taken = [_uid, "ACCEPTED"] in (_op select OP_PLAYERS);
            (_d displayCtrl 38011) ctrlSetText (["Принять", "Принято"] select _taken);
            (_d displayCtrl 38011) ctrlEnable ((_op select OP_STATE) == "ACTIVE" && {!_taken});
        };
        };
        };
    };
    case "HQ": {
        uiNamespace setVariable ["A38_TERM_HQ_ROW", _id];
        private _value = _id select [(_id find ":") + 1];
        private _head = "<t size='1.1' color='#e0c060'>%1</t><br/><br/>";
        // The same order as A38_fnc_supportPoint: the field, the mark on the map, the point of view.
        private _grid = toString ((toArray (uiNamespace getVariable ["A38_TERM_GRID", ""])) select { !(_x in [38, 60, 62]) });
        private _mark = missionNamespace getVariable ["A38_SUPPORT_POINT", []];
        private _look = uiNamespace getVariable ["A38_TERM_LOOK", []];
        private _lookFresh = diag_tickTime - (uiNamespace getVariable ["A38_TERM_LOOK_AT", -1e6]) <= 30;
        private _gridOk = false;
        if (_grid != "") then {
            forceUnicode 1;
            private _found = (toLower _grid) regexFind ["(?:^|[^0-9])([0-9]{3})[ ,:;/-]*([0-9]{3})(?![0-9])/g"];
            if (count _found > 0) then {
                private _gx = ((_found select 0) select 1) select 0;
                private _gy = ((_found select 0) select 2) select 0;
                private _at = [100 * parseNumber _gx + 50, 100 * parseNumber _gy + 50, 0];
                _gridOk = (_at select 0) <= worldSize && {(_at select 1) <= worldSize} && {!surfaceIsWater _at}
                    && {mapGridPosition _at == (_gx + _gy)} && {player distance2D _at <= 25000};
            };
        };
        private _point = switch (true) do {
            case (_grid != "" && {_gridOk}): { format ["Точка: из поля «Квадрат», %1", _grid] };
            case ((_id find "REP:") == 0 && {([_grid] call A38_fnc_supportBearing) >= 0}): { format ["Сторона света от вас: «%1», до 1 км.", _grid] };
            case (_grid != ""): { format ["<t color='#dfae7c'>В поле «Квадрат» не точка: «%1». Нужны шесть цифр с карты, суша, до 25 км. Штаб такой запрос не примет.</t>", _grid] };
            case (count _mark >= 2): { format ["Точка: отметка на карте, квадрат %1, %2 км от вас", mapGridPosition _mark, round ((player distance2D _mark) / 100) / 10] };
            case (_value == "AIR" && {_lookFresh}): { "Точка: сектор ±30° в сторону, куда вы смотрели, до 6 км. Взгляд штаб помнит 30 с." };
            case (count _look >= 2 && {_lookFresh}): { format ["Точка: куда вы смотрели, квадрат %1, %2 м от вас. Взгляд штаб помнит 30 с.", mapGridPosition _look, round (player distance2D _look)] };
            default { "Точка не выбрана. Укажите квадрат или поставьте отметку на карте." };
        };
        switch (_id select [0, 4]) do {
            case "INFO": {
                (_d displayCtrl 38011) ctrlEnable false;
                if (_value == "ACT") then {
                    (missionNamespace getVariable ["A38_ACT_PUBLIC", []]) params [["_stage", 0], ["_title", ""], ["_done", 0], ["_need", 0], ["_total", 0], ["_all", 0], ["_line", ""], "", ["_engaged", false]];
                    private _closed = (((missionNamespace getVariable ["A38_ACT_BEATS", []]) param [0, []]) findIf { (_x find "ACT_CLOSED") == 0 }) >= 0;
                    private _where = switch (true) do {
                        case (_stage in [1, 2, 3, 4]): { format ["Этап %1 из 4: %2. Засчитано на этапе: %3 из %4. Всего: %5 из %6.", _stage, _title, _done, _need, _total, _all] };
                        case (_stage >= 5 && {_closed}): { format ["%1. Этапы первой фазы сняты, штаб работает по плану высадки.", _title] };
                        case (_stage >= 5): { format ["%1. Этапы первой фазы закрыты: %2 из %3.", _title, _total, _all] };
                        default { "Штаб уточняет обстановку." };
                    };
                    private _rule = if (_line == "GUR" && {_stage in [1, 2]} && {!_engaged} && {(missionNamespace getVariable ["A38_SOF_ORIGIN", ""]) == "UA"}) then {
                        "<br/><br/>Группа ГУР МО — не воюющая сторона. Пока по вам не открыли огонь, удары НАТО по вашему слову штаб не даёт. Донесения и отделение доступны."
                    } else { "" };
                    _text = format [_head + "%2%3<br/><br/><t color='#b0b0b0'>Донесения идут в штаб с этой вкладки или по рации на 79,4 МГц. Запросы поддержки там же. Решает штаб, ответ приходит в эфир.</t>", "Штаб сил НАТО", _where, _rule];
                } else {
                    private _rows = (uiNamespace getVariable ["A38_TERM_SUPPORT", []]) apply { format ["%1: %2", _x select 1, _x select 2] };
                    _text = format [_head + "%2<br/><br/>Подтверждённых целей на карте: %3<br/><br/><t color='#b0b0b0'>Всё, что может дать штаб, зависит от того, что осталось у НАТО: от Перта, снабжения и частей рядом с фронтом.</t>",
                        "Возможности НАТО", _rows joinString "<br/>", count (missionNamespace getVariable ["A38_SUPPORT_TARGETS", []])];
                };
            };
            case "REP:": {
                (_d displayCtrl 38011) ctrlSetText "Передать";
                private _report = [["", "противник", "Тип называть не нужно, если это пехота или машины. Куда они идут, тоже."], ["ARM", "бронетехника", "Танки, БМП, тяжёлая техника."],
                    ["AIR", "авиация", "Свои координаты из GPS или пустое поле: штаб посмотрит вокруг вас на 6 км."],
                    ["AD", "ПВО", "Зенитные комплексы и радары."], ["ARTY", "артиллерия", "Орудия, миномёты и РСЗО."], ["LOG", "снабжение", "Грузовики, катера и другой транспорт."]] select { (_x select 0) == _value };
                if (count _report > 0) then {
                    _text = format [_head + "%2<br/><br/>%3<br/><br/><t color='#b0b0b0'>До 1 км впишите в поле сторону света от себя: «юго-восток». Дальше координаты с карты: 011 122, ошибка до 5 единиц по каждой оси не страшна. Подтверждённое донесение приносит очки снабжения и доверие, цель 10 минут держится на карте. По координатам штаб может сам выслать штурмовик, вертолёт или отряд, чаще всего когда на фронте спокойно. Пустое донесение снижает доверие. Ответ через одну-две минуты.</t>",
                        "Донесение: " + ((_report select 0) select 1), (_report select 0) select 2, _point];
                };
            };
            case "SUP:": {
                (_d displayCtrl 38011) ctrlSetText "Запросить";
                private _row = (uiNamespace getVariable ["A38_TERM_SUPPORT", []]) select { (_x select 0) == _value };
                if (count _row > 0) then {
                    (_row select 0) params ["_key", "_name", "", "_stock", "_max", "_ready", "_code", "_blocked", "_known"];
                    private _about = switch (_key) do {
                        case "SQUAD": { "Восемь бойцов на машине, идут по дороге со стороны наших районов. Точка: наш район, соседний с ним или до 3,5 км от нашего." };
                        case "ARMOR": { "Бронемашина с экипажем из ближайшей части НАТО. Точка: как у отделения." };
                        case "ARTY": { "Шесть снарядов 155 мм, разброс 60 м, подлёт около минуты. До 12 км от нашего района со снабжением. Свои не ближе 150 м, у подтверждённой цели 75 м." };
                        case "MLRS": { "Двенадцать ракет, разброс 110 м, подлёт около минуты. До 15 км от нашего района со снабжением. Свои не ближе 250 м, у подтверждённой цели 120 м." };
                        case "CAS": { "Штурмовик в сектор на несколько минут. Работает по тому, что увидит у точки." };
                        default { "Перехватчик в сектор на несколько минут. Пока он там, авиация ОСПД не бьёт по целям ближе 3 км от точки." };
                    };
                    private _term = if (_stock > 0) then { "готово" } else { if (_ready > 0) then { format ["через %1 мин", ceil (_ready / 60)] } else { "не назначен" } };
                    private _why = switch (true) do {
                        case (!_known): { "Штаб ещё не передал сводку." };
                        case (_blocked): { ["NEUTRAL", _key, 0] call A38_fnc_supportLine };
                        case (!(_code in ["", "OK"])): { [_code, _key, 0] call A38_fnc_supportLine };
                        case (_max <= 0): { "На этом этапе штаб этого не выделяет." };
                        case (_stock <= 0): { "Запас выбран, новый будет к указанному сроку." };
                        default { "" };
                    };
                    _text = format [_head + "%2<br/><br/>%3<br/>Запас: %4 из %5<br/>Срок: %6%7", "Запрос: " + _name, _about, _point, _stock, _max, _term,
                        ["", format ["<br/><br/><t color='#dfae7c'>Почему нельзя: %1</t>", _why]] select (_why != "")];
                };
            };
            case "SVC:": {
                (_d displayCtrl 38011) ctrlSetText "Запросить";
                _text = switch (_value) do {
                    case "SQUAD": { "Четыре бойца вашего контингента переходят к вам из части НАТО рядом с фронтом. Раз в 30 мин." };
                    case "UAV": { "Разведывательный квадрокоптер и терминал управления. Раз в 30 мин." };
                    case "ARMOR": { "Бронемашина вашего контингента на базе в Перте. Раз в 30 мин." };
                    case "HELI": { "Вертолёт в аэропорту Перта, если аэропорт удерживается. Раз в 30 мин." };
                    default { "" };
                };
            };
        };
    };
    case "BUY": {
        if ((_id select [0, 4]) in ["FAC:", "CAT:"]) then {
            (_d displayCtrl 38011) ctrlSetText "Открыть";
            _text = "Откройте раздел. Поставляется выбранная модель с указанной ценой. Очки снабжения начисляются за операции и подтверждённые донесения.";
            if ((_id select [0,4]) == "FAC:" && {((call A38_fnc_buyCatalog) findIf {(_x select 7) == (_id select [4])}) < 0}) then {
                (_d displayCtrl 38011) ctrlEnable false;
                _text = "Для этого контингента в запущенной игре нет доступной техники и пехоты. Подключите его моды в наборе Australia 2038 и перезапустите игру. Каталог использует только реально загруженные образцы.";
            };
        } else {
            private _catalog = call A38_fnc_buyCatalog;
            private _index = _catalog findIf { (_x select 0) == _id };
            if (_index >= 0) then {
                (_catalog select _index) params ["", "_name", "_price", "_kind", "", "_what", "_class", "_origin"];
                // Names come from the configs of loaded mods.
                _name = [_name] call A38_fnc_textEscape;
                _what = [_what] call A38_fnc_textEscape;
                private _faction = (missionNamespace getVariable ["A38_SHOP_FACTIONS", []]) select {(_x select 0) == _origin};
                if (count _faction > 0) then {_what = ([(_faction select 0) select 1] call A38_fnc_textEscape) + "<br/>" + _what;};
                private _delivery = if (_kind == "INF") then {"Бойцы прибывают в ваш отряд. Лимит купленных живых бойцов: 16; начальные девять в этот лимит не входят."} else {"Наземная техника доставляется к вам в дружественной зоне, в остальных случаях в Перт. Авиация — на действующий аэродром НАТО."};
                private _funds = [] call A38_fnc_myFunds;
                (_d displayCtrl 38011) ctrlSetText "Купить";
                private _detail = if (_funds < _price) then {"<br/><t color='#dfae7c'>Не хватает очков снабжения</t>"} else {"<br/><t color='#a4dfc0'>Доступно для заказа</t>"};
                (_d displayCtrl 38011) ctrlEnable (_funds >= _price);
                _text = format [
                    "<t size='1.1' color='#e0c060'>%1</t>%2<br/><br/>%3<br/><br/>Цена: %4 ОС<br/>На счёте: %5 ОС<br/><br/><t color='#b0b0b0'>Очки снабжения выдаются за операции и подтверждённые донесения. %6</t>",
                    _name, _detail, _what, _price, round _funds, _delivery
                ];
            };
        };
    };
    case "BUILD": {
        private _specs = call A38_fnc_sofBuildCatalog;
        private _i = _specs findIf { (_x select 0) == _id };
        if (_i >= 0) then {
            (_specs select _i) params ["", "_label", "_price", "_class", "_detail"];
            private _hint = if (isClass (configFile >> "CfgVehicles" >> _class)) then {
                "Встаньте пешком лицом к свободной ровной площадке. Оборона, РЛС и связь строятся возле штаба."
            } else { "Модель отсутствует в текущем наборе модов." };
            _text = format ["<t color='#e0c060'>%1</t><br/><br/>%2<br/><br/>%3<br/><br/>Цена: %4 ОС", _label, _detail, _hint, _price];
        };
    };
    case "TRAVEL": {
        _text = "Соберите подчинённых в радиусе 60 м. Отряд должен быть пешим. Переброска доступна между безопасными лагерями и штабами раз в минуту.";
    };
    case "COMMAND": {
        _text = if ((uiNamespace getVariable ["A38_TERM_STAGE", 0]) == 0) then {
            format ["Подразделение перейдёт под ваше командование на %1 мин или до выполнения приказа. Стратегическое командование в это время ему приказов не отдаёт.", ceil (60 / _scale)]
        } else {
            "Чужой район: наступление. Дружественный район: переброска. Текущий район: удерживать."
        };
    };
};
(_d displayCtrl 38003) ctrlSetStructuredText parseText _text;
private _info = _d displayCtrl 38003;
private _position = ctrlPosition _info;
_position set [3, (ctrlTextHeight _info + 0.035) max (safeZoneH * 0.46)];
_info ctrlSetPosition _position;
_info ctrlCommit 0;
