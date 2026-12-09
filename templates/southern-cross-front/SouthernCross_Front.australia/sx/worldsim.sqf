// «Южный крест · Фронт» — события мира (аварии, крушения, пожары, происшествия, выезды служб).
// Грузится везде; основная логика работает только на сервере.
// В шину событий SX_fnc_event попадает только то, что физически создано на карте.

SX_ws_types = [
    "crash2cars", "truckDitch", "carFire", "buildingFire", "civHeliCrash", "milHeliCrash",
    "lostTourist", "roadFight", "robbery", "policeChase", "checkpoint", "refugees",
    "protest", "blackout", "milConvoyWreck", "uxo", "herd", "boatAdrift", "looters", "weatherAftermath"
];

if (!("worldsim" call SX_fnc_on)) exitWith {
    SX_wsLive = [];
    SX_fnc_worldSpawn = { nil };
};

// Именованная функция для отдачи приказа движения у владельца группы (вызывается через SX_fnc_ownerDo)
SX_fnc_wsMoveWaypoints = {
    params [["_grp", grpNull, [grpNull]], ["_points", [], [[]]], ["_beh", "AWARE", [""]], ["_spd", "NORMAL", [""]], ["_cycle", false, [false]]];
    if (isNull _grp || {!local _grp}) exitWith {};
    while { count (waypoints _grp) > 0 } do {
        deleteWaypoint [_grp, 0];
    };
    _grp setBehaviour _beh;
    _grp setSpeedMode _spd;
    {
        private _wp = _grp addWaypoint [[_x select 0, _x select 1, 0], 0];
        _wp setWaypointType "MOVE";
        _wp setWaypointBehaviour _beh;
        _wp setWaypointSpeed _spd;
        _wp setWaypointCompletionRadius 25;
    } forEach _points;
    if (_cycle && {count _points > 0}) then {
        private _p0 = _points select 0;
        private _wpc = _grp addWaypoint [[_p0 select 0, _p0 select 1, 0], 0];
        _wpc setWaypointType "CYCLE";
    };
};

if (!isServer) exitWith {};

if (isNil "SX_wsLive") then { SX_wsLive = [] };
if (isNil "SX_wsCleanup") then { SX_wsCleanup = [] };

// ------------------------------------------------------------------ Вспомогательные функции сервера

SX_fnc_wsCls = {
    params [["_key", "", [""]]];
    switch (_key) do {
        case "civ":      { [[selectRandom ["C_man_1", "C_Man_casual_1_F", "C_Man_casual_2_F", "C_man_polo_1_F", "C_man_polo_2_F"], "C_man_1"]] call NF_fnc_firstClass };
        case "pilotCiv": { [["C_man_pilot_F", "C_man_1"]] call NF_fnc_firstClass };
        case "pilotW":   { [["B_Helipilot_F", "B_Pilot_F", "B_Soldier_F"]] call NF_fnc_firstClass };
        case "pilotE":   { [["O_Helipilot_F", "O_Pilot_F", "O_Soldier_F"]] call NF_fnc_firstClass };
        case "solW":     { [["B_Soldier_F", "B_Soldier_lite_F"]] call NF_fnc_firstClass };
        case "solE":     { [["O_Soldier_F", "O_Soldier_lite_F"]] call NF_fnc_firstClass };
        case "solG":     { [["I_G_Soldier_F", "I_Soldier_F"]] call NF_fnc_firstClass };
        case "cop":      { [["B_GEN_Soldier_F", "B_G_Soldier_lite_F", "B_Soldier_lite_F"]] call NF_fnc_firstClass };
        case "medic":    { [["C_Man_Paramedic_01_F", "C_man_polo_1_F", "C_man_1"]] call NF_fnc_firstClass };
        case "car":      { [[selectRandom ["C_Offroad_01_F", "C_Hatchback_01_F", "C_SUV_01_F", "C_Van_01_transport_F"], "C_Offroad_01_F"]] call NF_fnc_firstClass };
        case "truck":    { [[selectRandom ["C_Truck_02_covered_F", "C_Truck_02_transport_F", "C_Van_01_box_F"], "C_Van_01_transport_F"]] call NF_fnc_firstClass };
        case "copCar":   { [["B_GEN_Offroad_01_gen_F", "C_Offroad_01_F"]] call NF_fnc_firstClass };
        case "amb":      { [["C_Van_02_medevac_F", "C_IDAP_Van_02_medevac_F", "C_Van_01_box_F", "C_Offroad_01_F"]] call NF_fnc_firstClass };
        case "heliCiv":  { [["C_Heli_Light_01_civil_F", "B_Heli_Light_01_F"]] call NF_fnc_firstClass };
        case "wreckH":   { [["Land_Wreck_Heli_Attack_01_F", "Land_Wreck_Heli_Attack_02_F", "C_Heli_Light_01_civil_F"]] call NF_fnc_firstClass };
        case "milCarW":  { [["B_MRAP_01_F", "B_Truck_01_covered_F", "B_Offroad_01_F"]] call NF_fnc_firstClass };
        case "milCarE":  { [["O_MRAP_02_F", "O_Truck_02_covered_F", "O_G_Offroad_01_F"]] call NF_fnc_firstClass };
        case "boat":     { [["C_Boat_Civil_01_F", "C_Rubberboat", "B_Boat_Transport_01_F"]] call NF_fnc_firstClass };
        case "cone":     { [["RoadCone_L_F", "RoadCone_F"]] call NF_fnc_firstClass };
        case "barrier":  { [["RoadBarrier_F", "Land_CncBarrier_F"]] call NF_fnc_firstClass };
        case "bag":      { [["Land_BagFence_Long_F", "Land_CncBarrier_F"]] call NF_fnc_firstClass };
        case "uxoObj":   { [["Bomb_04_F", "Bo_GBU12_LGB", "Land_CanisterFuel_F"]] call NF_fnc_firstClass };
        case "pole":     { [["Land_PowerPoleWooden_L_F", "Land_PowerPoleWooden_F", "Land_WoodPile_F"]] call NF_fnc_firstClass };
        case "animal":   { [[selectRandom ["Sheep_random_F", "Goat_random_F"], "Sheep_random_F"]] call NF_fnc_firstClass };
        default { "" };
    };
};

// Владелец клетки карты ("WEST" | "EAST")
SX_fnc_wsCellSide = {
    params [["_pos", [0, 0, 0], [[]]]];
    private _s = "";
    if (!isNil "NF_fnc_ownerAt") then {
        private _res = [_pos select 0, _pos select 1] call NF_fnc_ownerAt;
        if (!isNil "_res" && {_res isEqualType ""}) then { _s = _res };
    };
    if (_s in ["WEST", "EAST"]) exitWith { _s };
    private _best = "WEST";
    private _bd = 1e9;
    {
        private _d = (_x select 1) distance2D _pos;
        if (_d < _bd) then { _bd = _d; _best = _x select 2 };
    } forEach NF_towns;
    if (_best in ["WEST", "EAST"]) then { _best } else { "WEST" }
};

// Расстояние до ближайшего живого игрока
SX_fnc_wsNearestPlayerDist = {
    params [["_pos", [0, 0, 0], [[]]]];
    private _players = call NF_fnc_utilPlayers;
    if (_players isEqualTo []) exitWith { 1e9 };
    private _min = 1e9;
    {
        if (alive _x) then {
            private _d = _x distance2D _pos;
            if (_d < _min) then { _min = _d };
        };
    } forEach _players;
    _min
};

// Находится ли точка в прямой видимости и ближе 1500 м от игрока
SX_fnc_wsSeenByPlayer = {
    params [["_pos", [0, 0, 0], [[]]]];
    private _players = call NF_fnc_utilPlayers;
    private _pASL = AGLToASL [_pos select 0, _pos select 1, 1.7];
    (_players findIf {
        alive _x && {(_x distance2D _pos) < 1500} && {([vehicle _x, "VIEW"] checkVisibility [eyePos _x, _pASL]) > 0.25}
    }) >= 0
};

