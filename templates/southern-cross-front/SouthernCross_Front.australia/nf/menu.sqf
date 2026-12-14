NF_fnc_menuNavalStatusReply = {
    params [["_answer", "", ["", []]]];
    systemChat (if (_answer isEqualType "") then { _answer } else { str _answer });
};
NF_fnc_menuNavalStatusRequest = {
    params [["_unit", objNull, [objNull]], ["_pos", [0, 0, 0], [[]]]];
    if (!isServer || {isNull _unit} || {!isPlayer _unit} || {owner _unit != remoteExecutedOwner}) exitWith {};
    if (isNil "SX_fnc_navalStatus") exitWith {};
    private _answer = ["WEST", _pos] call SX_fnc_navalStatus;
    [_answer] remoteExecCall ["NF_fnc_menuNavalStatusReply", remoteExecutedOwner];
};
if (!hasInterface) exitWith {};
// Командное меню Южного креста. Только клиент. Действия — shop.sqf.
if (!isNil "NF_menuLoaded") exitWith {};
NF_menuLoaded = true;

NF_menuTabs = [["sx", "Южный крест"], ["job", "Задания"], ["inf", "Пехота и отряды"], ["veh", "Техника"], ["air", "Самолёты и БПЛА"], ["heli","Вертолёты"], ["arty","Артиллерия"], ["mlrs","РСЗО"], ["sea","Суда"], ["sta", "Стационарные, ПВО, ПРО"], ["com", "КШМ, связь, склады"], ["log", "Логистика"], ["own", "Мои отряды"], ["red", "Переброска"]];
NF_menuTab = "sx";
NF_menuDest = "own";
NF_menuRows = [];      // строки списка: [подпись, вид, данные, описание]
NF_menuPick = [];      // ожидание точки на карте: [вид, данные]

NF_fnc_menuDisplay = { uiNamespace getVariable ["NF_menuDisplayV", displayNull] };
NF_fnc_menuNote = {
    params [["_text", "", [""]], ["_ok", true, [true]]];
    private _d = call NF_fnc_menuDisplay;
    if (isNull _d) exitWith { systemChat _text; hintSilent parseText format ["<t color='%1'>%2</t>", ["#ff9a8a", "#9fe09f"] select _ok, _text]; [] spawn { sleep 6; hintSilent "" } };
    private _c = _d getVariable ["nf_note", controlNull];
    _c ctrlSetText _text;
    _c ctrlSetTextColor ([[1, 0.6, 0.55, 1], [0.6, 0.9, 0.6, 1]] select _ok);
};
NF_fnc_menuPool = {
    private _side = player call NF_fnc_sideStr;
    ((missionNamespace getVariable ["NF_pools", createHashMap]) getOrDefault [_side, createHashMap]) getOrDefault [_this, 0]
};
NF_fnc_menuName = { (NF_econ get "names") getOrDefault [_this, _this] };

// полоса очков: все пулы стороны, цвет по остатку
NF_fnc_menuPools = {
    private _d = call NF_fnc_menuDisplay;
    if (isNull _d) exitWith {};
    private _fmt = {
        private _v = _this call NF_fnc_menuPool;
        private _m = (NF_econ get "max") getOrDefault [_this, 1];
        private _s = (NF_econ get "start") getOrDefault [_this, 1];
        private _col = if (_v < 0.25 * _s) then { "#ff8a7a" } else { ["#ffd28a", "#9fe09f"] select (_v >= 0.6 * _s) };
        format ["%1 <t color='%4'>%2</t>/%3", _this call NF_fnc_menuName, round _v, _m, _col]
    };
    (_d getVariable ["nf_pools", controlNull]) ctrlSetStructuredText parseText format ["<t size='0.82'>Лимиты: %1<br/>Боекомплект: %2</t>",
        ((NF_econ get "limitPools") apply { _x call _fmt }) joinString " · ", ((NF_econ get "ammoPools") apply { _x call _fmt }) joinString " · "];
};

