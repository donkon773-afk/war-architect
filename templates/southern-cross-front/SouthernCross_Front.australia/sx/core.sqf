// «Южный крест · Фронт» — ядро слоя SX: общие функции надстроек этой миссии. Грузится на сервере, HC и клиентах
// сразу после nf\config.sqf, nf\world.sqf, nf\util.sqf и ДО остальных модулей (их код может звать SX_* при загрузке).
//
// Что здесь:
//   SX_fnc_log, SX_fnc_param, SX_feat (выключатели подсистем из параметров лобби), SX_fnc_on
//   SX_fnc_basePos, SX_fnc_landPos, SX_fnc_seaPos, SX_fnc_isWater, SX_fnc_placeText
//   SX_fnc_hcCount, SX_fnc_budget (потолки подсистем под число HC), SX_fnc_noHC (группу не отдавать HC)
//   SX_fnc_ownerDo (выполнить именованную функцию у владельца объекта/группы)
//   Шина событий мира: SX_fnc_event (создать), SX_fnc_eventsNear, SX_fnc_eventsSince, SX_eventHooks (подписчики)
//
// Шина событий — единственный источник правды для эфира: в эфир и в ответы штаба попадает только то, что записано здесь,
// а записывается сюда только то, что РЕАЛЬНО создано в игре (объекты события хранятся в записи).

SX_version = "0.1";

// ["TAG", "текст"] → строка RPT «SX|TAG|текст»
SX_fnc_log = {
    params [["_tag", "LOG", [""]], ["_text", "", [""]]];
    diag_log text format ["SX|%1|%2", _tag, _text];
};

// ["имяПараметра", значениеПоУмолчанию] → значение параметра лобби (в одиночной игре и в редакторе — по умолчанию)
SX_fnc_param = {
    params [["_name", "", [""]], ["_def", 0, [0]]];
    if (!isMultiplayer) exitWith { _def };
    private _v = [_name, _def] call BIS_fnc_getParamValue;
    if (isNil "_v" || {!(_v isEqualType 0)}) then { _def } else { _v }
};

// Выключатели подсистем: параметр лобби SX_<имя> = 0 выключает подсистему целиком (окно для слабого сервера и для отладки).
SX_feat = createHashMapFromArray [
    ["naval",     (["SX_naval", 1] call SX_fnc_param) > 0],      // флот сторон
    ["newmods",   (["SX_newmods", 1] call SX_fnc_param) > 0],    // техника и дроны новых модов
    ["worldsim",  (["SX_worldsim", 2] call SX_fnc_param) > 0],   // события мира
    ["broadcast", (["SX_broadcast", 1] call SX_fnc_param) > 0],  // эфир с физическими ведущими
    ["airlift",   (["SX_airlift", 1] call SX_fnc_param) > 0],    // вертолётный десант
    ["weather",   (["SX_weather", 2] call SX_fnc_param) > 0]     // динамическая погода
];
// насыщенность мира: 1 — редко, 2 — обычно, 3 — густо (параметр SX_worldsim)
SX_worldLevel = (["SX_worldsim", 2] call SX_fnc_param) max 0;
// "naval" call SX_fnc_on → подсистема включена?
SX_fnc_on = { SX_feat getOrDefault [_this, false] };

// Режим и снабжение из лобби (Architect War): 0 — как в сценарии конструктора (aw_scenario.sqf), иначе параметр важнее.
// Грузится после aw_scenario.sqf и раньше модулей, которые читают AW_warOnly и AW_supplyMode.
private _jobs = ["SX_jobs", 0] call SX_fnc_param;
if (_jobs == 1) then { AW_warOnly = false };
if (_jobs == 2) then { AW_warOnly = true };
private _sup = ["SX_supply", 0] call SX_fnc_param;
if (_sup in [1, 2, 3]) then { AW_supplyMode = ["auto", "air", "ground"] select (_sup - 1) };
// Стартовая пауза (sx\hold.sqf): пока ведущий выбирает стороны и снаряжение, мир стоит. Ударные циклы проверяют её сами.
SX_fnc_held = { missionNamespace getVariable ["SX_hold", false] };