// Реальное число живых свидетелей в 300 м, не считая участников события
SX_fnc_wsWitnesses = {
    params [["_pos", [0, 0, 0], [[]]], ["_exclude", [], [[]]]];
    private _men = _pos nearEntities ["CAManBase", 300];
    count (_men select { alive _x && {!(_x in _exclude)} && {!(_x isKindOf "HeadlessClient_F")} })
};

// Создание юнита с отметкой события
SX_fnc_wsCreateMan = {
    params ["_grp", "_cls", "_pos"];
    if (_cls == "" || {isNull _grp}) exitWith { objNull };
    private _u = [_grp, [_cls, [_pos select 0, _pos select 1, 0], [], 2, "NONE"]] call NF_fnc_utilCreateMan;
    if (!isNull _u) then {
        _u setVariable ["SX_wsEntity", true, true];
        [_u, "allowFleeing", 0] call NF_fnc_netCall;
    };
    _u
};

// Создание техники или объекта
SX_fnc_wsCreateVeh = {
    params ["_cls", "_pos", ["_dir", 0, [0]]];
    if (_cls == "") exitWith { objNull };
    private _v = createVehicle [_cls, [_pos select 0, _pos select 1, 0], [], 0, "CAN_COLLIDE"];
    if (!isNull _v) then {
        _v setDir _dir;
        _v setPosATL [_pos select 0, _pos select 1, 0];
        _v setVariable ["SX_wsEntity", true, true];
    };
    _v
};

// Эффекты огня и дыма (ванильные объекты частиц)
SX_fnc_wsSpawnFire = {
    params ["_pos", ["_withFire", true, [false]], ["_withSmoke", true, [false]]];
    private _fx = [];
    private _p = [_pos select 0, _pos select 1, _pos param [2, 0]];
    if (_withFire && {isClass (configFile >> "CfgVehicles" >> "test_EmptyObjectForFireBig")}) then {
        private _f = createVehicle ["test_EmptyObjectForFireBig", _p, [], 0, "CAN_COLLIDE"];
        _f setPosATL _p;
        _fx pushBack _f;
    };
    if (_withSmoke && {isClass (configFile >> "CfgVehicles" >> "test_EmptyObjectForSmoke")}) then {
        private _s = createVehicle ["test_EmptyObjectForSmoke", _p, [], 0, "CAN_COLLIDE"];
        _s setPosATL _p;
        _fx pushBack _s;
    };
    _fx
};

// Выдать гражданскому простое оружие для криминальных сцен
SX_fnc_wsArmUnit = {
    params ["_u"];
    if (isNull _u) exitWith {};
    private _wpn = selectRandom ["hgun_PDW2000_F", "SMG_02_F", "hgun_Rook40_F"];
    private _mag = switch (_wpn) do {
        case "SMG_02_F": { "30Rnd_9x21_Mag_SMG_02" };
        case "hgun_PDW2000_F": { "30Rnd_9x21_Mag" };
        default { "16Rnd_9x21_Mag" };
    };
    if (isClass (configFile >> "CfgWeapons" >> _wpn)) then {
        [_u, "addMagazines", [_mag, 4]] call NF_fnc_netCall;
        [_u, "addWeapon", _wpn] call NF_fnc_netCall;
    };
};

// Дорога рядом с точкой: [позиция на дороге, направление дороги, объект дороги] или []
SX_fnc_wsNearRoad = {
    params ["_pos", ["_rad", 600, [0]]];
    private _roads = [_pos select 0, _pos select 1, 0] nearRoads _rad;
    if (_roads isEqualTo []) exitWith { [] };
    private _best = _roads select 0;
    private _bd = (_pos distance2D _best);
    {
        private _d = _pos distance2D _x;
        if (_d < _bd) then { _bd = _d; _best = _x };
    } forEach _roads;
    private _rp = getPosATL _best;
    private _conn = roadsConnectedTo _best;
    private _dir = if (_conn isNotEqualTo []) then { _rp getDir (getPosATL (_conn select 0)) } else { random 360 };
    [[_rp select 0, _rp select 1, 0], _dir, _best]
};

// Ближайшая точка интереса из SX_poi по списку типов
SX_fnc_wsNearestPoi = {
    params ["_pos", ["_types", [], [[]]], ["_maxDist", 1e9, [0]]];
    private _cands = SX_poi select { (_types isEqualTo []) || {(_x select 0) in _types} };
    if (_cands isEqualTo []) exitWith { [] };
    private _best = [];
    private _bd = _maxDist;
    {
        private _d = (_x select 2) distance2D _pos;
        if (_d < _bd) then { _bd = _d; _best = _x };
    } forEach _cands;
    _best
};

// Переключение симуляции объектов события по расстоянию до игроков (2500 м)
SX_fnc_wsApplySim = {
    params ["_objs", "_pos", ["_forceOn", false, [false]]];
    private _enable = _forceOn || {([_pos] call SX_fnc_wsNearestPlayerDist) <= 2500};
    {
        if (!isNull _x && {(_x isKindOf "CAManBase") || {(_x isKindOf "LandVehicle")} || {(_x isKindOf "Air")} || {(_x isKindOf "Ship")}}) then {
            if ((simulationEnabled _x) isNotEqualTo _enable) then {
                _x enableSimulationGlobal _enable;
            };
        };
    } forEach _objs;
    _enable
};

// Регистрация живого события: сначала объекты уже в мире, затем запись в SX_fnc_event и SX_wsLive
SX_fnc_wsRegister = {
    params [
        "_wsType", "_kind", "_pos", "_text", "_objs",
        ["_opts", [], [[]]],
        ["_srvKind", "none", [""]],
        ["_victims", [], [[]]],
        ["_fx", [], [[]]],
        ["_extra", createHashMap, [createHashMap]]
    ];
    private _cleanObjs = _objs select { !isNull _x };
    if (_cleanObjs isEqualTo [] && {(_extra getOrDefault ["lamps", []]) isEqualTo []}) exitWith { nil };

    private _menInEvent = _cleanObjs select { _x isKindOf "CAManBase" };
    private _wit = [_pos, _menInEvent] call SX_fnc_wsWitnesses;

    private _hasScale = (_opts findIf { (_x select 0) == "scale" }) >= 0;
    if (!_hasScale) then { _opts pushBack ["scale", 1] };
    _opts pushBack ["witnesses", _wit];
    _opts pushBack ["objs", _cleanObjs];
    _opts pushBack ["open", true];

    private _ev = [_kind, _pos, _text, _opts] call SX_fnc_event;
    if (count _ev == 0) exitWith { nil };

    private _hasMove = _extra getOrDefault ["moving", false];
    [_cleanObjs, _pos, _hasMove] call SX_fnc_wsApplySim;

    private _live = createHashMapFromArray [
        ["wsType", _wsType],
        ["ev", _ev],
        ["pos", [_pos select 0, _pos select 1, 0]],
        ["stage", if (_srvKind == "none") then { "waitEnd" } else { "init" }],
        ["tStart", serverTime],
        ["tNext", serverTime + (if (_srvKind == "none") then { 240 + random 180 } else { 60 + random 120 })],
        ["srvKind", _srvKind],
        ["srvVeh", objNull],
        ["srvUnits", []],
        ["srvFrom", ""],
        ["objs", _cleanObjs],
        ["victims", _victims select { !isNull _x }],
        ["fx", _fx select { !isNull _x }],
        ["extra", _extra]
    ];
    SX_wsLive pushBack _live;
    _ev
};

