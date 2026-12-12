// «Южный крест» · слой SX — ключевые цели: ЗРК, РЛС, РСЗО, пусковые крылатых ракет и штабы (КШМ) противника как задания отряду.
// Грузится на КАЖДОЙ машине: учёт целей — на сервере, строка меню — у клиентов.
//
// Цели — НАСТОЯЩИЕ объекты ядра генералов противника, а не отдельные декорации (как было в ЮК):
//   техника генералов стороны SX_sideE (A3W_gens → "vehs") с категорией A3W_cat "air_defense" / "radar" / "missile" / "artillery"
//   (из артиллерии — только РСЗО), и КШМ ракетного штаба ядра (A3WH → "gens" → "list", флаг A3WH_hq).
// Каждый уничтоженный ключевой объект (кем угодно) снимает очки из пулов противника (NF_pools → "EAST") — истощение
// ускоряется, — пишет событие "keytarget" в шину и сводки генералов. Отряду игроков за свой выстрел — репутация.
// Условие победы не меняется (nf\front.sqf: у стороны меньше 10 % суши).
//
// Публичное:
//   SX_ktView (все машины) — [[вид, сколько уничтожено], …] и [[название, [x,y]], …] активных целей
//   SX_ktHooks (сервер) — { params ["_kind", "_obj", "_byPlayers"]; } после уничтожения
// Выключатель: параметр лобби SX_keytargets (0 — выкл).

SX_feat set ["keytargets", (["SX_keytargets", 1] call SX_fnc_param) > 0 && {!(missionNamespace getVariable ["AW_warOnly", false])}];   // «только война» — без них

if (isNil "SX_kt_cfg") then {
    SX_kt_cfg = createHashMapFromArray [
        ["scan",     30],      // с: пересмотр целей
        ["check",    5],       // с: проверка живых заданий
        ["maxTasks", 5],       // заданий одновременно
        ["perKind",  2],       // заданий одного вида одновременно
        ["fuzz",     250],     // м: точность разведки — точка задания смещена не больше чем на столько
        ["moveRe",   700],     // м: цель ушла дальше — точка задания обновляется
        ["maxDist",  15000],   // м: цели дальше от отряда игроков в задания не попадают
        // вид → [название, [[пул противника, очки], …], репутация отряду, вес (больше — важнее)]
        ["kinds", createHashMapFromArray [
            ["sam",     ["ЗРК",                     [["static", 300], ["a_ad", 200]], 2, 3]],
            ["radar",   ["РЛС",                     [["static", 200], ["air", 200]], 2, 3]],
            ["mlrs",    ["РСЗО",                    [["mlrs", 350], ["a_arty", 150]], 2, 2]],
            ["missile", ["пусковая крылатых ракет", [["mlrs", 450]], 3, 2]],
            ["hq",      ["штаб (КШМ)",              [["man", 150], ["light", 150], ["heavy", 150], ["arty", 150], ["mlrs", 150], ["eng", 150], ["air", 150], ["static", 150]], 4, 4]]
        ]]
    ];
};
if (isNil "SX_ktHooks") then { SX_ktHooks = [] };

// ------------------------------------------------------------------ клиент: строка меню
if (hasInterface) then {
    SX_menuRows pushBack {
        if !("keytargets" call SX_fnc_on) exitWith { [] };
        private _v = missionNamespace getVariable ["SX_ktView", []];
        if (_v isEqualTo []) exitWith { [] };
        _v params [["_stats", [], [[]]], ["_live", [], [[]]]];
        private _kinds = SX_kt_cfg get "kinds";
        private _done = (_stats select { (_x select 1) > 0 }) apply { format ["%1 — %2", (_kinds getOrDefault [_x select 0, [_x select 0]]) select 0, _x select 1] };
        private _list = _live apply { format ["%1 — %2 км", _x select 0, (round (((_x select 1) distance2D (getPosATL player)) / 100)) / 10] };
        [[format ["Ключевые цели: в работе %1, уничтожено %2", count _live, count _done], "none", "",
            format ["Цели — настоящие ЗРК, РЛС, РСЗО, пусковые и штабы генералов противника. Каждая уничтоженная снимает очки из его запасов.<br/><br/>В работе:<br/>%1<br/><br/>Уничтожено:<br/>%2",
                if (_list isEqualTo []) then { "нет" } else { _list joinString "<br/>" },
                if (_done isEqualTo []) then { "пока ничего" } else { _done joinString "<br/>" }]]]
    };
};

