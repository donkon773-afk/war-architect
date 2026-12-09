// «Напф: линия фронта» — гражданские (docs/NAPF_FRONT.md): машины, ездящие между городами, и жители городов.
// Только сервер. Всё появляется рядом с игроком вне его видимости и исчезает вдали.
// На каждом гражданском: NF_civ = true, NF_mood = отношение к WEST (-1..+1), NF_town = имя города (все — публичные).
//
// Для других модулей:
//   [имя города] call NF_fnc_civMood → отношение города к WEST (-1 враждебны … +1 дружелюбны), с поправками за убитых
//   NF_civKilled — сколько гражданских убила группа игрока (publicVariable)
if (!isServer) exitWith {};

NF_civ_cfg = createHashMapFromArray [
    ["tick",           15],     // с: шаг цикла
    // машины между городами (при NF_perfLow — вдвое меньше)
    ["maxCars",        2],      // едущих машин одновременно
    ["carRange",       2500],   // м: дальше от игрока машина удаляется
    ["carMin",         900],    // м: кольцо появления вокруг игрока
    ["carMax",         1600],
    ["carOpen",        1100],   // м: ближе — только за рельефом
    ["carGap",         45],     // с: пауза между появлениями
    ["carHopMin",      600],    // м: соседний город маршрута — не ближе
    ["carHopMax",      5000],   // м: …и не дальше
    ["carKeepNear",    300],    // м: машину рядом с игроком не удаляем
    ["carDoneDist",    500],    // м: приехавшая машина удаляется, когда игрок дальше
    // жители
    ["maxPeds",        4],      // базовый предел жителей, уточняется по числу headless-клиентов
    ["pedOn",          400],    // м: игрок ближе к городу (к его краю) — жители появляются
    ["pedTownR",       220],    // м: радиус города, где ищем дома
    ["pedOff",         700],    // м: житель дальше от игрока удаляется
    ["pedMinDist",     120],    // м: ближе к игроку не появляются
    ["pedPerTick",     1],      // появлений за шаг
    ["pedMoveMin",     40],     // с: житель стоит у дома от … до …, потом идёт к другому
    ["pedMoveMax",     110],
    ["nightFrom",      22],     // ч: ночью жителей вдвое меньше, стоят у домов
    ["nightTo",        5],
    // отношение
    ["frontNear",      3500],   // м: город EAST ближе этого к городам WEST — прифронтовой (нейтральный)
    ["loyalBelow",     -0.2],   // «шум» города ниже — в глубоком тылу он лоялен EAST (около 40 % городов)
    ["hostileBelow",   -0.35],  // отношение ниже — житель может сообщить о группе игрока на блокпост
    ["reportChance",   0.25],   // вероятность за одну проверку
    ["reportEvery",    30],     // с: между проверками
    ["reportDist",     60],     // м: видит вооружённого бойца ближе
    ["reportCooldown", 300],    // с: один и тот же житель сообщает не чаще
    ["killRadius",     3000],   // м: убийство гражданского портит отношение городов в этом радиусе
    ["killPenalty",    0.25]    // на столько за каждого убитого
];

// классы (существующие; жители — европейские типажи)
NF_civ_men = ["C_man_polo_1_F_euro", "C_man_polo_2_F_euro", "C_man_polo_3_F_euro", "C_man_polo_4_F_euro",
    "C_man_polo_5_F_euro", "C_man_polo_6_F_euro", "C_man_1", "C_man_hunter_1_F", "C_man_w_worker_F",
    "C_Man_1_enoch_F", "C_Man_2_enoch_F", "C_Man_3_enoch_F", "C_Man_4_enoch_F", "C_Man_5_enoch_F", "C_Man_6_enoch_F"]
    select { isClass (configFile >> "CfgVehicles" >> _x) };
NF_civ_carCls = ["C_Offroad_01_F", "C_Hatchback_01_F", "C_SUV_01_F", "C_Van_01_transport_F", "C_Truck_02_transport_F",
    "C_Van_02_vehicle_F", "CUP_C_Octavia_CIV", "CUP_C_Datsun", "CUP_C_Volha_CR_CIV", "CUP_C_SUV_CIV", "CUP_C_Pickup_unarmed_CIV"]
    select { isClass (configFile >> "CfgVehicles" >> _x) };

NF_civ_carRecs = [];               // машины: hashmap veh, drv, grp, born
NF_civ_peds = [];                  // жители (юниты)
NF_civ_houses = createHashMap;     // город → точки у домов (считается один раз на город)
NF_civ_retired = createHashMap;    // живые жители вне радиуса игроков, с прежней личностью
NF_civ_moodAdj = createHashMap;    // город → поправка отношения (убийства гражданских)
NF_civTalkScenes = [];             // разговоры жителей рядом с игроками
NF_civTalkNext = 0;
NF_civTalkSeq = 0;
NF_civ_nextCar = 0;
NF_civ_nextReport = 0;
NF_civKilled = 0;
publicVariable "NF_civKilled";

