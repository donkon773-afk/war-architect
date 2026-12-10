// «Южный крест · Фронт» — стартовая пауза: пока ведущий выбирает стороны и подбирает снаряжение отряду, мир стоит.
// Грузится на всех машинах сразу после sx\setup.sqf (до ожидания выбора сторон); работает только сервер.
//
// Настоящей паузы в сетевой игре нет, поэтому пауза собрана из трёх частей:
//   1) часы почти стоят: ускорение времени 0,1 вместо ×7 (меньше движок не даёт; 10 минут подбора — минута игры);
//   2) ИИ вне отряда игроков в 5 км от игроков, вся авиация и все корабли заморожены (enableSimulationGlobal false). Проход раз в 3 с:
//      так замерзают и новые объекты, и разбуженные nf\perf.sqf. Размораживаются только те, кого заморозила пауза (метка SX_holdFrozen);
//   3) ударные циклы ждут конца паузы сами (SX_fnc_held: sx\newmods, sx\naval, ЧВК), а War Kit получает время запуска РЭБ и дронов
//      только после неё — вместе с настоящими базами (место базы игроков могли выбрать на карте).
// Конец паузы: ведущий нажал «К бою» на экране снаряжения (sx\loadout.sqf зовёт SX_fnc_holdRelease с его машины).
// Страховки: снаряжение выключено параметром — через 10 с после выбора сторон; ведущего нет 30 с; 35 минут после выбора сторон.
// Параметр лобби SX_hold = 0 — паузы нет.

if (isNil "SX_hold_cfg") then {
    SX_hold_cfg = createHashMapFromArray [
        ["radius",   5000],     // м: замораживать ИИ ближе этого к любому игроку (дальних и так держит динамическая симуляция)
        ["step",     3],        // с: проход заморозки
        ["clock",    0.1],      // ускорение времени на паузе (минимум движка)
        ["maxWait",  2100],     // с после выбора сторон: дольше пауза не держится
        ["hostGone", 30],       // с: ведущего нет на сервере — пауза снимается
        ["noPrep",   10],       // с после выбора сторон, если экран снаряжения выключен параметром
        ["ewDelay",  5],        // с после паузы: старт станций РЭБ War Kit
        ["uasDelay", 150]       // с после паузы: первые дроны War Kit (как было от начала миссии)
    ];
};

SX_fnc_holdOn = { (["SX_hold", 1] call SX_fnc_param) > 0 };

if (!isServer) exitWith {};

if (isNil "SX_holdFrozen") then { SX_holdFrozen = [] };

// [объект] → не трогать: игрок, отряд игроков, их машины, слоты HC и логика
SX_fnc_holdSpare = {
    params ["_o"];
    if (_o isKindOf "HeadlessClient_F" || {_o isKindOf "Logic"}) exitWith { true };
    private _crew = if (_o isKindOf "CAManBase") then { [_o] } else { crew _o };
    (_crew findIf { isPlayer _x || {(group _x) in SX_holdGroups} }) >= 0
};

// один проход заморозки → сколько объектов заморожено сейчас
SX_fnc_holdFreezePass = {
    private _humans = allPlayers - (entities "HeadlessClient_F");
    SX_holdGroups = [];
    { SX_holdGroups pushBackUnique (group _x) } forEach (_humans + playableUnits + switchableUnits);
    private _pg = missionNamespace getVariable ["NF_playerGroup", grpNull];
    if (!isNull _pg) then { SX_holdGroups pushBackUnique _pg };
    private _eyes = _humans apply { getPosATL _x };
    private _r = SX_hold_cfg get "radius";
    private _n = 0;
    {
        private _o = _x;
        if (alive _o && {simulationEnabled _o} && {!(_o getVariable ["SX_holdFrozen", false])}) then {
            private _p = getPosATL _o;
            private _wide = _o isKindOf "Air" || {_o isKindOf "Ship"} || {!isNull (objectParent _o) && {(objectParent _o) isKindOf "Air" || {(objectParent _o) isKindOf "Ship"}}};
            if ((_wide || {(_eyes findIf { (_x distance2D _p) < _r }) >= 0}) && {!([_o] call SX_fnc_holdSpare)}) then {
                _o enableSimulationGlobal false;
                _o setVariable ["SX_holdFrozen", true];
                SX_holdFrozen pushBack _o;
                _n = _n + 1;
            };
        };
    } forEach ((allUnits select { !isPlayer _x }) + (vehicles select { (crew _x) isNotEqualTo [] }));
    _n
};

