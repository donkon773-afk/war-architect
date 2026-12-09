// «Южный крест · Фронт» — плавность: прогрев моделей, очередь покупок, замер рывков, подтягивание отставших. Сервер и клиент.
// Замеры 23.11: первое создание класса техники 50–300 мс, второе 1–4 мс; покупки через мост шли одним кадром (до 3,8 с).
if (!isNil "NF_smoothLoaded") exitWith {};
NF_smoothLoaded = true;

NF_smooth_cfg = createHashMapFromArray [
    ["warmStep",    0.30],    // пауза между классами в меню выбора
    ["warmMax",     36],      // предзагрузка только частых классов и недавних покупок
    ["histMax",     60],      // сколько купленных классов помнит профиль
    ["buyGap",      1.5],     // с между поставками очереди
    ["buyFps",      18],      // ниже — очередь ждёт
    ["buyWait",     10],      // с: но не дольше этого
    ["queueMax",    40],
    ["perfSpike",   250],     // мс: кадр дольше — строка SPIKE в журнал
    ["perfHitch",   100],     // мс: кадр дольше — рывок
    ["sitEvery",    8],      // с: фоновый пересчёт сводок миссии
    // отставшие: дистанции ×2 (сектор был ~2,5 км, стал 4–5; базы 18 км)
    ["pullEvery",   10],     // с между полными проходами по группам
    ["pullLag",     640],    // м от ведущего: отстал (было 320)
    ["pullFar",    1600],    // м: оторвался (было 800) — подтянуть, даже если группа уже встала
    ["pullStuck",     8],    // м за проход: меньше — стоит. Не ×2, иначе обычный шаг сойдёт за застревание
    ["pullStuckT",  120],    // с без хода, прежде чем «застрял» (переброска 8–18 км, паузы длиннее)
    ["pullPlayer",  800],    // м: ближе к игроку не переносить никогда
    ["pullView",   2500]     // м: ближе и рельеф не закрывает — считаем, что игрок видит
];
// не прогреваем: скрипты этих модов ругаются при мгновенном удалении
NF_smooth_skip = ["lavad_", "pook_bgm109"];

// класс → прогреть модель и конфиг на этой машине (объект живёт один кадр под землёй)
NF_fnc_warm = {
    private _c = _this;
    if (_c == "" || {_c in NF_warmed} || {!isClass (configFile >> "CfgVehicles" >> _c)} || {_c isKindOf "CAManBase"}) exitWith { false };
    NF_warmed set [_c, true];
    private _l = toLower _c;
    if ((NF_smooth_skip findIf { (_l find _x) >= 0 }) >= 0) exitWith { false };
    // прячем и удаляем не сразу: скрипты модов (Warrior, LAV-AD) через 5 с обращаются к машине и падают на пустом объекте
    private _v = _c createVehicleLocal [-300 - 40 * (count NF_warmed), -300, 0];
    if (!isNull _v) then {
        _v allowDamage false;
        _v enableSimulation false;
        _v hideObject true;
        [_v] spawn { params ["_v"]; sleep 8; deleteVehicle _v };
    };
    true
};
if (isNil "NF_warmed") then { NF_warmed = createHashMap };

// список классов для прогрева: магазин, техника окружения, самолёты снабжения, станции и то, что покупали в прошлых партиях
NF_fnc_warmList = {
    private _l = [];
    { private _h = _y; { _l pushBackUnique (_h getOrDefault [_x, ""]) } forEach ["light", "apc", "ifv", "tank", "hmg", "gmg"] } forEach (missionNamespace getVariable ["NF_amb_cls", createHashMap]);
    { _l pushBackUnique ([NF_net_cfg getOrDefault [_x, []]] call NF_fnc_firstClass) } forEach (["mobileWest", "mobileEast"] select { !isNil "NF_net_cfg" });
    { _l pushBackUnique _x } forEach ["CUP_B_C130J_Cargo_GB", "Flex_CUP_IAF_C130J_Cargo", "B_MRAP_01_F", "CUP_B_MTVR_Ammo_USMC", "CUP_O_Ural_Reammo_RU"];
    private _hist = profileNamespace getVariable ["NF_warmHist", []];
    if (_hist isEqualType []) then {
        {if (_x isEqualType "") then {_l pushBackUnique _x}} forEach (_hist select [(count _hist - 10) max 0]);
    };
    (_l - [""]) select [0, NF_smooth_cfg get "warmMax"]
};