// строки выбранной вкладки
NF_catalogPage = 0;
NF_catalogFilter = "";
NF_catalogFilterKey = [];
NF_catalogFiltered = [];
NF_fnc_menuBuild = {
    private _rows = [];
    switch (NF_menuTab) do {
        case "sx": {
            if (!isNil "SX_fnc_airRequest") then {
                _rows pushBack ["Вызвать вертолёт к себе", "sx_air_extract", "", "Вертолёт заберёт вашу группу."];
                _rows pushBack ["Десант по точке на карте", "sx_air_insert", "", "Щёлкните по карте, чтобы указать место высадки."];
            };
            if (!isNil "SX_fnc_navalRequest") then {
                _rows pushBack ["Огонь флота по точке на карте", "sx_naval_fire", "", "Щёлкните по карте, чтобы указать цель."];
            };
            if (!isNil "SX_fnc_navalStatus") then {
                _rows pushBack ["Где наш флот", "sx_naval_status", "", "Запросить положение и состояние флота."];
            };
            if (!isNil "SX_wx" && {!isNil "SX_wxNext"}) then {
                _rows pushBack ["Погода и прогноз", "sx_weather", "", "Показать текущую погоду и ближайший прогноз."];
            };
            { private _r = call _x; if (_r isEqualType []) then { _rows append _r } } forEach (missionNamespace getVariable ["SX_menuRows", []]);
            if (_rows isEqualTo []) then { _rows pushBack ["Подсистемы недоступны", "none", "", "Проверьте параметры миссии и загруженные модули."] };
        };
        case "job": {
            private _rep = missionNamespace getVariable ["NF_rep", 0];
            _rows pushBack [format ["Репутация группы: %1 — %2", _rep, _rep call NF_fnc_repName], "none", "", "Растёт от заданий и помощи людям, падает от срывов, угроз и убитых жителей. Она влияет на отношение людей и доступные задания."];
            _rows pushBack ["Контрольные точки","save","", "Список записей кампании и сохранение прогресса хостом."];
            { _x params ["_slot", "_id", "_title"]; _rows pushBack ["В работе: " + _title, "jobcancel", [_slot, _id], "Нажмите «Выполнить», чтобы отказаться от задания (репутация −1)."] } forEach (missionNamespace getVariable ["NF_jobView", []]);
            {
                _x params ["_id", "_key", "_title", "_story", "_pos", "_pool", "_pay", "_jslot", "_tag", "_until", "_town"];
                if (time < _until) then {
                    private _label = switch (_jslot) do { case "air": {"Авиация · "}; case "night": {"Ночь · "}; case "op": {"Операция · "}; default {""} };
                    if (_tag == "urgent") then { _label = "Срочно · " + _label };
                    if (_tag == "coalition") then { _label = "Просьба коалиции · " + _label };
                    private _busy = (missionNamespace getVariable ["NF_jobView",[]]) findIf {(_x select 0) == _jslot} >= 0;
                    private _details = format ["%1<br/><br/>Район: %2 · %3 км<br/>Пул «%4»: +%5<br/>Сведения: +%6%7<br/>Взять в течение %8 мин.",_story,_town,(round ((player distance2D _pos) / 100)) / 10,_pool call NF_fnc_menuName,_pay,[_x] call NF_fnc_jobIntel,[""," (двойная награда)"] select (_tag == "coalition"),ceil ((_until - time) / 60)];
                    if (_key in NF_opField) then { _details = _details + "<br/>На выполнение — 90 минут. Если надолго уйдёте из района, штаб предупредит об отзыве." };
                    if (_busy) then { _details = _details + "<br/>Сначала завершите действующее задание этого вида." };
                    _rows pushBack [_label + _title + " — " + _town,["job","none"] select _busy,_id,_details];
                };
            } forEach (missionNamespace getVariable ["NF_jobBoard", []]);
        };
        case "log": {
            private _auto = (missionNamespace getVariable ["NF_logAuto", createHashMap]) getOrDefault [player call NF_fnc_sideStr, []];
            {
                _rows pushBack [format ["Рейс снабжения: %1 (+%2), сейчас %3", _x call NF_fnc_menuName, (NF_econ get "delivery") get _x, round (_x call NF_fnc_menuPool)], "flight", _x,
                    format ["Самолёт доставит %1 очков в пул «%2».<br/>Один рейс одновременно, около 15 минут вместе с разгрузкой. Прикройте аэродром: борт можно потерять.", (NF_econ get "delivery") get _x, _x call NF_fnc_menuName]];
            } forEach ((NF_econ get "limitPools") + (NF_econ get "ammoPools"));
            {
                _rows pushBack [format ["Автозаказ %1: %2", _x call NF_fnc_menuName, ["выкл", "ВКЛ"] select (_x in _auto)], "auto", _x, "Если пул опустится ниже 40 % стартового и очередь пуста, рейс закажется сам. Можно отметить несколько пулов: первым пойдёт самый пустой."];
            } forEach ((NF_econ get "limitPools") + (NF_econ get "ammoPools"));
            _rows pushBack ["Грузовик снабжения к моей технике", "truck", "", format ["Выедет с ближайшего склада и пополнит боекомплект техники вашей группы. Стоит %1 «инженерные машины» и очки БК.", NF_econ get "truckCost"]];
            _rows pushBack ["Пополнить технику здесь (у базы или склада)", "rearm", "", "Пополняет боекомплект, топливо и чинит технику группы за очки БК."];
        };
        case "own": {
            {
                if (!isNull _x && {({ alive _x } count units _x) > 0}) then {
                    private _n = format ["%1 — %2 чел., %3", groupId _x, { alive _x } count units _x, (getPosATL leader _x) call NF_fnc_placeName];
                    private _g = _x;
                    { _rows pushBack [format ["%1: %2", _n, _x select 0], _x select 1, _g, _x select 2] } forEach [
                        ["ко мне", "sq_follow", "Отряд идёт к вашей нынешней позиции."], ["двигаться (точка на карте)", "sq_move", "Укажите точку на карте."],
                        ["атаковать (точка на карте)", "sq_attack", "Отряд зачистит район точки."], ["занять оборону на месте", "sq_hold", "Отряд держит позицию."],
                        ["передать генералу", "sq_gen", "Отряд переходит под командование нейросети-генерала."]];
                };
            } forEach (missionNamespace getVariable ["NF_mySquads", []]);
            if (_rows isEqualTo []) then { _rows pushBack ["Своих отрядов нет", "none", "", "Купите отряд во вкладке «Пехота и отряды» с получателем «отдельный отряд»."] };
        };
        case "red": {
            _rows pushBack ["На главную базу", "redeploy", objNull, "Переброска всей группы (рядом с вами, пешком) от развёрнутой КШМ или с базы."];
            { if (!isNull _x && {_x call NF_fnc_hqDeployed}) then { _rows pushBack [format ["К КШМ: %1", (getPosATL _x) call NF_fnc_placeName], "redeploy", _x, "Переброска группы к этой КШМ."] } } forEach (missionNamespace getVariable ["NF_hqs", []]);
        };
        default {
            private _entries = NF_catalogTabs getOrDefault [NF_menuTab,[]];
            if (NF_catalogFilter != "") then {
                private _key = [NF_menuTab,NF_catalogFilter,count _entries];
                if (_key isNotEqualTo NF_catalogFilterKey) then {
                    NF_catalogFiltered = _entries select {((NF_catalogSearchText get (_x select 0)) find NF_catalogFilter) >= 0};
                    NF_catalogFilterKey = _key;
                };
                _entries = NF_catalogFiltered;
                if (_entries isEqualTo []) then {_rows pushBack ["Совпадений пока нет","none","","Измените название, страну или код модели."]};
            };
            private _last = (ceil ((count _entries) / 32) - 1) max 0;
            NF_catalogPage = NF_catalogPage min _last;
            if (NF_catalogPage > 0) then {_rows pushBack ["‹ Предыдущая страница","catpage",NF_catalogPage - 1,"Вернуться к предыдущим 32 позициям."]};
            {
                _x params ["_key", "_tab", "_title", "_pool", "_price", "_kind"];
                if (_tab == NF_menuTab) then {
                    private _have = _pool call NF_fnc_menuPool;
                    private _how = switch (_kind) do {
                        case "man"; case "squad"; case "crew"; case "static"; case "air": { "Получатель выбирается справа: своя группа, отдельный отряд или генерал." };
                        case "hq": { "Командно-штабная машина. Доезжаете до места, выходите и выбираете в колёсике «Развернуть КШМ»: она станет точкой возрождения, снабжения и узлом связи." };
                        case "radio": { "Передвижная радиостанция: после минуты стоянки поднимает мачту и расширяет покрытие." };
                        case "mast"; case "relay": { "Ставится там, где вы стоите. Чем выше место, тем дальше покрытие. Работает, только если дотягивается до другой своей станции." };
                        case "depot": { "Точка указывается на карте: своя территория вне мёртвой зоны, не ближе 800 м к другому складу." };
                        case "prop": { "Ставится перед вами." };
                        default { "Выдаётся у базы, склада БК или развёрнутой КШМ." };
                    };
                    _rows pushBack [format ["%1 — %2 %3%4", _title, _price, _pool call NF_fnc_menuName, ["", "  (мало очков)"] select (_have < _price)], "buy", _key,
                        format ["<t size='1.1'>%1</t><br/><br/>Цена: %2 очков, пул «%3» (есть %4)<br/><br/>%5", _title call NF_fnc_talkXml, _price, _pool call NF_fnc_menuName, round _have, _how]];
                };
            } forEach (_entries select [32 * NF_catalogPage,32]);
            if (NF_catalogPage < _last) then {_rows pushBack [format ["Следующая страница ›  (%1/%2)",NF_catalogPage + 1,_last + 1],"catpage",NF_catalogPage + 1,"Открыть следующие 32 позиции."]};
            if (!NF_catalogReady) then {_rows pushBack ["Читаем каталог загруженных модов…","none","","Штатные позиции доступны сразу."]};
        };
    };
    NF_menuRows = _rows;
};

