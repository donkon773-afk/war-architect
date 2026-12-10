// «Напф: линия фронта» — окружение вокруг игрока (docs/NAPF_FRONT.md): блокпосты на дорогах, дозоры, пешие и
// моторизованные патрули, редкая броня, брошенные машины. Только сервер.
// Это силы, НЕ принадлежащие генералам (у групп нет A3W_gen): они появляются рядом с игроком и исчезают вдали.
// Группа окружения помечена: _grp getVariable "NF_amb" → "checkpoint" | "op" | "foot" | "motor" | "armor" | "hunt".
// Сторона определяется владельцем клетки фронта: у EAST — противник, у WEST — редкие свои патрули и блокпосты.
//
// Функции для других модулей:
//   call NF_fnc_ambSites            → [[pos, state, side], ...] точки блокпостов; state: "none" (ещё не создавался),
//                                     "alive" (есть, даже если сейчас убран из мира), "dead" (уничтожен навсегда)
//   [pos, radius] call NF_fnc_ambNear → [[тип, pos, число живых, сторона], ...] живое окружение рядом
//   [pos] call NF_fnc_ambAlert      → bool: ближайший патруль EAST идёт проверить точку
//   [pos] call NF_fnc_ambHunt       → bool: создать поисковую группу (отделение + лёгкая машина) и послать на точку
if (!isServer) exitWith {};

NF_amb_cfg = createHashMapFromArray [
    ["tick",         15],     // с: шаг цикла
    // бюджет (при NF_perfLow — вдвое меньше)
    ["maxUnits",     18],     // живых юнитов окружения одновременно
    ["maxGroups",    5],      // дополнительный предел групп по числу HC задан в NF_amb_groupBudget
    ["maxVeh",       3],      // техники с экипажем (станковое оружие не в счёт)
    ["maxEmpty",     4],      // пустых машин
    ["maxFriendly",  2],      // групп WEST по свою сторону фронта
    ["siteOver",     6],      // блокпост может превысить бюджет юнитов на столько (он важнее патрулей)
    // блокпосты
    ["siteOn",       1300],   // м: игрок ближе — блокпост создаётся
    ["siteOff",      2000],   // м: игрок дальше (и не видит) — блокпост убирается, потери запоминаются
    ["maxSites",     40],     // всего точек блокпостов
    ["townSites",    28],     // из них у городов EAST
    ["townDouble",   8],      // у стольких ближайших к маршруту игрока городов — по две точки
    ["pairSites",    8],      // на дорогах между соседними городами EAST
    ["westSites",    4],      // у городов WEST (свои блокпосты)
    ["siteMin",      350],    // м: точка у города — от центра не ближе
    ["siteMax",      600],    // м: …и не дальше
    ["siteGap",      400],    // м: между точками блокпостов
    ["armorEvery",   3],      // у каждого N-го блокпоста EAST — бронемашина с пушкой
    // случайные группы
    ["ringMin",     1200],    // м: кольцо появления вокруг игрока
    ["ringMax",     2600],
    ["minSpawn",   1200],    // м: ближе к игроку ничего не появляется
    ["openDist",   1200],    // м: минимальная дистанция появления на открытом месте
    ["farOff",       2000],   // м: всё, что дальше от всех игроков, удаляется
    ["keepVehNear",  300],    // м: технику рядом с игроком не удаляем
    ["spawnGap",     25],     // с: пауза между появлениями
    ["wantFoot",     2],      // пеших патрулей
    ["wantFootDead", 3],      // …в мёртвой зоне
    ["wantOp",       2],      // дозоров (в мёртвой зоне это «секреты» обеих сторон)
    ["wantMotor",    1],      // моторизованных патрулей
    ["armorChance",  0.2],    // вероятность появления бронегруппы при проверке
    ["armorCheck",   180],    // с: между проверками
    ["armorGap",     600],    // с: пауза после появления бронегруппы
    ["patrolMin",    300],    // м: радиус пешего патруля
    ["patrolMax",    500],
    ["forestMin",    1.0],    // порог «в лесу» для выражения forest + trees (0..2)
    ["emptyMil",     0.3],    // доля брошенных военных машин (на территории EAST)
    ["emptyLocked",  0.4],    // доля запертых
    ["emptyWheels",  0.25],   // доля с пробитым колесом
    // тревога
    ["alertRange",   2500],   // м: патруль дальше на тревогу не идёт
    ["alertGap",     60],     // с: между тревогами
    // армии по участкам: запад — КНР, юг и юго-восток — Иран, остальное — РФ
    ["cnMaxX",       7000],
    ["irMaxY",       7500],
    ["irEastX",      13500],
    ["irEastY",      11500]
];