// прогрев моделей в первые секунды: экрана выбора начала нет, война уже идёт
[] spawn {
    private _dl = diag_tickTime + 30;
    waitUntil { uiSleep 0.5; time > 2 && {diag_tickTime > _dl || {!isNil "NF_shop" && {!isNil "NF_net_cfg"}}} };
    uiSleep 2;
    private _t0 = diag_tickTime;
    private _n = 0;
    private _list = call NF_fnc_warmList;
    {
        private _at = diag_tickTime;
        if (_x call NF_fnc_warm) then {
            _n = _n + 1;
            private _ms = round (1000 * (diag_tickTime - _at));
            if (_ms >= 80) then {["PERFSTEP",format ["прогрев %1 · %2 мс",_x,_ms]] call NF_fnc_log};
            uiSleep (NF_smooth_cfg get "warmStep");
        };
    } forEach _list;
    ["SMOOTH", format ["прогрев: классов %1 из %2 за %3 с", _n, count _list, round (diag_tickTime - _t0)]] call NF_fnc_log;
};

// горожанки: их анимации (мод BMS) грузятся с первой появившейся женщиной — 0,7–1,9 с одним кадром посреди игры (25.11).
// Грузим до начала и держим одну скрытую, чтобы движок их не выгрузил.
if (hasInterface) then {
    [] spawn {
        waitUntil { uiSleep 0.5; time > 1 && {!isNil "NF_femaleCivClasses"} && {!isNil "NF_fnc_log"} };
        private _c = NF_femaleCivClasses findIf { (getText (configFile >> "CfgVehicles" >> _x >> "moves")) != "CfgMovesMaleSdr" };
        if (_c < 0) exitWith {};
        private _t0 = diag_tickTime;
        NF_warmWoman = (NF_femaleCivClasses select _c) createVehicleLocal [-600, -600, 0];
        if (isNull NF_warmWoman) exitWith {};
        NF_warmWoman allowDamage false;
        NF_warmWoman hideObject true;
        NF_warmWoman enableSimulation false;
        uiSleep 1;
        ["SMOOTH", format ["анимации горожанок загружены за %1 с", (diag_tickTime - _t0 - 1) toFixed 1]] call NF_fnc_log;
    };
};

// пехота окружения и третьей силы: модели и текстуры подгружаются заранее и без рывка (preloadObject не создаёт объект)
if (hasInterface) then {
    [] spawn {
        waitUntil { uiSleep 1; time > 4 && {!isNil "NF_fnc_log"} && {!isNil "NF_cell_cls" || {!isServer}} };
        private _l = [];
        { private _h = _y; { _l pushBackUnique (_h getOrDefault [_x, ""]) } forEach ["sl", "rifle", "mg", "at", "medic", "marksman", "gl"] } forEach (missionNamespace getVariable ["NF_amb_cls", createHashMap]);
        { _l pushBackUnique _y } forEach (missionNamespace getVariable ["NF_cell_cls", createHashMap]);
        _l = (_l - [""]) select { isClass (configFile >> "CfgVehicles" >> _x) };
        private _t0 = diag_tickTime;
        {
            private _c = _x;
            private _till = diag_tickTime + 2.5;
            waitUntil { uiSleep 0.1; (50 preloadObject _c) || {diag_tickTime > _till} };
            uiSleep 1;
        } forEach _l;
        ["SMOOTH", format ["прогрев пехоты: классов %1 за %2 с", count _l, round (diag_tickTime - _t0)]] call NF_fnc_log;
    };
};

