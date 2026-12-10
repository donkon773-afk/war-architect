// War Architect · ударные дроны. Обобщение «Фронта» (sx\newmods.sqf: SX_fnc_fpvStrike, SX_fnc_mavicDrop) без привязки
// к его сторонам, секторам и шине событий.
//   [сторона, откуда, цель] call AW_fnc_fpvStrike → bool   FPV-камикадзе по бойцу, технике или кораблю
//   [сторона, точка]        call AW_fnc_fpvDrop   → bool   коптер: два сброса гранат и возврат
// Обе функции — только сервер. Дрон создаёт сервер, а команды полёта и подрыв выполняются у владельца дрона
// (AW_fnc_fpvLocal через remoteExecCall на объект): на выделенном сервере с несколькими HC дрон слушается, у кого бы ни был.
// Классы: Crocus (мод FPV), Mavic 3, иначе стандартный AR-2 — берётся первый загруженный. РЭБ: если подключён модуль ew
// (AW_fnc_ewJammed), запуск в зону чужой глушилки отклоняется, а дрон, влетевший в неё, теряет управление и падает.
// AW_cfg "fpvAuto": стороны сами бьют по замеченным целям раз в "fpvEvery" с, не больше "fpvCap" дронов в воздухе.
// Есть мод War Kit и AW_cfg "fpvWarKit": дронами управляет он (FPV с оператором, барражирующие, наземные роботы),
// своя автоматика модуля выключается, а AW_fnc_fpvStrike / AW_fnc_fpvDrop остаются для сценария.
// На стартовой паузе (модуль hold) пусков нет.

if (isNil "AW_fpvActive") then { AW_fpvActive = createHashMap };       // str сторона → [дроны в воздухе]

// у владельца дрона: ["prep"|"step"|"boom"|"drop"|"mavic"|"down"|"kill", дрон, …]
AW_fnc_fpvLocal = {
    params [["_cmd", "", [""]], ["_uav", objNull, [objNull]], ["_a", [], [[], ""]], ["_b", 40, [0]]];
    if (isNull _uav) exitWith {};
    if (!local _uav) exitWith {
        // владелец сменился в пути — переслать один раз
        if (!isRemoteExecuted || {isServer}) then { _this remoteExecCall ["AW_fnc_fpvLocal", _uav] };
    };
    switch (_cmd) do {
        case "prep": {
            _uav setCaptive false;
            private _g = group (driver _uav);
            if (!isNull _g) then { _g setBehaviour "CARELESS"; _g setCombatMode "BLUE"; _g setSpeedMode "FULL" };
            { _x disableAI "AUTOTARGET"; _x disableAI "TARGET"; _x disableAI "FSM"; _x allowFleeing 0 } forEach (crew _uav);
        };
        case "step": {
            if (alive _uav) then { _uav engineOn true; _uav flyInHeight _b; (driver _uav) doMove _a };
        };
        case "boom": {
            // мод Crocus подрывает дрон своим скриптом; иначе — заряд под дроном
            if (!isNil "DB_fnc_fpv_onDestroy") exitWith { [_uav] call DB_fnc_fpv_onDestroy; if (alive _uav) then { _uav setDamage 1 } };
            private _p = getPosATL _uav;
            private _m = createVehicle [_a, [_p select 0, _p select 1, (_p select 2) max 0.4], [], 0, "CAN_COLLIDE"];
            if (!isNull _m) then { _m setVelocity [0, 0, -30] };
            _uav setDamage 1;
        };
        case "mavic": {
            if (!isNil "mavic_drop_fnc_initDrone") then { [_uav, "Mavic_VOG25"] call mavic_drop_fnc_initDrone };
        };
        case "drop": {
            if (!alive _uav) exitWith {};
            if (!isNil "mavic_drop_fnc_dropGrenade") exitWith { [_uav, true] call mavic_drop_fnc_dropGrenade };
            private _p = getPosATL _uav;
            private _g = createVehicle ["G_40mm_HE", [_p select 0, _p select 1, ((_p select 2) - 1.2) max 0.5], [], 0, "CAN_COLLIDE"];
            if (!isNull _g) then { _g setVelocity [0, 0, -12] };
        };
        case "down": { _uav setFuel 0 };
        case "kill": { _uav setDamage 1 };
    };
};

// [дрон, сторона, откуда] → дрон под чужим РЭБ? (без модуля ew — никогда)
AW_fnc_fpvJammed = {
    params ["_uav", "_side", "_from"];
    if (isNil "AW_fnc_ewJammed") exitWith { false };
    [_side, getPosATL _uav, (_uav distance2D _from) max 50] call AW_fnc_ewJammed
};