// ---------- классы: первый существующий из списка (последний в списке — ванильный запасной) ----------
private _mk = {
    params ["_pairs"];
    private _h = createHashMap;
    { _h set [_x select 0, [_x select 1] call NF_fnc_firstClass] } forEach _pairs;
    _h
};
NF_amb_cls = createHashMapFromArray [
    ["RU", [[
        ["sl",       ["CUP_O_RU_Soldier_SL_EMR", "rhs_msv_emr_sergeant", "rhs_msv_emr_officer", "O_Soldier_SL_F"]],
        ["rifle",    ["CUP_O_RU_Soldier_EMR", "rhs_msv_emr_rifleman", "O_Soldier_F"]],
        ["mg",       ["CUP_O_RU_Soldier_MG_EMR", "rhs_msv_emr_machinegunner", "O_Soldier_AR_F"]],
        ["at",       ["CUP_O_RU_Soldier_AT_EMR", "rhs_msv_emr_at", "O_Soldier_LAT_F"]],
        ["medic",    ["CUP_O_RU_Soldier_Medic_M_EMR_V2", "rhs_msv_emr_medic", "O_medic_F"]],
        ["marksman", ["CUP_O_RU_Soldier_Marksman_EMR", "rhs_msv_emr_marksman", "O_soldier_M_F"]],
        ["gl",       ["CUP_O_RU_Soldier_GL_EMR", "rhs_msv_emr_grenadier", "O_Soldier_GL_F"]],
        ["light",    ["CUP_O_UAZ_MG_RU", "rhs_tigr_sts_msv", "O_MRAP_02_hmg_F"]],
        ["apc",      ["CUP_O_BTR80A_GREEN_RU", "rhs_btr80a_msv", "O_APC_Wheeled_02_rcws_v2_F"]],
        ["ifv",      ["CUP_O_BMP2_RU", "rhs_bmp2_msv", "CUP_O_BMP3_RU", "O_APC_Tracked_02_cannon_F"]],
        ["tank",     ["CUP_O_T72_RU", "CUP_O_T90_RU", "rhs_t72bd_tv", "rhs_t90a_tv", "O_MBT_02_cannon_F"]],
        ["hmg",      ["CUP_O_KORD_high_RU", "rhs_KORD_high_MSV", "O_HMG_01_high_F"]],
        ["gmg",      ["CUP_O_AGS_RU", "RHS_AGS30_TriPod_MSV", "O_GMG_01_F"]]
    ]] call _mk],
    ["IR", [[
        ["sl",       ["Flex_CUP_IAF_teamleader", "Flex_CUP_IAF_officer", "CUP_O_RU_Soldier_SL_EMR", "O_Soldier_SL_F"]],
        ["rifle",    ["Flex_CUP_IAF_rifleman", "CUP_O_RU_Soldier_EMR", "O_Soldier_F"]],
        ["mg",       ["Flex_CUP_IAF_machinegunner", "CUP_O_RU_Soldier_MG_EMR", "O_Soldier_AR_F"]],
        ["at",       ["Flex_CUP_IAF_antitank", "CUP_O_RU_Soldier_AT_EMR", "O_Soldier_LAT_F"]],
        ["medic",    ["Flex_CUP_IAF_medic", "CUP_O_RU_Soldier_Medic_M_EMR_V2", "O_medic_F"]],
        ["marksman", ["Flex_CUP_IAF_marksman", "CUP_O_RU_Soldier_Marksman_EMR", "O_soldier_M_F"]],
        ["gl",       ["Flex_CUP_IAF_grenadier", "CUP_O_RU_Soldier_GL_EMR", "O_Soldier_GL_F"]],
        ["light",    ["Flex_CUP_IAF_UAZ_MG", "CUP_O_UAZ_MG_RU", "O_MRAP_02_hmg_F"]],
        ["apc",      ["Flex_CUP_IAF_BTR90", "CUP_O_BTR80A_GREEN_RU", "O_APC_Wheeled_02_rcws_v2_F"]],
        ["ifv",      ["Flex_CUP_IAF_BMP2", "CUP_O_BMP2_RU", "O_APC_Tracked_02_cannon_F"]],
        ["tank",     ["Flex_CUP_IAF_T72", "Flex_CUP_IAF_T90MS", "CUP_O_T72_RU", "O_MBT_02_cannon_F"]],
        ["hmg",      ["Flex_CUP_IAF_KORD_High", "Flex_CUP_IAF_DSHKM", "CUP_O_KORD_high_RU", "O_HMG_01_high_F"]],
        ["gmg",      ["Flex_CUP_IAF_AGS", "CUP_O_AGS_RU", "O_GMG_01_F"]]
    ]] call _mk],
    ["CN", [[
        ["sl",       ["PLA_Soldier_SL_F", "PLA_Soldier_TL_F", "CUP_O_RU_Soldier_SL_EMR", "O_Soldier_SL_F"]],
        ["rifle",    ["PLA_Soldier_F", "CUP_O_RU_Soldier_EMR", "O_Soldier_F"]],
        ["mg",       ["PLA_Soldier_MG_F", "CUP_O_RU_Soldier_MG_EMR", "O_Soldier_AR_F"]],
        ["at",       ["PLA_Soldier_AT_F", "CUP_O_RU_Soldier_AT_EMR", "O_Soldier_LAT_F"]],
        ["medic",    ["PLA_Soldier_medic_F", "CUP_O_RU_Soldier_Medic_M_EMR_V2", "O_medic_F"]],
        ["marksman", ["PLA_Soldier_mk_F", "CUP_O_RU_Soldier_Marksman_EMR", "O_soldier_M_F"]],
        ["gl",       ["PLA_Soldier_GL_F", "CUP_O_RU_Soldier_GL_EMR", "O_Soldier_GL_F"]],
        ["light",    ["VME_PLA_EQ2050_MG", "CUP_O_UAZ_MG_RU", "O_MRAP_02_hmg_F"]],
        ["apc",      ["VME_PLA_ZBL09", "CUP_O_BTR80A_GREEN_RU", "O_APC_Wheeled_02_rcws_v2_F"]],
        ["ifv",      ["VME_PLA_ZBD04", "CUP_O_BMP2_RU", "O_APC_Tracked_02_cannon_F"]],
        ["tank",     ["VME_PLA_ZTZ99A", "VME_PLA_ZTZ96A", "CUP_O_T72_RU", "O_MBT_02_cannon_F"]],
        ["hmg",      ["VME_PLA_QJZ89", "CUP_O_KORD_high_RU", "O_HMG_01_high_F"]],
        ["gmg",      ["VME_PLA_QLZ04", "CUP_O_AGS_RU", "O_GMG_01_F"]]
    ]] call _mk],
    // свои (WEST): британцы; брони у своих патрулей нет
    ["UK", [[
        ["sl",       ["UK3CB_BAF_SC_MTP", "CUP_B_BAF_Soldier_TeamLeader_MTP", "B_Soldier_SL_F"]],
        ["rifle",    ["UK3CB_BAF_Rifleman_MTP", "CUP_B_BAF_Soldier_Rifleman_MTP", "B_Soldier_F"]],
        ["mg",       ["UK3CB_BAF_MGGPMG_MTP", "CUP_B_BAF_Soldier_HeavyGunner_MTP", "B_soldier_AR_F"]],
        ["at",       ["UK3CB_BAF_LAT_MTP", "CUP_B_BAF_Soldier_RiflemanAT_MTP", "B_soldier_LAT_F"]],
        ["medic",    ["UK3CB_BAF_Medic_MTP", "CUP_B_BAF_Soldier_Medic_MTP", "B_medic_F"]],
        ["marksman", ["UK3CB_BAF_Marksman_MTP", "CUP_B_BAF_Soldier_Marksman_MTP", "B_soldier_M_F"]],
        ["gl",       ["UK3CB_BAF_Grenadier_MTP", "CUP_B_BAF_Soldier_Grenadier_MTP", "B_Soldier_GL_F"]],
        ["light",    ["UK3CB_BAF_Jackal2_L2A1_W_MTP", "UK3CB_BAF_LandRover_WMIK_HMG_FFR_Green_A", "B_MRAP_01_hmg_F"]],
        ["apc",      []],
        ["ifv",      []],
        ["tank",     []],
        ["hmg",      ["UK3CB_BAF_Static_L111A1_Deployed_High", "B_HMG_01_high_F"]],
        ["gmg",      ["UK3CB_BAF_Static_L111A1_Deployed_High", "B_HMG_01_high_F"]]
    ]] call _mk]
];
NF_ambWestNations = ["UK"];
{
    _x params ["_key","","_members"];
    private _loadouts = createHashMapFromArray ((keys (NF_amb_cls get "UK")) apply {[_x,(NF_amb_cls get "UK") get _x]});
    {if (isClass (configFile >> "CfgVehicles" >> _x)) then {_loadouts set [NF_nationRoles select _forEachIndex,_x]}} forEach _members;
    NF_amb_cls set [_key,_loadouts];
    NF_ambWestNations pushBack _key;
} forEach NF_nations;
// объекты блокпоста (ванильные)
NF_amb_props = [[
    ["fence",   ["Land_BagFence_Long_F"]],
    ["hbar",    ["Land_HBarrier_3_F"]],
    ["stripes", ["Land_CncBarrier_stripes_F", "Land_CncBarrier_F"]],
    ["gate",    ["Land_BarGate_01_open_F", "Land_BarGate_F"]],
    ["bunker",  ["Land_BagBunker_Small_F"]]
]] call _mk;
// пустые машины: гражданские и брошенные военные
NF_amb_emptyCiv = ["C_Offroad_01_F", "C_Hatchback_01_F", "C_SUV_01_F", "C_Van_01_transport_F", "CUP_C_Octavia_CIV",
    "CUP_C_Datsun", "CUP_C_Volha_CR_CIV", "CUP_C_Pickup_unarmed_CIV", "CUP_C_Tractor_CIV"]
    select { isClass (configFile >> "CfgVehicles" >> _x) };
NF_amb_emptyMil = ["CUP_O_UAZ_Unarmed_RU", "CUP_O_UAZ_Open_RU", "CUP_O_Ural_RU", "rhs_tigr_msv", "O_Truck_02_transport_F"]
    select { isClass (configFile >> "CfgVehicles" >> _x) };

// составы (роли из NF_amb_cls)
NF_amb_roles = createHashMapFromArray [
    ["checkpoint", ["sl", "mg", "rifle", "at", "rifle", "medic"]],
    ["op",         ["marksman", "rifle"]],
    ["foot",       ["sl", "mg", "at", "rifle", "gl", "medic", "rifle", "marksman"]],
    ["hunt",       ["sl", "mg", "rifle", "gl", "rifle", "medic"]]
];

NF_amb_sites = [];        // точки блокпостов (hashmap), см. NF_fnc_ambBuildSites
NF_amb_live = [];         // живые записи окружения (hashmap): type, side, grps, vehs, objs, site, pos, born
NF_amb_ready = false;     // точки блокпостов посчитаны
NF_amb_nextRoam = 0;
NF_amb_nextArmor = 0;
NF_amb_alertT = -1e6;
NF_amb_n = 0;
// Предел одновременно действующих фоновых групп: 0, 1, 2 или 3+ HC.
NF_amb_groupBudget = [3, 5, 7, 9];

// ================= вспомогательное =================

// владелец клетки: "WEST" | "EAST" | "" (если модуля фронта нет — по ближайшему городу)
NF_fnc_ambOwner = {
    private _p = _this;
    if (!isNil "NF_fnc_ownerAt") exitWith { _p call NF_fnc_ownerAt };
    if (surfaceIsWater _p) exitWith { "" };
    private _best = "";
    private _bd = 1e9;
    {
        private _d = (_x select 1) distance2D _p;
        if (_d < _bd) then { _bd = _d; _best = _x select 2 };
    } forEach NF_towns;
    _best
};