// ================= замер рывков (как PERF v2 «Южного креста», на машине с экраном) =================
if (hasInterface) then {
    NF_pfDt = [];
    NF_pfLast = diag_tickTime;
    NF_pfMade = [];            // созданные за кадр объекты и число убитых — для самописца
    NF_pfDead = 0;
    NF_pfSpikeAt = 0;
    NF_pfNote = "";            // что делалось последним (очередь покупок и т. п.) — для разбора рывков
    addMissionEventHandler ["EachFrame", {
        private _t = diag_tickTime;
        private _ms = (_t - NF_pfLast) * 1000;
        NF_pfDt pushBack _ms;
        NF_pfLast = _t;
        // самописец: что случилось в кадре дольше perfSpike (не чаще раза в секунду)
        if (_ms > (NF_smooth_cfg get "perfSpike") && {_t > NF_pfSpikeAt}) then {
            NF_pfSpikeAt = _t + 1;
            [round _ms,isGameFocused,visibleMap,!isNull findDisplay 312,NF_pfMade,NF_pfDead,diag_activeScripts,NF_pfNote] spawn {
                ["SPIKE",format (["%1 мс | в фокусе %2 | карта %3 | зевс %4 | создано %5 | убито %6 | скриптов %7 | %8"] + _this)] call NF_fnc_log;
            };
        };
        if (NF_pfMade isNotEqualTo []) then { NF_pfMade = [] };
        NF_pfDead = 0;
    }];
    addMissionEventHandler ["EntityCreated", { params ["_e"]; private _c = typeOf _e; if (_c != "" && {count NF_pfMade < 12}) then { NF_pfMade pushBack _c } }];
    addMissionEventHandler ["EntityKilled", { NF_pfDead = NF_pfDead + 1 }];
    [] spawn {
        while { true } do {
            uiSleep 60;
            private _d = [];
            isNil { _d = NF_pfDt; NF_pfDt = [] };
            private _n = count _d;
            if (_n > 10) then {
                private _sum = 0;
                { _sum = _sum + _x } forEach _d;
                private _h50 = { _x > 50 } count _d;
                private _h100 = { _x > 100 } count _d;
                private _h500 = { _x > 500 } count _d;
                _d sort false;
                ["PERF2", format ["fps %1 | 1%2-low %3 | худший кадр %4 мс | кадров >50 мс %5, >100 мс %6, >500 мс %7 | юнитов %8, техники %9, скриптов %10 | дальность %11/%12",
                    round (1000 * _n / (_sum max 1)), "%", round (1000 / ((_d select (floor (_n * 0.01))) max 1)), round (_d select 0), _h50, _h100, _h500,
                    count allUnits, count vehicles, diag_activeScripts select 0, round viewDistance, round (getObjectViewDistance select 0)]] call NF_fnc_log;
            };
        };
    };
};

// ================= сервер =================
if (!isServer) exitWith {};
NF_buyQ = [];                  // [gen, class, n, at, pool, cost, men, cat]
NF_buyNow = [];                // заказ в работе (его цена и люди ещё считаются обещанными)
NF_buyDirect = "";             // жетон поставки, которую сейчас исполняет очередь (такой приказ идёт мимо очереди)
NF_econHold = -1;              // до этого времени подгонка очков ядра ждёт: очередь проводит покупку
NF_sitCache = createHashMap;   // генерал → [время, текст]

