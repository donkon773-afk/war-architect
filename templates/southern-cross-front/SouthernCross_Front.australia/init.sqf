// «Южный крест · Фронт» — загрузка модулей. Контракт: docs/SOUTHERN_CROSS_FRONT.md.
// Выполняется на каждой машине (в одиночной игре — один раз: она и сервер, и клиент).
// Сбой или отсутствие файла не роняет остальные: каждый модуль грузится отдельно и пишется в журнал («SX|LOAD|…» в RPT).

NF_loaded = [];
private _load = {
    params ["_file"];
    if !(fileExists _file) exitWith { diag_log text format ["SX|LOAD|нет файла %1", _file] };
    private _t = diag_tickTime;
    call compile preprocessFileLineNumbers _file;
    NF_loaded pushBack _file;
    diag_log text format ["SX|LOAD|%1 за %2 мс", _file, round ((diag_tickTime - _t) * 1000)];
};

// 1. Общие данные, ядро SX, заглушки и облик сторон
{ [_x] call _load } forEach [
    "nf\config.sqf", "nf\world.sqf",
    "aw_scenario.sqf",      // сценарий конструктора Architect War (карта, стороны, ресурсы, территории, армии); нет файла — как есть
    "nf\util.sqf",
    "sx\core.sqf", "nf\stubs.sqf",
    "nf\coalition.sqf", "nf\appearance.sqf"
];
// Eden может повторно использовать прежнюю конфигурацию при перезапуске предпросмотра.
if (isNil "NF_fnc_zeusConfigure") then { ["nf\zeus.sqf"] call _load };

// 1а. Стартовый выбор сторон и фракций (перенос DCW): модули войны грузятся только после него
["sx\setup.sqf"] call _load;
// стартовая пауза: мир стоит, пока ведущий выбирает стороны и подбирает снаряжение (снимает экран снаряжения sx\loadout.sqf)
["sx\hold.sqf"] call _load;
if (isNil "SX_setupDone") then { diag_log text "SX|LOAD|ждём стартовый выбор сторон" };
waitUntil { uiSleep 0.25; missionNamespace getVariable ["SX_setupDone", false] };
call SX_fnc_setupLocal;
if (isServer) then { call SX_fnc_setupServer };

// списки подписчиков на события модулей и фаза войны (сразу фаза 2 — полномасштабная война)
if (isNil "NF_townHooks") then { NF_townHooks = [] };
if (isNil "NF_phaseHooks") then { NF_phaseHooks = [] };
if (isNil "NF_winHooks") then { NF_winHooks = [] };
NF_phase = 2;
if (isNil "NF_winner") then { NF_winner = "" };

// точка возрождения для сетевой игры (маркер стороны игроков у её базы) ставит SX_fnc_setupServer

// 2. Серверные модули (порядок важен: фронт и экономика раньше приказов)
if (isServer) then {
    { [_x] call _load } forEach ["nf\front.sqf", "nf\economy.sqf", "nf\supply.sqf", "nf\ammo.sqf"];
};

// сообщения War Kit (РЭБ, дроны) — в сводку генералам стороны и в чат её игрокам
if (isServer) then {
    BFW_onEvent = {
        params ["_side", "_text"];
        [["EAST", "WEST"] select (_side == SX_sideW), _text] call NF_fnc_eventSide;
        private _to = allPlayers select { side group _x == _side };
        if (_to isNotEqualTo []) then { _text remoteExecCall ["systemChat", _to] };
    };
};

// 3. Модули движка (сервер и клиент)
// wk_civradio — сразу после net.sqf (переименует гражданские частоты до копии WK_baseFreqs в wk_comms);
// wk_ew — после wk_comms (оборачивает NF_fnc_netJam из net.sqf, его меню — в «Южный крест»)
{ [_x] call _load } forEach ["nf\net.sqf", "nf\wk_civradio.sqf", "nf\wk_radio.sqf", "nf\radio.sqf", "nf\wk_comms.sqf", "nf\wk_ew.sqf"];

if (isServer) then {
    { [_x] call _load } forEach ["nf\orders.sqf"];
};
{ [_x] call _load } forEach ["nf\perf.sqf"];
if (isServer) then {
    { [_x] call _load } forEach ["nf\ambient.sqf", "nf\civilians.sqf"];
};
{ [_x] call _load } forEach [
    "nf\talk.sqf", "nf\obey.sqf", "nf\rp.sqf", "nf\personal.sqf",
    "nf\hq.sqf", "nf\save.sqf", "nf\cells.sqf",
    "nf\missions.sqf", "nf\ops.sqf", "nf\live.sqf",
    "nf\shop.sqf", "nf\catalog.sqf", "nf\smooth.sqf",
    "nf\client.sqf", "nf\repair.sqf", "nf\squad.sqf",
    // WarKit: службы (скорая, полиция, народная милиция; только сервер, после live.sqf), просьбы жителей (после talk.sqf) и режим «Антистасис»
    "nf\wk_services.sqf", "nf\wk_events.sqf", "nf\wk_antistasi.sqf"
];

// 4. Надстройки «Южного креста» (на всех машинах: функции клиента, HC и сервера)
{ [_x] call _load } forEach [
    "sx\newmods.sqf", "sx\airlift.sqf", "sx\naval.sqf",
    "sx\dlcships.sqf",      // корабли из DLC (Jets, Expeditionary Forces, Apex): строго после sx\naval.sqf — оборачивает его функции
    "sx\worldsim.sqf", "sx\broadcast.sqf",
    "sx\designate.sqf",     // целеуказание текстом: обязательно после nf\squad.sqf
    // ЧВК Sharp End International: люди и группы. Раньше модулей ниже — они читают SX_pmc
    "sx\pmc_roster.sqf", "sx\pmc.sqf",
    // личности обычных бойцов обеих армий: после pmc_roster (не повторять позывные), до nf\squad-разговоров
    "sx\personas.sqf",
    // спецподразделения: бонусы бойцам командира роли special (сервер раздаёт, применяется там, где боец локален)
    "sx\special.sqf",
    // перенос механик старого «Южного креста» (docs\SX_MERGE_TABLE.md); score — раньше hcshop, firemenu, camps
    "sx\strongpoints.sqf", "sx\keytargets.sqf", "sx\flyby.sqf", "sx\abm.sqf",
    "sx\score.sqf", "sx\hcshop.sqf", "sx\firemenu.sqf", "sx\camps.sqf",
    "sx\sidejobs.sqf", "sx\villages.sqf", "sx\talkmenu.sqf",
    "sx\arsenal.sqf", "sx\loadout.sqf", "sx\medevac.sqf", "sx\convoys.sqf", "sx\cleanup.sqf",
    // группа ГУР «Warhammer», сюжет и запросы коалиции (после pmc.sqf: берёт его группы, речь и нейросеть)
    "sx\gur.sqf"
];

// 4а. Подмена составов выбранными фракциями (после загрузки ambient, civilians, airlift)
call SX_fnc_setupApply;

// 5. Только клиент (окна и радиопанель)
if (hasInterface) then {
    { [_x] call _load } forEach ["nf\radio_ui.sqf", "nf\menu.sqf"];
};

// 6. Время и динамическая погода
if (isServer) then { [] execVM "weather.sqf" };

diag_log text format ["SX|LOAD|готово: %1 файлов", count NF_loaded];