// Точки линии фронта. Если функция фронта ещё не загружена, строим ориентир по границе владений городов.
NF_fnc_ambFrontPoints = {
    private _out = [];
    if (!isNil "NF_fnc_frontPoints") then {
        private _raw = call NF_fnc_frontPoints;
        {
            if (_x isEqualType []) then {
                if (count _x >= 2 && {(_x select 0) isEqualType 0} && {(_x select 1) isEqualType 0}) then {
                    _out pushBack [_x select 0, _x select 1, 0];
                } else {
                    if (count _x > 0 && {(_x select 0) isEqualType []}) then {
                        {
                            if (_x isEqualType [] && {count _x >= 2} && {(_x select 0) isEqualType 0} && {(_x select 1) isEqualType 0}) then {
                                _out pushBack [_x select 0, _x select 1, 0];
                            };
                        } forEach (_x select 0);
                    };
                };
            };
        } forEach _raw;
    };
    if (_out isEqualTo []) then {
        {
            private _town = _x;
            private _tp = _town select 1;
            private _owner = _town select 2;
            private _best = [];
            private _bd = 1e9;
            {
                if ((_x select 2) != _owner) then {
                    private _d = _tp distance2D (_x select 1);
                    if (_d < _bd) then { _bd = _d; _best = _x select 1 };
                };
            } forEach NF_towns;
            if (_best isNotEqualTo []) then {
                _out pushBackUnique [((_tp select 0) + (_best select 0)) / 2, ((_tp select 1) + (_best select 1)) / 2, 0];
            };
        } forEach NF_towns;
    };
    _out
};

// Точка находится не дальше 6 км от линии фронта.
NF_fnc_ambInBelt = {
    // зовут и как «позиция call», и как «[позиция] call»: params от голой позиции брал её первое число и падал
    private _pos = if ((_this param [0, 0]) isEqualType []) then { _this select 0 } else { _this };
    private _points = call NF_fnc_ambFrontPoints;
    (_points findIf { (_x distance2D _pos) <= 6000 }) >= 0
};

// клетка в мёртвой зоне?
NF_fnc_ambDead = {
    private _p = _this;
    if (isNil "NF_fnc_isDead") exitWith { false };
    _p call NF_fnc_isDead
};

// [группа, режим, позиция или маршрут] → настроить маршрут у владельца группы
NF_fnc_ambWaypointTask = {
    params ["_grp", "_mode", "_data"];
    if (isNull _grp || {!local _grp}) exitWith {};
    for "_i" from ((count (waypoints _grp)) - 1) to 0 step -1 do { deleteWaypoint [_grp, _i] };
    if (_mode == "send") then {
        private _pos = _data;
        private _wp = _grp addWaypoint [_pos, 30];
        _wp setWaypointType "SAD";
        _wp setWaypointTimeout [60, 120, 180];
        for "_i" from 1 to 3 do {
            private _w = _grp addWaypoint [_pos getPos [120 + random 130, random 360], 20];
            _w setWaypointType "MOVE";
        };
        private _cycle = _grp addWaypoint [_pos, 30];
        _cycle setWaypointType "CYCLE";
        _grp setCurrentWaypoint _wp;
    };
    if (_mode == "route") then {
        private _route = _data;
        {
            private _w = _grp addWaypoint [_x, 0];
            _w setWaypointType "MOVE";
            _w setWaypointCompletionRadius 40;
        } forEach _route;
        private _cycle = _grp addWaypoint [_route select 0, 0];
        _cycle setWaypointType "CYCLE";
    };
};

// [pos, сторона] → армия участка: "RU" | "IR" | "CN" | "UK"
NF_fnc_ambArmy = {
    params ["_pos", ["_side", "EAST"]];
    if (_side == "WEST") exitWith {NF_ambWestNations select ((floor ((_pos select 0) / 1850) + 3 * floor ((_pos select 1) / 2300)) mod count NF_ambWestNations)};
    private _cfg = NF_amb_cfg;
    private _px = _pos select 0;
    private _py = _pos select 1;
    if (_px < (_cfg get "cnMaxX")) exitWith { "CN" };
    if (_py < (_cfg get "irMaxY") || { _px > (_cfg get "irEastX") && { _py < (_cfg get "irEastY") } }) exitWith { "IR" };
    "RU"
};

// живые игроки; если игрок убит и ещё не переключился — живые бойцы его группы
NF_fnc_ambPlayers = {
    (call NF_fnc_utilPlayers) select { alive _x }
};

// [pos, игроки, в укрытии] → точку не видит ни один игрок: не ближе minSpawn, а на открытом месте —
// за рельефом либо дальше openDist
NF_fnc_ambHidden = {
    params ["_pos", "_players", ["_covered", false]];
    private _min = NF_amb_cfg get "minSpawn";
    private _asl = (AGLToASL [_pos select 0, _pos select 1, 0]) vectorAdd [0, 0, 1.7];
    (_players findIf {
        private _d = _x distance2D _pos;
        private _delta = abs (((_x getDir _pos) - (getDir _x) + 360) mod 360);
        private _angle = _delta min (360 - _delta);
        _d < _min || { _angle < 75 && { !(terrainIntersectASL [eyePos _x, _asl]) } }
    }) < 0
};

// [центр, радиус, мин. расстояние от центра, чего избегать, зазор] → [pos, направление дороги, ширина] или []
NF_ambSiteRoads = createHashMap;
NF_fnc_ambRoadPick = {
    params ["_c", "_rMax", ["_rMin", 0], ["_avoid", []], ["_gap", 0]];
    // Дороги у одного города используются повторно при расстановке блокпостов.
    private _roads = if (_rMax == (NF_amb_cfg get "siteMax")) then {
        private _key = [_c select 0,_c select 1,_rMax];
        if !(_key in NF_ambSiteRoads) then { NF_ambSiteRoads set [_key,_c nearRoads _rMax] };
        NF_ambSiteRoads get _key
    } else { _c nearRoads _rMax };
    if (_rMin > 0) then { _roads = _roads select { (_x distance2D _c) >= _rMin } };
    private _res = [];
    private _n = 0;
    while { _res isEqualTo [] && { _n < 12 } && { _roads isNotEqualTo [] } } do {
        _n = _n + 1;
        private _r = selectRandom _roads;
        (getRoadInfo _r) params [["_type", ""], ["_w", 6], ["_ped", false], "", "", "", ["_beg", [0, 0, 0]], ["_end", [0, 0, 0]], ["_bridge", false]];
        private _p = getPosATL _r;
        if (!_ped && { !_bridge } && { !(_type in ["TRAIL", "HIDE"]) } && { !surfaceIsWater _p }
            && { (_avoid findIf { (_x distance2D _p) < _gap }) < 0 }) then {
            private _dir = if ((_beg distance2D _end) > 1) then { _beg getDir _end } else { random 360 };
            _res = [[_p select 0, _p select 1, 0], _dir, (_w max 4) min 12];
        };
    };
    _res
};

// [запись] → число живых юнитов записи
NF_fnc_ambAliveN = {
    params ["_rec"];
    private _n = 0;
    { if (!isNull _x) then { _n = _n + ({ alive _x } count (units _x)) } } forEach (_rec get "grps");
    _n
};

// → [юнитов, групп, техники с экипажем, пустых машин, групп WEST]
NF_fnc_ambCount = {
    private _u = 0;
    private _g = 0;
    private _v = 0;
    private _e = 0;
    private _f = 0;
    {
        private _rec = _x;
        if ((_rec get "type") == "empty") then {
            _e = _e + 1;
        } else {
            {
                if (!isNull _x) then {
                    private _n = { alive _x } count (units _x);
                    if (_n > 0) then {
                        _g = _g + 1;
                        _u = _u + _n;
                        if ((_rec get "side") == "WEST") then { _f = _f + 1 };
                    };
                };
            } forEach (_rec get "grps");
            _v = _v + ({ !isNull _x && { alive _x } && { !(_x isKindOf "StaticWeapon") } && { ((crew _x) findIf { alive _x }) >= 0 } } count (_rec get "vehs"));
        };
    } forEach NF_amb_live;
    [_u, _g, _v, _e, _f]
};