// Выбор позиции для нового случайного события планировщика
SX_fnc_wsPickSpot = {
    private _players = (call NF_fnc_utilPlayers) select { alive _x };
    private _pos = [];
    if (_players isNotEqualTo [] && {random 1 < 0.7}) then {
        private _pl = selectRandom _players;
        private _pBase = getPosATL _pl;
        for "_i" from 1 to 12 do {
            private _cand = _pBase getPos [1000 + random 7000, random 360];
            if !(surfaceIsWater _cand) then {
                if (([_cand] call SX_fnc_wsNearestPlayerDist) >= 700 && {!([_cand] call SX_fnc_wsSeenByPlayer)}) then {
                    private _rd = [_cand, 600] call SX_fnc_wsNearRoad;
                    if (_rd isNotEqualTo []) exitWith { _pos = _rd select 0 };
                    private _lp = [_cand, 300, 6, 0.3] call SX_fnc_landPos;
                    if (_lp isNotEqualTo []) exitWith { _pos = _lp };
                };
            };
            if (_pos isNotEqualTo []) exitWith {};
        };
    };
    if (_pos isEqualTo []) then {
        for "_i" from 1 to 10 do {
            private _anchor = if (random 1 < 0.55) then { (selectRandom NF_towns) select 1 } else { (selectRandom SX_poi) select 2 };
            private _cand = [_anchor select 0, _anchor select 1, 0] getPos [80 + random 600, random 360];
            if (([_cand] call SX_fnc_wsNearestPlayerDist) >= 700 && {!([_cand] call SX_fnc_wsSeenByPlayer)}) then {
                private _lp = [_cand, 400, 6, 0.3] call SX_fnc_landPos;
                if (_lp isNotEqualTo []) exitWith { _pos = _lp };
            };
        };
    };
    _pos
};

// ------------------------------------------------------------------ Каталог событий (20 типов)

// 1. ДТП двух машин
SX_ws_crash2cars = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _rd = [_inPos, 600] call SX_fnc_wsNearRoad;
    private _p = if (_rd isNotEqualTo []) then { _rd select 0 } else { [_inPos, 300, 8, 0.25] call SX_fnc_landPos };
    if (_p isEqualTo []) exitWith { nil };
    private _dir = if (_rd isNotEqualTo []) then { _rd select 1 } else { random 360 };

    private _v1 = ["car" call SX_fnc_wsCls, _p getPos [2.5, _dir], _dir + 18] call SX_fnc_wsCreateVeh;
    private _v2 = ["car" call SX_fnc_wsCls, _p getPos [3.2, _dir + 180], _dir + 160] call SX_fnc_wsCreateVeh;
    if (isNull _v1 || {isNull _v2}) exitWith { deleteVehicle _v1; deleteVehicle _v2; nil };
    _v1 setDamage 0.55; _v1 setFuel 0;
    _v2 setDamage 0.65; _v2 setFuel 0;

    private _g = createGroup [civilian, true];
    private _d1 = [_g, "civ" call SX_fnc_wsCls, _p getPos [5, _dir + 90]] call SX_fnc_wsCreateMan;
    private _d2 = [_g, "civ" call SX_fnc_wsCls, _p getPos [5, _dir - 90]] call SX_fnc_wsCreateMan;
    {
        if (!isNull _x) then {
            _x setDamage 0.6;
            [_x, "setUnitPos", "DOWN"] call NF_fnc_netCall;
            [_x, "disableAI", "PATH"] call NF_fnc_netCall;
        };
    } forEach [_d1, _d2];

    private _fx = [_p getPos [2.5, _dir], false, true] call SX_fnc_wsSpawnFire;
    private _objs = [_v1, _v2, _d1, _d2] + _fx;
    ["crash2cars", "accident", _p, "столкнулись два легковых автомобиля, есть раненые", _objs, [["side", "CIV"], ["scale", 1]], "ambulance", [_d1, _d2], _fx] call SX_fnc_wsRegister
};

// 2. Фура в кювете
SX_ws_truckDitch = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _rd = [_inPos, 600] call SX_fnc_wsNearRoad;
    if (_rd isEqualTo []) exitWith { nil };
    private _rPos = _rd select 0;
    private _dir = _rd select 1;
    private _ditch = _rPos getPos [9, _dir + 90];
    if (surfaceIsWater _ditch) exitWith { nil };

    private _tr = ["truck" call SX_fnc_wsCls, _ditch, _dir + 35] call SX_fnc_wsCreateVeh;
    if (isNull _tr) exitWith { nil };
    _tr setDamage 0.45; _tr setFuel 0;
    _tr setVectorUp [0.22, 0.1, 0.97];

    private _g = createGroup [civilian, true];
    private _drv = [_g, "civ" call SX_fnc_wsCls, _rPos getPos [4, _dir + 80]] call SX_fnc_wsCreateMan;
    if (!isNull _drv) then {
        _drv setDamage 0.35;
        [_drv, "disableAI", "PATH"] call NF_fnc_netCall;
    };
    private _cone1 = ["cone" call SX_fnc_wsCls, _rPos getPos [12, _dir + 180], _dir] call SX_fnc_wsCreateVeh;
    private _cone2 = ["cone" call SX_fnc_wsCls, _rPos getPos [18, _dir + 180], _dir] call SX_fnc_wsCreateVeh;
    private _fx = [_ditch, false, true] call SX_fnc_wsSpawnFire;
    private _objs = [_tr, _drv, _cone1, _cone2] + _fx;
    ["truckDitch", "accident", _ditch, "грузовик съехал с трассы в кювет", _objs, [["side", "CIV"], ["scale", 1]], "police", [_drv], _fx] call SX_fnc_wsRegister
};

// 3. Пожар машины
SX_ws_carFire = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _rd = [_inPos, 600] call SX_fnc_wsNearRoad;
    private _p = if (_rd isNotEqualTo []) then { (_rd select 0) getPos [4, (_rd select 1) + 90] } else { [_inPos, 300, 6, 0.25] call SX_fnc_landPos };
    if (_p isEqualTo [] || {surfaceIsWater _p}) exitWith { nil };

    private _v = ["car" call SX_fnc_wsCls, _p, random 360] call SX_fnc_wsCreateVeh;
    if (isNull _v) exitWith { nil };
    _v setDamage 0.82; _v setFuel 0;

    private _g = createGroup [civilian, true];
    private _u = [_g, "civ" call SX_fnc_wsCls, _p getPos [14, random 360]] call SX_fnc_wsCreateMan;
    if (!isNull _u) then {
        [_u, "disableAI", "PATH"] call NF_fnc_netCall;
        [_u, "doWatch", _p] call NF_fnc_netCall;
    };
    private _fx = [_p, true, true] call SX_fnc_wsSpawnFire;
    private _objs = [_v, _u] + _fx;
    ["carFire", "fire", _p, "загорелся автомобиль у обочины", _objs, [["side", "CIV"], ["scale", 1]], "police", [_u], _fx] call SX_fnc_wsRegister
};

// 4. Пожар строения
SX_ws_buildingFire = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _blds = nearestObjects [[_inPos select 0, _inPos select 1, 0], ["House", "Building"], 500];
    _blds = _blds select { !isNull _x && {(boundingBoxReal _x select 1 select 2) > 2.5} };
    private _bPos = [];
    if (_blds isNotEqualTo []) then {
        _bPos = getPosATL (selectRandom _blds);
    } else {
        private _tPos = (selectRandom NF_towns) select 1;
        private _tb = nearestObjects [[_tPos select 0, _tPos select 1, 0], ["House", "Building"], 500];
        if (_tb isNotEqualTo []) then { _bPos = getPosATL (selectRandom _tb) };
    };
    if (_bPos isEqualTo [] || {([_bPos] call SX_fnc_wsNearestPlayerDist) < 600}) exitWith { nil };

    private _fx = [[_bPos select 0, _bPos select 1, 1.2], true, true] call SX_fnc_wsSpawnFire;
    private _outPos = [_bPos, 40, 4, 0.35] call SX_fnc_landPos;
    if (_outPos isEqualTo []) then { _outPos = _bPos getPos [18, random 360] };

    private _g = createGroup [civilian, true];
    private _men = [];
    for "_i" from 1 to 3 do {
        private _m = [_g, "civ" call SX_fnc_wsCls, _outPos getPos [2 + _i * 2, random 360]] call SX_fnc_wsCreateMan;
        if (!isNull _m) then {
            if (_i == 1) then { _m setDamage 0.5 };
            [_m, "disableAI", "PATH"] call NF_fnc_netCall;
            _men pushBack _m;
        };
    };
    private _objs = _men + _fx;
    ["buildingFire", "fire", _bPos, "пожар в жилом или хозяйственном строении", _objs, [["side", "CIV"], ["scale", 2]], "ambulance", _men, _fx] call SX_fnc_wsRegister
};