// Точки подключения модулей слоя SX (чтобы новый модуль не правил общие файлы движка):
//   SX_menuRows   — клиент: код без аргументов → массив строк [подпись, вид, данные, описание] для вкладки «Южный крест» меню;
//   SX_menuDo     — клиент: вид → код [вид, данные, _pick]; _pick = { [видТочки, данные] call _pick } просит щелчок по карте;
//   SX_menuPickDo — клиент: видТочки → код [видТочки, данные, [x,y]] после щелчка по карте;
//   SX_saveHooks  — сервер: [ключ, "SX_fnc_xSave", "SX_fnc_xLoad"]; запись: call → любое значение; загрузка: [значение] call.
if (isNil "SX_menuRows") then { SX_menuRows = [] };
if (isNil "SX_menuDo") then { SX_menuDo = createHashMap };
if (isNil "SX_menuPickDo") then { SX_menuPickDo = createHashMap };
if (isNil "SX_saveHooks") then { SX_saveHooks = [] };

// сторона ("WEST"/"EAST") → [x,y,0] главной базы (после запуска войны — база генералов)
SX_fnc_basePos = { _this call NF_fnc_basePos };

SX_fnc_isWater = {
    params [["_p", [0, 0, 0], [[]]]];
    surfaceIsWater [_p select 0, _p select 1]
};

// [центр, радиус, свободныйРадиус, наклон] → сухая ровная точка [x,y,0] не дальше радиуса; не нашлось — ближайшая сухая; совсем нет — [].
// Дёшево: до 40 проб isFlatEmpty по спирали. Зовите вне кадра, где это возможно (scheduled).
SX_fnc_landPos = {
    params [["_c", [0, 0, 0], [[]]], ["_r", 300, [0]], ["_clear", 8, [0]], ["_grad", 0.25, [0]]];
    private _c2 = [_c select 0, _c select 1, 0];
    private _found = [];
    private _dry = [];
    for "_i" from 0 to 39 do {
        // exitWith внутри then вышел бы только из then, поэтому цикл гасится условием
        if (_found isEqualTo []) then {
            private _p = _c2 getPos [_r * sqrt (_i / 39), _i * 137.5];
            if !(surfaceIsWater _p) then {
                if (_dry isEqualTo []) then { _dry = _p };
                if ((_p isFlatEmpty [_clear, -1, _grad, _clear max 4, 0, false, objNull]) isNotEqualTo []) then { _found = _p };
            };
        };
    };
    if (_found isEqualTo []) then { _found = _dry };
    if (_found isEqualTo []) exitWith { [] };
    [_found select 0, _found select 1, 0]
};

// [центр, радиус, минГлубина] → точка на воде [x,y,0] глубже минГлубины (м) не дальше радиуса или []
SX_fnc_seaPos = {
    params [["_c", [0, 0, 0], [[]]], ["_r", 800, [0]], ["_depth", 12, [0]]];
    private _c2 = [_c select 0, _c select 1, 0];
    private _found = [];
    for "_i" from 0 to 47 do {
        private _p = _c2 getPos [_r * sqrt (_i / 47), _i * 137.5];
        if (surfaceIsWater _p && {(getTerrainHeightASL _p) < (0 - _depth)}) exitWith { _found = _p };
    };
    if (_found isEqualTo []) exitWith { [] };
    [_found select 0, _found select 1, 0]
};

// [позиция] → «1,2 км СВ от Леоноры»-подобный текст (обёртка NF_fnc_placeName, терпит nil и пустые позиции)
SX_fnc_placeText = {
    // принимает и [позиция], и [объект], и саму позицию [x,y,z] без обёртки (так зовёт часть старого кода)
    private _p = if (_this isEqualType [] && {count _this > 0}) then { _this select 0 } else { _this };
    if (isNil "_p") exitWith { "" };
    if (_p isEqualType 0) then { _p = _this };
    if (_p isEqualType objNull) then { _p = if (isNull _p) then { [] } else { getPosATL _p } };
    if !(_p isEqualType []) exitWith { "" };
    if (count _p < 2) exitWith { "" };
    _p call NF_fnc_placeName
};

// → число подключённых headless-клиентов
SX_fnc_hcCount = { count ((entities "HeadlessClient_F") select { isPlayer _x }) };