// [тип] → сколько живых записей этого типа
NF_fnc_ambCountType = {
    params ["_type"];
    if (_type == "empty") exitWith { { (_x get "type") == "empty" } count NF_amb_live };
    { (_x get "type") == _type && { ([_x] call NF_fnc_ambAliveN) > 0 } } count NF_amb_live
};

// ================= создание =================

// [pos, сторона, армия, роли, тип] → группа (или grpNull)
NF_fnc_ambMakeGroup = {
    params ["_pos", "_side", "_army", "_roles", "_type"];
    private _cls = NF_amb_cls get _army;
    private _grp = createGroup [_side call NF_fnc_sideObj, true];
    if (isNull _grp) exitWith { grpNull };
    _grp setVariable ["NF_amb", _type, true];
    {
        private _c = _cls getOrDefault [_x, ""];
        if (_c != "") then {
            if (canSuspend) then { sleep 0.01 };
            private _at = diag_tickTime;
            [_grp, [_c, _pos, [], 6, "FORM"]] call NF_fnc_utilCreateMan;
            private _ms = round (1000 * (diag_tickTime - _at));
            if (_ms >= 80) then {["PERFSTEP",format ["ambient %1 · %2 · %3 мс",_type,_c,_ms]] call NF_fnc_log};
        };
    } forEach _roles;
    _grp
};

// техника окружения: отметка «угнана игроком» — такую машину модуль больше не трогает
NF_fnc_ambVehEH = {
    params ["_veh"];
    _veh setVariable ["NF_amb", true, true];
    _veh addEventHandler ["GetIn", {
        params ["_v", "", "_unit"];
        if ([_unit] call NF_fnc_isPlayerGroup) then { _v setVariable ["NF_amb_stolen", true, true] };
    }];
};

// [класс, pos, направление, группа] → техника с экипажем в этой группе (или objNull)
NF_fnc_ambMakeVeh = {
    params ["_cls", "_pos", "_dir", "_grp"];
    if (_cls == "" || { isNull _grp }) exitWith { objNull };
    private _p = _pos findEmptyPosition [0, 25, _cls];
    if (_p isEqualTo []) then { _p = _pos };
    if (canSuspend) then { sleep 0.01 };
    private _veh = createVehicle [_cls, _p, [], 0, "NONE"];
    [_veh, "setDir", _dir] call NF_fnc_netCall;
    [_veh, "setVectorUp", (surfaceNormal (getPosATL _veh))] call NF_fnc_netCall;
    if (canSuspend) then { sleep 0.01 };
    createVehicleCrew _veh;
    // экипаж создаётся стороной из конфига машины — переводим в нашу группу (сторона группы решает, чей он)
    private _crew = crew _veh;
    // машина без экипажа окружению не нужна
    if (_crew isEqualTo []) exitWith { deleteVehicle _veh; objNull };
    private _old = [];
    { _old pushBackUnique (group _x) } forEach _crew;
    [_crew, "joinSilent", _grp] call NF_fnc_netCall;
    { if (!(_x isEqualTo _grp) && { count (units _x) == 0 }) then { deleteGroup _x } } forEach _old;
    [_grp, "addVehicle", _veh] call NF_fnc_netCall;
    [_veh] call NF_fnc_ambVehEH;
    _veh
};

// [группа, pos] → группа бросает маршрут и идёт искать к точке, потом кружит рядом
NF_fnc_ambSendTo = {
    params ["_grp", "_pos"];
    if (isNull _grp) exitWith {};
    // спящая группа до точки не дойдёт — будим
    _grp enableDynamicSimulation false;
    [_grp, "setBehaviour", "AWARE"] call NF_fnc_netCall;
    [_grp, "setCombatMode", "RED"] call NF_fnc_netCall;
    [_grp, "setSpeedMode", "NORMAL"] call NF_fnc_netCall;
    [_grp, "NF_fnc_ambWaypointTask", [_grp, "send", _pos]] call SX_fnc_ownerDo;
    _grp setVariable ["NF_amb_alert", time];
};

// [pos, сторона] → две точки на дорогах у ближайших городов этой стороны (маршрут моторизованного патруля)
NF_fnc_ambRoute = {
    params ["_pos", "_side"];
    private _t = [];
    {
        private _tp = _x select 1;
        private _d = _tp distance2D _pos;
        if (_d > 300 && { _d < 6000 } && { (_tp call NF_fnc_ambOwner) == _side } && { !(_tp call NF_fnc_ambDead) }) then {
            _t pushBack [_d, _tp];
        };
    } forEach NF_towns;
    _t sort true;
    if (count _t < 2) exitWith { [] };
    private _a = (_t select 0) select 1;
    private _b = (selectRandom (_t select [1, 3])) select 1;
    [_a, _b] apply {
        private _r = [_x, 150] call NF_fnc_ambRoadPick;
        if (_r isEqualTo []) then { [_x select 0, _x select 1, 0] } else { _r select 0 }
    }
};

// ================= блокпосты =================

// расстояние от точки до отрезка (маршрут «место крушения → база WEST»)
NF_fnc_ambSegDist = {
    params ["_p", "_a", "_b"];
    private _abx = (_b select 0) - (_a select 0);
    private _aby = (_b select 1) - (_a select 1);
    private _l2 = (_abx * _abx + _aby * _aby) max 1;
    private _t = (((((_p select 0) - (_a select 0)) * _abx) + (((_p select 1) - (_a select 1)) * _aby)) / _l2) max 0 min 1;
    _p distance2D [(_a select 0) + _t * _abx, (_a select 1) + _t * _aby]
};

// один раз при старте: фиксированный на всю игру набор точек блокпостов
NF_fnc_ambBuildSites = {
    private _cfg = NF_amb_cfg;
    private _a = NF_mcfg get "playerStart";
    private _b = "WEST" call NF_fnc_basePos;
    private _gap = _cfg get "siteGap";
    private _used = [];       // занятые позиции
    private _sites = [];
    private _add = {
        params ["_r", "_side", "_town", "_kind"];
        private _id = count _sites;
        private _armor = (_side == "EAST") && { ((_id + 1) mod (_cfg get "armorEvery")) == 0 };
        _sites pushBack (createHashMapFromArray [
            ["id", _id], ["pos", _r select 0], ["dir", _r select 1], ["width", _r select 2],
            ["state", "none"], ["side", _side], ["town", _town], ["kind", _kind], ["active", false],
            ["full", 4 + floor (random 3)], ["left", -1],
            ["static", selectRandom ["hmg", "hmg", "gmg"]], ["staticAlive", true],
            ["armor", _armor], ["armorKind", selectRandom ["apc", "ifv"]], ["armorAlive", _armor]
        ]);
        _used pushBack (_r select 0);
    };
    // города по близости к маршруту игрока: ближние получают блокпосты первыми
    private _east = [];
    private _west = [];
    {
        _x params ["_name", "_tp", "_owner"];
        private _row = [[_tp, _a, _b] call NF_fnc_ambSegDist, _name, _tp];
        if (_owner == "EAST") then { _east pushBack _row } else { _west pushBack _row };
    } forEach NF_towns;
    _east sort true;
    _west sort true;

    // 1) у городов EAST: 1–2 точки на дорогах в 350–600 м от центра
    private _n = 0;
    {
        _x params ["", "_name", "_tp"];
        private _want = [1, 2] select (_forEachIndex < (_cfg get "townDouble"));
        for "_k" from 1 to _want do {
            if (_n < (_cfg get "townSites")) then {
                private _r = [_tp, _cfg get "siteMax", _cfg get "siteMin", _used, _gap] call NF_fnc_ambRoadPick;
                if (_r isNotEqualTo []) then { [_r, "EAST", _name, "town"] call _add; _n = _n + 1 };
            };
        };
    } forEach _east;
    // 2) между соседними городами EAST: точка на дороге примерно посередине
    private _pairs = 0;
    private _done = [];
    {
        _x params ["", "_name", "_tp"];
        if (_pairs < (_cfg get "pairSites")) then {
            private _best = [];
            private _bd = 5000;
            {
                _x params ["", "_name2", "_tp2"];
                private _d = _tp distance2D _tp2;
                if (_name2 != _name && { _d > 1200 } && { _d < _bd } && { !(([_name, _name2] joinString "|") in _done) }) then {
                    _bd = _d;
                    _best = [_name2, _tp2];
                };
            } forEach _east;
            if (_best isNotEqualTo []) then {
                _best params ["_name2", "_tp2"];
                _done pushBack ([_name, _name2] joinString "|");
                _done pushBack ([_name2, _name] joinString "|");
                private _mid = [((_tp select 0) + (_tp2 select 0)) / 2, ((_tp select 1) + (_tp2 select 1)) / 2, 0];
                private _r = [_mid, 350, 0, _used, _gap] call NF_fnc_ambRoadPick;
                if (_r isNotEqualTo []) then {
                    [_r, "EAST", format ["%1 — %2", _name, _name2], "road"] call _add;
                    _pairs = _pairs + 1;
                };
            };
        };
    } forEach _east;
    // 3) у городов WEST: свои блокпосты
    private _w = 0;
    {
        _x params ["", "_name", "_tp"];
        if (_w < (_cfg get "westSites")) then {
            private _r = [_tp, _cfg get "siteMax", _cfg get "siteMin", _used, _gap] call NF_fnc_ambRoadPick;
            if (_r isNotEqualTo []) then { [_r, "WEST", _name, "town"] call _add; _w = _w + 1 };
        };
    } forEach _west;

    if (count _sites > (_cfg get "maxSites")) then { _sites resize (_cfg get "maxSites") };
    NF_amb_sites = _sites;
    NF_amb_ready = true;
    ["AMB", format ["точки блокпостов: %1 (у городов EAST %2, между городами %3, у городов WEST %4)", count _sites, _n, _pairs, _w]] call NF_fnc_log;
};