// ================= вспомогательное =================

// живые игроки; если игрок убит и ещё не переключился — живые бойцы его группы
NF_fnc_civPlayers = {
    (call NF_fnc_utilPlayers) select { alive _x }
};

NF_fnc_civPlayerRelated = {
    params [["_u", objNull, [objNull]]];
    if (isNull _u) exitWith {false};
    private _g = group _u;
    !isNull _g && {(units _g) findIf {isPlayer _x} >= 0}
};

// владелец клетки: "WEST" | "EAST" | "" (если модуля фронта нет — по ближайшему городу)
NF_fnc_civOwner = {
    private _p = _this;
    if (!isNil "NF_fnc_ownerAt") exitWith { _p call NF_fnc_ownerAt };
    if (surfaceIsWater _p) exitWith { "" };
    (_p call NF_fnc_nearestTown) params ["_name"];
    private _i = NF_towns findIf { (_x select 0) == _name };
    if (_i < 0) then { "" } else { (NF_towns select _i) select 2 }
};

NF_fnc_civDead = {
    private _p = _this;
    if (isNil "NF_fnc_isDead") exitWith { false };
    _p call NF_fnc_isDead
};

NF_fnc_civNight = {
    private _h = dayTime;
    _h >= (NF_civ_cfg get "nightFrom") || { _h < (NF_civ_cfg get "nightTo") }
};

// [имя города] → отношение города к WEST: -1 (враждебны) … +1 (дружелюбны)
// Основа постоянна для города (зависит от имени и глубины тыла), плюс поправки за убитых гражданских.
NF_fnc_civMood = {
    params [["_name", "", [""]]];
    private _i = NF_towns findIf { (_x select 0) == _name };
    if (_i < 0) exitWith { 0 };
    (NF_towns select _i) params ["", "_tp", "_owner"];
    private _cfg = NF_civ_cfg;
    // «шум» города по буквам его имени: -1..+1, один и тот же в каждой игре
    private _sum = 0;
    { _sum = _sum + _x * (_forEachIndex + 3) } forEach (toArray _name);
    private _noise = ((_sum mod 200) / 100) - 1;
    private _base = 0;
    if (_owner == "WEST") then {
        _base = 0.5 + 0.3 * _noise;
    } else {
        // глубина тыла: расстояние до ближайшего города WEST (по стартовым владельцам)
        private _d = 1e9;
        { if ((_x select 2) == "WEST") then { _d = _d min ((_x select 1) distance2D _tp) } } forEach NF_towns;
        if (_d < (_cfg get "frontNear")) then {
            _base = 0.1 + 0.3 * _noise;                     // прифронтовые — нейтральны
        } else {
            if (_noise < (_cfg get "loyalBelow")) then {
                _base = -0.7 + 0.3 * (_noise + 1);          // часть глубокого тыла лояльна EAST
            } else {
                _base = 0.25 * _noise;                      // остальные — нейтральны
            };
        };
    };
    ((_base + (NF_civ_moodAdj getOrDefault [_name, 0])) max -1) min 1
};

// [pos, игроки, мин. расстояние, расстояние «на открытом месте»] → точку не видит ни один игрок
NF_fnc_civHidden = {
    params ["_pos", "_players", "_min", "_open"];
    private _asl = (AGLToASL [_pos select 0, _pos select 1, 0]) vectorAdd [0, 0, 1.7];
    (_players findIf {
        private _d = _x distance2D _pos;
        _d < _min || { _d < _open && { !(terrainIntersectASL [eyePos _x, _asl]) } }
    }) < 0
};

// [юнит, город] → пометить гражданского и повесить обработчик гибели
NF_fnc_civMark = {
    params ["_u", "_town"];
    _u setVariable ["NF_civ", true, true];
    _u setVariable ["NF_town", _town, true];
    private _mood = ((([_town] call NF_fnc_civMood) + (random 0.5) - 0.25) max -1) min 1;
    _u setVariable ["NF_mood", (round (_mood * 100)) / 100, true];

};