// 5. Упавший гражданский вертолёт
SX_ws_civHeliCrash = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _p = [_inPos, 400, 10, 0.3] call SX_fnc_landPos;
    if (_p isEqualTo []) exitWith { nil };

    private _h = ["heliCiv" call SX_fnc_wsCls, _p, random 360] call SX_fnc_wsCreateVeh;
    if (isNull _h) exitWith { nil };
    _h setDamage 0.88; _h setFuel 0;

    private _g = createGroup [civilian, true];
    private _pil = [_g, "pilotCiv" call SX_fnc_wsCls, _p getPos [12, random 360]] call SX_fnc_wsCreateMan;
    if (!isNull _pil) then {
        _pil setDamage 0.65;
        [_pil, "setUnitPos", "DOWN"] call NF_fnc_netCall;
        [_pil, "disableAI", "PATH"] call NF_fnc_netCall;
    };
    private _fx = [_p, true, true] call SX_fnc_wsSpawnFire;
    private _objs = [_h, _pil] + _fx;
    ["civHeliCrash", "crash", _p, "упал лёгкий гражданский вертолёт, над местом падения дым", _objs, [["side", "CIV"], ["scale", 2]], "ambulance", [_pil], _fx] call SX_fnc_wsRegister
};

// 6. Упавший военный борт
SX_ws_milHeliCrash = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _p = [_inPos, 400, 10, 0.3] call SX_fnc_landPos;
    if (_p isEqualTo []) exitWith { nil };

    private _sideStr = [_p] call SX_fnc_wsCellSide;
    private _sideObj = _sideStr call NF_fnc_sideObj;
    private _wCls = "wreckH" call SX_fnc_wsCls;
    private _w = [_wCls, _p, random 360] call SX_fnc_wsCreateVeh;
    if (isNull _w) exitWith { nil };
    if (!(_wCls isKindOf "Wreck")) then { _w setDamage 0.9; _w setFuel 0 };

    private _hidePos = _p getPos [45 + random 35, random 360];
    if (surfaceIsWater _hidePos) then { _hidePos = _p getPos [18, 0] };
    private _g = createGroup [_sideObj, true];
    [_g] call SX_fnc_noHC;
    private _pCls = (if (_sideStr == "EAST") then { "pilotE" } else { "pilotW" }) call SX_fnc_wsCls;
    private _pil = [_g, _pCls, _hidePos] call SX_fnc_wsCreateMan;
    if (!isNull _pil) then {
        _pil setDamage 0.4;
        [_pil, "setBehaviour", "STEALTH"] call NF_fnc_netCall;
        [_pil, "setUnitPos", "MIDDLE"] call NF_fnc_netCall;
        [_pil, "disableAI", "PATH"] call NF_fnc_netCall;
    };
    private _fx = [_p, true, true] call SX_fnc_wsSpawnFire;
    private _sTxt = if (_sideStr == "EAST") then { "Восточного блока" } else { "коалиции" };
    private _objs = [_w, _pil] + _fx;
    ["milHeliCrash", "crash", _p, format ["крушение военного вертолёта %1", _sTxt], _objs, [["side", _sideStr], ["scale", 3]], "none", [_pil], _fx] call SX_fnc_wsRegister
};

// 7. Заблудившийся турист в буше (1–2 км от дороги)
SX_ws_lostTourist = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _rd = [_inPos, 900] call SX_fnc_wsNearRoad;
    private _base = if (_rd isNotEqualTo []) then { _rd select 0 } else { _inPos };
    private _p = [];
    for "_i" from 1 to 8 do {
        private _cand = _base getPos [1100 + random 800, random 360];
        if !(surfaceIsWater _cand) then {
            if (((_cand nearRoads 700) isEqualTo []) && {([_cand] call SX_fnc_wsNearestPlayerDist) > 700}) then {
                private _lp = [_cand, 150, 3, 0.35] call SX_fnc_landPos;
                if (_lp isNotEqualTo []) exitWith { _p = _lp };
            };
        };
    };
    if (_p isEqualTo []) exitWith { nil };

    private _g = createGroup [civilian, true];
    private _u = [_g, "civ" call SX_fnc_wsCls, _p] call SX_fnc_wsCreateMan;
    if (isNull _u) exitWith { deleteGroup _g; nil };
    _u setDamage 0.25;
    [_u, "disableAI", "PATH"] call NF_fnc_netCall;
    [_u, "setUnitPos", "MIDDLE"] call NF_fnc_netCall;
    ["lostTourist", "missing", _p, "в буше вдали от трассы потерялся человек, подаёт сигналы о помощи", [_u], [["side", "CIV"], ["scale", 1]], "ambulance", [_u], []] call SX_fnc_wsRegister
};

// 8. Драка у придорожного места
SX_ws_roadFight = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _poi = [_inPos, ["roadhouse", "camp"], 8000] call SX_fnc_wsNearestPoi;
    private _anchor = if (_poi isNotEqualTo []) then { _poi select 2 } else { _inPos };
    if (([_anchor] call SX_fnc_wsNearestPlayerDist) < 600) then { _anchor = _inPos };
    private _p = [_anchor, 120, 5, 0.25] call SX_fnc_landPos;
    if (_p isEqualTo []) exitWith { nil };

    private _g = createGroup [civilian, true];
    private _men = [];
    for "_i" from 1 to 4 do {
        private _m = [_g, "civ" call SX_fnc_wsCls, _p getPos [1.5 + _i, _i * 90]] call SX_fnc_wsCreateMan;
        if (!isNull _m) then {
            [_m, "disableAI", "PATH"] call NF_fnc_netCall;
            if (_i == 1) then { _m setDamage 0.55; [_m, "setUnitPos", "DOWN"] call NF_fnc_netCall };
            if (_i == 2) then { _m setDamage 0.3 };
            _men pushBack _m;
        };
    };
    private _car = ["car" call SX_fnc_wsCls, _p getPos [9, random 360], random 360] call SX_fnc_wsCreateVeh;
    private _objs = _men + [_car];
    ["roadFight", "arrest", _p, "потасовка у придорожной стоянки, один человек пострадал", _objs, [["side", "CIV"], ["scale", 1]], "police", _men, []] call SX_fnc_wsRegister
};

// 9. Ограбление у магазина / роудхауса
SX_ws_robbery = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _poi = [_inPos, ["roadhouse", "industry"], 12000] call SX_fnc_wsNearestPoi;
    private _anchor = if (_poi isNotEqualTo []) then { _poi select 2 } else { (selectRandom NF_towns) select 1 };
    if (([_anchor] call SX_fnc_wsNearestPlayerDist) < 700) exitWith { nil };
    private _p = [_anchor, 100, 5, 0.25] call SX_fnc_landPos;
    if (_p isEqualTo []) exitWith { nil };

    private _gRob = createGroup [SX_sideG, true];
    private _robbers = [];
    for "_i" from 1 to (2 + floor random 2) do {
        private _r = [_gRob, "civ" call SX_fnc_wsCls, _p getPos [3 + _i * 2, random 360]] call SX_fnc_wsCreateMan;
        if (!isNull _r) then {
            [_r] call SX_fnc_wsArmUnit;
            _robbers pushBack _r;
        };
    };
    [[_gRob, _p, 30], "taskDefend"] call NF_fnc_utilTaskCall;

    private _gCiv = createGroup [civilian, true];
    private _clerk = [_gCiv, "civ" call SX_fnc_wsCls, _p] call SX_fnc_wsCreateMan;
    if (!isNull _clerk) then {
        [_clerk, "setCaptive", true] call NF_fnc_netCall;
        [_clerk, "disableAI", "PATH"] call NF_fnc_netCall;
        [_clerk, "setUnitPos", "MIDDLE"] call NF_fnc_netCall;
    };
    private _van = ["car" call SX_fnc_wsCls, _p getPos [8, random 360], random 360] call SX_fnc_wsCreateVeh;
    private _objs = _robbers + [_clerk, _van];
    ["robbery", "shooting", _p, "вооружённое ограбление придорожного заведения", _objs, [["side", "GUER"], ["scale", 2]], "police", [_clerk], []] call SX_fnc_wsRegister
};