// [точка, сколько юнитов можно, можно ли технику, сколько групп WEST уже есть] → создан ли блокпост
NF_fnc_ambSpawnSite = {
    params ["_site", "_room", "_vehRoom", "_friendly"];
    private _cfg = NF_amb_cfg;
    private _pos = _site get "pos";
    private _side = _pos call NF_fnc_ambOwner;
    // в мёртвой зоне, вне пояса фронта и на воде блокпостов нет
    if (_side == "" || { _pos call NF_fnc_ambDead } || { !(_pos call NF_fnc_ambInBelt) }) exitWith { false };
    if (_side == "WEST" && { _friendly >= (_cfg get "maxFriendly") }) exitWith { false };
    private _left = _site get "left";
    private _n = if (_left < 0) then { _site get "full" } else { _left };
    private _armorOn = (_side == "EAST") && { _site get "armor" } && { _site get "armorAlive" } && { _vehRoom };
    if (_n > _room) exitWith { false };
    if (_n == 0 && { !_armorOn }) exitWith { false };

    private _army = [_pos, _side] call NF_fnc_ambArmy;
    private _cls = NF_amb_cls get _army;
    private _dir = _site get "dir";
    private _half = (_site get "width") / 2;
    // точка относительно дороги: вдоль (+ вперёд по направлению) и вбок (+ вправо)
    private _fnAt = {
        params ["_along", "_lat"];
        [(_pos select 0) + _along * (sin _dir) + _lat * (cos _dir), (_pos select 1) + _along * (cos _dir) - _lat * (sin _dir), 0]
    };

    // укрепления: дорога остаётся свободной (шлагбаум поднят, блоки — на обочинах), чтобы не застревали машины ИИ
    private _objs = [];
    {
        _x params ["_key", "_along", "_lat", "_dOff"];
        private _c = NF_amb_props getOrDefault [_key, ""];
        if (_c != "") then {
            private _p = [_along, _lat] call _fnAt;
            if (canSuspend) then { sleep 0.01 };
            private _o = createVehicle [_c, _p, [], 0, "CAN_COLLIDE"];
            [_o, "setDir", (_dir + _dOff)] call NF_fnc_netCall;
            [_o, "setPosATL", _p] call NF_fnc_netCall;
            [_o, "setVectorUp", (surfaceNormal _p)] call NF_fnc_netCall;
            if (_c == "Land_BarGate_F") then { _o animate ["Door_1_rot", 1, true] };
            _o enableDynamicSimulation true;
            _objs pushBack _o;
        };
    } forEach [
        ["gate",    0,  _half + 1.5, 0],
        ["stripes", -9, -(_half + 0.4), 90],
        ["stripes", 9,  _half + 0.4, 90],
        ["fence",   3,  _half + 3, 90],
        ["fence",   -3, _half + 3, 90],
        ["hbar",    4,  -(_half + 5.5), 90],
        ["hbar",    -3, -(_half + 5.5), 90],
        ["bunker",  -8, _half + 6, 0]
    ];

    private _grps = [];
    private _vehs = [];
    private _grp = grpNull;
    private _static = objNull;
    if (_n > 0) then {
        _grp = [[0, _half + 5] call _fnAt, _side, _army, ((NF_amb_roles get "checkpoint") select [0, _n]), "checkpoint"] call NF_fnc_ambMakeGroup;
    };
    if (!isNull _grp) then {
        _grps pushBack _grp;
        // станковое оружие смотрит вдоль дороги
        private _sc = _cls getOrDefault [_site get "static", ""];
        if ((_site get "staticAlive") && { _sc != "" } && { count (units _grp) >= 2 }) then {
            private _sp = [5, -(_half + 2.5)] call _fnAt;
            if (canSuspend) then { sleep 0.01 };
            _static = createVehicle [_sc, _sp, [], 0, "CAN_COLLIDE"];
            [_static, "setDir", _dir] call NF_fnc_netCall;
            [_static, "setPosATL", _sp] call NF_fnc_netCall;
            [_static] call NF_fnc_ambVehEH;
            private _gunner = (units _grp) select ((count (units _grp)) - 1);
            [_gunner, "assignAsGunner", _static] call NF_fnc_netCall;
            [_gunner, "moveInGunner", _static] call NF_fnc_netCall;
            _vehs pushBack _static;
        };
        [[_grp, _pos], "taskDefend"] call NF_fnc_utilTaskCall;
        [_grp, "setCombatMode", "YELLOW"] call NF_fnc_netCall;
        _grp enableDynamicSimulation true;
    };
    // бронемашина с пушкой — отдельной группой, стоит у дороги
    private _armorVeh = objNull;
    if (_armorOn) then {
        private _ac = _cls getOrDefault [_site get "armorKind", ""];
        if (_ac == "") then { _ac = _cls getOrDefault ["apc", ""] };
        if (_ac != "") then {
            private _ag = createGroup [_side call NF_fnc_sideObj, true];
            if (!isNull _ag) then {
                _ag setVariable ["NF_amb", "checkpoint", true];
                _armorVeh = [_ac, [14, _half + 9] call _fnAt, _dir, _ag] call NF_fnc_ambMakeVeh;
                if (isNull _armorVeh) then {
                    deleteGroup _ag;
                } else {
                    [_ag, "setBehaviour", "SAFE"] call NF_fnc_netCall;
                    [_ag, "setCombatMode", "YELLOW"] call NF_fnc_netCall;
                    _ag enableDynamicSimulation true;
                    _grps pushBack _ag;
                    _vehs pushBack _armorVeh;
                };
            };
        };
    };

    private _rec = createHashMapFromArray [
        ["type", "checkpoint"], ["side", _side], ["grps", _grps], ["vehs", _vehs], ["objs", _objs],
        ["site", _site get "id"], ["pos", _pos], ["born", time], ["main", _grp], ["static", _static], ["armorVeh", _armorVeh]
    ];
    NF_amb_live pushBack _rec;
    _site set ["active", true];
    _site set ["state", "alive"];
    _site set ["side", _side];
    _site set ["rec", _rec];
    ["AMB", format ["блокпост №%1 создан (%2, %3, %4): бойцов %5, станковое %6, броня %7",
        _site get "id", _side, _army, _pos call NF_fnc_placeName, _n, !isNull _static, !isNull _armorVeh]] call NF_fnc_log;
    true
};