// гибель гражданского: если виновата группа игрока — счётчик, журнал, отношение городов вокруг хуже
NF_fnc_civOnKilled = {
    params ["_unit", "_killer", ["_instigator", objNull]];
    private _who = _instigator;
    if (isNull _who) then { _who = _killer };
    // с ACE убийцей часто записан сам погибший — берём последний источник урона
    if (isNull _who || { _who == _unit }) then { _who = _unit getVariable ["NF_utilLastDamage", objNull] };
    if (!isNull _who && { !(_who isKindOf "CAManBase") }) then {
        private _d = driver _who;
        _who = if (isNull _d) then { effectiveCommander _who } else { _d };
    };
    if (isNull _who || {!([_who] call NF_fnc_civPlayerRelated)}) exitWith {};
    NF_civKilled = NF_civKilled + 1;
    publicVariable "NF_civKilled";
    [getPosATL _unit,NF_civKilled] spawn NF_fnc_civKillMood;
};
NF_fnc_civKillMood = {
    params ["_pos","_total"];
    private _cfg = NF_civ_cfg;
    private _hit = [];
    {
        _x params ["_name", "_tp"];
        if ((_tp distance2D _pos) < (_cfg get "killRadius")) then {
            NF_civ_moodAdj set [_name, ((NF_civ_moodAdj getOrDefault [_name, 0]) - (_cfg get "killPenalty")) max -2];
            _hit pushBack _name;
        };
    } forEach NF_towns;
    // живые жители этих городов тоже меняют отношение
    {
        if (alive _x && { (_x getVariable ["NF_town", ""]) in _hit }) then {
            _x setVariable ["NF_mood", ((_x getVariable ["NF_mood", 0]) - (_cfg get "killPenalty")) max -1, true];
        };
    } forEach NF_civ_peds;
    ["CIV", format ["группа игрока убила гражданского (%1), всего %2; отношение хуже в городах: %3",
        _pos call NF_fnc_placeName, _total, _hit joinString ", "]] call NF_fnc_log;
    ["Гибель гражданского", "Местные жители это запомнят: отношение к вам в округе стало хуже."] call NF_fnc_notify;
};

// ================= машины =================

// [водитель, стрелявший] → стрельба рядом: остановка и бегство пешком
NF_fnc_civFlee = {
    params [["_drv", objNull], ["_firer", objNull]];
    if (isNull _drv || {isPlayer _drv} || { !alive _drv } || { _drv getVariable ["NF_civ_fled", false] }) exitWith {};
    _drv setVariable ["NF_civ_fled", true, true];
    [_drv, _firer] spawn {
        params ["_drv", "_firer"];
        private _veh = vehicle _drv;
        private _grp = group _drv;
        for "_i" from ((count (waypoints _grp)) - 1) to 0 step -1 do { deleteWaypoint [_grp, _i] };
        _grp enableDynamicSimulation false;
        if (_veh != _drv) then {
            [_veh, "forceSpeed", 0] call NF_fnc_netCall;
            sleep 2;
            [_drv, "unassignVehicle", []] call NF_fnc_netCall;
            [_drv, "action", ["GetOut", _veh]] call NF_fnc_netCall;
            sleep 2;
            if (alive _drv && { vehicle _drv != _drv }) then { [_drv, "moveOut", []] call NF_fnc_netCall };
            [_veh, "forceSpeed", -1] call NF_fnc_netCall;
        };
        if (alive _drv) then {
            private _dir = if (isNull _firer) then { random 360 } else { _firer getDir _drv };
            [_grp, "setBehaviour", "CARELESS"] call NF_fnc_netCall;
            [_grp, "setSpeedMode", "FULL"] call NF_fnc_netCall;
            [_drv, "setUnitPos", "UP"] call NF_fnc_netCall;
            [_drv, "doMove", (_drv getPos [250 + random 100, _dir])] call NF_fnc_netCall;
            ["CIV", format ["стрельба рядом с гражданской машиной (%1): водитель бежит", (getPosATL _drv) call NF_fnc_placeName]] call NF_fnc_log;
        };
    };
};

// [pos, сторона] → цепочка из 2–3 точек на дорогах у соседних городов этой стороны (или [])
NF_fnc_civRoute = {
    params ["_pos", "_side"];
    private _cfg = NF_civ_cfg;
    private _route = [];
    private _from = _pos;
    private _usedNames = [];
    private _hops = 2 + floor (random 2);
    for "_h" from 1 to _hops do {
        private _cand = NF_towns select {
            private _d = (_x select 1) distance2D _from;
            _d > (_cfg get "carHopMin") && { _d < (_cfg get "carHopMax") } && { !((_x select 0) in _usedNames) }
                && { ((_x select 1) call NF_fnc_civOwner) == _side } && { !((_x select 1) call NF_fnc_civDead) }
        };
        if (_cand isNotEqualTo []) then {
            (selectRandom _cand) params ["_name", "_tp"];
            _usedNames pushBack _name;
            private _roads = _tp nearRoads 120;
            private _p = if (_roads isEqualTo []) then { [_tp select 0, _tp select 1, 0] } else { getPosATL (selectRandom _roads) };
            _route pushBack _p;
            _from = _tp;
        };
    };
    _route
};