// ------------------------------------------------------------------ сервер
// класс → это РСЗО? (кэш; классификация экономики nf\economy.sqf)
SX_fnc_ktIsMlrs = {
    private _c = _this;
    if (isNil "SX_ktMlrs") then { SX_ktMlrs = createHashMap };
    private _hit = SX_ktMlrs getOrDefault [_c, -1];
    if (_hit isEqualType true) exitWith { _hit };
    private _r = if (isNil "NF_fnc_econIsMlrs") then { false } else { _c call NF_fnc_econIsMlrs };
    SX_ktMlrs set [_c, _r];
    _r
};

// [машина] → вид ключевой цели или ""
SX_fnc_ktKind = {
    params ["_v"];
    if (_v getVariable ["A3WH_hq", false]) exitWith { "hq" };
    private _cat = _v getVariable ["A3W_cat", ""];
    if (_cat == "") then { _cat = (group (effectiveCommander _v)) getVariable ["A3W_cat", ""] };
    switch (_cat) do {
        case "air_defense": { "sam" };
        case "radar": { "radar" };
        case "missile": { "missile" };
        case "artillery": { if ((typeOf _v) call SX_fnc_ktIsMlrs) then { "mlrs" } else { "" } };
        default { "" };
    }
};

// [объект] → точка задания со смещением «точности разведки»
SX_fnc_ktFuzz = {
    params ["_v"];
    private _p = (getPosATL _v) getPos [random (SX_kt_cfg get "fuzz"), random 360];
    [round (_p select 0), round (_p select 1), 0]
};

// кто получает задания: отряд игроков, а без него — вся сторона игроков
SX_fnc_ktOwner = {
    if (!isNil "NF_playerGroup" && {!isNull NF_playerGroup}) exitWith { NF_playerGroup };
    SX_sideW
};

// ищет новые цели и выдаёт задания (сервер, scheduled)
SX_fnc_ktScan = {
    if !(call NF_fnc_warOn) exitWith {};
    private _cfg = SX_kt_cfg;
    private _kinds = _cfg get "kinds";
    private _free = (_cfg get "maxTasks") - count SX_ktLive;
    if (_free <= 0) exitWith {};
    // откуда считать расстояние: командир отряда игроков или любой игрок
    private _ref = [];
    private _own = call SX_fnc_ktOwner;
    if (_own isEqualType grpNull && {alive leader _own}) then { _ref = getPosATL leader _own } else {
        private _pl = (call NF_fnc_utilPlayers) select { alive _x };
        if (_pl isNotEqualTo []) then { _ref = getPosATL (_pl select 0) };
    };
    if (_ref isEqualTo []) exitWith {};
    private _byKind = createHashMap;
    { private _k = _y get "kind"; _byKind set [_k, (_byKind getOrDefault [_k, 0]) + 1] } forEach SX_ktLive;
    private _cands = [];
    {
        private _gid = _x;
        private _g = A3W_gens getOrDefault [_gid, createHashMap];
        if ((_g getOrDefault ["side", sideUnknown]) isEqualTo SX_sideE) then {
            private _list = +(_g getOrDefault ["vehs", []]);
            if (!isNil "A3WH") then { _list append ((((A3WH getOrDefault ["gens", createHashMap]) getOrDefault [_gid, createHashMap]) getOrDefault ["list", []])) };
            {
                if (!isNull _x && {alive _x} && {!(_x getVariable ["SX_kt", false])}) then {
                    private _d = _x distance2D _ref;
                    if (_d < (_cfg get "maxDist")) then {
                        private _k = [_x] call SX_fnc_ktKind;
                        if (_k != "") then { _cands pushBack [_d / ((_kinds get _k) select 3), _x, _k, _gid] };
                    };
                };
            } forEach _list;
        };
    } forEach (missionNamespace getVariable ["A3W_genIds", []]);
    _cands sort true;
    {
        _x params ["", "_v", "_k", "_gid"];
        if (_free > 0 && {(_byKind getOrDefault [_k, 0]) < (_cfg get "perKind")}) then {
            _free = _free - 1;
            _byKind set [_k, (_byKind getOrDefault [_k, 0]) + 1];
            [_v, _k, _gid] call SX_fnc_ktAdd;
        };
    } forEach _cands;
};