// [точка] → запомнить потери действующего блокпоста; вернуть true, если он уничтожен
NF_fnc_ambSiteState = {
    params ["_site"];
    private _rec = _site getOrDefault ["rec", createHashMap];
    if (count _rec == 0) exitWith { false };
    private _main = _rec getOrDefault ["main", grpNull];
    private _alive = if (isNull _main) then { 0 } else { { alive _x } count (units _main) };
    _site set ["left", _alive];
    private _st = _rec getOrDefault ["static", objNull];
    if (_site get "staticAlive") then { _site set ["staticAlive", !isNull _st && { alive _st } && { !(_st getVariable ["NF_amb_stolen", false]) }] };
    private _av = _rec getOrDefault ["armorVeh", objNull];
    if (!isNull _av) then {
        _site set ["armorAlive", alive _av && { ((crew _av) findIf { alive _x }) >= 0 } && { !(_av getVariable ["NF_amb_stolen", false]) }];
    };
    private _armorLeft = (_site get "armor") && { _site get "armorAlive" };
    private _dead = (_alive == 0) && { !_armorLeft };
    if (_dead && { (_site get "state") != "dead" }) then {
        _site set ["state", "dead"];
        ["AMB", format ["блокпост №%1 (%2, %3) уничтожен", _site get "id", _site get "side", (_site get "pos") call NF_fnc_placeName]] call NF_fnc_log;
    };
    _dead
};

// ================= случайные группы =================

// [игроки, "forest" | "hill" | "road"] → [pos, направление, ширина дороги] вне видимости или []
NF_fnc_ambFindSpot = {
    params ["_players", "_kind"];
    private _cfg = NF_amb_cfg;
    private _pl = selectRandom _players;
    private _rMin = _cfg get "ringMin";
    private _rMax = _cfg get "ringMax";
    if (_kind == "road") then { _rMin = _rMin max 800 };
    private _c = _pl getPos [_rMin + random (_rMax - _rMin), random 360];
    private _ws = worldSize;
    private _res = [];
        if ((_c select 0) > 200 && { (_c select 0) < (_ws - 200) } && { (_c select 1) > 200 } && { (_c select 1) < (_ws - 200) } && { !surfaceIsWater _c } && { _c call NF_fnc_ambInBelt }) then {
            if (_kind == "road") then {
                private _r = [_c, 180] call NF_fnc_ambRoadPick;
                if (_r isNotEqualTo []) then {
                    private _land = [_r select 0, 50, 4, 0.4] call SX_fnc_landPos;
                    if (_land isNotEqualTo [] && { [_land, _players, false] call NF_fnc_ambHidden }) then { _res = [_land, _r select 1, _r select 2] };
                };
        } else {
            // один вызов selectBestPlaces на попытку (попытка — не чаще раза за шаг цикла)
            private _expr = ["(forest + trees) * (1 - sea) * (1 - houses)", "(forest + trees + 2 * hills) * (1 - sea) * (1 - houses)"] select (_kind == "hill");
            private _b = selectBestPlaces [_c, 120, _expr, 40, 1];
            if (_b isNotEqualTo []) then {
                (_b select 0) params ["_q", "_val"];
                private _p = [_q select 0, _q select 1, 0];
                private _land = [_p, 90, 4, 0.4] call SX_fnc_landPos;
                private _covered = (_kind == "forest") && { _val >= (_cfg get "forestMin") };
                if (_land isNotEqualTo [] && { _land call NF_fnc_ambInBelt } && { [_land, _players, _covered] call NF_fnc_ambHidden }) then { _res = [_land, random 360, 0] };
            };
        };
    };
    if (_res isNotEqualTo [] && { !((_res select 0) call NF_fnc_ambInBelt) }) then { _res = [] };
    _res
};

// [тип, игроки, запас юнитов, запас техники, групп WEST] → создано ли
NF_fnc_ambSpawnRoam = {
    params ["_type", "_players", "_uRoom", "_vRoom", "_friendly"];
    private _cfg = NF_amb_cfg;
    private _kind = switch (_type) do {
        case "op": { "hill" };
        case "foot": { "forest" };
        default { "road" };
    };
    private _spot = [_players, _kind] call NF_fnc_ambFindSpot;
    if (_spot isEqualTo []) exitWith { false };
    _spot params ["_pos", "_dir", "_width"];
    private _side = _pos call NF_fnc_ambOwner;
    if (_side == "" || { !(_pos call NF_fnc_ambInBelt) }) exitWith { false };
    private _dead = _pos call NF_fnc_ambDead;
    if (_side == "WEST" && { _type != "empty" } && { _type == "armor" || { _friendly >= (_cfg get "maxFriendly") } }) exitWith { false };
    private _army = [_pos, _side] call NF_fnc_ambArmy;
    private _cls = NF_amb_cls get _army;
    private _grps = [];
    private _vehs = [];
    private _ok = false;

    switch (_type) do {
        // дозор: двое на возвышенности или опушке, сидят на месте
        case "op": {
            private _grp = [_pos, _side, _army, NF_amb_roles get "op", "op"] call NF_fnc_ambMakeGroup;
            if (!isNull _grp && { count (units _grp) > 0 }) then {
                [_grp, "setBehaviour", "AWARE"] call NF_fnc_netCall;
                [_grp, "setCombatMode", "YELLOW"] call NF_fnc_netCall;
                [_grp, "setFormDir", _dir] call NF_fnc_netCall;
                { [_x, "setUnitPos", "MIDDLE"] call NF_fnc_netCall; [_x, "doStop", []] call NF_fnc_netCall } forEach (units _grp);
                _grp enableDynamicSimulation true;
                _grps pushBack _grp;
                _ok = true;
            };
        };
        // пешее отделение-патруль
        case "foot": {
            private _n = (6 + floor (random 3)) min _uRoom;
            if (_n >= 4) then {
                private _grp = [_pos, _side, _army, (NF_amb_roles get "foot") select [0, _n], "foot"] call NF_fnc_ambMakeGroup;
                if (!isNull _grp && { count (units _grp) > 0 }) then {
                    [[_grp, _pos, (_cfg get "patrolMin") + random ((_cfg get "patrolMax") - (_cfg get "patrolMin"))], "taskPatrol"] call NF_fnc_utilTaskCall;
                    [_grp, "setBehaviour", (["SAFE", "AWARE"] select _dead)] call NF_fnc_netCall;
                    [_grp, "setCombatMode", "YELLOW"] call NF_fnc_netCall;
                    [_grp, "setSpeedMode", "LIMITED"] call NF_fnc_netCall;
                    _grp enableDynamicSimulation true;
                    _grps pushBack _grp;
                    _ok = true;
                };
            };
        };
        // моторизованный патруль между двумя городами и редкая бронегруппа
        case "motor";
        case "armor": {
            private _key = if (_type == "armor") then { selectRandom ["tank", "ifv"] } else { ["light", "apc"] select (random 1 < 0.35) };
            private _vc = _cls getOrDefault [_key, ""];
            if (_vc == "") then { _vc = _cls getOrDefault ["light", ""] };
            private _route = [_pos, _side] call NF_fnc_ambRoute;
            if (_vc != "" && { _vRoom > 0 } && { _uRoom >= 3 } && { _route isNotEqualTo [] }) then {
                private _grp = createGroup [_side call NF_fnc_sideObj, true];
                if (!isNull _grp) then {
                    _grp setVariable ["NF_amb", _type, true];
                    private _veh = [_vc, _pos, _dir, _grp] call NF_fnc_ambMakeVeh;
                    if (isNull _veh) then {
                        deleteGroup _grp;
                    } else {
                        [_grp, "setBehaviour", "SAFE"] call NF_fnc_netCall;
                        [_grp, "setCombatMode", "YELLOW"] call NF_fnc_netCall;
                        [_grp, "setSpeedMode", "LIMITED"] call NF_fnc_netCall;
                        [_grp, "NF_fnc_ambWaypointTask", [_grp, "route", _route]] call SX_fnc_ownerDo;
                        _grp enableDynamicSimulation true;
                        _grps pushBack _grp;
                        _vehs pushBack _veh;
                        _ok = true;
                    };
                };
            };
        };
        // пустая машина на обочине: гражданская или брошенная военная
        case "empty": {
            private _mil = (_side == "EAST") && { random 1 < (_cfg get "emptyMil") } && { NF_amb_emptyMil isNotEqualTo [] };
            private _list = [NF_amb_emptyCiv, NF_amb_emptyMil] select _mil;
            if (_list isNotEqualTo []) then {
                private _vc = selectRandom _list;
                private _p = (_pos getPos [(_width / 2) + 2.5, _dir + 90]) findEmptyPosition [0, 15, _vc];
                if (_p isNotEqualTo []) then {
                    if (canSuspend) then { sleep 0.01 };
                    private _veh = createVehicle [_vc, _p, [], 0, "NONE"];
                    [_veh, "setDir", (_dir + (selectRandom [0, 180]) + (random 30) - 15)] call NF_fnc_netCall;
                    [_veh, "setFuel", (0.1 + random 0.7)] call NF_fnc_netCall;
                    if (random 1 < (_cfg get "emptyLocked")) then { _veh setVehicleLock "LOCKED" };
                    if (random 1 < (_cfg get "emptyWheels")) then {
                        private _hp = ((getAllHitPointsDamage _veh) param [0, []]) select { ((toLower _x) find "wheel") >= 0 };
                        if (_hp isNotEqualTo []) then { [_veh, "setHitPointDamage", [selectRandom _hp, 1]] call NF_fnc_netCall };
                    };
                    [_veh] call NF_fnc_ambVehEH;
                    _veh enableDynamicSimulation true;
                    _vehs pushBack _veh;
                    _ok = true;
                };
            };
        };
    };

    if (_ok) then {
        NF_amb_n = NF_amb_n + 1;
        NF_amb_live pushBack (createHashMapFromArray [
            ["type", _type], ["side", _side], ["grps", _grps], ["vehs", _vehs], ["objs", []],
            ["site", -1], ["pos", _pos], ["born", time]
        ]);
        if (_type != "empty") then {
            ["AMB", format ["%1 (%2, %3) появился: %4, до игрока %5 м", _type, _side, _army, _pos call NF_fnc_placeName, round ((_players select 0) distance2D _pos)]] call NF_fnc_log;
        };
    };
    _ok
};

