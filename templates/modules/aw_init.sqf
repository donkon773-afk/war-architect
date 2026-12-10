// War Architect · модули сценария (templates\modules). Подключение в init.sqf миссии:
//     [] execVM "aw\aw_init.sqf";
// Выполняется на каждой машине. Настройки — AW_cfg (HashMap); миссия может задать её раньше, иначе берутся значения ниже.
// Каждый модуль грузится отдельно: сбой одного не роняет остальные (строка "AW|LOAD|..." в RPT).
//
//   view   — дальность прорисовки: пешком / авиация (и камера дрона) / Зевс, с удержанием после посадки
//   hcfix  — отряды High Command слушаются приказов, даже если кто-то остановил командира doStop
//   hold   — стартовая пауза, пока ведущий подбирает снаряжение в Арсенале
//   ew     — РЭБ: чужие дроны в зоне глушилки падают, запуск FPV в зону РЭБ запрещён (AW_fnc_ewCanLaunch)
//   naval  — классы кораблей: сначала проверенный список, потом найденные в конфиге загруженных модов
//   weather — время суток и живая погода с правдивым прогнозом (AW_wx, AW_wxNext)
//   fpv    — ударные FPV-дроны и коптеры со сбросом гранат (AW_fnc_fpvStrike, AW_fnc_fpvDrop); с War Kit — его дроны
//   radio  — связь подразделений: вышки, узлы баз, ретрансляторы, рельеф, погода, глушение; слабая связь задерживает приказ
//   bridge — мост ИИ-командующего: один контракт (приказ / сводка / проверка покупки) для a3mcp_war и BlackFox Bridge
//   cleanup — уборка тел, обломков, брошенного оружия и пустой техники вдали от игроков
//   repair — полевой ремонт техники игроком и бойцом-инженером
//
// Общие настройки: "sides" — воюющие стороны, "bases" — HashMap "WEST"/"EAST"/"GUER" → [x, y] (иначе метки respawn_*).

if (isNil "AW_cfg") then { AW_cfg = createHashMap };
{
    _x params ["_k", "_v"];
    if !(_k in AW_cfg) then { AW_cfg set [_k, _v] };
} forEach [
    ["modules",     ["view", "hcfix", "hold", "ew", "naval"]],
    // view
    ["viewGround",  7000], ["objGround", 2400],
    ["viewAir",     12000], ["objAir", 10000],
    ["viewZeus",    12000], ["objZeus", 6000],
    ["airHold",     25],
    // hold
    ["holdRadius",  5000], ["holdClock", 0.1], ["holdMax", 1800],
    // ew
    ["ewRadius",    800],
    ["ewClasses",   ["Sania_with_tripod", "Volnorez_1", "B_Radar_System_01_F", "O_Radar_System_02_F"]],
    ["ewStep",      2],
    ["ewWarKit",    true],      // есть мод War Kit — включить его станции РЭБ (диапазоны, пеленг, метки на карте)
    ["ewDelay",     60],        // с после стартовой паузы до развёртывания станций War Kit
    ["ewAuto",      1],         // без War Kit: столько глушилок поставить у базы каждой стороны (0 — не ставить)
    ["ewPlaceClasses", ["Sania_with_tripod", "Volnorez_1", "Land_PortableLongRangeRadio_F"]],
    // общие для новых модулей
    ["sides",       [west, east]], ["bases", createHashMap], ["notify", true],
    // weather
    ["weatherLevel", 2],        // 0 — погода не меняется, 1 — редко, 2 — часто, 3 — очень часто
    ["weatherTime", 0],         // ускорение времени (0 — не трогать)
    ["weatherHour", -1],        // час начала (−1 — не трогать дату миссии)
    ["weatherStart", ""],       // начальное состояние: clear, fair, cloudy, overcast, drizzle, rain, storm, fog, haze, dust
    ["weatherDust", false],     // пыльная мгла и буря (для пустынных карт)
    // fpv
    ["fpvCap",      2],         // дронов стороны в воздухе одновременно
    ["fpvAuto",     true],      // стороны сами применяют дроны по замеченным целям
    ["fpvEvery",    [240, 420]],// с между применениями у стороны
    ["fpvFrom",     [1000, 2000]], // м от цели до точки пуска
    ["fpvDelay",    150],       // с после стартовой паузы до первых дронов
    ["fpvWarKit",   true],      // есть мод War Kit — дронами управляет он (FPV, барражирующие, наземные роботы)
    // radio
    ["radioNodeRadius", 7200], ["radioLow", 0.25], ["radioMin", 0.10],
    ["radioDelay",  25],        // с задержки нового приказа при слабой связи
    ["radioLoss",   0.5],       // вероятность потери приказа ИИ-командующего, когда связи нет совсем
    ["radioStep",   20],        // с: проверка связи групп на сервере
    ["radioTowers", "auto"],    // вышки карты: "auto" — стороне ближайшей базы, "all" — всем, "none" — не учитывать
    ["radioTowerMax", 40], ["radioClasses", []],
    // bridge
    ["bridgeAiSide", sideUnknown], // сторона, которой командует ИИ через BlackFox Bridge (не задана — вторая из "sides")
    ["bridgeBfSitrep", true],
    // cleanup
    ["cleanTick", 30], ["cleanDist", 1500], ["cleanBody", 300], ["cleanWreck", 420], ["cleanHolder", 240],
    ["cleanEmpty", 900],        // с без экипажа до удаления пустой техники (0 — пустую технику не трогать)
    ["cleanBaseKeep", 600], ["cleanRays", 80], ["cleanMax", 40],
    // repair
    ["repairKitFloor", 0.3],    // до какого повреждения чинит ремкомплект без инженера
    // naval
    ["shipClasses", createHashMap], ["boatClasses", createHashMap]
];

