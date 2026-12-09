// «Южный крест» · слой SX — фоновые пролёты авиации рядом с игроком (из ЮК: acw\war\fn_airFlyby.sqf).
// Грузится на КАЖДОЙ машине; работает только на сервере.
//
// Воздушную войну ведут генералы настоящими самолётами. Этот модуль — только фон там, где они не летают:
//   — раз в минуту с небольшой вероятностью выбирается игрок на земле;
//   — если в 5 км от него нет ни одного самолёта (своего или чужого), пара самолётов стороны — хозяина клетки фронта под игроком —
//     проходит на высоте 450–900 м в стороне от него;
//   — без боевого применения: экипажи «в плену» (captive), огонь запрещён, цели не ищут; пролёт не считается потерей и не идёт
//     в учёт генералов;
//   — пара удаляется, когда все игроки от неё дальше 6,5 км или прошло 4 мин.
// Типы самолётов: те, что сейчас летают у генералов стороны; иначе — самолёты её фракции из стартового выбора; иначе — ванильные.
// Выключатель: параметр лобби SX_flyby (0 — выкл).

SX_feat set ["flyby", (["SX_flyby", 1] call SX_fnc_param) > 0];

if (isNil "SX_fly_cfg") then {
    SX_fly_cfg = createHashMapFromArray [
        ["check",   60],      // с: как часто пробовать
        ["chance",  0.2],     // вероятность пролёта на одной проверке
        ["gap",     420],     // с: между пролётами не меньше
        ["clearR",  5000],    // м: в этом радиусе от игрока не должно быть самолётов
        ["spawnR",  7000],    // м: где появляется пара (и сколько летит после траверза)
        ["passMin", 700],     // м: на каком расстоянии в стороне от игрока проходит
        ["passMax", 1800],
        ["altMin",  450],     // м: высота
        ["altMax",  900],
        ["life",    240],     // с: предел жизни пролёта
        ["goneR",   6500]     // м: все игроки дальше — пара удаляется
    ];
};

// [сторона] → классы самолётов для пролёта (сервер)
SX_fnc_flyClasses = {
    params ["_side"];
    if (isNil "SX_flyCls") then { SX_flyCls = createHashMap };
    // 1. что сейчас летает у генералов этой стороны
    private _gen = [];
    if (call NF_fnc_warOn) then {
        {
            private _g = A3W_gens getOrDefault [_x, createHashMap];
            if ((_g getOrDefault ["side", sideUnknown]) isEqualTo _side) then {
                { if (!isNull _x && {_x isKindOf "Plane"} && {!unitIsUAV _x} && {getNumber (configOf _x >> "transportSoldier") < 4}) then { _gen pushBackUnique (typeOf _x) } } forEach (_g getOrDefault ["vehs", []]);
            };
        } forEach (missionNamespace getVariable ["A3W_genIds", []]);
    };
    if (_gen isNotEqualTo []) exitWith { _gen };
    // 2. самолёты фракции стартового выбора (кэш: перебор конфига один раз на сторону)
    private _key = str _side;
    private _c = SX_flyCls getOrDefault [_key, []];
    if (_c isEqualTo []) then {
        private _setup = missionNamespace getVariable ["SX_setup", createHashMap];
        private _fac = "";
        if (_side isEqualTo SX_sideW) then { _fac = _setup getOrDefault ["facP", ""] };
        if (_side isEqualTo SX_sideE) then { _fac = _setup getOrDefault ["facE", ""] };
        if (_fac != "") then {
            private _cond = format ["getNumber (_x >> 'scope') == 2 && {getText (_x >> 'faction') == '%1'} && {(configName _x) isKindOf 'Plane'} && {getNumber (_x >> 'isUav') == 0} && {getNumber (_x >> 'transportSoldier') < 4}", _fac];
            _c = (_cond configClasses (configFile >> "CfgVehicles")) apply { configName _x };
        };
        // 3. ванильные по номеру стороны в конфиге (0 — восток, 1 — запад, 2 — независимые)
        if (_c isEqualTo []) then {
            private _id = (([_side] call BIS_fnc_sideID) max 0) min 2;
            _c = ([["O_Plane_Fighter_02_F", "O_Plane_CAS_02_dynamicLoadout_F"], ["B_Plane_Fighter_01_F", "B_Plane_CAS_01_dynamicLoadout_F"],
                ["I_Plane_Fighter_04_F", "I_Plane_Fighter_03_dynamicLoadout_F"]] select _id) select { isClass (configFile >> "CfgVehicles" >> _x) };
        };
        SX_flyCls set [_key, _c];
    };
    _c
};

