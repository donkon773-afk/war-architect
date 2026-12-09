// «Южный крест · Фронт» — производительность, потолки ИИ под число HC, упрощённый режим дальних групп, раздача на HC и уборка.
// Грузится на сервере, HC и клиентах; каждая часть запускается один раз.
//
// Как править настройки:
//   Общие пороги лежат в NF_perf_cfg ниже. Таблица hcTable внутри него задаёт 4 значения для [0 HC, 1 HC, 2 HC, 3+ HC]:
//     aiMax      — предел живых ИИ фронта (сверх него закрываются покупки генералов флагом NF_perfBuyBlock)
//     plyMax     — общий предел живых ИИ для покупок самих игроков (NF_perfPlyBlock)
//     groupsMax  — предел активных групп одной стороны (движок допускает не больше 288)
//     fullInf    — м от игроков: пехота вне боя дальше этого порога переводится в упрощённый режим (без симуляции и модели)
//     fullVeh    — м от игроков: наземная техника дальше этого порога переводится в дальний режим ИИ
//     cleanup    — с: период уборки трупов, обломков и пустых групп
//   Текущее число HC читается из missionNamespace getVariable ["SX_hc", 0] и подставляется автоматически.

NF_perf_cfg = createHashMapFromArray [
    // таблица потолков по числу HC:      0 HC    1 HC    2 HC   3+ HC
    ["hcTable", createHashMapFromArray [
        ["aiMax",     [150,  220,  300,  380]],
        ["plyMax",    [240,  320,  420,  520]],
        ["groupsMax", [210,  235,  255,  265]],
        ["fullInf",   [2800, 3200, 3500, 4200]],
        ["fullVeh",   [4000, 4500, 5000, 6000]],
        ["cleanup",   [15,   18,   20,   25]]
    ]],
    // динамическая симуляция движка (включается у окружения и гражданских — ambient.sqf, civilians.sqf)
    ["dsGroup",       1200],  // м: группы ИИ «просыпаются» ближе этого к игроку
    ["dsVehicle",     1600],  // м: техника с экипажем
    ["dsEmpty",       350],   // м: пустая техника
    ["dsProp",        250],   // м: предметы (мешки, блоки)
    ["dsMoving",      1.5],   // множитель дистанций, когда игрок движется
    // монитор сервера
    ["tick",          10],    // с: шаг основного цикла (замер FPS)
    ["simEvery",      6],     // с: период порционной проверки дальних групп и раздачи на HC (не меньше 5 с)
    ["countEvery",    30],    // с: пересчёт юнитов и групп, переключение флагов покупок
    ["logEvery",      60],    // с: строка SX|PERF в журнал и вызов SX_perfHooks
    ["fpsWindow",     120],   // с: окно усреднения FPS
    ["fpsLow",        22],    // средний FPS ниже — NF_perfLow = true (окружение и гражданские вдвое реже)
    ["fpsOk",         30],    // средний FPS выше — NF_perfLow = false
    // бюджет ИИ на хосте (не на выделенном сервере предел плавает за FPS между aiFloor и aiCeil)
    ["aiMax",         300],   // начальное значение до первого чтения таблицы HC
    ["aiOk",          20],    // запас гистерезиса для повторного открытия покупок
    ["aiFloor",       110],
    ["aiCeil",        200],
    ["plyMax",        420],
    ["fpsDown",       30],    // на хосте: средний FPS ниже — предел опускается на 6 каждые 30 с
    ["fpsUp",         42],    // на хосте: выше — поднимается на 4
    // дальний режим подсистем ИИ (отключение AUTOCOMBAT/COVER/LAMBS у владельца группы)
    ["farOn",         2500],  // м: дальше от игроков — облегчённый ИИ
    ["farOff",        1900],  // м: ближе — полный ИИ
    // упрощённый режим глубокого тыла на сервере (enableSimulationGlobal false + hideObjectGlobal true для пехоты вне боя)
    ["simInfDist",    3500],  // м по умолчанию для пехоты (перекрывается fullInf из hcTable)
    ["simVehDist",    5000],  // м по умолчанию для наземной техники (перекрывается fullVeh из hcTable)
    ["simWakeGap",    400],   // м: гистерезис пробуждения при приближении игрока
    ["simCombatDist", 900],   // м: если ближе есть враг или недавний бой — группу не скрываем и сразу будим
    ["groupsMax",     255],
    ["groupsGap",     15],    // на сколько меньше groupsMax должно стать, чтобы снова открыть покупки
    ["buyEventGap",   300],   // с: уведомление генералам о закрытии покупок не чаще
    // раздача групп на HC (работает только если нет внешнего балансира A3OPT_hcState)
    ["hcEvery",       20],    // с: как часто проверять нераспределённые группы
    ["hcPerPass",     6],     // максимум переносов за один проход
    // уборка
    ["corpseMax",     30],    // трупов больше — удаляем старые и далёкие
    ["corpseAge",     240],   // с
    ["corpseDist",    400],   // м от игроков
    ["wreckMax",      14],    // обломков техники больше — удаляем старые и далёкие
    ["wreckAge",      360],
    ["wreckDist",     600],
    ["cleanupEvery",  20],    // с по умолчанию (перекрывается cleanup из hcTable)
    ["holderEvery",   60],    // с: уборка брошенного оружия и воронок
    ["holderDist",    250],   // м от игроков
    ["emptyGroupAge", 25],    // с: группа пуста дольше — удаляем
    // клиент
    ["viewDist",      8500],  // м: обзор пешком и в наземной технике
    ["objDist",       2100],  // м: дальность объектов (только уменьшаем относительно настроек игрока)
    ["objDistLow",    1500],  // м: дальность объектов при NF_perfLow
    ["viewAir",       12000],
    ["objAir",        12000], // м: в воздухе выше 15 м
    ["viewZeus",      12000], // м: обзор в интерфейсе Зевса
    ["objZeus",       6000],  // м: объекты в интерфейсе Зевса
    ["airHold",       25],    // с: дальняя прорисовка держится после посадки
    ["shadowDist",    100],   // м: дальность теней
    ["terrainGrid",   25]     // детализация рельефа (больше — грубее)
];