NF_fnc_menuFill = {
    private _d = call NF_fnc_menuDisplay;
    if (isNull _d) exitWith {};
    private _lb = _d getVariable ["nf_list", controlNull];
    private _shop = !(NF_menuTab in ["case","job","log","own","red"]);
    (_d getVariable ["nf_search",controlNull]) ctrlShow _shop;
    (_d getVariable ["nf_searchLabel",controlNull]) ctrlShow _shop;
    private _cur = lbCurSel _lb;
    private _old = NF_menuRows apply { _x select 0 };
    [] call NF_fnc_menuBuild;
    if ((NF_menuRows apply { _x select 0 }) isEqualTo _old && {lbSize _lb == count NF_menuRows}) exitWith {};
    lbClear _lb;
    {
        private _i = _lb lbAdd (_x select 0);
        if ((_x select 0) find "(мало очков)" >= 0) then { _lb lbSetColor [_i, [0.6, 0.6, 0.6, 1]] };
        if ((_x select 0) find "СРОЧНО" == 0) then { _lb lbSetColor [_i, [1, 0.7, 0.4, 1]] };
        if ((_x select 0) find "ВКЛ" >= 0) then { _lb lbSetColor [_i, [0.6, 0.9, 0.6, 1]] };
    } forEach NF_menuRows;
    if (NF_menuRows isNotEqualTo []) then { _lb lbSetCurSel ((_cur max 0) min (count NF_menuRows - 1)) };
};