// [сторона] → сколько дронов стороны в воздухе (список заодно чистится)
AW_fnc_fpvCount = {
    params ["_side"];
    private _list = (AW_fpvActive getOrDefault [str _side, []]) select { !isNull _x && {alive _x} };
    AW_fpvActive set [str _side, _list];
    count _list
};

// Сервер: [сторона, классы, точка, высота, курс] → дрон с экипажем стороны или objNull
AW_fnc_fpvSpawn = {
    params ["_side", "_classes", "_pos", "_alt", "_dir"];
    private _i = _classes findIf { isClass (configFile >> "CfgVehicles" >> _x) };
    if (_i < 0) exitWith { objNull };
    private _uav = createVehicle [_classes select _i, [_pos select 0, _pos select 1, _alt], [], 0, "FLY"];
    if (isNull _uav) exitWith { objNull };
    _uav setPosASL [_pos select 0, _pos select 1, ((getTerrainHeightASL _pos) max 0) + _alt];
    _uav setDir _dir;
    createVehicleCrew _uav;
    private _grp = group (driver _uav);
    if (!isNull _grp && {side _grp != _side}) then {
        private _new = createGroup [_side, true];
        (crew _uav) joinSilent _new;
        _grp = _new;
    };
    if (!isNull _grp) then {
        // не отдавать балансировщикам headless-клиентов и не пускать под чужие скрипты дронов (DDT)
        _grp setVariable ["A3OPT_noHC", true];
        _grp setVariable ["acex_headless_blacklist", true];
        _grp setVariable ["ddtExclude", true, true];
        _grp setVariable ["AW_radioSkip", true, true];
    };
    _uav setVariable ["ddtReg", true, true];
    _uav setVariable ["AW_drone", true, true];
    _uav setVariable ["AW_ewDown", true, true];                 // подавление этого дрона ведёт его собственный цикл полёта
    // глушилка Sania убивает экипаж любых беспилотников без проверки стороны, если флаг не поднят заранее
    _uav setVariable ["DB_jammer_isUavJamming", true, true];
    ["prep", _uav] remoteExecCall ["AW_fnc_fpvLocal", _uav];
    (AW_fpvActive getOrDefault [str _side, [], true]) pushBack _uav;
    _uav
};

// Сервер: [сторона, откуда, цель] → запущен ли FPV
AW_fnc_fpvStrike = {
    params [["_side", west, [west]], ["_from", [0, 0, 0], [[]]], ["_target", objNull, [objNull]]];
    if (!isServer || {missionNamespace getVariable ["AW_hold", false]}) exitWith { false };
    if (isNull _target || {!alive _target} || {count _from < 2}) exitWith { false };
    // бить только по настоящему бойцу, технике или кораблю (не по логике и пустым объектам)
    if (!(_target isKindOf "CAManBase" || {_target isKindOf "LandVehicle"} || {_target isKindOf "Ship"}) || {_target isKindOf "Logic"}) exitWith { false };
    if (([_side] call AW_fnc_fpvCount) >= (AW_cfg get "fpvCap")) exitWith { false };
    if (!isNil "AW_fnc_ewCanLaunch" && {!([_side, getPosATL _target] call AW_fnc_ewCanLaunch)}) exitWith { false };

    private _inf = _target isKindOf "CAManBase";
    private _p = switch (_side) do { case west: { "B" }; case east: { "O" }; default { "I" } };
    private _classes = ((["Crocus_AP", "Crocus_AT"] select [parseNumber !_inf, 1]) + (["Crocus_AP", "Crocus_AT"] select [parseNumber _inf, 1]) + ["UAV_01_F"]) apply { format ["%1_%2", _p, _x] };
    private _uav = [_side, _classes, _from, 40, _from getDir _target] call AW_fnc_fpvSpawn;
    if (isNull _uav) exitWith { false };
    ["FPV", format ["%1: пуск %2 по %3, %4 м", _side, typeOf _uav, typeOf _target, round (_from distance2D _target)]] call AW_fnc_log;

    [_uav, _side, _from, _target, ["R_PG32V_F", "R_TBG32V_F"] select _inf] spawn {
        params ["_uav", "_side", "_from", "_target", "_ammo"];
        private _deadline = time + 240;
        private _last = getPosATL _target;
        private _jammed = false;
        private _hit = false;
        while { alive _uav && {time < _deadline} && {!_jammed} && {!_hit} } do {
            if (alive _target) then { _last = getPosATL _target };
            if ([_uav, _side, _from] call AW_fnc_fpvJammed) then { _jammed = true } else {
                private _d2 = _uav distance2D _last;
                if (((getPosATL _uav) distance _last) <= 25 || {_d2 <= 18 && {((getPosATL _uav) select 2) < 30}}) then { _hit = true } else {
                    ["step", _uav, [_last select 0, _last select 1, 0], [40, 12] select (_d2 < 160)] remoteExecCall ["AW_fnc_fpvLocal", _uav];
                    sleep 2;
                };
            };
        };
        if (isNull _uav) exitWith {};
        if (_hit && {alive _uav}) then { ["boom", _uav, _ammo] remoteExecCall ["AW_fnc_fpvLocal", _uav]; sleep 1 };
        if (_jammed && {alive _uav}) then {
            ["FPV", format ["%1: %2 подавлен РЭБ у %3", _side, typeOf _uav, mapGridPosition _uav]] call AW_fnc_log;
            ["down", _uav] remoteExecCall ["AW_fnc_fpvLocal", _uav];
            sleep 4;
            if (alive _uav) then { ["kill", _uav] remoteExecCall ["AW_fnc_fpvLocal", _uav] };
        };
        // не долетел за 4 минуты — убрать
        if (alive _uav && {!_hit} && {!_jammed}) then { deleteVehicleCrew _uav; deleteVehicle _uav };
    };
    true
};