// Точка расширения: функции без параметров, вызываются на сервере раз в минуту в scheduled-среде.
if (isNil "SX_perfHooks") then { SX_perfHooks = [] };

// "ключ" call NF_fnc_perfCap → потолок из hcTable под текущее число HC (SX_hc)
NF_fnc_perfCap = {
    params [["_key", "", [""]]];
    private _tbl = NF_perf_cfg get "hcTable";
    private _row = _tbl getOrDefault [_key, []];
    if (_row isEqualTo []) exitWith { NF_perf_cfg getOrDefault [_key, 0] };
    private _idx = ((missionNamespace getVariable ["SX_hc", 0]) max 0) min ((count _row) - 1);
    _row select _idx
};

// Живые игроки-люди; если все временно мертвы перед возрождением — живые бойцы их групп, чтобы вокруг них не гасла симуляция.
NF_fnc_perfPlayers = {
    private _all = call NF_fnc_utilPlayers;
    private _p = _all select { alive _x };
    if (_p isEqualTo []) then {
        {
            private _g = group _x;
            if (!isNull _g) then {
                { if (alive _x) then { _p pushBackUnique _x } } forEach (units _g);
            };
        } forEach _all;
    };
    _p
};

// [группа] → в группе есть игрок или это отряд игрока?
NF_fnc_perfIsPlayerGrp = {
    params [["_g", grpNull, [grpNull]]];
    if (isNull _g) exitWith { false };
    ((units _g) findIf { isPlayer _x }) >= 0
};

// [группа] → группу нельзя отдавать на HC?
NF_fnc_perfNoHC = {
    params [["_g", grpNull, [grpNull]]];
    if (isNull _g) exitWith { true };
    (_g getVariable ["A3OPT_noTransfer", false])
    || { _g getVariable ["A3OPT_noHC", false] }
    || { _g getVariable ["NF_noHC", false] }
    || { _g getVariable ["acex_headless_blacklist", false] }
    || { [_g] call NF_fnc_perfIsPlayerGrp }
    || { ((units _g) findIf { (_x getVariable ["A3OPT_noTransfer", false]) || { (vehicle _x) getVariable ["A3OPT_noTransfer", false] } }) >= 0 }
};

// Восстанавливаем лишь подсистемы ИИ, которые этот модуль сам отключил у владельца юнита.
NF_fnc_perfWake = {
    params ["_u"];
    private _state = _u getVariable ["NF_perfRest", []];
    if (_state isEqualTo []) exitWith {};
    _state params ["_features", "_nearEH", "_hitEH", "_suppEH", "_lambs"];
    _u setVariable ["NF_perfRest", nil];
    if (local _u) then {
        { _u enableAI _x } forEach _features;
        _u setVariable ["lambs_danger_disableAI", _lambs];
        _u setVariable ["NF_perfCarry", nil, true];
    };
    _u removeEventHandler ["FiredNear", _nearEH];
    _u removeEventHandler ["Hit", _hitEH];
    _u removeEventHandler ["Suppressed", _suppEH];
};

NF_fnc_perfContact = {
    params ["_unit"];
    private _g = group _unit;
    if (isNull _g) exitWith {};
    _g setVariable ["NF_perfAlertUntil", time + 60, true];
    _g setVariable ["NF_far", false, true];
    { [_x] call NF_fnc_perfWake } forEach (units _g);
};

if (isNil "NF_perfResting") then { NF_perfResting = [] };

NF_fnc_perfFar = {
    if (!isServer && { isRemoteExecuted && { remoteExecutedOwner != 2 } }) exitWith {};
    private _records = _this;
    // Снимок состояния переносится вместе с юнитом; номера EH остаются локальными.
    {
        private _u = _x;
        private _carry = _u getVariable ["NF_perfCarry", []];
        if (local _u && { _carry isNotEqualTo [] } && { isNil { _u getVariable "NF_perfRest" } }) then {
            { _u enableAI _x } forEach (_carry select 0);
            _u setVariable ["lambs_danger_disableAI", _carry select 1];
            _u setVariable ["NF_perfCarry", nil, true];
        };
    } forEach allUnits;
    private _players = call NF_fnc_perfPlayers;
    // Смена группы, высадка игрока и пополнение не должны оставлять ИИ в старом режиме.
    private _resting = [];
    {
        private _state = _x getVariable ["NF_perfRest", []];
        if (isNull _x || { _state isEqualTo [] }) then { continue };
        private _g = group _x;
        if (!local _x || { !alive _x } || { isPlayer _x } || { _g != (_state select 5) } || { _records findIf { (_x select 0) == _g && { _x select 2 } } < 0 }) then {
            [_x] call NF_fnc_perfWake;
        } else {
            _resting pushBack _x;
        };
    } forEach NF_perfResting;
    NF_perfResting = _resting;
    {
        _x params ["_g", "_cat", "_eligible"];
        if (isNull _g || { !local _g }) then { continue };
        if (_g getVariable ["SX_keepSim", false] || { _g getVariable ["SX_perfSimOff", false] }) then {
            { [_x] call NF_fnc_perfWake } forEach (units _g);
            continue;
        };
        private _members = units _g;
        private _far = _g getVariable ["NF_far", false];
        private _radius = NF_perf_cfg get (["farOn", "farOff"] select _far);
        private _rest = _players isNotEqualTo [] && { _members isNotEqualTo [] }
            && { _eligible } && { !([_g] call NF_fnc_perfIsPlayerGrp) }
            && { _cat in ["infantry", "vehicle", "armor", "hq", "static", "artillery", "air_defense", "radar", "missile"] }
            && { time >= (_g getVariable ["NF_perfAlertUntil", 0]) }
            && { _members findIf {
                private _u = _x;
                private _v = vehicle _u;
                isPlayer _u || { _v isKindOf "Air" } || { _v isKindOf "Ship" }
                || { behaviour _u in ["COMBAT", "STEALTH"] }
                || { !isNull assignedTarget _u } || { getSuppression _u > 0 }
                || { _players findIf { _x distance2D _u < _radius } >= 0 }
            } < 0 } && { isNull ((leader _g) findNearestEnemy (leader _g)) };
        _g setVariable ["NF_far", _rest, true];
        {
            private _u = _x;
            if (_rest && { alive _u } && { local _u }) then {
                isNil {
                    if (!isNil { _u getVariable "NF_perfRest" } || { time < (_g getVariable ["NF_perfAlertUntil", 0]) }) exitWith {};
                    // Сенсоры, выбор целей и движение остаются включёнными.
                    private _features = ["AUTOCOMBAT", "COVER", "RADIOPROTOCOL", "LIGHTS", "MINEDETECTION"] select { _u checkAIFeature _x };
                    private _nearEH = _u addEventHandler ["FiredNear", { _this call NF_fnc_perfContact }];
                    private _hitEH = _u addEventHandler ["Hit", { _this call NF_fnc_perfContact }];
                    private _suppEH = _u addEventHandler ["Suppressed", { _this call NF_fnc_perfContact }];
                    _u setVariable ["NF_perfRest", [_features, _nearEH, _hitEH, _suppEH, _u getVariable ["lambs_danger_disableAI", false], _g]];
                    _u setVariable ["NF_perfCarry", [_features, _u getVariable ["lambs_danger_disableAI", false]], true];
                    _u setVariable ["lambs_danger_disableAI", true];
                    { _u disableAI _x } forEach _features;
                    NF_perfResting pushBackUnique _u;
                };
            } else {
                [_u] call NF_fnc_perfWake;
            };
        } forEach _members;
        if (_forEachIndex mod 8 == 7) then { sleep 0.01 };
    } forEach _records;
};