// [игрок] → пролёт пары рядом с ним; true, если пара поднята (сервер)
SX_fnc_flyRun = {
    params ["_pl"];
    private _cfg = SX_fly_cfg;
    private _pp = getPosATL _pl;
    private _role = _pp call NF_fnc_ownerAt;
    if !(_role in ["WEST", "EAST"]) then { _role = "WEST" };
    private _side = _role call NF_fnc_sideObj;
    private _cls = [_side] call SX_fnc_flyClasses;
    if (_cls isEqualTo []) exitWith { false };
    private _c = selectRandom _cls;
    private _a = random 360;
    private _pass = (_cfg get "passMin") + random ((_cfg get "passMax") - (_cfg get "passMin"));
    private _alt = (_cfg get "altMin") + random ((_cfg get "altMax") - (_cfg get "altMin"));
    private _start = _pp getPos [_cfg get "spawnR", _a];
    private _abeam = _pp getPos [_pass, _a + (selectRandom [90, -90])];
    private _dir = _start getDir _abeam;
    private _end = _abeam getPos [_cfg get "spawnR", _dir];
    private _grp = createGroup [_side, true];
    if (isNull _grp) exitWith { false };
    [_grp] call SX_fnc_noHC;                 // приказы ниже отдаются локально — группа остаётся на сервере
    private _vehs = [];
    for "_i" from 0 to 1 do {
        // ведомый — на 180 м сзади и правее
        private _p = _start getPos [180 * _i, _dir + 150];
        _p set [2, _alt + 40 * _i];
        private _v = createVehicle [_c, _p, [], 0, "FLY"];
        if (!isNull _v) then {
            _v setDir _dir;
            _v setPosATL _p;
            createVehicleCrew _v;
            private _crew = crew _v;
            if (_crew isEqualTo []) then { deleteVehicle _v } else {
                private _old = group (_crew select 0);
                _crew joinSilent _grp;
                if (!isNull _old && {_old != _grp} && {(units _old) isEqualTo []}) then { deleteGroup _old };
                _v setVariable ["SX_flyby", true, true];
                _v setCaptive true;
                _v engineOn true;
                _v flyInHeight _alt;
                _v setVelocityModelSpace [0, 150, 0];
                _v setVehicleRadar 2;
                _vehs pushBack _v;
            };
        };
    };
    if (_vehs isEqualTo []) exitWith { deleteGroup _grp; false };
    {
        _x setCaptive true;
        _x disableAI "TARGET";
        _x disableAI "AUTOTARGET";
        _x disableAI "AUTOCOMBAT";
        _x allowFleeing 0;
        _x setVariable ["SX_flyby", true, true];
    } forEach (units _grp);
    _grp setBehaviourStrong "CARELESS";
    _grp setCombatMode "BLUE";
    _grp setSpeedMode "NORMAL";
    _grp setFormation "ECH RIGHT";
    _grp setVariable ["SX_role", "flyby", true];
    private _wp = _grp addWaypoint [_end, 0];
    _wp setWaypointType "MOVE";
    _grp setCurrentWaypoint _wp;
    SX_flyLive pushBack _grp;
    ["FLY", format ["пара %1 (%2) у %3: траверз %4 м, высота %5 м", _c, _role, [_pp] call SX_fnc_placeText, round _pass, round _alt]] call SX_fnc_log;
    private _w = (call NF_fnc_utilPlayers) select { (_x distance2D _pp) < 3000 };
    ["flyby", _pp, format ["Над районом прошла пара самолётов (%1)", getText (configFile >> "CfgVehicles" >> _c >> "displayName")], [
        ["side", _role], ["witnesses", count _w], ["objs", +_vehs], ["scale", 1]
    ]] call SX_fnc_event;
    // уборка после пролёта
    [_vehs, _grp] spawn {
        params ["_vehs", "_grp"];
        private _t0 = time;
        waitUntil {
            sleep 5;
            private _pl = call NF_fnc_utilPlayers;
            private _alive = _vehs select { alive _x };
            private _seen = (_pl findIf { private _p = _x; (_alive findIf { (_x distance2D _p) < (SX_fly_cfg get "goneR") }) >= 0 }) >= 0;
            (_alive isEqualTo []) || {time - _t0 > (SX_fly_cfg get "life")} || {time - _t0 > 40 && {!_seen}}
        };
        { if (alive _x) then { deleteVehicleCrew _x; deleteVehicle _x } } forEach _vehs;
        // катапультировавшиеся пилоты сбитой пары: убираем, если рядом нет игроков
        private _pl = call NF_fnc_utilPlayers;
        {
            private _u = _x;
            if (alive _u && {vehicle _u == _u} && {(_pl findIf { (_x distance2D _u) < 1000 }) < 0}) then { deleteVehicle _u };
        } forEach (units _grp);
        SX_flyLive = SX_flyLive - [_grp];
    };
    true
};

if (isServer && {isNil "SX_flyLoop"}) then {
    SX_flyLive = [];
    SX_flyLoop = [] spawn {
        waitUntil { sleep 5; time > 120 };
        private _last = -1e4;
        while { true } do {
            sleep (SX_fly_cfg get "check");
            SX_flyLive = SX_flyLive select { !isNull _x };
            if ("flyby" call SX_fnc_on && {SX_flyLive isEqualTo []} && {time - _last > (SX_fly_cfg get "gap")}
                && {random 1 < (SX_fly_cfg get "chance")} && {!(missionNamespace getVariable ["NF_perfLow", false])}) then {
                // игрок на земле или низко над ней
                private _pl = (call NF_fnc_utilPlayers) select { alive _x && {!((vehicle _x) isKindOf "Air")} };
                if (_pl isNotEqualTo []) then {
                    private _p = selectRandom _pl;
                    // в 5 км нет самолётов — генералы здесь не летают
                    private _busy = ((_p nearEntities ["Plane", SX_fly_cfg get "clearR"]) findIf { alive _x }) >= 0;
                    if (!_busy && {[_p] call SX_fnc_flyRun}) then { _last = time };
                };
            };
        };
    };
};