// выполнить выбранную строку
NF_fnc_menuDo = {
    private _d = call NF_fnc_menuDisplay;
    if (isNull _d) exitWith {};
    private _i = lbCurSel (_d getVariable ["nf_list", controlNull]);
    if (_i < 0 || {_i >= count NF_menuRows}) exitWith {};
    (NF_menuRows select _i) params ["", "_kind", "_data"];
    private _pick = {
        // закрыть окно и ждать щелчка по карте
        NF_menuPick = _this;
        (call NF_fnc_menuDisplay) closeDisplay 1;
        [] spawn { uiSleep 0.1; if (!visibleMap) then { openMap true } };
        hintSilent "Щёлкните по карте: точка. Закрыть карту — отмена.";
    };
    switch (_kind) do {
        case "sx_air_extract": {
            ["WEST", group player, getPosATL player, "extract", player] remoteExecCall ["SX_fnc_airRequest", 2];
        };
        case "sx_air_insert": { ["sx_air_insert", group player] call _pick };
        case "sx_naval_fire": { ["sx_naval_fire", ""] call _pick };
        case "sx_naval_status": {
            [player, getPosATL player] remoteExecCall ["NF_fnc_menuNavalStatusRequest", 2];
        };
        case "sx_weather": {
            private _now = SX_wx;
            private _next = SX_wxNext;
            hint format ["Погода: %1 — %2\nОблачность: %3 · дождь: %4 · туман: %5 · ветер: %6\n\nПрогноз: %7 — %8\nНачало через %9 с",
                _now select 0, _now select 1, _now select 2, _now select 3, _now select 4, _now select 5,
                _next select 0, _next select 1, round (((_next select 2) - serverTime) max 0)];
        };
        case "save": {
            _d closeDisplay 1;
            call NF_fnc_saveOpen;
        };
        case "catpage": {NF_catalogPage = _data; NF_menuRows = []; call NF_fnc_menuFill; (_d getVariable ["nf_list",controlNull]) lbSetCurSel 0};
        case "buy": {
            private _it = _data call NF_fnc_shopItem;
            if ((_it select 5) == "depot") then { ["depot", _data] call _pick } else { [player, _data, NF_menuDest, []] remoteExec ["NF_fnc_shopBuy", 2] };
        };

        case "job": { [player, _data] remoteExec ["NF_fnc_jobAccept", 2]; ["заявка отправлена в штаб", true] call NF_fnc_menuNote };
        case "jobcancel": { [player, _data select 0, _data select 1, "cancel"] remoteExec ["NF_fnc_jobInteract", 2]; ["отказ отправлен", true] call NF_fnc_menuNote };
        case "flight"; case "auto"; case "truck"; case "rearm": { [player, _kind, _data] remoteExec ["NF_fnc_logAction", 2] };
        case "sq_move": { ["move", _data] call _pick };
        case "sq_attack": { ["attack", _data] call _pick };
        case "sq_follow": { [player, _data, "follow", []] remoteExec ["NF_fnc_squadOrder", 2] };
        case "sq_hold": { [player, _data, "hold", []] remoteExec ["NF_fnc_squadOrder", 2] };
        case "sq_gen": { [player, _data, "gen", []] remoteExec ["NF_fnc_squadOrder", 2] };
        case "redeploy": { [player, _data] remoteExec ["NF_fnc_redeploy", 2]; _d closeDisplay 1 };
        default {
            private _h = (missionNamespace getVariable ["SX_menuDo", createHashMap]) getOrDefault [_kind, {}];
            [_kind, _data, _pick] call _h;
        };
    };
};