// [gen, class, n, at] → ["ok"|"error", текст] или nil (пусть решает ядро). Зовётся из приказов: без sleep.
NF_fnc_buyEnqueue = {
    params ["_gen", "_cls", "_n", "_at"];
    if (isNil "A3W_catalog" || {isNil "A3W_gens"} || {!(_gen in A3W_gens)}) exitWith { nil };
    private _ent = A3W_catalog getOrDefault [toLower _cls, []];
    if (count _ent < 4) exitWith { nil };
    _ent params ["_cname", "_cat", "_price"];
    if (count NF_buyQ >= (NF_smooth_cfg get "queueMax")) exitWith { ["error", "очередь поставок переполнена — подождите хода"] };
    private _why = [_gen, _cls, _n] call A3W_missionBuyCheck;
    if (_why == "" && {!isNil "A3WH_fnc_buyCheck"}) then { _why = [_gen, _cls] call A3WH_fnc_buyCheck };
    if (_why != "") exitWith { ["error", _why] };
    private _g = A3W_gens get _gen;
    private _unit = round (_price * ((_g getOrDefault ["mult", createHashMap]) getOrDefault [_cat, 1]));
    private _side = _g getOrDefault ["sideStr", ""];
    private _pool = [_cname, _cat] call NF_fnc_poolOf;
    // уже обещанное из этого пула
    private _res = 0;
    { if ((_x select 4) == _pool && {((A3W_gens getOrDefault [_x select 0, createHashMap]) getOrDefault ["sideStr", ""]) == _side}) then { _res = _res + (_x select 5) } } forEach (NF_buyQ + NF_buyNow);
    private _have = [_side, _pool] call NF_fnc_poolGet;
    if (_have - _res < _unit * _n) exitWith { ["error", format ["мало очков лимита «%1»: нужно %2, есть %3 (ещё %4 обещано прежним заказам)", _pool call NF_fnc_econName, _unit * _n, floor _have, round _res]] };
    // предел категории вместе с заказанным
    private _isGrp = (toLower (_cname select [0, 4])) == "grp:";
    private _men = 1;
    if (_isGrp) then {
        private _cfg = configFile >> "CfgGroups";
        { _cfg = _cfg >> _x } forEach ((_cname select [4]) splitString "/");
        _men = count ("true" configClasses _cfg);
    };
    private _cap = (_g getOrDefault ["caps", createHashMap]) getOrDefault [_cat, -1];
    private _add = if (_isGrp) then { _n * _men } else { _n };
    private _q = 0;
    { if ((_x select 0) == _gen && {(_x select 7) == _cat}) then { _q = _q + (_x select 6) } } forEach (NF_buyQ + NF_buyNow);
    private _cur = if (isNil "A3W_fnc_catCount") then { 0 } else { [_gen, _cat] call A3W_fnc_catCount };
    if (_cap >= 0 && {_cur + _q + _add > _cap}) exitWith { ["error", format ["лимит «%1»: %2 + %3 (заказано %4) > %5", _cat, _cur, _add, _q, _cap]] };
    // по одной единице за раз; техника парами остаётся одной группой
    private _chunk = if (_isGrp) then { 1 } else { [2, 5] select (_cname isKindOf "CAManBase") };
    private _left = _n;
    while { _left > 0 } do {
        private _k = _chunk min _left;
        NF_buyQ pushBack [_gen, _cname, _k, _at, _pool, _unit * _k, [_k, _k * _men] select _isGrp, _cat];
        _left = _left - _k;
    };
    ["ok", format ["заказано %1 x%2 за %3: группа будет создана в ближайшую минуту, номер — в следующих сводках. До точки за несколько километров идти дольше — ведите группу по номеру", _cname, _n, _unit * _n]]
};

// исполнить одну поставку (scheduled: создание бойцов само распределяется по кадрам)
NF_fnc_buyDeliver = {
    params ["_gen", "_cls", "_n", "_at"];
    private _veh = if ((toLower (_cls select [0, 4])) == "grp:") then { "" } else { _cls };
    if (_veh != "" && {!(_veh isKindOf "CAManBase")}) then {
        if (isMultiplayer) then { _veh remoteExec ["NF_fnc_warm", -2] };      // гости прогревают модель у себя
        if (_veh call NF_fnc_warm) then { sleep 0.6 };
        private _h = profileNamespace getVariable ["NF_warmHist", []];
        if !(_h isEqualType []) then { _h = [] };
        if !(_veh in _h) then {
            _h pushBack _veh;
            if (count _h > (NF_smooth_cfg get "histMax")) then { _h deleteAt 0 };
            profileNamespace setVariable ["NF_warmHist", _h];
        };
    };
    private _tok = format ["%1_%2", diag_tickTime, random 1e6];
    private _args = [["class", _cls], ["n", _n], ["nfq", _tok]];
    if (_at isNotEqualTo []) then { _args pushBack ["at", _at] };
    NF_buyDirect = _tok;
    NF_econHold = time + 30;       // срок, а не флаг: сбой в покупке не остановит экономику
    private _r = [_gen, [["buy", _args]]] call A3WX_fnc_orders;
    NF_econHold = -1;
    NF_buyDirect = "";
    call NF_fnc_econSync;
    private _one = if (_r isEqualType [] && {_r isNotEqualTo []}) then { _r select 0 } else { [] };
    if (count _one >= 3 && {(_one select 1) == "error"}) then {
        [[_gen], format ["ПОСТАВКА отменена (%1): %2", _cls, _one select 2]] call A3W_fnc_event;
        ["SMOOTH", format ["%1: поставка %2 отменена: %3", _gen, _cls, _one select 2]] call NF_fnc_log;
    };
};