// 10. Полицейская погоня
SX_ws_policeChase = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _rd = [_inPos, 700] call SX_fnc_wsNearRoad;
    if (_rd isEqualTo []) exitWith { nil };
    private _rPos = _rd select 0;
    private _dir = _rd select 1;

    private _farRoads = (_rPos getPos [1800, _dir]) nearRoads 700;
    private _dest = if (_farRoads isNotEqualTo []) then { getPosATL (selectRandom _farRoads) } else { _rPos getPos [1500, _dir] };
    if (surfaceIsWater _dest) exitWith { nil };

    private _carRun = ["car" call SX_fnc_wsCls, _rPos, _dir] call SX_fnc_wsCreateVeh;
    private _carCop = ["copCar" call SX_fnc_wsCls, _rPos getPos [25, _dir + 180], _dir] call SX_fnc_wsCreateVeh;
    if (isNull _carRun || {isNull _carCop}) exitWith { deleteVehicle _carRun; deleteVehicle _carCop; nil };

    private _gRun = createGroup [civilian, true];
    private _uRun = [_gRun, "civ" call SX_fnc_wsCls, _rPos] call SX_fnc_wsCreateMan;
    [_uRun, "moveInDriver", _carRun] call NF_fnc_netCall;

    private _gCop = createGroup [SX_sideW, true];
    private _uCop1 = [_gCop, "cop" call SX_fnc_wsCls, _rPos] call SX_fnc_wsCreateMan;
    private _uCop2 = [_gCop, "cop" call SX_fnc_wsCls, _rPos] call SX_fnc_wsCreateMan;
    [_uCop1, "moveInDriver", _carCop] call NF_fnc_netCall;
    [_uCop2, "moveInCargo", _carCop] call NF_fnc_netCall;

    [_gRun, "SX_fnc_wsMoveWaypoints", [_gRun, [_dest], "CARELESS", "FULL", false]] call SX_fnc_ownerDo;
    [_gCop, "SX_fnc_wsMoveWaypoints", [_gCop, [_dest], "AWARE", "FULL", false]] call SX_fnc_ownerDo;

    private _objs = [_carRun, _carCop, _uRun, _uCop1, _uCop2];
    private _extra = createHashMapFromArray [["moving", true]];
    ["policeChase", "arrest", _rPos, "патрульный экипаж преследует нарушителя по трассе", _objs, [["side", "CIV"], ["scale", 1]], "none", [_uRun], [], _extra] call SX_fnc_wsRegister
};

// 11. Временный блокпост стороны-владельца клетки
SX_ws_checkpoint = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _rd = [_inPos, 600] call SX_fnc_wsNearRoad;
    if (_rd isEqualTo []) exitWith { nil };
    private _p = _rd select 0;
    private _dir = _rd select 1;

    private _sideStr = [_p] call SX_fnc_wsCellSide;
    private _sideObj = _sideStr call NF_fnc_sideObj;
    private _solCls = (if (_sideStr == "EAST") then { "solE" } else { "solW" }) call SX_fnc_wsCls;
    private _vehCls = (if (_sideStr == "EAST") then { "milCarE" } else { "milCarW" }) call SX_fnc_wsCls;

    private _b1 = ["barrier" call SX_fnc_wsCls, _p getPos [4, _dir + 90], _dir] call SX_fnc_wsCreateVeh;
    private _b2 = ["barrier" call SX_fnc_wsCls, _p getPos [4, _dir - 90], _dir] call SX_fnc_wsCreateVeh;
    private _bag = ["bag" call SX_fnc_wsCls, _p getPos [7, _dir + 75], _dir + 90] call SX_fnc_wsCreateVeh;
    private _veh = [_vehCls, _p getPos [10, _dir - 70], _dir + 30] call SX_fnc_wsCreateVeh;

    private _g = createGroup [_sideObj, true];
    private _men = [];
    for "_i" from 1 to 4 do {
        private _m = [_g, _solCls, _p getPos [5 + _i, _dir + (_i * 80)]] call SX_fnc_wsCreateMan;
        if (!isNull _m) then { _men pushBack _m };
    };
    [[_g, _p, 35], "taskDefend"] call NF_fnc_utilTaskCall;

    private _sTxt = if (_sideStr == "EAST") then { "Восточного блока" } else { "коалиции" };
    private _objs = [_b1, _b2, _bag, _veh] + _men;
    ["checkpoint", "convoy", _p, format ["развёрнут досмотровый пост сил %1 на дороге", _sTxt], _objs, [["side", _sideStr], ["scale", 1]], "none", _men, []] call SX_fnc_wsRegister
};

// 12. Колонна беженцев
SX_ws_refugees = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _rd = [_inPos, 600] call SX_fnc_wsNearRoad;
    if (_rd isEqualTo []) exitWith { nil };
    private _p = _rd select 0;
    private _dir = _rd select 1;

    private _sideStr = [_p] call SX_fnc_wsCellSide;
    private _basePos = _sideStr call SX_fnc_basePos;
    private _toRearDir = _p getDir _basePos;
    private _dest = _p getPos [1200, _toRearDir];
    private _destRd = [_dest, 500] call SX_fnc_wsNearRoad;
    if (_destRd isNotEqualTo []) then { _dest = _destRd select 0 };
    if (surfaceIsWater _dest) then { _dest = _p getPos [600, _dir] };

    private _g = createGroup [civilian, true];
    private _men = [];
    private _cnt = 5 + floor random 4;
    for "_i" from 1 to _cnt do {
        private _m = [_g, "civ" call SX_fnc_wsCls, _p getPos [_i * 3, _dir + 180]] call SX_fnc_wsCreateMan;
        if (!isNull _m) then { _men pushBack _m };
    };
    [_g, "SX_fnc_wsMoveWaypoints", [_g, [_dest], "SAFE", "LIMITED", false]] call SX_fnc_ownerDo;

    private _extra = createHashMapFromArray [["moving", true]];
    ["refugees", "convoy", _p, format ["группа из %1 местных жителей уходит пешком вдоль дороги в тыл", count _men], _men, [["side", "CIV"], ["scale", 2]], "none", _men, [], _extra] call SX_fnc_wsRegister
};

// 13. Митинг у центра города
SX_ws_protest = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _town = _inPos call NF_fnc_nearestTown;
    private _tName = _town select 0;
    private _tPos = _town select 2;
    if (([_tPos] call SX_fnc_wsNearestPlayerDist) < 700) exitWith { nil };
    private _p = [_tPos, 180, 6, 0.25] call SX_fnc_landPos;
    if (_p isEqualTo []) exitWith { nil };

    private _g = createGroup [civilian, true];
    private _men = [];
    private _cnt = 8 + floor random 7;
    for "_i" from 1 to _cnt do {
        private _m = [_g, "civ" call SX_fnc_wsCls, _p getPos [2 + random 8, random 360]] call SX_fnc_wsCreateMan;
        if (!isNull _m) then {
            [_m, "disableAI", "PATH"] call NF_fnc_netCall;
            [_m, "doWatch", _p] call NF_fnc_netCall;
            _men pushBack _m;
        };
    };
    ["protest", "protest", _p, format ["собрание жителей (%1 чел.) в населённом пункте %2", count _men, _tName], _men, [["side", "CIV"], ["scale", 2]], "police", _men, []] call SX_fnc_wsRegister
};

// 14. Отключение света (гаснут фонари в 400 м, ремонт при завершении)
SX_ws_blackout = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _town = _inPos call NF_fnc_nearestTown;
    private _tName = _town select 0;
    private _tPos = [_town select 2 select 0, _town select 2 select 1, 0];

    private _lamps = nearestObjects [_tPos, ["Lamps_base_F", "PowerLines_base_F", "Land_LampStreet_F", "Land_LampShabby_F", "Land_LampHalogen_F"], 400];
    _lamps = _lamps select { !isNull _x && {alive _x} };
    if (_lamps isEqualTo []) exitWith { nil };

    { _x setDamage 0.95 } forEach _lamps;

    private _p = [_tPos, 200, 5, 0.3] call SX_fnc_landPos;
    if (_p isEqualTo []) then { _p = _tPos };
    private _van = ["truck" call SX_fnc_wsCls, _p, random 360] call SX_fnc_wsCreateVeh;
    private _g = createGroup [civilian, true];
    private _w1 = [_g, "civ" call SX_fnc_wsCls, _p getPos [4, 40]] call SX_fnc_wsCreateMan;
    private _w2 = [_g, "civ" call SX_fnc_wsCls, _p getPos [4, 220]] call SX_fnc_wsCreateMan;
    { if (!isNull _x) then { [_x, "disableAI", "PATH"] call NF_fnc_netCall } } forEach [_w1, _w2];

    private _extra = createHashMapFromArray [["lamps", _lamps]];
    ["blackout", "power", _p, format ["аварийное отключение уличного освещения в районе %1 (погасло опор: %2)", _tName, count _lamps], [_van, _w1, _w2], [["side", "CIV"], ["scale", 2]], "none", [_w1, _w2], [], _extra] call SX_fnc_wsRegister
};