// [игроки] → создать машину с водителем на дороге вне видимости; вернуть, получилось ли
NF_fnc_civSpawnCar = {
    params ["_players"];
    private _cfg = NF_civ_cfg;
    if (NF_civ_carCls isEqualTo [] || { NF_civ_men isEqualTo [] }) exitWith { false };
    private _pl = selectRandom _players;
    private _c = _pl getPos [(_cfg get "carMin") + random ((_cfg get "carMax") - (_cfg get "carMin")), random 360];
    if (surfaceIsWater _c) exitWith { false };
    private _roads = _c nearRoads 150;
    if (_roads isEqualTo []) exitWith { false };
    // до 6 попыток найти обычный участок дороги (не мост, не тропа)
    private _road = objNull;
    private _dir = 0;
    for "_t" from 1 to 6 do {
        if (isNull _road) then {
            private _r = selectRandom _roads;
            (getRoadInfo _r) params [["_type", ""], "", ["_ped", false], "", "", "", ["_beg", [0, 0, 0]], ["_end", [0, 0, 0]], ["_bridge", false]];
            if (!_ped && { !_bridge } && { !(_type in ["TRAIL", "HIDE"]) }) then {
                _road = _r;
                _dir = if ((_beg distance2D _end) > 1) then { _beg getDir _end } else { random 360 };
            };
        };
    };
    if (isNull _road) exitWith { false };
    private _p = getPosATL _road;
    _p = [_p select 0, _p select 1, 0];
    if !([_p, _players, _cfg get "carMin", _cfg get "carOpen"] call NF_fnc_civHidden) exitWith { false };
    // гражданские не ездят через мёртвую зону и не выезжают со своей стороны фронта
    private _side = _p call NF_fnc_civOwner;
    if (_side == "" || { _p call NF_fnc_civDead }) exitWith { false };
    private _route = [_p, _side] call NF_fnc_civRoute;
    if (count _route < 2) exitWith { false };

    private _grp = createGroup [civilian, true];
    if (isNull _grp) exitWith { false };
    _grp setVariable ["NF_civ", "car", true];
    private _veh = createVehicle [selectRandom NF_civ_carCls, _p, [], 0, "NONE"];
    // носом в сторону первой точки маршрута
    private _to = _p getDir (_route select 0);
    private _diff = abs (((_dir - _to + 540) mod 360) - 180);
    if (_diff > 90) then { _dir = _dir + 180 };
    [_veh, "setDir", _dir] call NF_fnc_netCall;
    [_veh, "setFuel", (0.4 + random 0.5)] call NF_fnc_netCall;
    if (canSuspend) then { sleep 0.01 };
    private _drvCls = [random 1 < 0.5,floor random 10000] call NF_fnc_civBody;
    if (!isNil "NF_fnc_rideBody") then { _drvCls = [_drvCls, floor random 100] call NF_fnc_rideBody };
    private _drv = [_grp, [_drvCls, _p, [], 5, "NONE"]] call NF_fnc_utilCreateMan;
    [_drv, "assignAsDriver", _veh] call NF_fnc_netCall;
    [_drv, "moveInDriver", _veh] call NF_fnc_netCall;
    (_p call NF_fnc_nearestTown) params ["_town"];
    [_drv, _town] call NF_fnc_civMark;
    if (typeOf _drv in NF_femaleCivClasses) then {[_drv,str (getPosWorld _drv)] call NF_fnc_femaleVoice};
    [_grp, "setBehaviour", "CARELESS"] call NF_fnc_netCall;
    [_grp, "setCombatMode", "BLUE"] call NF_fnc_netCall;
    [_grp, "setSpeedMode", (selectRandom ["LIMITED", "NORMAL"])] call NF_fnc_netCall;
    {
        private _w = _grp addWaypoint [_x, 0];
        _w setWaypointType "MOVE";
        _w setWaypointCompletionRadius 40;
        if (_forEachIndex == ((count _route) - 1)) then {
            _w setWaypointStatements ["true", "if (local this) then { (vehicle this) setVariable ['NF_civ_done', true, true] }"];
        };
    } forEach _route;
    _veh setVariable ["NF_civ", true, true];
    _veh addEventHandler ["GetIn", {
        params ["_v", "", "_unit"];
        if ([_unit] call NF_fnc_isPlayerGroup) then { _v setVariable ["NF_civ_stolen", true, true] };
    }];
    [_veh] remoteExecCall ["NF_fnc_utilCivFireEH", 0, format ["NF_civFire_%1", netId _veh]];
    [_drv] remoteExecCall ["NF_fnc_utilCivFireEH", 0, format ["NF_civFire_%1", netId _drv]];
    _grp enableDynamicSimulation true;
    NF_civ_carRecs pushBack (createHashMapFromArray [["veh", _veh], ["drv", _drv], ["grp", _grp], ["born", time]]);
    true
};