// ================= уборка =================

// [запись] → удалить всё, что к ней относится (кроме угнанной игроком техники и техники рядом с игроком)
NF_fnc_ambDelete = {
    params ["_rec"];
    private _players = (call NF_fnc_utilPlayers) select { alive _x };
    private _near = NF_amb_cfg get "keepVehNear";
    private _vehs = (_rec get "vehs") select { !isNull _x };
    private _keep = _vehs select {
        private _v = _x;
        (_v getVariable ["NF_amb_stolen", false])
            || { (_players findIf { (_x distance2D _v) < _near }) >= 0 }
            || { ((crew _v) findIf { [_x] call NF_fnc_isPlayerGroup }) >= 0 }
    };
    {
        private _g = _x;
        if (!isNull _g) then {
            {
                private _u = _x;
                if (!([_u] call NF_fnc_isPlayerGroup)) then {
                    private _v = objectParent _u;
                    if (isNull _v) then { deleteVehicle _u } else { _v deleteVehicleCrew _u };
                };
            } forEach (units _g);
        };
    } forEach (_rec get "grps");
    {
        private _v = _x;
        if !(_v in _keep) then {
            { _v deleteVehicleCrew _x } forEach (crew _v);
            deleteVehicle _v;
        };
    } forEach _vehs;
    { if (!isNull _x) then { deleteVehicle _x } } forEach (_rec get "objs");
    { if (!isNull _x && { count (units _x) == 0 }) then { deleteGroup _x } } forEach (_rec get "grps");
};

// ================= шаг цикла =================
NF_fnc_ambTick = {
    private _players = call NF_fnc_ambPlayers;
    if (_players isEqualTo []) exitWith {};
    private _cfg = NF_amb_cfg;
    private _k = [1, 0.5] select (missionNamespace getVariable ["NF_perfLow", false]);
    private _maxU = ceil ((_cfg get "maxUnits") * _k);
    private _hc = missionNamespace getVariable ["SX_hc", 0];
    private _maxG = NF_amb_groupBudget select (_hc min 3);
    private _maxV = ceil ((_cfg get "maxVeh") * _k);
    private _maxE = ceil ((_cfg get "maxEmpty") * _k);
    private _off = _cfg get "farOff";

    // ---- 1) уборка далёкого и мёртвого ----
    private _keep = [];
    {
        private _rec = _x;
        private _type = _rec get "type";
        if ((_rec get "site") < 0) then {
            // опорные точки записи: живые юниты, иначе техника, иначе место появления
            private _refs = [];
            { if (!isNull _x) then { { if (alive _x) then { _refs pushBack (getPosATL _x) } } forEach (units _x) } } forEach (_rec get "grps");
            private _vehs = (_rec get "vehs") select { !isNull _x && { !(_x getVariable ["NF_amb_stolen", false]) } };
            _rec set ["vehs", _vehs];
            private _gone = false;
            if (_refs isEqualTo []) then {
                // живых нет: без техники запись не нужна; с техникой — ждём, пока игрок уйдёт
                if (_vehs isEqualTo []) then { _gone = true } else { _refs = _vehs apply { getPosATL _x } };
            };
            if (!_gone) then {
                private _far = (_refs findIf { private _p = _x; (_players findIf { (_x distance2D _p) < _off }) >= 0 }) < 0;
                if (_far) then {
                    [_rec] call NF_fnc_ambDelete;
                    _gone = true;
                    if (_type != "empty") then { ["AMB", format ["%1 убран: далеко от игрока", _type]] call NF_fnc_log };
                };
            };
            if (!_gone) then { _keep pushBack _rec };
        } else {
            // блокпост: следим за потерями; убираем, когда игрок далеко и не видит
            private _site = NF_amb_sites select (_rec get "site");
            [_site] call NF_fnc_ambSiteState;
            private _pos = _site get "pos";
            private _asl = (AGLToASL _pos) vectorAdd [0, 0, 2];
            private _siteOff = _cfg get "siteOff";
            private _seen = (_players findIf {
                private _d = _x distance2D _pos;
                _d < _siteOff || { _d < (_siteOff + 500) && { !(terrainIntersectASL [eyePos _x, _asl]) } }
            }) >= 0;
            if (_seen) then {
                _keep pushBack _rec;
            } else {
                [_rec] call NF_fnc_ambDelete;
                _site set ["active", false];
                _site set ["rec", createHashMap];
                ["AMB", format ["блокпост №%1 убран из мира: осталось бойцов %2, состояние %3", _site get "id", _site get "left", _site get "state"]] call NF_fnc_log;
            };
        };
    } forEach NF_amb_live;
    NF_amb_live = _keep;

    (call NF_fnc_ambCount) params ["_u", "_g", "_v", "_e", "_f"];

    // ---- 2) блокпосты: не больше одного за шаг ----
    if (NF_amb_ready) then {
        private _on = _cfg get "siteOn";
        private _i = NF_amb_sites findIf {
            private _p = _x get "pos";
            !(_x get "active") && { (_x get "state") != "dead" } && { (_players findIf { (_x distance2D _p) < _on }) >= 0 }
        };
        if (_i >= 0 && { _g < (_maxG - 1) }) then {
            private _site = NF_amb_sites select _i;
            if ([_site, (_maxU + (_cfg get "siteOver")) - _u, _v < _maxV, _f] call NF_fnc_ambSpawnSite) then {
                (call NF_fnc_ambCount) params ["_u2", "_g2", "_v2", "_e2", "_f2"];
                _u = _u2; _g = _g2; _v = _v2; _e = _e2; _f = _f2;
            };
        };
    };

    // ---- 3) случайные группы: не больше одной за шаг и не чаще spawnGap ----
    if (time >= NF_amb_nextRoam) then {
        private _pp = getPosATL (_players select 0);
        private _deadZone = _pp call NF_fnc_ambDead;
        private _uRoom = _maxU - _u;
        private _cand = [];
        if (_g < _maxG) then {
            if (_uRoom >= 4 && { (["foot"] call NF_fnc_ambCountType) < (ceil (([_cfg get "wantFoot", _cfg get "wantFootDead"] select _deadZone) * _k)) }) then { _cand pushBack "foot" };
            if (_uRoom >= 2 && { (["op"] call NF_fnc_ambCountType) < (ceil ((_cfg get "wantOp") * _k)) }) then { _cand pushBack "op" };
            if (_uRoom >= 3 && { _v < _maxV }) then {
                if ((["motor"] call NF_fnc_ambCountType) < (ceil ((_cfg get "wantMotor") * _k))) then { _cand pushBack "motor" };
                // бронегруппа: редкая и не больше одной одновременно
                if (time >= NF_amb_nextArmor && { (["armor"] call NF_fnc_ambCountType) == 0 }) then {
                    if (random 1 < (_cfg get "armorChance")) then { _cand pushBack "armor" } else { NF_amb_nextArmor = time + (_cfg get "armorCheck") };
                };
            };
        };
        if (_e < _maxE) then { _cand pushBack "empty" };
        if (_cand isNotEqualTo []) then {
            private _type = selectRandom _cand;
            if ([_type, _players, _uRoom, _maxV - _v, _f] call NF_fnc_ambSpawnRoam) then {
                NF_amb_nextRoam = time + (_cfg get "spawnGap");
                if (_type == "armor") then { NF_amb_nextArmor = time + (_cfg get "armorGap") };
            };
        };
    };
};