// Потолки подсистем слоя SX. Расчёт на 2 HC; при 3 HC потолки подняты, без HC — урезаны.
// "ключ" call SX_fnc_budget → число. Ключи: ships (боевых кораблей на сторону), boats (катеров на сторону), helis (транспортных бортов на
// сторону одновременно в воздухе), events (живых событий мира одновременно), actors (физических персонажей эфира и служб),
// civTalk (гражданских «разговорных» сцен одновременно), fpv (FPV/барражирующих одновременно на сторону сверх War Kit).
SX_budgetTable = createHashMapFromArray [
    //            0 HC  1 HC  2 HC  3+ HC
    ["ships",   [  4,    4,    5,    6]],
    ["boats",   [  2,    2,    3,    4]],
    ["helis",   [  1,    2,    3,    4]],
    ["events",  [  2,    3,    5,    7]],
    ["actors",  [ 10,   14,   20,   26]],
    ["civTalk", [  1,    2,    3,    4]],
    ["fpv",     [  2,    3,    4,    6]]
];
SX_fnc_budget = {
    private _row = SX_budgetTable getOrDefault [_this, [1, 1, 1, 1]];
    private _n = _row select ((missionNamespace getVariable ["SX_hc", 0]) min 3);
    // насыщенность мира влияет только на «мирные» потолки
    if (_this in ["events", "civTalk"]) then { _n = round (_n * ([0, 0.6, 1, 1.5] select (SX_worldLevel min 3))) };
    _n
};

// [группа] → группа остаётся на сервере: её не забирает ни балансир A3 Optimizer, ни встроенная раздача миссии.
// Нужно тому, чьи приказы сервер отдаёт локальными командами без пересылки владельцу.
SX_fnc_noHC = {
    params [["_g", grpNull, [grpNull]]];
    if (isNull _g) exitWith {};
    { _g setVariable [_x, true, true] } forEach ["A3OPT_noTransfer", "A3OPT_noHC", "NF_noHC", "acex_headless_blacklist"];
};

// [объект|группа, "имяФункции", аргументы] → выполнить глобальную функцию там, где цель локальна (сервер — сразу, иначе владельцу).
// Передаётся ИМЯ функции, а не код: по сети уходит только строка и аргументы.
SX_fnc_ownerDo = {
    params [["_t", objNull, [objNull, grpNull]], ["_fn", "", [""]], ["_args", []]];
    if (isNull _t || {_fn == ""}) exitWith {};
    if (local _t) exitWith { _args call (missionNamespace getVariable [_fn, {}]) };
    if (!isServer) exitWith { [_t, _fn, _args] remoteExecCall ["SX_fnc_ownerDo", 2] };
    private _o = if (_t isEqualType grpNull) then { groupOwner _t } else { owner _t };
    if (_o > 0) then { _args remoteExecCall [_fn, _o] };
};

// ------------------------------------------------------------------ шина событий мира (только сервер хранит и раздаёт)
// Запись события — HashMap:
//   id (число), t (serverTime создания), day ("день N, ЧЧ:ММ" игровое время), kind (строка: crash, accident, fire, shooting, raid, convoy,
//   naval, strike, airlift, medevac, arrest, protest, weather, broadcast, power, missing, smuggle, …), pos [x,y,0], place (текст места),
//   text (одна фраза, что произошло — от третьего лица, без домыслов), side ("WEST"/"EAST"/"GUER"/"CIV"/""), witnesses (сколько людей видело),
//   objs (объекты события в игре — обломки, машины, люди), actors (имена участников-персонажей), scale (1 местное … 3 вся страна),
//   aired (HashMap: канал → serverTime выхода в эфир), open (событие ещё идёт).
if (isServer) then {
    if (isNil "SX_events") then { SX_events = [] };
    if (isNil "SX_eventSeq") then { SX_eventSeq = 0 };
};
if (isNil "SX_eventHooks") then { SX_eventHooks = [] };       // код, получает запись события; ошибки подписчика не роняют шину

// [kind, pos, text, opts] call SX_fnc_event → запись (HashMap) или createHashMap вне сервера.
// opts — массив пар: ["side","WEST"], ["witnesses",12], ["objs",[...]], ["actors",["..."]], ["scale",2], ["open",true], ["data",любое]
SX_fnc_event = {
    params [["_kind", "", [""]], ["_pos", [0, 0, 0], [[], objNull]], ["_text", "", [""]], ["_opts", [], [[]]]];
    if (!isServer) exitWith { createHashMap };
    if (_pos isEqualType objNull) then { _pos = getPosATL _pos };
    _pos = [_pos param [0, 0], _pos param [1, 0], 0];
    SX_eventSeq = SX_eventSeq + 1;
    private _e = createHashMapFromArray [
        ["id", SX_eventSeq], ["t", serverTime], ["kind", _kind], ["pos", _pos], ["place", [_pos] call SX_fnc_placeText], ["text", _text],
        ["day", format ["день %1, %2", (missionNamespace getVariable ["SX_dayNo", 1]), [dayTime, "HH:MM"] call BIS_fnc_timeToString]],
        ["side", ""], ["witnesses", 0], ["objs", []], ["actors", []], ["scale", 1], ["open", false], ["aired", createHashMap], ["data", []]
    ];
    { if (_x isEqualType [] && {count _x >= 2} && {(_x select 0) isEqualType ""}) then { _e set [_x select 0, _x select 1] } } forEach _opts;
    SX_events pushBack _e;
    if (count SX_events > 160) then { SX_events deleteRange [0, (count SX_events) - 160] };
    ["EVENT", format ["#%1 %2 | %3 | %4 | свидетелей %5", _e get "id", _kind, _e get "place", _text, _e get "witnesses"]] call SX_fnc_log;
    { private _h = _x; if (_h isEqualType {}) then { isNil { [_e] call _h } } } forEach SX_eventHooks;
    _e
};