// уборка машин: далеко от игрока, приехала, водитель убежал или погиб, машину угнали
NF_fnc_civCarsTick = {
    params ["_players"];
    private _cfg = NF_civ_cfg;
    private _keep = [];
    {
        private _rec = _x;
        private _veh = _rec get "veh";
        private _drv = _rec get "drv";
        private _drvOk = !isNull _drv && { alive _drv };
        private _stolen = !isNull _veh && { _veh getVariable ["NF_civ_stolen", false] };
        // водитель: убираем, когда он далеко (или сразу, если машина приехала и игрок не рядом)
        if (_drvOk) then {
            private _dp = getPosATL _drv;
            private _d = 1e9;
            { _d = _d min (_x distance2D _dp) } forEach _players;
            private _done = !isNull _veh && { _veh getVariable ["NF_civ_done", false] };
            private _fled = _drv getVariable ["NF_civ_fled", false];
            if (_d > (_cfg get "carRange") || { _done && { _d > (_cfg get "carDoneDist") } } || { (_fled || _stolen) && { _d > (_cfg get "pedOff") } }) then {
                private _v = objectParent _drv;
                if (isNull _v) then { deleteVehicle _drv } else { _v deleteVehicleCrew _drv };
                _drvOk = false;
            };
        };
        // машина без водителя: удаляем, когда игрок далеко; угнанную не трогаем и забываем
        private _vehOk = !isNull _veh && { !_stolen };
        if (_vehOk && { !_drvOk }) then {
            private _vp = getPosATL _veh;
            private _near = (_players findIf { (_x distance2D _vp) < (_cfg get "carKeepNear") }) >= 0;
        private _mine = ((crew _veh) findIf { [_x] call NF_fnc_civPlayerRelated }) >= 0;
        private _far = (_players findIf { (_x distance2D _vp) < (_cfg get "carDoneDist") }) < 0;
            if (_far && { !_near } && { !_mine }) then {
                { _veh deleteVehicleCrew _x } forEach (crew _veh);
                deleteVehicle _veh;
                _vehOk = false;
            };
        };
        if (_drvOk || { _vehOk }) then { _keep pushBack _rec };
    } forEach NF_civ_carRecs;
    NF_civ_carRecs = _keep;
};

// ================= жители =================

// [имя города, центр] → точки у домов города (считается один раз)
NF_fnc_civHouses = {
    params ["_name", "_tp"];
    if (_name in NF_civ_houses) exitWith { NF_civ_houses get _name };
    private _r = NF_civ_cfg get "pedTownR";
    private _objs = nearestTerrainObjects [_tp, ["HOUSE"], _r, false];
    // сначала дома, в которые можно войти; если таких нет — любые
    private _enter = _objs select { ((_x buildingPos 0) isNotEqualTo [0, 0, 0]) };
    if (_enter isNotEqualTo []) then { _objs = _enter };
    if (count _objs > 30) then { _objs = (_objs call BIS_fnc_arrayShuffle) select [0, 30] };
    private _spots = [];
    {
        private _rad = ((((boundingBoxReal _x) select 2) / 2) + 1.5) max 4 min 14;
        private _p = _x getPos [_rad, random 360];
        if (!surfaceIsWater _p) then { _spots pushBack [_p select 0, _p select 1, 0] };
    } forEach _objs;
    // домов нет вовсе — несколько точек у центра
    if (_spots isEqualTo []) then {
        for "_i" from 1 to 8 do {
            private _p = _tp getPos [20 + random 100, random 360];
            if (!surfaceIsWater _p) then { _spots pushBack [_p select 0, _p select 1, 0] };
        };
    };
    NF_civ_houses set [_name, _spots];
    _spots
};