// ================= СЕРВЕР =================
if (isServer && { isNil "NF_perf_srvOn" }) then {
    NF_perf_srvOn = true;

    // На выделенном сервере FPS меряет частоту тиков движка, а не кадры рендера.
    if (isDedicated) then { NF_perf_cfg set ["fpsLow", 10]; NF_perf_cfg set ["fpsOk", 16] };
    enableDynamicSimulationSystem true;
    "Group" setDynamicSimulationDistance (NF_perf_cfg get "dsGroup");
    "Vehicle" setDynamicSimulationDistance (NF_perf_cfg get "dsVehicle");
    "EmptyVehicle" setDynamicSimulationDistance (NF_perf_cfg get "dsEmpty");
    "Prop" setDynamicSimulationDistance (NF_perf_cfg get "dsProp");
    "IsMoving" setDynamicSimulationDistanceCoef (NF_perf_cfg get "dsMoving");

    NF_perfLow = false;
    publicVariable "NF_perfLow";
    NF_perfBuyBlock = false;
    publicVariable "NF_perfBuyBlock";
    NF_perfPlyBlock = false;
    publicVariable "NF_perfPlyBlock";
    NF_perfAi = "aiMax" call NF_fnc_perfCap;
    NF_perf_stats = createHashMap;
    SX_perfHidden = [];     // юниты и машины, у которых этот модуль отключил симуляцию/видимость

    // Вернуть симуляцию и видимость одному объекту или всем объектам группы.
    NF_fnc_perfSimRestoreObj = {
        params [["_o", objNull, [objNull]]];
        if (isNull _o) exitWith {};
        if (_o getVariable ["SX_perfSim", false]) then {
            _o enableSimulationGlobal true;
            _o setVariable ["SX_perfSim", nil];
        };
        if (_o getVariable ["SX_perfHide", false]) then {
            _o hideObjectGlobal false;
            _o setVariable ["SX_perfHide", nil];
        };
    };

    NF_fnc_perfSimWakeGroup = {
        params [["_g", grpNull, [grpNull]]];
        if (isNull _g) exitWith {};
        private _objs = _g getVariable ["SX_perfObjs", []];
        { [_x] call NF_fnc_perfSimRestoreObj } forEach _objs;
        {
            [_x] call NF_fnc_perfSimRestoreObj;
            private _v = objectParent _x;
            if (!isNull _v) then { [_v] call NF_fnc_perfSimRestoreObj };
        } forEach (units _g);
        _g setVariable ["SX_perfObjs", nil];
        _g setVariable ["SX_perfSimOff", nil, true];
    };

    // Порционная проверка дальних групп (сервер, вызывается не чаще раза в 5 с в scheduled-среде).
    // Пехота вне боя дальше fullInf: enableSimulationGlobal false + hideObjectGlobal true.
    // Наземная техника вне боя дальше fullVeh: enableSimulationGlobal false (без скрытия модели техники с карты).
    // Авиация, корабли, группы с SX_keepSim и экипажи/группы с A3OPT_noTransfer — никогда не трогаются.
    NF_fnc_perfSimStep = {
        private _players = call NF_fnc_perfPlayers;
        // Чистим список скрытых от удалённых, мёртвых или вышедших из-под управления группы объектов.
        private _stillHidden = [];
        {
            if (!isNull _x) then {
                private _grp = group _x;
                if (!alive _x || { isPlayer _x } || { !(_grp getVariable ["SX_perfSimOff", false]) }) then {
                    [_x] call NF_fnc_perfSimRestoreObj;
                } else {
                    _stillHidden pushBack _x;
                };
            };
        } forEach SX_perfHidden;
        SX_perfHidden = _stillHidden;

        // Если живых игроков сейчас нет — будим всех, кого ранее усыпили, и выходим.
        if (_players isEqualTo []) exitWith {
            {
                if (_x getVariable ["SX_perfSimOff", false]) then { [_x] call NF_fnc_perfSimWakeGroup };
            } forEach allGroups;
            SX_perfHidden = [];
        };

        private _infOn = ("fullInf" call NF_fnc_perfCap) max (NF_perf_cfg get "simInfDist");
        private _vehOn = ("fullVeh" call NF_fnc_perfCap) max (NF_perf_cfg get "simVehDist");
        private _gap = NF_perf_cfg get "simWakeGap";
        private _combatR = NF_perf_cfg get "simCombatDist";

        // Опорные точки врагов по сторонам для быстрой проверки «идёт ли бой рядом» без тяжёлых вызовов на спящих юнитах.
        private _posW = [];
        private _posE = [];
        private _posG = [];
        {
            private _ld = leader _x;
            if (!isNull _ld && { alive _ld }) then {
                private _p = getPosWorld _ld;
                switch (side _x) do {
                    case SX_sideW: { _posW pushBack _p };
                    case SX_sideE: { _posE pushBack _p };
                    case SX_sideG: { _posG pushBack _p };
                };
            };
        } forEach allGroups;

        private _groups = +allGroups;
        {
            private _g = _x;
            if (!isNull _g) then {
                private _wasOff = _g getVariable ["SX_perfSimOff", false];
                private _alive = (units _g) select { alive _x };
                if (_alive isEqualTo []) then {
                    if (_wasOff) then { [_g] call NF_fnc_perfSimWakeGroup };
                } else {
                    private _ld = leader _g;
                    if (isNull _ld || { !alive _ld }) then { _ld = _alive select 0 };
                    private _gPos = getPosWorld _ld;

                    // Запреты: игроки, SX_keepSim, A3OPT_noTransfer на группе/юните/машине, авиация, корабли, гражданские ведущие/персонажи.
                    private _skip = (_g getVariable ["SX_keepSim", false])
                        || { _g getVariable ["A3OPT_noTransfer", false] }
                        || { [_g] call NF_fnc_perfIsPlayerGrp }
                        || { side _g == civilian && { (_g getVariable ["SX_actor", false]) || { isNil { _g getVariable "NF_civ" } && { isNil { _g getVariable "NF_amb" } } } } };

                    private _hasVeh = false;
                    if (!_skip) then {
                        {
                            private _v = objectParent _x;
                            if ((_x getVariable ["A3OPT_noTransfer", false]) || { _x getVariable ["SX_keepSim", false] } || { _x getVariable ["NF_utilProtected", false] }) exitWith { _skip = true };
                            if (!isNull _v) then {
                                if ((_v isKindOf "Air") || { _v isKindOf "Ship" } || { _v getVariable ["A3OPT_noTransfer", false] } || { _v getVariable ["SX_keepSim", false] }) exitWith { _skip = true };
                                _hasVeh = true;
                            };
                        } forEach _alive;
                    };

                    if (_skip) then {
                        if (_wasOff) then { [_g] call NF_fnc_perfSimWakeGroup };
                    } else {
                        private _thr = if (_hasVeh) then { _vehOn } else { _infOn };
                        if (_wasOff) then { _thr = (_thr - _gap) max 1200 };

                        // Расстояние до ближайшего игрока
                        private _farPlayers = (_players findIf { (_x distance2D _ld) < _thr }) < 0;

                        // Бой: тревога группы, режим COMBAT/STEALTH у активных, активная цель или враг ближе simCombatDist
                        private _inCombat = (time < (_g getVariable ["NF_perfAlertUntil", 0]));
                        if (!_inCombat && { !_wasOff }) then {
                            _inCombat = (_alive findIf {
                                ([_x] call NF_fnc_utilBehaviour) in ["COMBAT", "STEALTH"]
                                || { !isNull assignedTarget _x }
                                || { getSuppression _x > 0 }
                            }) >= 0;
                        };
                        if (!_inCombat && { _farPlayers }) then {
                            private _enemies = switch (side _g) do {
                                case SX_sideW: { _posE + _posG };
                                case SX_sideE: { _posW + _posG };
                                case SX_sideG: { _posW + _posE };
                                default { [] };
                            };
                            if (_enemies isNotEqualTo []) then {
                                _inCombat = (_enemies findIf { (_x distance2D _gPos) < _combatR }) >= 0;
                            };
                        };

                        if (_farPlayers && { !_inCombat }) then {
                            // Переводим в упрощённый режим: пехоту вне машин скрываем и выключаем симуляцию, технике и экипажу — выключаем симуляцию.
                            private _objs = _g getVariable ["SX_perfObjs", []];
                            {
                                private _u = _x;
                                private _v = objectParent _u;
                                if (isNull _v) then {
                                    if !(_u getVariable ["SX_perfSim", false]) then {
                                        _u enableSimulationGlobal false;
                                        _u setVariable ["SX_perfSim", true];
                                    };
                                    if !(_u getVariable ["SX_perfHide", false]) then {
                                        _u hideObjectGlobal true;
                                        _u setVariable ["SX_perfHide", true];
                                    };
                                    _objs pushBackUnique _u;
                                    SX_perfHidden pushBackUnique _u;
                                } else {
                                    // У техники не выключаем симуляцию на крутом склоне или в воде; пехотинцев внутри не прячем отдельно от кузова.
                                    if !(surfaceIsWater (getPosWorld _v)) then {
                                        if !(_v getVariable ["SX_perfSim", false]) then {
                                            _v enableSimulationGlobal false;
                                            _v setVariable ["SX_perfSim", true];
                                        };
                                        if !(_u getVariable ["SX_perfSim", false]) then {
                                            _u enableSimulationGlobal false;
                                            _u setVariable ["SX_perfSim", true];
                                        };
                                        _objs pushBackUnique _v;
                                        _objs pushBackUnique _u;
                                        SX_perfHidden pushBackUnique _v;
                                        SX_perfHidden pushBackUnique _u;
                                    };
                                };
                            } forEach _alive;
                            _g setVariable ["SX_perfObjs", _objs];
                            if (!_wasOff) then { _g setVariable ["SX_perfSimOff", true, true] };
                        } else {
                            if (_wasOff) then { [_g] call NF_fnc_perfSimWakeGroup };
                        };
                    };
                };
            };
            // Порционная уступка планировщику: без просадок кадра при сотнях групп.
            if (_forEachIndex mod 12 == 11) then { sleep 0.03 };
        } forEach _groups;
    };

    // Мягкая раздача ИИ-групп на HC, если внешний балансир A3 Optimizer не активен (A3OPT_hcState отсутствует/пуст).
    // Если A3OPT_hcState опубликован — ничего не переносим сами, только учитываем его сводку.
    NF_fnc_perfHcBalance = {
        private _ext = missionNamespace getVariable ["A3OPT_hcState", []];
        if (_ext isEqualType [] && { _ext isNotEqualTo [] }) exitWith {};
        private _hcs = (entities "HeadlessClient_F") select { isPlayer _x && { owner _x > 2 } };
        if (_hcs isEqualTo []) exitWith {};

        // Текущая нагрузка по owner HC (в юнитах)
        private _loads = createHashMap;
        { _loads set [owner _x, 0] } forEach _hcs;
        {
            private _own = groupOwner _x;
            if (_own in _loads) then {
                private _w = ({ alive _x } count (units _x)) max 1;
                _loads set [_own, (_loads get _own) + _w];
            };
        } forEach allGroups;

        private _moved = 0;
        private _limit = NF_perf_cfg get "hcPerPass";
        {
            if (_moved >= _limit) exitWith {};
            private _g = _x;
            if (!isNull _g && { groupOwner _g == 2 } && { !([_g] call NF_fnc_perfNoHC) } && { !(_g getVariable ["SX_perfSimOff", false]) }) then {
                private _alive = (units _g) select { alive _x };
                if (_alive isNotEqualTo []) then {
                    // Выбираем HC с наименьшим весом
                    private _bestOwn = -1;
                    private _bestLoad = 1e9;
                    {
                        private _ld = _loads get _x;
                        if (_ld < _bestLoad) then { _bestLoad = _ld; _bestOwn = _x };
                    } forEach (keys _loads);
                    if (_bestOwn > 2) then {
                        if (_g setGroupOwner _bestOwn) then {
                            _loads set [_bestOwn, _bestLoad + (count _alive)];
                            _moved = _moved + 1;
                            sleep 0.05;
                        };
                    };
                };
            };
        } forEach allGroups;
    };

    // Подсчёт живых юнитов, групп и распределения по владельцам → HashMap (он же в NF_perf_stats)
    NF_fnc_perfCount = {
        private _sides = [SX_sideW, SX_sideE, SX_sideG, civilian];
        private _u = [0, 0, 0, 0];       // живые юниты по сторонам
        private _g = [0, 0, 0, 0];       // группы с живыми по сторонам
        private _gAll = [0, 0, 0, 0];    // все группы стороны, включая пустые (их считает предел движка)
        private _ai = 0;
        private _mine = 0;               // бойцы игроков: их отряды и купленные ими группы
        private _genU = 0;
        private _genG = 0;
        private _ambU = 0;
        private _ambG = 0;
        private _owners = createHashMap; // ownerId -> [групп, живыхЮнитов]
        private _hiddenG = 0;
        private _hiddenU = 0;
        {
            private _grp = _x;
            private _i = _sides find (side _grp);
            if (_i >= 0) then {
                _gAll set [_i, (_gAll select _i) + 1];
                private _alive = (units _grp) select { alive _x };
                private _n = count _alive;
                if (_n > 0) then {
                    _u set [_i, (_u select _i) + _n];
                    _g set [_i, (_g select _i) + 1];
                    private _nAi = { !isPlayer _x } count _alive;
                    _ai = _ai + _nAi;
                    if ((_grp getVariable ["NF_mine", false]) || { [_grp] call NF_fnc_perfIsPlayerGrp }) then { _mine = _mine + _nAi };
                    if (!isNil { _grp getVariable "A3W_gen" }) then { _genU = _genU + _n; _genG = _genG + 1 };
                    if (!isNil { _grp getVariable "NF_amb" }) then { _ambU = _ambU + _n; _ambG = _ambG + 1 };
                    if (_grp getVariable ["SX_perfSimOff", false]) then { _hiddenG = _hiddenG + 1; _hiddenU = _hiddenU + _n };
                    private _own = groupOwner _grp;
                    private _pair = _owners getOrDefault [_own, [0, 0]];
                    _owners set [_own, [(_pair select 0) + 1, (_pair select 1) + _n]];
                };
            };
        } forEach allGroups;
        private _st = createHashMapFromArray [
            ["units", _u], ["groups", _g], ["groupsAll", _gAll], ["ai", _ai], ["mine", _mine],
            ["genUnits", _genU], ["genGroups", _genG], ["ambUnits", _ambU], ["ambGroups", _ambG],
            ["civUnits", _u select 3], ["civGroups", _g select 3],
            ["groupsMax", selectMax _gAll], ["owners", _owners],
            ["hiddenGroups", _hiddenG], ["hiddenUnits", _hiddenU], ["t", time]
        ];
        NF_perf_stats = _st;
        _st
    };

    // Сборка читаемой строки распределения по владельцам (сервер, HC из A3OPT_hcState или подключённые HC, клиенты)
    NF_fnc_perfOwnerText = {
        params [["_owners", createHashMap, [createHashMap]]];
        private _parts = [];
        private _srv = _owners getOrDefault [2, [0, 0]];
        _parts pushBack format ["srv:%1г/%2ю", _srv select 0, _srv select 1];

        private _seenHc = [2];
        private _ext = missionNamespace getVariable ["A3OPT_hcState", []];
        if (_ext isEqualType [] && { _ext isNotEqualTo [] }) then {
            {
                if (_x isEqualType [] && { count _x >= 4 }) then {
                    _x params ["_hcName", "_hcOwn", "_hcG", "_hcW"];
                    _seenHc pushBackUnique _hcOwn;
                    private _real = _owners getOrDefault [_hcOwn, [_hcG, _hcW]];
                    _parts pushBack format ["%1(#%2):%3г/%4ю(вес %5)", _hcName, _hcOwn, _real select 0, _real select 1, round _hcW];
                };
            } forEach _ext;
        } else {
            {
                private _own = owner _x;
                _seenHc pushBackUnique _own;
                private _p = _owners getOrDefault [_own, [0, 0]];
                _parts pushBack format ["%1(#%2):%3г/%4ю", vehicleVarName _x, _own, _p select 0, _p select 1];
            } forEach ((entities "HeadlessClient_F") select { isPlayer _x });
        };

        private _cliG = 0;
        private _cliU = 0;
        {
            if !(_x in _seenHc) then {
                private _p = _owners get _x;
                _cliG = _cliG + (_p select 0);
                _cliU = _cliU + (_p select 1);
            };
        } forEach (keys _owners);
        if (_cliG > 0 || { _cliU > 0 }) then {
            _parts pushBack format ["cli:%1г/%2ю", _cliG, _cliU];
        };
        _parts joinString " "
    };

    // Уборка: трупы, обломки, брошенное оружие, пустые группы.
    NF_fnc_perfCleanup = {
        params [["_holders", false]];
        private _cfg = NF_perf_cfg;
        private _players = call NF_fnc_perfPlayers;
        private _removed = [0, 0, 0, 0];
        if (_players isNotEqualTo []) then {
            // трупы: время гибели запоминаем при первой встрече; объекты из событий шины с флагом SX_keepSim не трогаем
            private _dead = allDeadMen;
            { if (isNil { _x getVariable "NF_deadT" }) then { _x setVariable ["NF_deadT", time] } } forEach _dead;
            if (count _dead > (_cfg get "corpseMax")) then {
                private _age = _cfg get "corpseAge";
                private _dist = _cfg get "corpseDist";
                {
                    private _b = _x;
                    if (!(_b getVariable ["SX_keepSim", false])
                        && { (time - (_b getVariable ["NF_deadT", time])) > _age }
                        && { (_players findIf { (_x distance2D _b) < _dist }) < 0 }) then {
                        private _v = objectParent _b;
                        if (isNull _v) then { deleteVehicle _b } else { _v deleteVehicleCrew _b };
                        _removed set [0, (_removed select 0) + 1];
                        sleep 0.01;
                    };
                } forEach _dead;
            };
            // обломки техники (не люди и не именные/событийные остовы)
            private _wrecks = (allDead - _dead) select {
                !isNull _x && { _x isKindOf "AllVehicles" } && { !(_x isKindOf "CAManBase") }
                && { vehicleVarName _x == "" } && { !(_x getVariable ["SX_keepSim", false]) }
            };
            { if (isNil { _x getVariable "NF_deadT" }) then { _x setVariable ["NF_deadT", time] } } forEach _wrecks;
            if (_wrecks isNotEqualTo []) then {
                private _age = (_cfg get "wreckAge") * ([2, 1] select (count _wrecks > (_cfg get "wreckMax")));
                private _dist = _cfg get "wreckDist";
                {
                    private _w = _x;
                    if ((time - (_w getVariable ["NF_deadT", time])) > _age && { (_players findIf { (_x distance2D _w) < _dist }) < 0 }) then {
                        if ((crew _w) findIf { alive _x } >= 0) then { continue };
                        { if (!alive _x) then { _w deleteVehicleCrew _x; sleep 0.01 } } forEach (crew _w);
                        if ((crew _w) findIf { alive _x } >= 0) then { continue };
                        deleteVehicle _w;
                        _removed set [1, (_removed select 1) + 1];
                        sleep 0.01;
                    };
                } forEach _wrecks;
            };
            // брошенное оружие и воронки
            if (_holders) then {
                private _dist = _cfg get "holderDist";
                {
                    private _h = _x;
                    if (!isNull _h && { isNull attachedTo _h } && { vehicleVarName _h == "" }
                        && { !(_h getVariable ["SX_keepSim", false]) }
                        && { (_players findIf { (_x distance2D _h) < _dist }) < 0 }) then {
                        deleteVehicle _h;
                        _removed set [2, (_removed select 2) + 1];
                        sleep 0.01;
                    };
                } forEach (entities [["WeaponHolderSimulated", "Crater", "CraterLong", "CraterLong_small"], [], false, true]);
            };
        };
        // пустые группы: удаляем только пустые дольше emptyGroupAge; группы генералов не трогаем
        private _ageG = _cfg get "emptyGroupAge";
        {
            private _grp = _x;
            if (count (units _grp) == 0) then {
                if (isNil { _grp getVariable "A3W_gen" } && { !([_grp] call NF_fnc_perfIsPlayerGrp) }) then {
                    private _t = _grp getVariable ["NF_emptyT", -1];
                    if (_t < 0) then {
                        _grp setVariable ["NF_emptyT", time];
                    } else {
                        if ((time - _t) >= _ageG) then {
                            if (local _grp) then {
                                deleteGroup _grp;
                            } else {
                                private _own = groupOwner _grp;
                                if (_own > 0) then { [_grp] remoteExec ["deleteGroup", _own] };
                            };
                            _removed set [3, (_removed select 3) + 1];
                            sleep 0.01;
                        };
                    };
                };
            } else {
                if (!isNil { _grp getVariable "NF_emptyT" }) then { _grp setVariable ["NF_emptyT", nil] };
            };
        } forEach allGroups;
        if ((_removed select 0) + (_removed select 1) + (_removed select 2) + (_removed select 3) > 0) then {
            ["PERF", format ["уборка: трупов %1, обломков %2, предметов/воронок %3, пустых групп %4",
                _removed select 0, _removed select 1, _removed select 2, _removed select 3]] call SX_fnc_log;
        };
        _removed
    };

    // Отдельный цикл упрощённой симуляции и мягкой раздачи HC (раз в simEvery >= 6 с).
    [] spawn {
        private _cfg = NF_perf_cfg;
        sleep 8;
        private _nextHc = time + 12;
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            call NF_fnc_perfSimStep;
            if (time >= _nextHc) then {
                _nextHc = time + (_cfg get "hcEvery");
                call NF_fnc_perfHcBalance;
            };
            sleep ((_cfg get "simEvery") max 5);
        };
        // Конец миссии — возвращаем симуляцию и видимость всем скрытым группам.
        {
            if (_x getVariable ["SX_perfSimOff", false]) then { [_x] call NF_fnc_perfSimWakeGroup };
        } forEach allGroups;
        SX_perfHidden = [];
    };

    // Основной цикл монитора FPS, бюджетов, уборки, журнала SX|PERF и хуков SX_perfHooks.
    [] spawn {
        private _cfg = NF_perf_cfg;
        private _fps = [];
        private _nextCount = time + 12;
        private _nextCleanup = time + ("cleanup" call NF_fnc_perfCap);
        private _nextLog = time + (_cfg get "logEvery");
        private _nextHolder = time + (_cfg get "holderEvery");
        private _lastBuyEvent = -1e6;
        private _avg = 50;
        sleep 5;
        ["PERF", format ["монитор запущен: ДС %1/%2/%3/%4 м, HC=%5, потолок ИИ=%6, полная сим пехота/техника=%7/%8 м",
            _cfg get "dsGroup", _cfg get "dsVehicle", _cfg get "dsEmpty", _cfg get "dsProp",
            missionNamespace getVariable ["SX_hc", 0], "aiMax" call NF_fnc_perfCap,
            "fullInf" call NF_fnc_perfCap, "fullVeh" call NF_fnc_perfCap]] call SX_fnc_log;

        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            // ---- средний FPS за окно ----
            _fps pushBack diag_fps;
            private _maxN = ceil ((_cfg get "fpsWindow") / (_cfg get "tick"));
            if (count _fps > _maxN) then { _fps deleteRange [0, (count _fps) - _maxN] };
            private _sum = 0;
            { _sum = _sum + _x } forEach _fps;
            _avg = _sum / ((count _fps) max 1);

            if (count _fps >= (_maxN / 2)) then {
                if (!NF_perfLow && { _avg < (_cfg get "fpsLow") }) then {
                    NF_perfLow = true;
                    publicVariable "NF_perfLow";
                    ["PERF", format ["NF_perfLow = true: средний FPS %1 ниже %2", round _avg, _cfg get "fpsLow"]] call SX_fnc_log;
                };
                if (NF_perfLow && { _avg > (_cfg get "fpsOk") }) then {
                    NF_perfLow = false;
                    publicVariable "NF_perfLow";
                    ["PERF", format ["NF_perfLow = false: средний FPS %1 выше %2", round _avg, _cfg get "fpsOk"]] call SX_fnc_log;
                };
            };

            // Дальний режим подсистем ИИ у владельцев групп (сервер и HC)
            private _records = (values (missionNamespace getVariable ["A3W_groups", createHashMap])) apply {
                [_x, _x getVariable ["A3W_cat", ""], !isNil { _x getVariable "A3W_gen" } && { !(_x getVariable ["NF_mine", false]) }]
            };
            _records remoteExec ["NF_fnc_perfFar", 0];

            // ---- подсчёт, потолки по HC и флаги покупок ----
            if (time >= _nextCount) then {
                _nextCount = time + (_cfg get "countEvery");
                private _st = call NF_fnc_perfCount;
                private _ai = _st get "ai";
                private _gMax = _st get "groupsMax";
                private _aiGen = _ai - (_st get "mine");

                private _capAi = "aiMax" call NF_fnc_perfCap;
                private _capPly = "plyMax" call NF_fnc_perfCap;
                private _capGrp = "groupsMax" call NF_fnc_perfCap;
                private _capGrpOk = _capGrp - (_cfg get "groupsGap");

                if (isDedicated) then {
                    NF_perfAi = _capAi;
                } else {
                    if (count _fps >= (_maxN / 2)) then {
                        if (_avg < (_cfg get "fpsDown")) then { NF_perfAi = ((NF_perfAi min (_aiGen + 10)) - 6) max (_cfg get "aiFloor") };
                        if (_avg > (_cfg get "fpsUp")) then { NF_perfAi = (NF_perfAi + 4) min (_capAi min (_cfg get "aiCeil")) };
                    };
                };

                if (!NF_perfBuyBlock && { _aiGen > NF_perfAi || { _gMax > _capGrp } }) then {
                    NF_perfBuyBlock = true;
                    publicVariable "NF_perfBuyBlock";
                    ["PERF", format ["NF_perfBuyBlock = true: ИИ фронта %1/%2, групп у стороны до %3/%4", _aiGen, NF_perfAi, _gMax, _capGrp]] call SX_fnc_log;
                    if ((time - _lastBuyEvent) >= (_cfg get "buyEventGap")) then {
                        _lastBuyEvent = time;
                        { [_x, "Бюджет сил исчерпан, покупки закрыты до потерь."] call NF_fnc_eventSide } forEach ["WEST", "EAST"];
                    };
                };
                if (NF_perfBuyBlock && { _aiGen < (NF_perfAi - (_cfg get "aiOk")) } && { _gMax < _capGrpOk }) then {
                    NF_perfBuyBlock = false;
                    publicVariable "NF_perfBuyBlock";
                    ["PERF", format ["NF_perfBuyBlock = false: ИИ фронта %1/%2, групп у стороны до %3/%4", _aiGen, NF_perfAi, _gMax, _capGrp]] call SX_fnc_log;
                };
                private _ply = _ai >= _capPly || { _gMax > _capGrp };
                if (_ply isNotEqualTo NF_perfPlyBlock) then {
                    NF_perfPlyBlock = _ply;
                    publicVariable "NF_perfPlyBlock";
                    ["PERF", format ["NF_perfPlyBlock = %1: ИИ всего %2/%3", _ply, _ai, _capPly]] call SX_fnc_log;
                };
            };

            // ---- уборка ----
            if (time >= _nextCleanup) then {
                _nextCleanup = time + (("cleanup" call NF_fnc_perfCap) max 10);
                private _holders = time >= _nextHolder;
                if (_holders) then { _nextHolder = time + (_cfg get "holderEvery") };
                [_holders] call NF_fnc_perfCleanup;
            };

            // ---- минутный журнал SX|PERF и вызов SX_perfHooks ----
            if (time >= _nextLog) then {
                _nextLog = time + (_cfg get "logEvery");
                private _st = if (count NF_perf_stats == 0) then { call NF_fnc_perfCount } else { NF_perf_stats };
                private _u = _st get "units";
                private _g = _st get "groupsAll";
                private _ownTxt = [_st get "owners"] call NF_fnc_perfOwnerText;
                private _hidObj = { !isNull _x } count SX_perfHidden;
                ["PERF", format [
                    "fps %1 (ср %2) | HC %3 | групп %4 (W:%5 E:%6 G:%7 C:%8) | юнитов %9 (W:%10 E:%11 G:%12 C:%13, ИИ %14/%15) | владельцы [%16] | скрыто %17 гр / %18 ю (%19 объ) | low:%20 buyBlock:%21",
                    round diag_fps, round _avg, missionNamespace getVariable ["SX_hc", 0],
                    (_g select 0) + (_g select 1) + (_g select 2) + (_g select 3),
                    _g select 0, _g select 1, _g select 2, _g select 3,
                    (_u select 0) + (_u select 1) + (_u select 2) + (_u select 3),
                    _u select 0, _u select 1, _u select 2, _u select 3,
                    _st get "ai", NF_perfAi,
                    _ownTxt,
                    _st get "hiddenGroups", _st get "hiddenUnits", _hidObj,
                    NF_perfLow, NF_perfBuyBlock
                ]] call SX_fnc_log;

                // Точка расширения: ошибки подписчиков не роняют цикл монитора.
                {
                    private _fn = _x;
                    if (_fn isEqualType {}) then {
                        try {
                            [] call _fn;
                        } catch {
                            ["PERF", format ["ошибка в SX_perfHooks: %1", _exception]] call SX_fnc_log;
                        };
                    };
                } forEach +SX_perfHooks;
            };

            sleep (_cfg get "tick");
        };

        { if (!isNull _x) then { [_x] call NF_fnc_perfWake } } forEach NF_perfResting;
        NF_perfResting = [];
        [] remoteExec ["NF_fnc_perfFar", 0];
    };
};