NF_fnc_menuOpen = {
    if (!isNull (call NF_fnc_menuDisplay) || {isNull player}) exitWith {};
    private _parent = findDisplay 46;
    if (isNull _parent) exitWith {};
    private _d = _parent createDisplay "RscDisplayEmpty";
    if (isNull _d) exitWith {};
    uiNamespace setVariable ["NF_menuDisplayV", _d];
    [_d] call NF_fnc_uiWheel;
    _d displayAddEventHandler ["Unload", { uiNamespace setVariable ["NF_menuDisplayV", displayNull] }];
    NF_menuRows = [];
    private _w = 0.78 * safezoneW;
    private _h = 0.72 * safezoneH;
    private _x0 = safezoneX + (safezoneW - _w) / 2;
    private _y0 = safezoneY + (safezoneH - _h) / 2;
    private _pad = 0.007 * safezoneW;
    private _row = 0.037 * safezoneH;
    private _wT = 0.15 * safezoneW;
    private _wI = 0.22 * safezoneW;
    private _hP = 0.085 * safezoneH;
    private _yM = _y0 + _row + _hP + 2 * _pad;
    private _hM = _h - _row - _hP - 3.5 * _pad - _row;
    private _xL = _x0 + 2 * _pad + _wT;
    private _wL = _w - _wT - _wI - 4 * _pad;
    private _xI = _xL + _wL + _pad;
    private _mk = {
        params ["_cls", "_pos", ["_txt", ""], ["_bg", []]];
        private _c = _d ctrlCreate [_cls, -1];
        _c ctrlSetPosition _pos;
        if (_txt != "") then { _c ctrlSetText _txt };
        if (_bg isNotEqualTo []) then { _c ctrlSetBackgroundColor _bg };
        _c ctrlCommit 0;
        _c
    };
    ["RscText", [_x0, _y0, _w, _h], "", [0.05, 0.07, 0.1, 0.95]] call _mk;
    (["RscText", [_x0 + _pad, _y0 + _pad * 0.4, _w * 0.5, _row], "Командное меню"] call _mk) ctrlSetTextColor [0.75, 0.88, 1, 1];
    private _searchLabel = ["RscText",[_xL,_y0 + _pad * 0.4,_wL * 0.23,_row],"Поиск"] call _mk;
    private _search = ["RscEdit",[_xL + _wL * 0.23,_y0 + _pad * 0.4,_wL * 0.77,_row],NF_catalogFilter] call _mk;
    _search ctrlSetTooltip "Название, страна или класс техники в выбранной категории";
    _d setVariable ["nf_search",_search];
    _d setVariable ["nf_searchLabel",_searchLabel];
    private _pools = ["RscStructuredText", [_x0 + _pad, _y0 + _row + _pad * 0.6, _w - 2 * _pad, _hP], "", [0, 0, 0, 0.4]] call _mk;
    private _tabs = ["RscListBox", [_x0 + _pad, _yM, _wT, _hM]] call _mk;
    private _list = ["RscListBox", [_xL, _yM, _wL, _hM]] call _mk;
    _list ctrlSetFontHeight (0.027 * safezoneH);
    private _info = ["RscStructuredText", [_xI, _yM, _wI, _hM - 2 * (_row + _pad)], "", [0, 0, 0, 0.4]] call _mk;
    private _dest = ["RscCombo", [_xI, _yM + _hM - 2 * _row - _pad, _wI, _row]] call _mk;
    private _do = ["RscButtonMenu", [_xI, _yM + _hM - _row, _wI, _row], "Выполнить"] call _mk;
    private _note = ["RscText", [_x0 + _pad, _yM + _hM + _pad * 0.6, _w - 2 * _pad, _row], "Двойной щелчок — выполнить · Esc — закрыть"] call _mk;
    _note ctrlSetFontHeight (0.028 * safezoneH);
    _note ctrlSetTextColor [0.6, 0.6, 0.6, 1];
    { _d setVariable _x } forEach [["nf_pools", _pools], ["nf_list", _list], ["nf_info", _info], ["nf_note", _note]];
    // «только война» (AW_warOnly, параметр лобби SX_jobs = 0): вкладки «Задания» нет. AW_warOnlyNow публикует сервер
    private _tabList = if (missionNamespace getVariable ["AW_warOnlyNow", missionNamespace getVariable ["AW_warOnly", false]]) then { NF_menuTabs select { (_x select 0) != "job" } } else { NF_menuTabs };
    if ((_tabList findIf { (_x select 0) == NF_menuTab }) < 0) then { NF_menuTab = (_tabList select 0) select 0 };
    {
        private _i = _tabs lbAdd (_x select 1);
        _tabs lbSetData [_i, _x select 0];
        if ((_x select 0) == NF_menuTab) then { _tabs lbSetCurSel _i };
    } forEach _tabList;
    {
        private _i = _dest lbAdd (_x select 1);
        _dest lbSetData [_i, _x select 0];
        if ((_x select 0) == NF_menuDest) then { _dest lbSetCurSel _i };
    } forEach [["team", "Кому: в мою группу"], ["own", "Кому: отдельный отряд (мой)"], ["gen", "Кому: генералу стороны"]];
    _search ctrlAddEventHandler ["KeyUp",{
        params ["_edit"];
        private _updated = toLower (trim ctrlText _edit);
        if (_updated != NF_catalogFilter) then {
            NF_catalogFilter = _updated;
            NF_catalogPage = 0;
            [_edit,_updated] spawn {params ["_c","_q"]; uiSleep 0.22; if (!isNull _c && {_q == NF_catalogFilter}) then {call NF_fnc_menuFill}};
        };
    }];
    _tabs ctrlAddEventHandler ["LBSelChanged", { params ["_c", "_i"]; NF_menuTab = _c lbData _i; NF_catalogPage = 0; NF_menuRows = []; ((ctrlParent _c) getVariable ["nf_info", controlNull]) ctrlSetStructuredText parseText ""; [] call NF_fnc_menuFill }];
    _dest ctrlAddEventHandler ["LBSelChanged", { params ["_c", "_i"]; NF_menuDest = _c lbData _i }];
    _list ctrlAddEventHandler ["LBSelChanged", {
        params ["_c", "_i"];
        if (_i >= 0 && {_i < count NF_menuRows}) then { ((ctrlParent _c) getVariable ["nf_info", controlNull]) ctrlSetStructuredText parseText ((NF_menuRows select _i) select 3) };
    }];
    _list ctrlAddEventHandler ["LBDblClick", { [] call NF_fnc_menuDo }];
    _do ctrlAddEventHandler ["ButtonClick", { [] call NF_fnc_menuDo }];
    [] call NF_fnc_menuPools;
    [] call NF_fnc_menuFill;
    [_d] spawn {
        params ["_d"];
        while { uiSleep 2; !isNull _d } do { [] call NF_fnc_menuPools; [] call NF_fnc_menuFill };
    };
};