// Сервер: [сторона, точка] → вылетел ли коптер на сброс
AW_fnc_fpvDrop = {
    params [["_side", west, [west]], ["_pos", [0, 0, 0], [[]]]];
    if (!isServer || {missionNamespace getVariable ["AW_hold", false]} || {count _pos < 2}) exitWith { false };
    if (([_side] call AW_fnc_fpvCount) >= (AW_cfg get "fpvCap")) exitWith { false };
    if (!isNil "AW_fnc_ewCanLaunch" && {!([_side, _pos] call AW_fnc_ewCanLaunch)}) exitWith { false };

    private _p = switch (_side) do { case west: { ["BLU", "B"] }; case east: { ["OPF", "O"] }; default { ["IND", "I"] } };
    private _classes = [format ["Mavic_3_%1", _p select 0], format ["Mavic_3T_%1", _p select 0], format ["%1_UAV_01_F", _p select 1]];
    // вылет из своего тыла: от точки в сторону базы, а без базы — с произвольного направления
    private _base = [_side] call AW_fnc_basePos;
    private _dir = if (_base isEqualTo []) then { random 360 } else { (_pos getDir _base) + (random 40 - 20) };
    private _home = _pos getPos [900 + random 400, _dir];
    private _drop = [_pos select 0, _pos select 1, 0];
    private _uav = [_side, _classes, _home, 55, _home getDir _pos] call AW_fnc_fpvSpawn;
    if (isNull _uav) exitWith { false };
    ["mavic", _uav] remoteExecCall ["AW_fnc_fpvLocal", _uav];
    ["FPV", format ["%1: вылет %2 на сброс у %3", _side, typeOf _uav, mapGridPosition _drop]] call AW_fnc_log;

    [_uav, _side, _home, _drop] spawn {
        params ["_uav", "_side", "_home", "_drop"];
        private _deadline = time + 260;
        private _reached = false;
        private _jammed = false;
        while { alive _uav && {time < _deadline} && {!_reached} && {!_jammed} } do {
            if ([_uav, _side, _home] call AW_fnc_fpvJammed) then { _jammed = true } else {
                if ((_uav distance2D _drop) <= 22) then { _reached = true } else {
                    ["step", _uav, _drop, 45] remoteExecCall ["AW_fnc_fpvLocal", _uav];
                    sleep 2;
                };
            };
        };
        if (_reached && {alive _uav}) then {
            ["step", _uav, _drop, 35] remoteExecCall ["AW_fnc_fpvLocal", _uav];
            sleep 1.5;
            ["drop", _uav] remoteExecCall ["AW_fnc_fpvLocal", _uav];
            sleep 3;
            ["drop", _uav] remoteExecCall ["AW_fnc_fpvLocal", _uav];
            sleep 1.5;
            private _back = time + 120;
            while { alive _uav && {time < _back} && {!_jammed} && {(_uav distance2D _home) > 60} } do {
                if ([_uav, _side, _home] call AW_fnc_fpvJammed) then { _jammed = true } else {
                    ["step", _uav, _home, 55] remoteExecCall ["AW_fnc_fpvLocal", _uav];
                    sleep 3;
                };
            };
        };
        if (isNull _uav) exitWith {};
        if (_jammed && {alive _uav}) then {
            ["FPV", format ["%1: %2 подавлен РЭБ у %3", _side, typeOf _uav, mapGridPosition _uav]] call AW_fnc_log;
            ["kill", _uav] remoteExecCall ["AW_fnc_fpvLocal", _uav];
        } else {
            deleteVehicleCrew _uav;
            deleteVehicle _uav;
        };
    };
    true
};