// ================= функции для других модулей =================

// → копия списка точек блокпостов [[pos, state, side], ...]
NF_fnc_ambSites = {
    NF_amb_sites apply { [+(_x get "pos"), _x get "state", _x get "side"] }
};

// [pos, radius] → [[тип, pos, число живых, сторона], ...] живого окружения рядом
NF_fnc_ambNear = {
    params [["_pos", [0, 0, 0], [[]]], ["_radius", 1000, [0]]];
    private _res = [];
    {
        private _rec = _x;
        if ((_rec get "type") != "empty") then {
            private _n = [_rec] call NF_fnc_ambAliveN;
            if (_n > 0) then {
                private _p = _rec get "pos";
                // блокпост стоит на месте, остальные — там, где сейчас первый живой
                if ((_rec get "site") < 0) then {
                    {
                        if (!isNull _x) then {
                            private _i = (units _x) findIf { alive _x };
                            if (_i >= 0) then { _p = getPosATL ((units _x) select _i) };
                        };
                    } forEach (_rec get "grps");
                };
                if ((_p distance2D _pos) <= _radius) then { _res pushBack [_rec get "type", [_p select 0, _p select 1, 0], _n, _rec get "side"] };
            };
        };
    } forEach NF_amb_live;
    _res
};

// [pos] → ближайший патруль EAST идёт проверить точку. Можно звать из любого кода (без sleep).
NF_fnc_ambAlert = {
    params [["_pos", [], [[]]]];
    if (count _pos < 2) exitWith { false };
    if (time < (NF_amb_alertT + (NF_amb_cfg get "alertGap"))) exitWith { false };
    private _best = grpNull;
    private _bd = NF_amb_cfg get "alertRange";
    {
        private _rec = _x;
        if ((_rec get "side") == "EAST" && { (_rec get "type") in ["foot", "motor", "hunt", "armor"] }) then {
            {
                private _grp = _x;
                if (!isNull _grp) then {
                    private _i = (units _grp) findIf { alive _x };
                    if (_i >= 0) then {
                        private _d = ((units _grp) select _i) distance2D _pos;
                        if (_d < _bd) then { _bd = _d; _best = _grp };
                    };
                };
            } forEach (_rec get "grps");
        };
    } forEach NF_amb_live;
    if (isNull _best) exitWith {
        ["AMB", format ["тревога (%1): свободного патруля рядом нет", _pos call NF_fnc_placeName]] call NF_fnc_log;
        false
    };
    NF_amb_alertT = time;
    [_best, _pos] call NF_fnc_ambSendTo;
    ["AMB", format ["тревога (%1): патруль «%2» идёт проверить, до точки %3 м", _pos call NF_fnc_placeName, _best getVariable ["NF_amb", "?"], round _bd]] call NF_fnc_log;
    true
};

// [pos] → создать поисковую группу EAST (отделение + лёгкая машина) вне видимости и послать на точку
NF_fnc_ambHunt = {
    params [["_pos", [], [[]]]];
    if (count _pos < 2) exitWith { false };
    private _players = call NF_fnc_ambPlayers;
    if (_players isEqualTo []) exitWith { false };
    private _cfg = NF_amb_cfg;
    (call NF_fnc_ambCount) params ["_u", "_g", "_v"];
    private _hc = missionNamespace getVariable ["SX_hc", 0];
    private _groupCap = NF_amb_groupBudget select (_hc min 3);
    if (_g >= _groupCap) exitWith { false };
    private _k = [1, 0.5] select (missionNamespace getVariable ["NF_perfLow", false]);
    // поисковая группа важнее патрулей, но не превышает предел групп
    private _room = (ceil ((_cfg get "maxUnits") * _k)) + (_cfg get "siteOver") - _u;
    if (_room < 4) exitWith { false };
    // точка появления: дорога в 700–1300 м от цели, на земле EAST, вне видимости
    private _spot = [];
    for "_t" from 1 to 6 do {
        if (_spot isEqualTo []) then {
            private _c = _pos getPos [1200 + random 600, random 360];
            if (!surfaceIsWater _c && { _c call NF_fnc_ambInBelt } && { (_c call NF_fnc_ambOwner) == "EAST" }) then {
                private _r = [_c, 200] call NF_fnc_ambRoadPick;
                if (_r isNotEqualTo [] && { [_r select 0, _players, false] call NF_fnc_ambHidden }) then { _spot = _r };
            };
        };
    };
    if (_spot isEqualTo []) then {
        private _s = [_players, "forest"] call NF_fnc_ambFindSpot;
        if (_s isNotEqualTo [] && { ((_s select 0) call NF_fnc_ambOwner) == "EAST" }) then { _spot = _s };
    };
    if (_spot isEqualTo []) exitWith {
        ["AMB", "поисковая группа: нет скрытой точки появления"] call NF_fnc_log;
        false
    };
    _spot params ["_sp", "_dir"];
    private _army = [_sp, "EAST"] call NF_fnc_ambArmy;
    private _grps = [];
    private _vehs = [];
    private _grp = [_sp, "EAST", _army, (NF_amb_roles get "hunt") select [0, _room min 6], "hunt"] call NF_fnc_ambMakeGroup;
    if (isNull _grp) exitWith { false };
    _grps pushBack _grp;
    [_grp, _pos] call NF_fnc_ambSendTo;
    // лёгкая машина с пулемётом — отдельной группой, если есть место в бюджете техники
    private _vc = (NF_amb_cls get _army) getOrDefault ["light", ""];
    if (_vc != "" && { _v < (ceil ((_cfg get "maxVeh") * _k)) } && { (_room - (count (units _grp))) >= 2 }) then {
        private _vg = createGroup [SX_sideE, true];
        if (!isNull _vg && { _g + 1 < _groupCap }) then {
            _vg setVariable ["NF_amb", "hunt", true];
            private _veh = [_vc, _sp getPos [12, _dir], _dir, _vg] call NF_fnc_ambMakeVeh;
            if (isNull _veh) then {
                deleteGroup _vg;
            } else {
                [_vg, _pos] call NF_fnc_ambSendTo;
                _grps pushBack _vg;
                _vehs pushBack _veh;
            };
        };
    };
    NF_amb_live pushBack (createHashMapFromArray [
        ["type", "hunt"], ["side", "EAST"], ["grps", _grps], ["vehs", _vehs], ["objs", []],
        ["site", -1], ["pos", _sp], ["born", time]
    ]);
    ["AMB", format ["поисковая группа (%1) вышла из точки %2 к точке %3: бойцов %4, машин %5",
        _army, _sp call NF_fnc_placeName, _pos call NF_fnc_placeName, count (units _grp), count _vehs]] call NF_fnc_log;
    true
};

// ================= запуск =================
[] spawn {
    waitUntil { sleep 1; time > 2 };
    call NF_fnc_ambBuildSites;
    NF_ambSiteRoads = createHashMap;
    while {(missionNamespace getVariable ["NF_winner", ""]) == ""} do {
        call NF_fnc_ambTick;
        sleep (NF_amb_cfg get "tick");
    };
};