AW_fnc_log = { params ["_tag", "_text"]; diag_log text format ["AW|%1|%2", _tag, _text] };

// ---------- общие помощники модулей ----------
// → игроки без headless-клиентов
AW_fnc_players = { allPlayers - (entities "HeadlessClient_F") };

// [сторона] → [x, y, 0] базы стороны или [] (AW_cfg "bases", иначе метка respawn_west / respawn_east / respawn_guerrila)
AW_fnc_basePos = {
    params [["_side", west, [west]]];
    private _b = AW_cfg get "bases";
    private _p = if (_b isEqualType createHashMap) then { _b getOrDefault [str _side, []] } else { [] };
    if (count _p < 2) then {
        private _name = switch (_side) do { case west: { "respawn_west" }; case east: { "respawn_east" }; case resistance: { "respawn_guerrila" }; default { "respawn_civilian" } };
        private _i = allMapMarkers findIf { ((toLower _x) find _name) == 0 };
        if (_i >= 0) then { _p = getMarkerPos (allMapMarkers select _i) };
    };
    if (count _p < 2) exitWith { [] };
    [_p select 0, _p select 1, 0]
};

// [сторона, текст] → строка в чат игрокам стороны (AW_cfg "notify" = false — молчать)
AW_fnc_notifySide = {
    params [["_side", west, [west]], ["_text", "", [""]]];
    if (!(AW_cfg get "notify") || {_text == ""}) exitWith {};
    private _to = (call AW_fnc_players) select { side group _x == _side };
    if (_to isNotEqualTo []) then { _text remoteExecCall ["systemChat", _to] };
};

// Сервер, scheduled: ["ew" | "uas", задержка с] → включён ли War Kit. Ждёт конца стартовой паузы, пишет старт и базы в BFW_cfg
// и запускает серверный цикл War Kit, если сценарий не включил его сам. В BFW_cfg пишем напрямую: BFW_fnc_configure
// отклоняет вызовы, пришедшие по сети не с сервера (ошибка из журнала «Фронта» от 2026-12-06: РЭБ ждал 36 минут).
AW_fnc_warKit = {
    params [["_key", "ew", [""]], ["_delay", 60, [0]]];
    if (!isServer || {isNil "BFW_cfg"} || {isNil "BFW_fnc_ewServer"} || {isNil "BFW_fnc_uasServer"}) exitWith { false };
    waitUntil { sleep 2; time > 5 && {!(missionNamespace getVariable ["AW_hold", false])} };
    private _set = createHashMapFromArray [[_key, true], [_key + "Start", time + _delay]];
    // War Kit знает только запад и восток; базы — [запад, восток] (так их читает BFW_fnc_warPicture)
    private _bases = [west, east] apply { [_x] call AW_fnc_basePos };
    if (_bases findIf { _x isEqualTo [] } < 0 && {(BFW_cfg getOrDefault ["bases", []]) isEqualTo []}) then {
        _set set ["bases", _bases apply { [_x select 0, _x select 1] }];
    };
    { BFW_cfg set [_x, _y] } forEach _set;
    publicVariable "BFW_cfg";
    if (_key == "ew" && {isNil "BFW_ewOn"}) then { [] spawn BFW_fnc_ewServer };
    if (_key == "uas" && {isNil "BFW_uasFlying"}) then { [] spawn BFW_fnc_uasServer };
    ["WARKIT", format ["%1 включён: старт через %2 с, базы %3", _key, _delay, BFW_cfg getOrDefault ["bases", []]]] call AW_fnc_log;
    true
};

// Порядок загрузки: пауза и погода раньше тех, кто на них смотрит; незнакомые модули — после знакомых, в порядке списка.
private _order = ["view", "hcfix", "hold", "weather", "ew", "fpv", "radio", "bridge", "naval", "cleanup", "repair"];
private _asked = AW_cfg get "modules";
private _load = (_order select { _x in _asked }) + (_asked select { !(_x in _order) });

private _dir = "aw\";
{
    private _file = _dir + "aw_" + _x + ".sqf";
    if (fileExists _file) then {
        private _t = diag_tickTime;
        call compile preprocessFileLineNumbers _file;
        ["LOAD", format ["%1 за %2 мс", _file, round ((diag_tickTime - _t) * 1000)]] call AW_fnc_log;
    } else {
        ["LOAD", format ["нет файла %1", _file]] call AW_fnc_log;
    };
} forEach _load;