// 15. Брошенная подбитая военная колонна
SX_ws_milConvoyWreck = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _rd = [_inPos, 600] call SX_fnc_wsNearRoad;
    if (_rd isEqualTo []) exitWith { nil };
    private _p = _rd select 0;
    private _dir = _rd select 1;

    private _sideStr = [_p] call SX_fnc_wsCellSide;
    private _vCls = (if (_sideStr == "EAST") then { "milCarE" } else { "milCarW" }) call SX_fnc_wsCls;
    private _v1 = [_vCls, _p, _dir + 12] call SX_fnc_wsCreateVeh;
    private _v2 = [_vCls, _p getPos [18, _dir + 180], _dir - 15] call SX_fnc_wsCreateVeh;
    if (isNull _v1 || {isNull _v2}) exitWith { deleteVehicle _v1; deleteVehicle _v2; nil };
    _v1 setDamage 0.78; _v1 setFuel 0;
    _v2 setDamage 0.85; _v2 setFuel 0;

    private _fx = [_p, false, true] call SX_fnc_wsSpawnFire;
    private _sTxt = if (_sideStr == "EAST") then { "Восточного блока" } else { "коалиции" };
    private _objs = [_v1, _v2] + _fx;
    ["milConvoyWreck", "raid", _p, format ["разбитая и брошенная техника колонны %1 на дороге", _sTxt], _objs, [["side", _sideStr], ["scale", 2]], "none", [], _fx] call SX_fnc_wsRegister
};

// 16. Неразорвавшийся боеприпас
SX_ws_uxo = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _p = [_inPos, 300, 6, 0.25] call SX_fnc_landPos;
    if (_p isEqualTo []) exitWith { nil };

    private _bomb = ["uxoObj" call SX_fnc_wsCls, _p, random 360] call SX_fnc_wsCreateVeh;
    if (isNull _bomb) exitWith { nil };
    _bomb enableSimulationGlobal false;

    private _objs = [_bomb];
    private _cCls = "cone" call SX_fnc_wsCls;
    for "_i" from 0 to 3 do {
        private _c = [_cCls, _p getPos [6, _i * 90], _i * 90] call SX_fnc_wsCreateVeh;
        if (!isNull _c) then { _objs pushBack _c };
    };

    private _sideStr = [_p] call SX_fnc_wsCellSide;
    private _g = createGroup [_sideStr call NF_fnc_sideObj, true];
    private _sCls = (if (_sideStr == "EAST") then { "solE" } else { "solW" }) call SX_fnc_wsCls;
    private _g1 = [_g, _sCls, _p getPos [14, 45]] call SX_fnc_wsCreateMan;
    private _g2 = [_g, _sCls, _p getPos [14, 225]] call SX_fnc_wsCreateMan;
    { if (!isNull _x) then { [_x, "disableAI", "PATH"] call NF_fnc_netCall; _objs pushBack _x } } forEach [_g1, _g2];

    ["uxo", "strike", _p, "обнаружен неразорвавшийся боеприпас, место оцеплено", _objs, [["side", _sideStr], ["scale", 1]], "police", [_g1, _g2], []] call SX_fnc_wsRegister
};

// 17. Стадо на дороге
SX_ws_herd = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _rd = [_inPos, 600] call SX_fnc_wsNearRoad;
    if (_rd isEqualTo []) exitWith { nil };
    private _p = _rd select 0;

    private _aCls = "animal" call SX_fnc_wsCls;
    if (_aCls == "") exitWith { nil };
    private _animals = [];
    for "_i" from 1 to (6 + floor random 5) do {
        private _ap = _p getPos [random 9, random 360];
        private _a = createAgent [_aCls, _ap, [], 0, "NONE"];
        if (!isNull _a) then { _animals pushBack _a };
    };
    if (_animals isEqualTo []) exitWith { nil };
    ["herd", "accident", _p, "стадо скота вышло на проезжую часть и мешает движению", _animals, [["side", "CIV"], ["scale", 1]], "none", _animals, []] call SX_fnc_wsRegister
};

// 18. Рыбаки без хода у берега
SX_ws_boatAdrift = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _seaAnchor = (selectRandom SX_seas) select 1;
    private _wPos = [[_seaAnchor select 0, _seaAnchor select 1, 0], 1800, 5] call SX_fnc_seaPos;
    if (_wPos isEqualTo [] || {([_wPos] call SX_fnc_wsNearestPlayerDist) < 700}) exitWith { nil };

    private _boat = ["boat" call SX_fnc_wsCls, _wPos, random 360] call SX_fnc_wsCreateVeh;
    if (isNull _boat) exitWith { nil };
    _boat setFuel 0; _boat setDamage 0.35;

    private _g = createGroup [civilian, true];
    private _m1 = [_g, "civ" call SX_fnc_wsCls, _wPos] call SX_fnc_wsCreateMan;
    private _m2 = [_g, "civ" call SX_fnc_wsCls, _wPos] call SX_fnc_wsCreateMan;
    [_m1, "moveInDriver", _boat] call NF_fnc_netCall;
    [_m2, "moveInCargo", _boat] call NF_fnc_netCall;

    ["boatAdrift", "naval", _wPos, "гражданский катер с двумя людьми потерял ход в море", [_boat, _m1, _m2], [["side", "CIV"], ["scale", 1]], "none", [_m1, _m2], []] call SX_fnc_wsRegister
};

// 19. Мародёры в посёлке
SX_ws_looters = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _town = _inPos call NF_fnc_nearestTown;
    private _tPos = _town select 2;
    if (([_tPos] call SX_fnc_wsNearestPlayerDist) < 700) exitWith { nil };
    private _p = [_tPos, 220, 5, 0.3] call SX_fnc_landPos;
    if (_p isEqualTo []) exitWith { nil };

    private _van = ["truck" call SX_fnc_wsCls, _p, random 360] call SX_fnc_wsCreateVeh;
    private _g = createGroup [SX_sideG, true];
    private _men = [];
    for "_i" from 1 to 4 do {
        private _m = [_g, "solG" call SX_fnc_wsCls, _p getPos [4 + _i * 2, random 360]] call SX_fnc_wsCreateMan;
        if (!isNull _m) then { _men pushBack _m };
    };
    [[_g, _p, 45], "taskPatrol"] call NF_fnc_utilTaskCall;
    private _objs = [_van] + _men;
    ["looters", "smuggle", _p, format ["группа вооружённых мародёров у построек (%1)", _town select 0], _objs, [["side", "GUER"], ["scale", 2]], "police", [], []] call SX_fnc_wsRegister
};