// [имя города, центр, игроки] → создать жителя у дома вне видимости; вернуть, получилось ли
NF_fnc_civSpawnPed = {
    params ["_name", "_tp", "_players"];
    if (NF_civ_men isEqualTo []) exitWith { false };
    private _spots = [_name, _tp] call NF_fnc_civHouses;
    if (_spots isEqualTo []) exitWith { false };
    private _p = selectRandom _spots;
    private _minD = NF_civ_cfg get "pedMinDist";
    private _asl = (AGLToASL _p) vectorAdd [0, 0, 1.6];
    // не на глазах: дальше pedMinDist и (вблизи) без прямой видимости
    private _seen = (_players findIf {
        private _d = _x distance2D _p;
        _d < _minD || { _d < 350 && { ([vehicle _x, "VIEW"] checkVisibility [eyePos _x, _asl]) > 0.1 } }
    }) >= 0;
    if (_seen) exitWith { false };
    private _grp = createGroup [civilian, true];
    if (isNull _grp) exitWith { false };
    _grp setVariable ["NF_civ", "ped", true];
    private _available = NF_civ_retired getOrDefault [_name,[]];
    private _card = if (_available isEqualTo []) then {createHashMap} else {createHashMapFromArray (_available select 0)};
    private _female = if (count _card > 0) then {(_card getOrDefault ["NF_npcSex","m"]) == "f"} else {random 1 < 0.5};
    private _seed = [_card getOrDefault ["NF_npcId",format ["%1_%2",_p,random 1e6]],4] call NF_fnc_talkHash;
    if (canSuspend) then { sleep 0.01 };
    private _u = [_grp, [[_female,_seed] call NF_fnc_civBody, _p, [], 2, "NONE"]] call NF_fnc_utilCreateMan;
    [_u, "setDir", (random 360)] call NF_fnc_netCall;
    [_u, _name] call NF_fnc_civMark;
    if (_female) then {[_u,_card getOrDefault ["NF_npcId",str _p]] call NF_fnc_femaleVoice};
    if (_available isNotEqualTo []) then {
        private _person = _available deleteAt 0;
        {_u setVariable [_x select 0,_x select 1,true]} forEach _person;
        _u setName (_u getVariable ["NF_npcName",name _u]);
    };
    [_grp, "setBehaviour", "SAFE"] call NF_fnc_netCall;
    [_grp, "setSpeedMode", "LIMITED"] call NF_fnc_netCall;
    [_u, "forceWalk", true] call NF_fnc_netCall;
    _u setVariable ["NF_civ_next", time + 10 + random 40];
    _grp enableDynamicSimulation true;
    NF_civ_peds pushBack _u;
    true
};

// жители: уборка далёких, прогулки между домами (днём), появление новых
NF_fnc_civPedsTick = {
    params ["_players", "_k"];
    private _cfg = NF_civ_cfg;
    private _night = call NF_fnc_civNight;
    private _off = _cfg get "pedOff";
    private _keep = [];
    {
        private _u = _x;
        if (!isNull _u && { alive _u }) then {
            if ((_players findIf { (_x distance2D _u) < _off }) < 0) then {
                if ((_u getVariable ["NF_npcId",""]) != "") then {
                    private _town = _u getVariable ["NF_town",""];
                    private _live = NF_civ_retired getOrDefault [_town,[],true];
                    _live pushBack (["NF_npcId","NF_npcName","NF_npcRole","NF_npcJob","NF_npcTown","NF_npcAge","NF_npcSex","NF_mood"] apply {[_x,_u getVariable [_x,""]]});
                };
                deleteVehicle _u;
            } else {
                _keep pushBack _u;
                if (!_night && { !(_u getVariable ["NF_talkBusy", false]) } && { time >= (_u getVariable ["NF_civ_next", 0]) }) then {
                    _u setVariable ["NF_civ_next", time + (_cfg get "pedMoveMin") + random ((_cfg get "pedMoveMax") - (_cfg get "pedMoveMin"))];
                    private _spots = NF_civ_houses getOrDefault [_u getVariable ["NF_town", ""], []];
                    if (_spots isNotEqualTo []) then { [_u, "doMove", (selectRandom _spots)] call NF_fnc_netCall };
                };
            };
        };
    } forEach NF_civ_peds;
    NF_civ_peds = _keep;

    // новые — в ближайшем к игроку городе, если игрок у него
    private _hc = (missionNamespace getVariable ["SX_hc", 0]) min 3;
    private _hcMax = [4, 6, 8, 10] select _hc;
    private _max = ceil ((_hcMax min ((_cfg get "maxPeds") max _hcMax)) * _k * ([1, 0.5] select _night));
    if (count NF_civ_peds < _max) then {
        private _pl = _players select 0;
        (_pl call NF_fnc_nearestTown) params ["_name", "_d", "_tp"];
        if (_d < ((_cfg get "pedOn") + (_cfg get "pedTownR")) && { !(_tp call NF_fnc_civDead) }) then {
            private _made = 0;
            for "_i" from 1 to (_cfg get "pedPerTick") do {
                if (((count NF_civ_peds) < _max) && { [_name, _tp, _players] call NF_fnc_civSpawnPed }) then { _made = _made + 1 };
            };
            if (_made > 0) then {
                ["CIV", format ["жители %1: +%2 (всего %3, отношение города %4)", _name, _made, count NF_civ_peds, ([_name] call NF_fnc_civMood) toFixed 2]] call NF_fnc_log;
            };
        };
    };
};