// Сервер: [сторона, "veh" | "inf"] → замеченная стороной цель противника или objNull. Цель считается замеченной, если сторона
// о ней знает (knowsAbout на сервере) или в 500 м от неё есть живой боец стороны. За проход смотрим не больше 40 случайных.
AW_fnc_fpvFindTarget = {
    params ["_side", "_kind"];
    private _foe = { (side group _this) getFriend _side < 0.6 && {(side group _this) in [west, east, resistance]} };
    private _pool = if (_kind == "veh") then {
        vehicles select { alive _x && {_x isKindOf "LandVehicle"} && {!(_x isKindOf "StaticWeapon")} && {(crew _x) findIf { alive _x } >= 0} && {(effectiveCommander _x) call _foe} }
    } else {
        (allGroups apply { leader _x }) select { alive _x && {isNull objectParent _x} && {_x call _foe} }
    };
    _pool = _pool call BIS_fnc_arrayShuffle;
    if (count _pool > 40) then { _pool resize 40 };
    private _i = _pool findIf {
        private _t = _x;
        (_side knowsAbout _t) > 1.5 || {((_t nearEntities ["CAManBase", 500]) findIf { alive _x && {side group _x == _side} }) >= 0}
    };
    if (_i < 0) exitWith { objNull };
    _pool select _i
};

if (!isServer || {!isNil "AW_fpvLoop"}) exitWith {};

AW_fpvLoop = [] spawn {
    // War Kit ведёт дроны сам
    private _kit = (AW_cfg get "fpvWarKit") && {isClass (configFile >> "CfgPatches" >> "bfw_warkit")};
    if (_kit) then { _kit = ["uas", AW_cfg get "fpvDelay"] call AW_fnc_warKit };
    if (_kit) exitWith { ["FPV", "дронами управляет War Kit; автоматика модуля выключена, AW_fnc_fpvStrike и AW_fnc_fpvDrop доступны сценарию"] call AW_fnc_log };
    if !(AW_cfg get "fpvAuto") exitWith { ["FPV", "автоматика выключена (fpvAuto), дроны пускает только сценарий"] call AW_fnc_log };

    waitUntil { sleep 5; time > 30 && {!(missionNamespace getVariable ["AW_hold", false])} };
    (AW_cfg get "fpvEvery") params ["_tMin", "_tMax"];
    (AW_cfg get "fpvFrom") params ["_dMin", "_dMax"];
    private _next = createHashMap;
    { _next set [str _x, time + (AW_cfg get "fpvDelay") + random (_tMax - _tMin)] } forEach (AW_cfg get "sides");
    ["FPV", format ["автоматика: стороны %1, не больше %2 дронов в воздухе", AW_cfg get "sides", AW_cfg get "fpvCap"]] call AW_fnc_log;

    while { true } do {
        sleep 30;
        if !(missionNamespace getVariable ["AW_hold", false]) then {
            {
                private _side = _x;
                if (time >= (_next get str _side)) then {
                    _next set [str _side, time + _tMin + random (_tMax - _tMin)];
                    private _done = false;
                    {
                        if (!_done) then {
                            private _t = [_side, _x] call AW_fnc_fpvFindTarget;
                            if (!isNull _t) then {
                                private _tp = getPosATL _t;
                                if (_x == "veh") then {
                                    private _base = [_side] call AW_fnc_basePos;
                                    private _dir = if (_base isEqualTo []) then { random 360 } else { (_tp getDir _base) + (random 40 - 20) };
                                    _done = [_side, _tp getPos [_dMin + random (_dMax - _dMin), _dir], _t] call AW_fnc_fpvStrike;
                                    if (_done) then { [_side, format ["БПЛА: ударный FPV-дрон идёт по технике противника, квадрат %1", mapGridPosition _t]] call AW_fnc_notifySide };
                                } else {
                                    _done = [_side, _tp] call AW_fnc_fpvDrop;
                                    if (_done) then { [_side, format ["БПЛА: коптер вышел на сброс по пехоте противника, квадрат %1", mapGridPosition _t]] call AW_fnc_notifySide };
                                };
                            };
                        };
                    } forEach (if (random 1 < 0.6) then { ["veh", "inf"] } else { ["inf", "veh"] });
                };
            } forEach (AW_cfg get "sides");
        };
    };
};