[] spawn {
    private _c = NF_smooth_cfg;
    while { true } do {
        sleep 0.5;
        if !(call NF_fnc_warOn) then { NF_buyQ = [] };          // война кончилась — заказы не переходят в следующую
        if (NF_buyQ isNotEqualTo [] && {!(missionNamespace getVariable ["NF_saveHold", false])} && {call NF_fnc_warOn} && {!isNil "A3WX_fnc_orders"}) then {
            // ждём запаса по кадру, но не вечно
            private _t = time;
            waitUntil { sleep 0.2; isDedicated || {diag_fps >= (_c get "buyFps")} || {time - _t > (_c get "buyWait")} };
            if (NF_buyQ isEqualTo [] || {!(call NF_fnc_warOn)}) then { continue };
            private _e = NF_buyQ deleteAt 0;
            NF_buyNow = [_e];
            [_e select 0, _e select 1, _e select 2, _e select 3] call NF_fnc_buyDeliver;
            NF_buyNow = [];
            sleep (_c get "buyGap");
        };
    };
};

// Сводка ядра (100–210 мс одним кадром на каждый ход генерала) считается в планировщике: штаб просит и забирает готовое.
NF_sitCore = createHashMap;          // генерал → готовая сводка
NF_sitJob = createHashMap;
NF_fnc_sitAsk = {
    params [["_gen", "", [""]]];
    if (isNil "A3W_gens" || {!(_gen in A3W_gens)} || {isNil "A3W_fnc_sitrep"}) exitWith { false };
    if !(scriptDone (NF_sitJob getOrDefault [_gen, scriptNull])) exitWith { true };
    // сводку не забрали (штаб не дождался) — её события не теряются, а уходят в следующую
    private _old = NF_sitCore deleteAt _gen;
    private _carry = if (isNil "_old") then { [] } else { (_old select 0) param [5, []] };
    NF_sitJob set [_gen, [_gen, _carry] spawn {
        params ["_gen", "_carry"];
        private _r = [[_gen] call A3W_fnc_sitrep];
        sleep 0.01;
        _r append [
            if (isNil "A3WX_fnc_sitrepExtra") then { [] } else { [_gen] call A3WX_fnc_sitrepExtra },
            missionNamespace getVariable ["A3W_winner", ""]
        ];
        sleep 0.01;
        _r append [
            if (isNil "A3WM_fnc_extra") then { [] } else { [_gen] call A3WM_fnc_extra },
            if (isNil "A3WR") then { "" } else { A3WR getOrDefault ["why", ""] }
        ];
        sleep 0.01;
        _r append [
            if (isNil "A3WI_fnc_intel") then { [] } else { [_gen] call A3WI_fnc_intel },
            if (isNil "A3WH_fnc_state") then { [] } else { [_gen] call A3WH_fnc_state }
        ];
        if (_carry isNotEqualTo [] && {count (_r select 0) > 5}) then { (_r select 0) set [5, _carry + ((_r select 0) select 5)] };
        NF_sitCore set [_gen, _r];
    }];
    true
};
NF_fnc_sitTake = {                   // готовая сводка или [] (ещё считается)
    params [["_gen", "", [""]]];
    if !(_gen in NF_sitCore) exitWith { [] };
    NF_sitCore deleteAt _gen
};

// фоновые сводки миссии: мост забирает готовый текст
[] spawn {
    waitUntil { sleep 1; !isNil "NF_fnc_sitBuild" };
    while {(missionNamespace getVariable ["NF_winner",""]) == ""} do {
        if (call NF_fnc_warOn) then {
            NF_sitSide = createHashMap;
            {
                private _t = [_x] call NF_fnc_sitBuild;
                NF_sitCache set [_x, [time, _t]];
                sleep 0.2;
            } forEach (missionNamespace getVariable ["A3W_genIds", []]);
        };
        sleep (NF_smooth_cfg get "sitEvery");
    };
};