// 20. Последствия непогоды (поваленный столб и машина на обочине)
SX_ws_weatherAftermath = {
    params [["_inPos", [0, 0, 0], [[]]]];
    private _rd = [_inPos, 800] call SX_fnc_wsNearRoad;
    private _p = if (_rd isNotEqualTo []) then { _rd select 0 } else { [_inPos, 300, 6, 0.3] call SX_fnc_landPos };
    if (_p isEqualTo []) exitWith { nil };
    private _dir = if (_rd isNotEqualTo []) then { _rd select 1 } else { random 360 };

    private _pole = ["pole" call SX_fnc_wsCls, _p, _dir + 85] call SX_fnc_wsCreateVeh;
    if (!isNull _pole) then { _pole setDamage 1; _pole setVectorUp [0.85, 0.2, 0.48] };
    private _car = ["car" call SX_fnc_wsCls, _p getPos [6, _dir + 110], _dir + 50] call SX_fnc_wsCreateVeh;
    if (isNull _car) exitWith { deleteVehicle _pole; nil };
    _car setDamage 0.5; _car setFuel 0;

    private _g = createGroup [civilian, true];
    private _drv = [_g, "civ" call SX_fnc_wsCls, _p getPos [8, _dir + 130]] call SX_fnc_wsCreateMan;
    if (!isNull _drv) then { _drv setDamage 0.3; [_drv, "disableAI", "PATH"] call NF_fnc_netCall };

    private _objs = [_pole, _car, _drv] select { !isNull _x };
    ["weatherAftermath", "accident", _p, "из-за непогоды на дорогу упала опора и повреждён автомобиль", _objs, [["side", "CIV"], ["scale", 1]], "police", [_drv], []] call SX_fnc_wsRegister
};

// ------------------------------------------------------------------ Публичный ручной запуск события

SX_fnc_worldSpawn = {
    params [["_type", "", [""]], ["_pos", [], [[]]]];
    if (!isServer || {!("worldsim" call SX_fnc_on)}) exitWith { nil };
    if (_type == "" || {!(_type in SX_ws_types)}) then {
        _type = selectRandom (SX_ws_types - ["weatherAftermath"]);
    };
    if (count _pos < 2) then {
        _pos = call SX_fnc_wsPickSpot;
    };
    if (_pos isEqualTo []) exitWith { nil };
    private _fn = missionNamespace getVariable [format ["SX_ws_%1", _type], {}];
    if (_fn isEqualTo {}) exitWith { nil };
    [_pos] call _fn
};

// ------------------------------------------------------------------ Выезд служб и завершение событий

SX_fnc_wsDispatchService = {
    params ["_live"];
    private _srvKind = _live get "srvKind";
    private _ePos = _live get "pos";
    private _poiTypes = if (_srvKind == "ambulance") then { ["hospital"] } else { ["police"] };
    private _poi = [_ePos, _poiTypes, 1e9] call SX_fnc_wsNearestPoi;
    private _poiName = if (_poi isNotEqualTo []) then { _poi select 1 } else { "дежурной части" };
    private _poiPos = if (_poi isNotEqualTo []) then { [_poi select 2 select 0, _poi select 2 select 1, 0] } else { _ePos getPos [1200, random 360] };

    // Если до всех игроков дальше 6 км или база службы слишком далеко — создаём экипаж в 500 м от места
    private _spawnOrigin = _poiPos;
    if (([_ePos] call SX_fnc_wsNearestPlayerDist) > 6000 || {(_poiPos distance2D _ePos) > 9000}) then {
        private _near500 = _ePos getPos [500, _ePos getDir _poiPos];
        private _rd500 = [_near500, 400] call SX_fnc_wsNearRoad;
        _spawnOrigin = if (_rd500 isNotEqualTo []) then { _rd500 select 0 } else { [_near500, 250, 6, 0.3] call SX_fnc_landPos };
        if (_spawnOrigin isEqualTo []) then { _spawnOrigin = _poiPos };
    };

    private _rdStart = [_spawnOrigin, 350] call SX_fnc_wsNearRoad;
    private _sPos = if (_rdStart isNotEqualTo []) then { _rdStart select 0 } else { [_spawnOrigin, 200, 6, 0.3] call SX_fnc_landPos };
    if (_sPos isEqualTo []) exitWith { false };

    private _vCls = (if (_srvKind == "ambulance") then { "amb" } else { "copCar" }) call SX_fnc_wsCls;
    private _uCls = (if (_srvKind == "ambulance") then { "medic" } else { "cop" }) call SX_fnc_wsCls;
    private _sSide = if (_srvKind == "ambulance") then { civilian } else { SX_sideW };

    private _veh = [_vCls, _sPos, _sPos getDir _ePos] call SX_fnc_wsCreateVeh;
    if (isNull _veh) exitWith { false };

    private _g = createGroup [_sSide, true];
    private _u1 = [_g, _uCls, _sPos] call SX_fnc_wsCreateMan;
    private _u2 = [_g, _uCls, _sPos] call SX_fnc_wsCreateMan;
    [_u1, "moveInDriver", _veh] call NF_fnc_netCall;
    [_u2, "moveInCargo", _veh] call NF_fnc_netCall;

    private _dest = [_ePos, 80] call SX_fnc_wsNearRoad;
    private _dPos = if (_dest isNotEqualTo []) then { _dest select 0 } else { _ePos };
    [_g, "SX_fnc_wsMoveWaypoints", [_g, [_dPos], "CARELESS", "FULL", false]] call SX_fnc_ownerDo;

    private _objs = _live get "objs";
    _objs append ([_veh, _u1, _u2] select { !isNull _x });
    _live set ["srvVeh", _veh];
    _live set ["srvUnits", [_u1, _u2] select { !isNull _x }];
    _live set ["srvFrom", _poiName];

    private _srvTitle = if (_srvKind == "ambulance") then { "бригада скорой помощи" } else { "патруль полиции" };
    private _distKm = (round ((_sPos distance2D _ePos) / 100)) / 10;
    ["service", _sPos, format ["%1 (%2) в пути к месту происшествия (%3), удаление %4 км", _srvTitle, _poiName, [_ePos] call SX_fnc_placeText, _distKm], [
        ["side", "CIV"], ["objs", [_veh, _u1, _u2] select { !isNull _x }], ["witnesses", [_sPos, [_u1, _u2]] call SX_fnc_wsWitnesses], ["scale", 1]
    ]] call SX_fnc_event;
    true
};

SX_fnc_wsFinishEvent = {
    params ["_live"];
    private _ev = _live get "ev";
    private _ePos = _live get "pos";
    private _victims = _live get "victims";
    private _fx = _live get "fx";
    private _srvVeh = _live get "srvVeh";
    private _srvUnits = _live get "srvUnits";
    private _extra = _live get "extra";

    // Гасим огонь и дым
    { if (!isNull _x) then { deleteVehicle _x } } forEach _fx;
    _live set ["fx", []];

    // Восстанавливаем освещение, если это было отключение света
    private _lamps = _extra getOrDefault ["lamps", []];
    if (_lamps isNotEqualTo []) then {
        { if (!isNull _x) then { _x setDamage 0 } } forEach _lamps;
    };

    // Реальный подсчёт исхода по состоянию участников
    private _aliveV = _victims select { !isNull _x && {alive _x} };
    private _deadCount = ({ !isNull _x && {!alive _x} } count _victims);
    private _woundedCount = ({ (damage _x) > 0.2 } count _aliveV);

    // Если служба жива рядом, грузим раненых в машину и отправляем обратно
    private _evacuated = 0;
    if (!isNull _srvVeh && {alive _srvVeh} && {(_srvUnits findIf { alive _x }) >= 0} && {(_srvVeh distance2D _ePos) < 250}) then {
        {
            if ((damage _x) > 0.15) then {
                _x setDamage 0.1;
                [_x, "enableAI", "PATH"] call NF_fnc_netCall;
                [_x, "moveInCargo", _srvVeh] call NF_fnc_netCall;
                _evacuated = _evacuated + 1;
            };
        } forEach _aliveV;
        private _gSrv = group ((_srvUnits select { alive _x }) select 0);
        private _backPos = _ePos getPos [1800, random 360];
        private _backRd = [_backPos, 500] call SX_fnc_wsNearRoad;
        if (_backRd isNotEqualTo []) then { _backPos = _backRd select 0 };
        if (!surfaceIsWater _backPos) then {
            [_gSrv, "SX_fnc_wsMoveWaypoints", [_gSrv, [_backPos], "SAFE", "NORMAL", false]] call SX_fnc_ownerDo;
        };
    };

    private _outcome = if (count _victims == 0) then {
        "последствия происшествия устранены"
    } else {
        format ["происшествие завершено: живы %1, погибло %2, эвакуировано %3", count _aliveV, _deadCount, _evacuated]
    };
    if (_lamps isNotEqualTo []) then {
        _outcome = format ["электроснабжение восстановлено, работа опор (%1 шт.) возобновлена", count _lamps];
    };

    _ev set ["open", false];
    _ev set ["data", createHashMapFromArray [
        ["outcome", _outcome],
        ["alive", count _aliveV],
        ["dead", _deadCount],
        ["wounded", _woundedCount],
        ["evacuated", _evacuated],
        ["endedAt", serverTime]
    ]];

    private _liveObjs = (_live get "objs") select { !isNull _x };
    ["service", _ePos, _outcome, [
        ["side", _ev getOrDefault ["side", "CIV"]], ["objs", _liveObjs], ["witnesses", [_ePos, _liveObjs] call SX_fnc_wsWitnesses], ["scale", 1]
    ]] call SX_fnc_event;

    SX_wsCleanup pushBack [_liveObjs, _ePos, serverTime];
};