// ================= КЛИЕНТ =================
if (hasInterface && { isNil "NF_perf_cliOn" }) then {
    NF_perf_cliOn = true;
    [] spawn {
        waitUntil { sleep 1; !isNull player };
        sleep 2;
        private _cfg = NF_perf_cfg;
        // Дальность держится всю игру: на земле viewDist, в воздухе выше 15 м — viewAir/objAir.
        private _ovd = getObjectViewDistance;
        private _base = (_ovd select 0) min (_cfg get "objDist");
        private _shadow = (_ovd select 1) min (_cfg get "shadowDist");
        enableEnvironment [false, true];
        // Режимы (перенос из «Южного креста», acw\fn_viewDistance.sqf):
        //   air  — свой самолёт/вертолёт выше 15 м или быстрее 90 км/ч, либо камера подключённого летящего дрона;
        //          держится ещё airHold с после посадки, чтобы на висении у земли не перерисовывать мир каждые 5 с;
        //   zeus — открыт интерфейс Зевса (окно 312): дальняя прорисовка, как просили для Зевса;
        //   ground — всё остальное.
        private _airUntil = -1;
        private _flying = { params ["_v"]; !isNull _v && {_v isKindOf "Air"} && {((getPosATL _v) select 2) > 15 || {speed _v > 90}} };
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            private _low = missionNamespace getVariable ["NF_perfLow", false];
            private _seat = vehicle player;
            private _eye = cameraOn;
            if ([_seat] call _flying || {!isNull _eye && {_eye != _seat} && {[_eye] call _flying}}) then { _airUntil = time + (_cfg getOrDefault ["airHold", 25]) };
            private _mode = if (time < _airUntil) then { "air" } else { ["ground", "zeus"] select (!isNull (findDisplay 312)) };
            private _want = switch (_mode) do {
                case "air":  { _cfg get "viewAir" };
                case "zeus": { _cfg getOrDefault ["viewZeus", _cfg get "viewAir"] };
                default      { _cfg get "viewDist" };
            };
            private _obj = switch (_mode) do {
                case "air":  { _cfg get "objAir" };
                case "zeus": { _cfg getOrDefault ["objZeus", 6000] };
                default      { [_base, _base min (_cfg get "objDistLow")] select _low };
            };
            if (abs (viewDistance - _want) > 50) then { setViewDistance _want };
            private _now = getObjectViewDistance;
            if (abs ((_now select 0) - _obj) > 40 || { (_now select 1) > _shadow + 5 }) then { setObjectViewDistance [_obj, _shadow] };
            if (getTerrainGrid < (_cfg get "terrainGrid")) then { setTerrainGrid (_cfg get "terrainGrid") };
            // в воздухе и в Зевсе — чаще: смена режима (взлёт, открытие Зевса) видна через 2 с, а не через 5
            sleep ([5, 2] select (_mode != "ground"));
        };
    };
};