// [машина, вид, генерал] → задание на цель
SX_fnc_ktAdd = {
    params ["_v", "_k", "_gid"];
    private _info = (SX_kt_cfg get "kinds") get _k;
    private _name = _info select 0;
    private _dname = getText (configOf _v >> "displayName");
    SX_ktSeq = SX_ktSeq + 1;
    private _tid = format ["SX_kt_%1", SX_ktSeq];
    private _p = [_v] call SX_fnc_ktFuzz;
    _v setVariable ["SX_kt", true];
    // кто уничтожил: MPKilled срабатывает и там, где машина не локальна (её мог забрать HC); пишет только сервер
    _v addMPEventHandler ["MPKilled", {
        params ["_v", "_killer", "_inst"];
        if (!isServer) exitWith {};
        _v setVariable ["SX_ktKiller", if (isNull _inst) then { _killer } else { _inst }];
    }];
    private _loss = ((_info select 1) apply { format ["%1 −%2", (_x select 0) call NF_fnc_econName, _x select 1] }) joinString ", ";
    [call SX_fnc_ktOwner, _tid, [
        format ["Разведка: %1 противника (%2) — %3. Точность около %4 м. Уничтожьте его: противник потеряет запасы (%5).",
            _name, _dname, [_p] call SX_fnc_placeText, SX_kt_cfg get "fuzz", _loss],
        format ["Ключевая цель: %1", _name], ""
    ], _p, "CREATED", 2, true, "destroy", true] call BIS_fnc_taskCreate;
    SX_ktLive set [_tid, createHashMapFromArray [
        ["obj", _v], ["kind", _k], ["gen", _gid], ["task", _tid], ["pos", _p], ["mark", getPosATL _v], ["name", _name], ["dname", _dname], ["t0", time]
    ]];
    SX_ktDirty = true;
    ["KT", format ["цель %1: %2 %3 (%4) %5", _tid, _name, typeOf _v, _gid, [_p] call SX_fnc_placeText]] call SX_fnc_log;
};

// [запись] → цель уничтожена
SX_fnc_ktDone = {
    params ["_rec"];
    private _v = _rec get "obj";
    private _k = _rec get "kind";
    private _info = (SX_kt_cfg get "kinds") get _k;
    _info params ["_name", "_lossTbl", "_rep"];
    private _txt = [];
    {
        _x params ["_pool", "_pts"];
        ["EAST", _pool, -_pts, format ["уничтожен ключевой объект: %1", _name]] call NF_fnc_poolAdd;
        _txt pushBack format ["%1 −%2", _pool call NF_fnc_econName, _pts];
    } forEach _lossTbl;
    private _pos = getPosATL _v;
    private _killer = _v getVariable ["SX_ktKiller", objNull];
    private _byUs = !isNull _killer && {isPlayer _killer || {[_killer] call NF_fnc_isPlayerGroup}};
    if (_byUs) then { [_rep, format ["Уничтожена ключевая цель: %1", _name]] call NF_fnc_repAdd };
    [_rec get "task", "SUCCEEDED", true] call BIS_fnc_taskSetState;
    SX_ktStats set [_k, (SX_ktStats getOrDefault [_k, 0]) + 1];
    private _w = (call NF_fnc_utilPlayers) select { (_x distance2D _pos) < 2000 };
    ["keytarget", _pos, format ["Уничтожен ключевой объект противника: %1 (%2)", _name, _rec get "dname"], [
        ["side", "EAST"], ["witnesses", count _w], ["objs", [_v]], ["scale", 2], ["data", [_k, _rec get "gen", _byUs]]
    ]] call SX_fnc_event;
    ["EAST", format ["Потерян ключевой объект: %1 (%2) — %3. Списано из запасов: %4", _name, _rec get "dname", [_pos] call SX_fnc_placeText, _txt joinString ", "]] call NF_fnc_eventSide;
    ["WEST", format ["Уничтожен ключевой объект противника: %1 (%2) — %3", _name, _rec get "dname", [_pos] call SX_fnc_placeText]] call NF_fnc_eventSide;
    ["Ключевая цель", format ["Уничтожена: %1 (%2). Запасы противника: %3.", _name, _rec get "dname", _txt joinString ", "]] call NF_fnc_notify;
    ["KT", format ["%1 уничтожена: %2 %3, отрядом игроков: %4", _rec get "task", _name, typeOf _v, _byUs]] call SX_fnc_log;
    { if (_x isEqualType {}) then { isNil { [_k, _v, _byUs] call _x } } } forEach SX_ktHooks;
};