// ------------------------------------------------------------------ Подписки: погода и сбитая авиация

SX_eventHooks pushBack {
    params ["_e"];
    if (!isServer || {!("worldsim" call SX_fnc_on)}) exitWith {};
    if ((_e getOrDefault ["kind", ""]) != "weather") exitWith {};
    if (count SX_wsLive >= ("events" call SX_fnc_budget)) exitWith {};
    private _txt = toLower (_e getOrDefault ["text", ""]);
    private _storm = ((_txt find "бур") >= 0) || {(_txt find "гроз") >= 0} || {(_txt find "шторм") >= 0} || {(_txt find "лив") >= 0} || {overcast > 0.78};
    if (_storm) then {
        [] spawn {
            sleep 5;
            if (count SX_wsLive < ("events" call SX_fnc_budget)) then {
                ["weatherAftermath", []] call SX_fnc_worldSpawn;
            };
        };
    };
};

if (isNil "SX_wsAirKilledEH") then {
    SX_wsAirKilledEH = addMissionEventHandler ["EntityKilled", {
        params ["_killed"];
        if (!isServer || {isNull _killed} || {!(_killed isKindOf "Air")} || {_killed isKindOf "ParachuteBase"}) exitWith {};
        if (_killed getVariable ["SX_wsEntity", false]) exitWith {};
        private _crew = crew _killed;
        private _sStr = _killed call NF_fnc_sideStr;
        if (_crew isEqualTo [] && {!(_sStr in ["WEST", "EAST", "GUER"])}) exitWith {};
        if !(_sStr in ["WEST", "EAST", "GUER"]) then {
            _sStr = (_crew select 0) call NF_fnc_sideStr;
        };
        if !(_sStr in ["WEST", "EAST", "GUER"]) exitWith {};

        private _pos = getPosATL _killed;
        private _disp = getText (configFile >> "CfgVehicles" >> typeOf _killed >> "displayName");
        if (_disp == "") then { _disp = "воздушное судно" };
        private _wit = [_pos, _crew] call SX_fnc_wsWitnesses;
        ["crash", _pos, format ["сбит или потерпел крушение борт «%1» (%2)", _disp, _sStr], [
            ["side", _sStr],
            ["objs", [_killed] + _crew],
            ["witnesses", _wit],
            ["scale", 2]
        ]] call SX_fnc_event;
    }];
};

// ------------------------------------------------------------------ Основной серверный цикл (раз в 10 с)

if (isNil "SX_wsLoop") then {
    SX_wsLoop = [] spawn {
        waitUntil { time > 8 };
        private _baseInterval = [600, 300, 180] select (((SX_worldLevel max 1) min 3) - 1);
        private _nextSpawn = serverTime + (45 + random 45);

        while { "worldsim" call SX_fnc_on } do {
            private _now = serverTime;

            // 1. Обновление живых событий
            for "_i" from (count SX_wsLive - 1) to 0 step -1 do {
                private _live = SX_wsLive select _i;
                private _ePos = _live get "pos";
                private _stage = _live get "stage";
                private _objs = (_live get "objs") select { !isNull _x };
                _live set ["objs", _objs];

                private _srvVeh = _live get "srvVeh";
                private _moving = ((_live get "extra") getOrDefault ["moving", false]) || {_stage == "enroute" && {!isNull _srvVeh} && {alive _srvVeh}};
                [_objs, _ePos, _moving] call SX_fnc_wsApplySim;

                switch (_stage) do {
                    case "init": {
                        if (_now >= (_live get "tNext")) then {
                            private _sent = [_live] call SX_fnc_wsDispatchService;
                            if (_sent) then {
                                _live set ["stage", "enroute"];
                                _live set ["tNext", _now + 240];
                            } else {
                                _live set ["stage", "waitEnd"];
                                _live set ["tNext", _now + (180 + random 180)];
                            };
                        };
                    };
                    case "enroute": {
                        private _srvUnits = (_live get "srvUnits") select { !isNull _x && {alive _x} };
                        private _arrived = (!isNull _srvVeh && {alive _srvVeh} && {(_srvVeh distance2D _ePos) < 120});
                        private _failed = (isNull _srvVeh || {!alive _srvVeh} || {_srvUnits isEqualTo []});
                        if (_arrived || _failed || {_now >= (_live get "tNext")}) then {
                            if (_arrived && {_srvUnits isNotEqualTo []}) then {
                                { [_x, "doGetOut", []] call NF_fnc_netCall } forEach _srvUnits;
                                private _vics = (_live get "victims") select { !isNull _x };
                                private _aliveN = { alive _x } count _vics;
                                private _deadN = { !alive _x } count _vics;
                                private _sName = if ((_live get "srvKind") == "ambulance") then { "бригада медиков" } else { "наряд полиции" };
                                ["service", _ePos, format ["%1 на месте (%2): живых участников %3, погибших %4", _sName, [_ePos] call SX_fnc_placeText, _aliveN, _deadN], [
                                    ["side", "CIV"], ["objs", _objs], ["witnesses", [_ePos, _objs] call SX_fnc_wsWitnesses], ["scale", 1]
                                ]] call SX_fnc_event;
                            } else {
                                if (_failed) then {
                                    ["service", _ePos, format ["связь с выехавшим экипажем к %1 потеряна", [_ePos] call SX_fnc_placeText], [
                                        ["side", "CIV"], ["objs", _objs], ["witnesses", [_ePos, _objs] call SX_fnc_wsWitnesses], ["scale", 1]
                                    ]] call SX_fnc_event;
                                };
                            };
                            _live set ["stage", "onscene"];
                            _live set ["tNext", _now + (180 + random 180)];
                        };
                    };
                    case "onscene";
                    case "waitEnd": {
                        if (_now >= (_live get "tNext")) then {
                            [_live] call SX_fnc_wsFinishEvent;
                            SX_wsLive deleteAt _i;
                        };
                    };
                };
            };

            // 2. Уборка завершённых событий (5 мин и нет игроков в 800 м; жёсткий предел 30 мин)
            for "_j" from (count SX_wsCleanup - 1) to 0 step -1 do {
                (SX_wsCleanup select _j) params ["_cObjs", "_cPos", "_tEnd"];
                private _age = _now - _tEnd;
                if (_age >= 1800 || {_age >= 300 && {([_cPos] call SX_fnc_wsNearestPlayerDist) > 800}}) then {
                    private _grps = [];
                    {
                        if (!isNull _x) then {
                            if (_x isKindOf "CAManBase") then { _grps pushBackUnique (group _x) };
                            deleteVehicle _x;
                        };
                    } forEach _cObjs;
                    {
                        if (!isNull _x && {count (units _x) == 0}) then { deleteGroup _x };
                    } forEach _grps;
                    SX_wsCleanup deleteAt _j;
                };
            };

            // 3. Планировщик новых событий по бюджету
            if (_now >= _nextSpawn) then {
                if (count SX_wsLive < ("events" call SX_fnc_budget)) then {
                    private _pool = SX_ws_types - ["weatherAftermath"];
                    private _pick = selectRandom _pool;
                    [_pick, []] call SX_fnc_worldSpawn;
                };
                private _jitter = 0.7 + random 0.6;
                _nextSpawn = _now + (_baseInterval * _jitter);
            };

            sleep 10;
        };
    };
};