// [позиция, радиус, неСтаршеСекунд] → события рядом, свежие первыми
SX_fnc_eventsNear = {
    params [["_p", [0, 0, 0], [[], objNull]], ["_r", 3000, [0]], ["_age", 3600, [0]]];
    if (isNil "SX_events") exitWith { [] };
    if (_p isEqualType objNull) then { _p = getPosATL _p };
    private _out = SX_events select { ((_x get "pos") distance2D _p) <= _r && {(serverTime - (_x get "t")) <= _age} };
    reverse _out;
    _out
};

// [неСтаршеСекунд, минМасштаб] → свежие события нужного масштаба, свежие первыми
SX_fnc_eventsSince = {
    params [["_age", 1800, [0]], ["_scale", 1, [0]]];
    if (isNil "SX_events") exitWith { [] };
    private _out = SX_events select { (serverTime - (_x get "t")) <= _age && {(_x get "scale") >= _scale} };
    reverse _out;
    _out
};

// [запись] → короткая строка для сводки/подсказки ИИ: «день 1, 06:40 · 2,1 км С от Леоноры · что произошло»
SX_fnc_eventLine = {
    params [["_e", createHashMap, [createHashMap]]];
    format ["%1 · %2 · %3", _e getOrDefault ["day", ""], _e getOrDefault ["place", ""], _e getOrDefault ["text", ""]]
};

// ------------------------------------------------------------------ служебное: число HC и проверка якорей мира (сервер)
if (isServer && {isNil "SX_coreLoop"}) then {
    SX_hc = 0;
    SX_dayNo = 1;
    SX_coreLoop = [] spawn {
        waitUntil { time > 3 };
        // якоря городов, оказавшиеся в воде, сдвигаются на ближайшую сушу (карта могла обновиться; координаты проверялись без игры)
        private _moved = 0;
        {
            private _p = _x select 1;
            if (surfaceIsWater [_p select 0, _p select 1]) then {
                private _l = [[_p select 0, _p select 1, 0], 1800, 6, 0.4] call SX_fnc_landPos;
                if (_l isNotEqualTo []) then {
                    _x set [1, [round (_l select 0), round (_l select 1)]];
                    _moved = _moved + 1;
                    ["WORLD", format ["якорь «%1» был в воде, сдвинут в %2", _x select 0, _x select 1]] call SX_fnc_log;
                } else {
                    ["WORLD", format ["якорь «%1» в воде, суши в 1800 м нет: %2", _x select 0, _p]] call SX_fnc_log;
                };
            };
        } forEach NF_towns;
        if (_moved > 0) then { publicVariable "NF_towns" };
        ["CORE", format ["слой SX %1: карта %2 (%3 м), подсистемы %4", SX_version, worldName, worldSize, (keys SX_feat) select { SX_feat get _x }]] call SX_fnc_log;
        private _lastHour = dayTime;
        while { true } do {
            private _n = call SX_fnc_hcCount;
            if (_n != SX_hc) then {
                SX_hc = _n;
                publicVariable "SX_hc";
                ["CORE", format ["headless-клиентов: %1; потолки: кораблей %2, бортов %3, событий %4", _n, "ships" call SX_fnc_budget, "helis" call SX_fnc_budget, "events" call SX_fnc_budget]] call SX_fnc_log;
            };
            if (dayTime < _lastHour) then { SX_dayNo = SX_dayNo + 1; publicVariable "SX_dayNo" };
            _lastHour = dayTime;
            sleep 20;
        };
    };
};