// действия на бойце игрока и на КШМ
NF_fnc_menuActions = {
    private _old = missionNamespace getVariable ["NF_menuUnit", objNull];
    if (!isNull _old && {!isNil "NF_menuActs"}) then { { _old removeAction _x } forEach NF_menuActs };
    NF_menuUnit = player;
    NF_menuActs = [
        player addAction ["<t color='#ffd28a'>Командное меню</t>", { [] call NF_fnc_menuOpen }, nil, 0.5, false, true, "", "_this == _target && {vehicle _this == _this}", 3],
        player addAction ["<t color='#9fe09f'>Развернуть КШМ</t>", { [player, cursorObject] remoteExec ["NF_fnc_hqToggle", 2] }, nil, 5, true, true, "", "_this == _target && {vehicle _this == _this} && {!isNull cursorObject} && {cursorObject getVariable ['NF_hq', false]} && {!(cursorObject getVariable ['NF_hqOn', false])} && {alive cursorObject} && {_this distance cursorObject < 10}", 3],
        player addAction ["<t color='#ff9a8a'>Свернуть КШМ</t>", { [player, cursorObject] remoteExec ["NF_fnc_hqToggle", 2] }, nil, 2, false, true, "", "_this == _target && {vehicle _this == _this} && {!isNull cursorObject} && {cursorObject getVariable ['NF_hqOn', false]} && {_this distance cursorObject < 10}", 3]
    ];
    if (isNil { player getVariable "NF_vehActEH" }) then {
        player setVariable ["NF_vehActEH", player addEventHandler ["GetInMan", { params ["_u", "", "_veh"]; if (_u == player) then { [_veh] call NF_fnc_vehActions } }]];
    };
    if (vehicle player != player) then { [vehicle player] call NF_fnc_vehActions };
};