// проверка живых заданий (сервер)
SX_fnc_ktCheck = {
    private _cfg = SX_kt_cfg;
    {
        private _id = _x;
        private _rec = SX_ktLive get _id;
        private _v = _rec get "obj";
        private _k = _rec get "kind";
        call {
            if (isNull _v) exitWith {
                // объект убран без гибели (конец партии, уборка) — задание снимается
                [_rec get "task", "CANCELED", true] call BIS_fnc_taskSetState;
                SX_ktLive deleteAt _id;
                SX_ktDirty = true;
            };
            // КШМ брошена (ядро сняло флаг A3WH_hq) — для противника штаб потерян так же, как уничтоженный
            if (!alive _v || {_k == "hq" && {_v getVariable ["A3WH_lost", false]}}) exitWith {
                [_rec] call SX_fnc_ktDone;
                SX_ktLive deleteAt _id;
                SX_ktDirty = true;
            };
            if ((_v distance2D (_rec get "mark")) > (_cfg get "moveRe")) then {
                private _p = [_v] call SX_fnc_ktFuzz;
                _rec set ["pos", _p];
                _rec set ["mark", getPosATL _v];
                [_rec get "task", _p] call BIS_fnc_taskSetDestination;
                SX_ktDirty = true;
            };
        };
    } forEach (keys SX_ktLive);
    if (SX_ktDirty) then {
        SX_ktDirty = false;
        private _stats = (keys (_cfg get "kinds")) apply { [_x, SX_ktStats getOrDefault [_x, 0]] };
        private _live = [];
        { private _p = _y get "pos"; _live pushBack [format ["%1 (%2)", _y get "name", _y get "dname"], [_p select 0, _p select 1]] } forEach SX_ktLive;
        SX_ktView = [_stats, _live];
        publicVariable "SX_ktView";
    };
};

// сохранение: только счёт уничтоженного (объекты генералов сохраняет и восстанавливает ядро, задания выдаются заново)
SX_fnc_ktSave = { if (isNil "SX_ktStats") then { [] } else { SX_ktStats toArray false } };
SX_fnc_ktLoad = {
    params [["_v", [], [[]]]];
    if (isNil "SX_ktStats") exitWith {};
    { if (_x isEqualType [] && {count _x == 2} && {(_x select 0) isEqualType ""} && {(_x select 1) isEqualType 0}) then { SX_ktStats set [_x select 0, _x select 1] } } forEach _v;
    SX_ktDirty = true;
};

if (isServer && {"keytargets" call SX_fnc_on} && {isNil "SX_ktLoop"}) then {
    SX_ktLive = createHashMap;       // id задания → запись
    SX_ktStats = createHashMap;      // вид → уничтожено
    SX_ktSeq = 0;
    SX_ktDirty = true;
    SX_saveHooks pushBack ["keytargets", "SX_fnc_ktSave", "SX_fnc_ktLoad"];
    SX_ktLoop = [] spawn {
        waitUntil { sleep 5; time > 60 };
        private _nextScan = 0;
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            sleep (SX_kt_cfg get "check");
            if ("keytargets" call SX_fnc_on && {!(missionNamespace getVariable ["NF_saveRestoring", false])}) then {
                call SX_fnc_ktCheck;
                if (time >= _nextScan) then {
                    _nextScan = time + (SX_kt_cfg get "scan");
                    call SX_fnc_ktScan;
                };
            };
        };
    };
};