// War Kit: время старта РЭБ и дронов и настоящие базы сторон ([запад, восток] — так их читает BFW_fnc_warPicture)
SX_fnc_holdWarKit = {
    params [["_start", true]];
    if (isNil "BFW_fnc_configure") exitWith {};
    private _cfg = createHashMap;
    if (_start) then {
        _cfg set ["ewStart", time + (SX_hold_cfg get "ewDelay")];
        _cfg set ["uasStart", time + (SX_hold_cfg get "uasDelay")];
    };
    if (SX_sideW in [west, east] && {SX_sideE in [west, east]} && {SX_sideW != SX_sideE}) then {
        private _b = NF_mcfg get "base";
        private _of = { private _v = _b getOrDefault [["EAST", "WEST"] select (_this == SX_sideW), []]; [_v param [0, 0], _v param [1, 0]] };
        _cfg set ["bases", [west call _of, east call _of]];
    };
    [_cfg] call BFW_fnc_configure;
    // BFW_fnc_configure отклоняет вызов, пришедший по сети не с сервера, а паузу снимает ведущий через remoteExecCall:
    // тогда старт оставался 1e7 и РЭБ с дронами ждали 40-минутной страховки. Сервер дописывает значения сам.
    if (isServer && {!isNil "BFW_cfg"}) then {
        private _fixed = false;
        { if ((BFW_cfg getOrDefault [_x, []]) isNotEqualTo _y) then { BFW_cfg set [_x, _y]; _fixed = true } } forEach _cfg;
        if (_fixed) then { publicVariable "BFW_cfg" };
    };
    ["HOLD", format ["War Kit: РЭБ с %1 с, дроны с %2 с, базы %3", round (BFW_cfg get "ewStart"), round (BFW_cfg get "uasStart"), BFW_cfg get "bases"]] call SX_fnc_log;
};

// [причина] → снять паузу (только сервер)
SX_fnc_holdEnd = {
    params [["_why", "", [""]]];
    if !(missionNamespace getVariable ["SX_hold", false]) exitWith {};
    SX_hold = false;
    publicVariable "SX_hold";
    private _n = 0;
    {
        if (!isNull _x) then {
            _x enableSimulationGlobal true;
            _x setVariable ["SX_holdFrozen", nil];
            _n = _n + 1;
        };
    } forEach SX_holdFrozen;
    SX_holdFrozen = [];
    setTimeMultiplier (if (isNil "WX_cfg") then { 1 } else { WX_cfg getOrDefault ["multiplier", 1] });
    [true] call SX_fnc_holdWarKit;
    ["HOLD", format ["пауза снята (%1): разморожено %2, время ×%3", _why, _n, timeMultiplier]] call SX_fnc_log;
    private _to = allPlayers - (entities "HeadlessClient_F");
    if (_to isNotEqualTo []) then { "Пауза снята: время и война пошли." remoteExecCall ["systemChat", _to] };
};

// с машины ведущего после экрана снаряжения: [] remoteExecCall ["SX_fnc_holdRelease", 2]
SX_fnc_holdRelease = {
    private _host = missionNamespace getVariable ["SX_setupHost", objNull];
    private _ok = !isMultiplayer || {!isRemoteExecuted} || {remoteExecutedOwner == 2} || {isNull _host} || {remoteExecutedOwner == owner _host};
    if (!_ok) exitWith {
        ["HOLD", format ["снятие паузы отклонено: запрос не от ведущего (машина %1)", remoteExecutedOwner]] call SX_fnc_log;
    };
    ["ведущий закончил подбор снаряжения"] call SX_fnc_holdEnd;
};

if (isNil "SX_holdLoop") then {
    SX_hold = call SX_fnc_holdOn;
    publicVariable "SX_hold";
    SX_holdLoop = [] spawn {
        if !(SX_hold) exitWith {
            ["HOLD", "стартовая пауза выключена параметром SX_hold"] call SX_fnc_log;
            // War Kit ждёт назначения старта (bfw_config.sqf): без паузы — сразу после выбора сторон, с настоящими базами
            waitUntil { sleep 1; missionNamespace getVariable ["SX_setupDone", false] };
            [true] call SX_fnc_holdWarKit;
        };
        ["HOLD", "стартовая пауза: мир стоит до конца выбора сторон и подбора снаряжения"] call SX_fnc_log;
        private _tSetup = -1;
        private _tGone = -1;
        private _said = false;
        while { SX_hold } do {
            if (timeMultiplier > (SX_hold_cfg get "clock")) then { setTimeMultiplier (SX_hold_cfg get "clock") };
            private _n = call SX_fnc_holdFreezePass;
            if (_n > 0) then { ["HOLD", format ["заморожено ещё %1 (всего %2)", _n, count SX_holdFrozen]] call SX_fnc_log };
            if (missionNamespace getVariable ["SX_setupDone", false]) then {
                if (_tSetup < 0) then { _tSetup = time };
                if (!_said) then {
                    _said = true;
                    private _to = allPlayers - (entities "HeadlessClient_F");
                    if (_to isNotEqualTo []) then { "Мир на паузе, пока ведущий подбирает снаряжение отряду." remoteExecCall ["systemChat", _to] };
                };
                private _host = missionNamespace getVariable ["SX_setupHost", objNull];
                if (isNull _host || {!(_host in allPlayers)}) then {
                    if (_tGone < 0) then { _tGone = time };
                } else {
                    _tGone = -1;
                };
                switch (true) do {
                    case ((["SX_loadout", 1] call SX_fnc_param) <= 0 && {time - _tSetup > (SX_hold_cfg get "noPrep")}): {
                        ["экран снаряжения выключен параметром"] call SX_fnc_holdEnd;
                    };
                    case (_tGone >= 0 && {time - _tGone > (SX_hold_cfg get "hostGone")}): {
                        ["ведущего нет на сервере"] call SX_fnc_holdEnd;
                    };
                    case (time - _tSetup > (SX_hold_cfg get "maxWait")): {
                        ["истёк предел паузы"] call SX_fnc_holdEnd;
                    };
                };
            };
            sleep (SX_hold_cfg get "step");
        };
    };
};