// враждебный житель, увидевший вооружённого бойца группы игрока, может сообщить на блокпост
NF_fnc_civReportTick = {
    params ["_players"];
    private _cfg = NF_civ_cfg;
    private _targets = _players select { (primaryWeapon _x) != "" || {(handgunWeapon _x) != ""} };
    if (_targets isEqualTo []) exitWith {};
    private _dist = _cfg get "reportDist";
    {
        private _c = _x;
        if (alive _c && { time > (_c getVariable ["NF_obQuiet", 0]) } && { (_c getVariable ["NF_mood", 0]) < (_cfg get "hostileBelow") } && { time >= (_c getVariable ["NF_civ_repT", 0]) }) then {
            private _i = _targets findIf {
                (_x distance _c) < _dist && { ([_c, "VIEW", vehicle _x] checkVisibility [eyePos _c, eyePos _x]) > 0.3 }
            };
            if (_i >= 0 && { random 1 < (_cfg get "reportChance") }) then {
                private _tp = getPosATL (_targets select _i);
                _c setVariable ["NF_civ_repT", time + (_cfg get "reportCooldown")];
                // сообщать есть кому только на земле EAST
                if ((_tp call NF_fnc_civOwner) == "EAST") then {
                    private _sent = false;
                    if (!isNil "NF_fnc_ambAlert") then { _sent = [_tp] call NF_fnc_ambAlert };
                    ["CIV", format ["житель (%1, отношение %2) сообщил о группе игрока: %3; патруль выслан: %4",
                        _c getVariable ["NF_town", "?"], _c getVariable ["NF_mood", 0], _tp call NF_fnc_placeName, _sent]] call NF_fnc_log;
                };
            };
        };
    } forEach NF_civ_peds;
};

// ================= разговоры жителей =================
NF_fnc_civTalkClient = {
    params ["_pos", "_text"];
    if (!hasInterface || {player distance2D _pos > 30}) exitWith {};
    systemChat _text;
};

NF_fnc_civTalkText = {
    params ["_pos"];
    private _events = [_pos, 6000, 2400] call SX_fnc_eventsNear;
    if (_events isNotEqualTo []) exitWith {
        private _e = _events select 0;
        format ["Слышал, у %1: %2", _e getOrDefault ["place", "неподалёку"], _e getOrDefault ["text", "что-то произошло"]]
    };
    private _wx = missionNamespace getVariable ["SX_wx", []];
    if (_wx isEqualType [] && {count _wx > 1} && {(_wx select 1) isEqualType ""}) exitWith {
        format ["Погода сегодня странная: %1.", _wx select 1]
    };
    selectRandom [
        "Дороги сегодня загружены, лучше ехать не спеша.",
        "Надеюсь, в ближайшем городе найдётся открытая лавка.",
        "С утра всё было тихо. Посмотрим, что будет дальше."
    ]
};

NF_fnc_civTalkCreate = {
    params ["_players"];
    if (!("civTalk" call SX_fnc_on)) exitWith {false};
    private _limit = "civTalk" call SX_fnc_budget;
    if (count NF_civTalkScenes >= _limit || {NF_civ_men isEqualTo []}) exitWith {false};
    private _pl = selectRandom _players;
    private _p = _pl getPos [180 + random 180, random 360];
    if (surfaceIsWater _p) exitWith {false};
    private _count = 2 + floor random 2;
    private _g = createGroup [civilian, true];
    if (isNull _g) exitWith {false};
    private _units = [];
    for "_n" from 0 to (_count - 1) do {
        private _at = _p getPos [1.5, 360 / _count * _n];
        private _u = [_g, [selectRandom NF_civ_men, _at, [], 0, "NONE"]] call NF_fnc_utilCreateMan;
        if (!isNull _u) then {
            _units pushBack _u;
            [_u, "disableAI", "PATH"] call NF_fnc_netCall;
            [_u, "setBehaviour", "CARELESS"] call NF_fnc_netCall;
        };
    };
    if (count _units < 2) exitWith {
        {if (!isNull _x) then {deleteVehicle _x}} forEach _units;
        if (units _g isEqualTo []) then {deleteGroup _g};
        false
    };
    {
        private _u = _x;
        private _other = _units select ((_forEachIndex + 1) mod count _units);
        [_u, "setDir", _u getDir _other] call NF_fnc_netCall;
    } forEach _units;
    NF_civTalkSeq = NF_civTalkSeq + 1;
    NF_civTalkScenes pushBack createHashMapFromArray [
        ["id", NF_civTalkSeq], ["pos", _p], ["units", _units], ["group", _g],
        ["next", time + 20 + random 20]
    ];
    true
};