// Подтягивание отставших на перебросках 8–18 км. Только сервер (ниже выхода !isServer).
// Перенос у владельца: не в поле зрения и не ближе 800 м к игроку. Квота — массив, чтобы счётчик жил внутри forEach.
// [позиция, игроки] → точку не видно и она не ближе 800 м
NF_fnc_smoothHidden = {
    params [["_p", [0, 0, 0], [[]]], ["_eyes", [], [[]]]];
    if ((count _p) < 2) exitWith { false };
    private _ok = true;
    private _near = (NF_smooth_cfg getOrDefault ["pullPlayer", 800]) max 800;
    private _view = NF_smooth_cfg getOrDefault ["pullView", 2500];
    {
        if (_ok && {alive _x}) then {
            private _pp = getPosATL _x;
            private _d = _pp distance2D _p;
            if (_d < _near) then {
                _ok = false;
            } else {
                if (_d < _view) then {
                    private _eye = ATLToASL [_pp select 0, _pp select 1, (_pp select 2) + 2];
                    private _aim = ATLToASL [_p select 0, _p select 1, 1.7];
                    if !(terrainIntersectASL [_eye, _aim]) then { _ok = false };
                };
            };
        };
    } forEach _eyes;
    _ok
};
// [объект, позиция, игроки] → перенести у владельца
NF_fnc_smoothPull = {
    params [["_ent", objNull, [objNull]], ["_pos", [], [[]]], ["_eyes", [], [[]]]];
    if (!isServer || {isNull _ent} || {!alive _ent} || {(count _pos) < 2} || {isNil "NF_fnc_netCall"}) exitWith { false };
    if (_ent isKindOf "Air" || {_ent isKindOf "Ship"} || {_ent isKindOf "StaticWeapon"}) exitWith { false };
    _pos = [_pos select 0, _pos select 1, 0];
    if (surfaceIsWater _pos) exitWith { false };
    if !([getPosATL _ent, _eyes] call NF_fnc_smoothHidden) exitWith { false };
    if !([_pos, _eyes] call NF_fnc_smoothHidden) exitWith { false };
    if (!local _ent && {(owner _ent) <= 0}) exitWith { false };
    [_ent, "setPosATL", _pos] call NF_fnc_netCall;
    [_ent, "setVelocity", [0, 0, 0]] call NF_fnc_netCall;
    true
};
// [группа, ведущий, позиция ведущего, группа идёт, игроки, квота-массив]
NF_fnc_smoothLag = {
    params ["_g", "_lead", "_lp", "_moving", "_eyes", "_box"];
    private _lag = NF_smooth_cfg getOrDefault ["pullLag", 640];
    private _far = NF_smooth_cfg getOrDefault ["pullFar", 1600];
    private _step = NF_smooth_cfg getOrDefault ["pullStuck", 8];
    private _wait = NF_smooth_cfg getOrDefault ["pullStuckT", 120];
    private _leadVeh = vehicle _lead;
    private _done = [];
    {
        if ((_box select 0) > 0) then {
            private _u = _x;
            if (_u != _lead && {alive _u} && {(lifeState _u) != "INCAPACITATED"} && {!(_u getVariable ["ACE_isUnconscious", false])} && {!(_u getVariable ["NF_smoothNoPull", false])}) then {
                private _ent = vehicle _u;
                if ((_ent == _u || {driver _ent == _u}) && {_ent != _leadVeh} && {!(_ent in _done)} && {!(_ent getVariable ["NF_smoothNoPull", false])} && {((crew _ent) findIf { isPlayer _x }) < 0} && {!(_ent isKindOf "Air")} && {!(_ent isKindOf "Ship")} && {!(_ent isKindOf "StaticWeapon")}) then {
                    _done pushBack _ent;
                    private _ep = getPosATL _ent;
                    private _d = _ep distance2D _lp;
                    private _id = netId _ent;
                    if (_id != "" && {_id != "0:0"}) then {
                        if (_d < _lag) then {
                            if (_id in NF_smoothPullMem) then { NF_smoothPullMem deleteAt _id };
                        } else {
                            if (_moving || {_d >= _far}) then {
                                private _behU = if (_ent == _u) then { _u } else { driver _ent };
                                if (([_behU] call NF_fnc_utilBehaviour) != "COMBAT") then {
                                    private _rec = NF_smoothPullMem getOrDefault [_id, []];
                                    if (_rec isEqualTo []) then {
                                        NF_smoothPullMem set [_id, [_ep, serverTime]];
                                    } else {
                                        _rec params ["_op", "_ot"];
                                        if ((_ep distance2D _op) >= _step) then {
                                            NF_smoothPullMem set [_id, [_ep, serverTime]];
                                        } else {
                                            if ((serverTime - _ot) >= _wait) then {
                                                private _to = _lp getPos [28, random 360];
                                                _to = [_to select 0, _to select 1, 0];
                                                if (surfaceIsWater _to) then {
                                                    _to = _lp getPos [36, random 360];
                                                    _to = [_to select 0, _to select 1, 0];
                                                };
                                                if !(surfaceIsWater _to) then {
                                                    if ([_ent, _to, _eyes] call NF_fnc_smoothPull) then {
                                                        private _who = if (_ent isKindOf "CAManBase") then { _ent } else { driver _ent };
                                                        if (!isNull _who && {alive _lead} && {_who != _lead}) then { [_who, "doFollow", _lead] call NF_fnc_netCall };
                                                        NF_smoothPullMem set [_id, [_to, serverTime]];
                                                        _box set [0, (_box select 0) - 1];
                                                        ["SMOOTH", format ["подтянут %1, отстал на %2 м", typeOf _ent, round _d]] call NF_fnc_log;
                                                    };
                                                };
                                            };
                                        };
                                    };
                                };
                            };
                        };
                    };
                };
            };
        };
    } forEach units _g;
};
if (isNil "NF_smoothPullMem") then { NF_smoothPullMem = createHashMap };
if (isNil "NF_smoothPullH") then {
    NF_smoothPullH = [] spawn {
        sleep 25;
        while { true } do {
            if (!(call NF_fnc_warOn) || {(missionNamespace getVariable ["NF_winner", ""]) != ""}) then {
                sleep 15;
            } else {
                private _lag = NF_smooth_cfg getOrDefault ["pullLag", 640];
                private _eyes = if (isNil "NF_fnc_utilPlayers") then {
                    allPlayers select {!(_x isKindOf "HeadlessClient_F")}
                } else {
                    call NF_fnc_utilPlayers
                };
                private _groups = allGroups select {
                    private _ld = leader _x;
                    !isNull _ld && {alive _ld} && {(side _x) in [SX_sideW, SX_sideE, SX_sideG]} && {(count units _x) > 1} && {((units _x) findIf { isPlayer _x }) < 0} && {!(_x getVariable ["NF_smoothNoPull", false])}
                };
                private _box = [12];
                private _i = 0;
                private _nG = count _groups;
                while { _i < _nG && {(_box select 0) > 0} } do {
                    {
                        if ((_box select 0) > 0 && {!isNull _x}) then {
                            private _lead = leader _x;
                            private _lv = vehicle _lead;
                            if (!isNull _lead && {alive _lead} && {!(_lv isKindOf "Air")} && {!(_lv isKindOf "Ship")}) then {
                                private _lp = getPosATL _lv;
                                private _moving = (speed _lv) > 2;
                                if (!_moving) then {
                                    private _wi = currentWaypoint _x;
                                    if (_wi >= 0 && {_wi < count waypoints _x}) then {
                                        private _wp = waypointPosition [_x, _wi];
                                        if ((_wp distance2D [0, 0]) > 50 && {(_wp distance2D _lp) > (_lag * 2)}) then { _moving = true };
                                    };
                                };
                                [_x, _lead, _lp, _moving, _eyes, _box] call NF_fnc_smoothLag;
                            };
                        };
                    } forEach (_groups select [_i, 8]);
                    _i = _i + 8;
                    sleep 1;
                };
                if ((serverTime - (missionNamespace getVariable ["NF_smoothPullWipe", 0])) > 600) then {
                    NF_smoothPullMem = createHashMap;
                    NF_smoothPullWipe = serverTime;
                };
                sleep (NF_smooth_cfg getOrDefault ["pullEvery", 10]);
            };
        };
    };
};