// В технике движок показывает действия машины, а не бойца: «Рация» и «Командное меню» вешаются на саму машину
// (локально, один раз на машину). На бойце эти пункты оставлены только для пешего режима — без дублей.
NF_fnc_vehActions = {
    params [["_veh", objNull, [objNull]]];
    if (isNull _veh || {_veh isKindOf "CAManBase"} || {_veh getVariable ["NF_vehActsSet", false]}) exitWith {};
    _veh setVariable ["NF_vehActsSet", true];
    private _radioPrio = if (isNil "NF_radioUi_cfg") then { 0.6 } else { NF_radioUi_cfg getOrDefault ["priority", 0.6] };
    _veh addAction ["<t color='#9fd0ff'>Рация</t>", { [] call NF_fnc_radioOpen }, nil, _radioPrio, false, true, "",
        "_this == player && {vehicle _this == _target} && {!isNil 'NF_fnc_radioOpen'}", 50];
    _veh addAction ["<t color='#ffd28a'>Командное меню</t>", { [] call NF_fnc_menuOpen }, nil, 0.5, false, true, "",
        "_this == player && {vehicle _this == _target}", 50];
};

[] spawn {
    waitUntil { !isNull player && {time > 2} && {!isNil "NF_shop"} };
    [] call NF_fnc_menuActions;
    if (isClass (configFile >> "CfgPatches" >> "cba_keybinding") && {!isNil "CBA_fnc_addKeybind"}) then {
        ["Южный крест", "nf_menu_open", ["Командное меню", "Задания, покупки, логистика, отряды"], { [] call NF_fnc_menuOpen; true }, {}, [50, [false, true, false]]] call CBA_fnc_addKeybind;
    };
    addMissionEventHandler ["MapSingleClick", {
        params ["", "_pos"];
        if (NF_menuPick isEqualTo []) exitWith {};
        NF_menuPick params ["_kind", "_data"];
        NF_menuPick = [];
        hintSilent "";
        openMap false;
        private _sxPick = (missionNamespace getVariable ["SX_menuPickDo", createHashMap]) getOrDefault [_kind, {}];
        if (_kind in (missionNamespace getVariable ["SX_menuPickDo", createHashMap])) exitWith { [_kind, _data, [_pos select 0, _pos select 1]] call _sxPick };
        if (_kind == "depot") then { [player, _data, "own", [_pos select 0, _pos select 1]] remoteExec ["NF_fnc_shopBuy", 2] }
        else {
            if (_kind == "sx_air_insert") then {
                ["WEST", _data, [_pos select 0, _pos select 1], "insert", player] remoteExecCall ["SX_fnc_airRequest", 2];
            } else {
                if (_kind == "sx_naval_fire") then {
                    ["WEST", [_pos select 0, _pos select 1], "auto", player] remoteExecCall ["SX_fnc_navalRequest", 2];
                } else {
                    [player, _data, _kind, [_pos select 0, _pos select 1]] remoteExec ["NF_fnc_squadOrder", 2];
                };
            };
        };
    }];
    addMissionEventHandler ["Map", { params ["_open"]; if (!_open && {NF_menuPick isNotEqualTo []}) then { NF_menuPick = []; hintSilent "" } }];
    // страховка к GetInMan: посадка скриптом/телепортом миссии событие не всегда даёт (проверка 04.12.2026)
    [] spawn {
        while { true } do {
            sleep 1;
            private _v = vehicle player;
            if (!isNull player && {_v != player} && {!(_v getVariable ["NF_vehActsSet", false])}) then { [_v] call NF_fnc_vehActions };
        };
    };
    while { true } do {
        sleep 5;
        if (!isNull player && {player isNotEqualTo (missionNamespace getVariable ["NF_menuUnit", objNull])}) then { [] call NF_fnc_menuActions };
        if (!isNull player && {vehicle player != player}) then { [vehicle player] call NF_fnc_vehActions };
    };
};