NF_fnc_civTalkTick = {
    params ["_players"];
    if (!("civTalk" call SX_fnc_on)) exitWith {};
    private _keep = [];
    {
        private _scene = _x;
        private _units = (_scene get "units") select {!isNull _x && {alive _x}};
        private _near = _players findIf {_x distance2D (_scene get "pos") < 700} >= 0;
        if (_near && {count _units >= 2}) then {
            _scene set ["units", _units];
            _keep pushBack _scene;
            if (time >= (_scene get "next")) then {
                private _pos = _scene get "pos";
                private _text = [_pos] call NF_fnc_civTalkText;
                private _names = ["Местный", "Житель", "Прохожий"];
                private _line = format ["%1: %2", selectRandom _names, _text];
                [_pos, _line] remoteExecCall ["NF_fnc_civTalkClient", 0];
                _scene set ["next", time + 20 + random 20];
            };
        } else {
            {
                if (!isNull _x && {!([_x] call NF_fnc_isPlayerGroup)}) then {deleteVehicle _x};
            } forEach (_scene get "units");
            private _g = _scene get "group";
            if (!isNull _g && {units _g isEqualTo []}) then {deleteGroup _g};
        };
    } forEach NF_civTalkScenes;
    NF_civTalkScenes = _keep;
    if (time >= NF_civTalkNext && {count NF_civTalkScenes < ("civTalk" call SX_fnc_budget)}) then {
        NF_civTalkNext = time + 15;
        [_players] call NF_fnc_civTalkCreate;
    };
};

SX_eventHooks pushBack {
    params ["_e"];
    private _pos = _e getOrDefault ["pos", [0, 0, 0]];
    private _kind = _e getOrDefault ["kind", ""];
    private _danger = _kind in ["shooting", "strike", "raid", "crash"];
    private _people = +NF_civ_peds;
    { _people append (_x get "units") } forEach NF_civTalkScenes;
    {
        private _u = _x;
        if (!isNull _u && {alive _u} && {_u distance2D _pos <= 300}) then {
            if (_danger) then {
                private _away = getPosATL _u getPos [100 + random 100, _pos getDir _u];
                [_u, "doMove", _away] call NF_fnc_netCall;
            } else {
                [_u, "setDir", getPosATL _u getDir _pos] call NF_fnc_netCall;
            };
        };
    } forEach _people;
};

// ================= запуск =================
[] spawn {
    waitUntil { sleep 1; time > 3 };
    ["CIV", format ["гражданские: классов жителей %1, машин %2", count NF_civ_men, count NF_civ_carCls]] call NF_fnc_log;
    sleep 5;
    while {NF_winner == ""} do {
        private _players = call NF_fnc_civPlayers;
        if (_players isNotEqualTo []) then {
            private _cfg = NF_civ_cfg;
            private _k = [1, 0.5] select (missionNamespace getVariable ["NF_perfLow", false]);
            [_players] call NF_fnc_civCarsTick;
            // едущие машины: с живым водителем за рулём, не приехавшие и не брошенные
            private _driving = {
                private _d = _x get "drv";
                private _v = _x get "veh";
                !isNull _d && { alive _d } && { !isNull _v } && { (driver _v) isEqualTo _d } && { !(_v getVariable ["NF_civ_done", false]) }
            } count NF_civ_carRecs;
            if (_driving < (ceil ((_cfg get "maxCars") * _k)) && { time >= NF_civ_nextCar } && { (count NF_civ_carRecs) < ((_cfg get "maxCars") * 2) }) then {
                if ([_players] call NF_fnc_civSpawnCar) then { NF_civ_nextCar = time + (_cfg get "carGap") };
            };
            [_players, _k] call NF_fnc_civPedsTick;
            [_players] call NF_fnc_civTalkTick;
            if (time >= NF_civ_nextReport) then {
                NF_civ_nextReport = time + (_cfg get "reportEvery");
                [_players] call NF_fnc_civReportTick;
            };
        };
        sleep (NF_civ_cfg get "tick");
    };
};

// Серверный учёт остаётся единым при переносе гражданских на HC.
addMissionEventHandler ["EntityKilled", {
    params ["_u", "_killer", "_instigator"];
    if (_u isKindOf "CAManBase" && {_u getVariable ["NF_civ", false]}) then {
        [_u, _killer, _instigator] call NF_fnc_civOnKilled;
    };
}];
NF_fnc_civNearFire = {
    params ["_obj", "_firer", "_dist"];
    if (!isServer || {isNull _obj} || {_dist >= 70} || {!(_obj getVariable ["NF_civ", false])}) exitWith {};
    if (isRemoteExecuted && {remoteExecutedOwner != owner _obj} && {remoteExecutedOwner != 2}) exitWith {};
    private _u = if (_obj isKindOf "CAManBase") then {_obj} else {driver _obj};
    [_u, _firer] call NF_fnc_civFlee;
};
