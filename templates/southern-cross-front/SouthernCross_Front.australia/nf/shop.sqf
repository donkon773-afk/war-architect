// Командное меню: каталог и серверные действия (покупки, КШМ, станции, склады, логистика, отряды).
// Грузится на сервере и на клиенте; окно — menu.sqf. Всё оплачивается из общих пулов стороны (economy.sqf).
if (!isNil "NF_shopLoaded") exitWith {};
NF_shopLoaded = true;

NF_shop_cfg = createHashMapFromArray [
    ["baseR", 1400], ["depotR", 500], ["hqR", 500],      // м: зоны снабжения (база, склад БК, развёрнутая КШМ)
    ["buildFoe", 400],     // м: строить нельзя, если противник ближе
    ["mastCost", 120], ["relayCost", 70],                // eng: полевая мачта, ретранслятор
    ["mastGap", 1600],     // м: между своими мачтами
    ["mastMax", 8],
    ["teamMax", 12],        // бойцов в группе игрока
    ["squadMax", 5],       // отдельных отрядов игрока
    ["autoLow", 0.4],      // автозаказ: пул ниже этой доли стартового
    ["buyGap", 2]          // с между покупками
];

// каталог: [ключ, вкладка, название, пул, цена, вид, классы или составы]
// вид: man — боец; squad — отряд; veh — машина без экипажа; crew — машина с экипажем; air — авиация (только база);
//      static — стационарное с расчётом; hq — КШМ; radio — передвижная станция; mast/relay — антенна; depot — склад
NF_shop = [
    ["m_rifle", "inf", "Стрелок",                 "man", 25, "man", [["UK3CB_BAF_Rifleman_MTP", "B_Soldier_F"]]],
    ["m_med",   "inf", "Медик",                   "man", 30, "man", [["UK3CB_BAF_Medic_MTP", "B_medic_F"]]],
    ["m_mg",    "inf", "Пулемётчик (GPMG)",       "man", 35, "man", [["UK3CB_BAF_MGGPMG_MTP", "B_soldier_AR_F"]]],
    ["m_nlaw",  "inf", "Гранатомётчик NLAW",      "man", 40, "man", [["UK3CB_BAF_LAT_MTP", "B_soldier_LAT_F"]]],
    ["m_jav",   "inf", "Оператор Javelin",        "man", 55, "man", [["UK3CB_BAF_MAT_MTP", "B_soldier_AT_F"]]],
    ["m_aa",    "inf", "Зенитчик (ПЗРК)",         "man", 55, "man", [["CUP_B_USMC_Soldier_AA", "B_soldier_AA_F"]]],
    ["m_dmr",   "inf", "Марксман",                "man", 35, "man", [["UK3CB_BAF_Marksman_MTP", "B_soldier_M_F"]]],
    ["m_eng",   "inf", "Сапёр-инженер",           "man", 35, "man", [["UK3CB_BAF_Engineer_MTP", "B_engineer_F"]]],
    ["m_ro",    "inf", "Радист с ранцевой рацией", "man", 45, "man", [["UK3CB_BAF_RO_MTP", "B_soldier_F"]]],
    ["s_sect",  "inf", "Отделение (8)",           "man", 240, "squad", ["UK3CB_BAF_SC_MTP", "UK3CB_BAF_RO_MTP", "UK3CB_BAF_MGGPMG_MTP", "UK3CB_BAF_LAT_MTP", "UK3CB_BAF_Medic_MTP", "UK3CB_BAF_Grenadier_MTP", "UK3CB_BAF_Rifleman_MTP", "UK3CB_BAF_Marksman_MTP"]],
    ["s_at",    "inf", "Расчёт ПТ: Javelin (4)",  "man", 180, "squad", ["UK3CB_BAF_SC_MTP", "UK3CB_BAF_MAT_MTP", "UK3CB_BAF_MAT_MTP", "UK3CB_BAF_MATC_MTP"]],
    ["s_aa",    "inf", "Расчёт ПЗРК (3)",         "man", 150, "squad", ["CUP_B_USMC_Soldier_AA", "CUP_B_USMC_Soldier_AA", "UK3CB_BAF_Rifleman_MTP"]],
    ["s_rec",   "inf", "Разведка с радистом (4)", "man", 150, "squad", ["UK3CB_BAF_SC_MTP", "UK3CB_BAF_RO_MTP", "UK3CB_BAF_Marksman_MTP", "UK3CB_BAF_Pointman_MTP"]],

    ["v_lr",    "veh", "Land Rover (транспорт)",  "light", 110, "veh",  [["CUP_B_LR_Transport_GB_W", "B_MRAP_01_F"]]],
    ["v_jack",  "veh", "Jackal 2 с пулемётом",    "light", 200, "crew", [["CUP_B_Jackal2_L2A1_GB_W", "B_MRAP_01_hmg_F"]]],
    ["v_mast",  "veh", "Mastiff с пулемётом",     "light", 260, "crew", [["CUP_B_Mastiff_HMG_GB_W", "B_MRAP_01_hmg_F"]]],
    ["v_lav",   "veh", "LAV-25",                  "light", 525, "crew", [["CUP_B_LAV25_green", "B_APC_Wheeled_01_cannon_F"]]],
    ["v_war",   "veh", "БМП Warrior",             "light", 700, "crew", [["UK3CB_BAF_Warrior_A3_W_MTP", "CUP_B_FV510_GB_W", "B_APC_Tracked_01_rcws_F"]]],
    ["v_cv9030","veh", "БМП CV9030 с активной защитой", "light", 863, "crew", [["BCS_CV9030_F"]]],
    ["v_chal",  "veh", "Танк Challenger 2",       "heavy", 900, "crew", [["CUP_B_Challenger2_Woodland_BAF", "B_MBT_01_cannon_F"]]],
    ["v_abr",   "veh", "Танк M1A1 FEP",           "heavy", 900, "crew", [["CUP_B_M1A1FEP_Woodland_USMC", "B_MBT_01_TUSK_F"]]],
    ["v_truck", "veh", "Грузовик MTVR",           "eng", 100, "veh",  [["CUP_B_MTVR_USMC", "B_Truck_01_covered_F"]]],
    ["v_ammo",  "veh", "MTVR с боеприпасами",     "eng", 150, "veh",  [["CUP_B_MTVR_Ammo_USMC", "B_Truck_01_ammo_F"]]],
    ["v_fuel",  "veh", "MTVR-топливозаправщик",   "eng", 130, "veh",  [["CUP_B_MTVR_Refuel_USMC", "B_Truck_01_fuel_F"]]],
    ["v_rep",   "veh", "MTVR-ремонтный",          "eng", 150, "veh",  [["CUP_B_MTVR_Repair_USMC", "B_Truck_01_Repair_F"]]],

    ["a_uav",   "air", "БПЛА-разведчик Darter",   "air", 120, "air", [["B_UAV_01_F"]]],
    ["a_crocus_at", "air", "FPV-дрон Crocus AT",  "air", 70, "air", [["B_Crocus_AT"]]],
    ["a_crocus_ap", "air", "FPV-дрон Crocus AP",  "air", 70, "air", [["B_Crocus_AP"]]],
    ["a_mavic", "air", "Квадрокоптер Mavic 3",    "air", 120, "air", [["Mavic_3_BLU"]]],
    ["a_reap",  "air", "Ударный БПЛА",            "air", 1000, "air", [["B_UAV_02_dynamicLoadout_F"]]],
    ["a_wild",  "air", "Вертолёт Wildcat",        "air", 700, "air", [["CUP_B_AW159_GB", "B_Heli_Light_01_F"]]],
    ["a_chin",  "air", "Вертолёт Chinook",        "air", 800, "air", [["CUP_B_CH47F_GB", "B_Heli_Transport_03_F"]]],
    ["a_viper", "air", "Ударный AH-1Z",           "air", 1300, "air", [["CUP_B_AH1Z_Dynamic_USMC", "B_Heli_Attack_01_dynamicLoadout_F"]]],
    ["a_a10",   "air", "Штурмовик A-10C",         "air", 1500, "air", [["USAF_A10", "B_Plane_CAS_01_dynamicLoadout_F"]]],
    ["a_hornet","air", "F/A-18E",                 "air", 1700, "air", [["JS_JC_FA18E", "B_Plane_Fighter_01_F"]]],

    ["t_mg",    "sta", "Пулемёт M2 на станке",    "static", 120, "static", [["CUP_B_M2StaticMG_USMC", "B_HMG_01_high_F"]]],
    ["t_gmg",   "sta", "Гранатомёт Mk19",         "static", 140, "static", [["CUP_B_MK19_TriPod_USMC", "B_GMG_01_high_F"]]],
    ["t_tow",   "sta", "ПТРК TOW-2",              "static", 200, "static", [["CUP_B_TOW2_TriPod_USMC", "B_static_AT_F"]]],
    ["t_mort",  "sta", "Миномёт 81 мм",           "arty", 400, "static", [["CUP_B_M252_USMC", "B_Mortar_01_F"]]],
    ["t_m777",  "sta", "Гаубица M777",            "arty", 1000, "static", [["pook_M777_BAF", "B_Mortar_01_F"]]],
    ["t_mlrs",  "sta", "РСЗО MLRS",               "mlrs", 1000, "crew",   [["pook_MLRS_BAF", "B_MBT_01_mlrs_F"]]],
    ["t_sting", "sta", "ПЗРК Stinger на станке",  "static", 350, "static", [["CUP_B_Stinger_AA_pod_Base_USMC", "B_static_AA_F"]]],
    ["t_aven",  "sta", "ЗРК Avenger",             "static", 900, "crew",   [["CUP_B_nM1097_AVENGER_USMC_WDL", "B_APC_Tracked_01_AA_F"]]],
    ["t_lavad", "sta", "ЗРАК LAV-AD",             "static", 1000, "crew",  [["LAVAD_B_LAV_AD", "B_APC_Tracked_01_AA_F"]]],
    ["t_nas",   "sta", "ЗРК NASAMS",              "static", 1500, "static", [["pook_NASAMS_battery", "E22_B_JC_W_SAM_system_01_F", "B_SAM_System_01_F"]]],
    ["t_pac2",  "sta", "Patriot PAC-2",           "static", 1800, "static", [["pook_MIM104_PAC2_Base", "B_SAM_System_03_F"]]],
    ["t_pac3",  "sta", "Patriot PAC-3 (ПРО)",     "static", 2600, "static", [["pook_MIM104_PAC3", "B_SAM_System_03_F"]]],
    ["t_radar", "sta", "РЛС",                     "static", 600, "static", [["B_Radar_System_01_F"]]],
    ["t_sania", "sta", "Глушилка на треноге",     "static", 600, "static", [["Sania_with_tripod"]]],
    ["t_bunk",  "sta", "Дот из мешков",           "eng", 60, "prop", [["Land_BagBunker_Small_F"]]],
    ["t_hbar",  "sta", "Стена HESCO",             "eng", 40, "prop", [["Land_HBarrier_Big_F"]]],

    ["m_gren", "inf", "Гренадер КМП США", "man", 32, "man", [["CUP_B_USMC_Soldier_GL", "B_Soldier_GL_F"]]],
    ["m_corps", "inf", "Санитар КМП США", "man", 32, "man", [["CUP_B_USMC_Medic", "B_medic_F"]]],
    ["m_m40", "inf", "Снайпер M40A3 (КМП США)", "man", 48, "man", [["CUP_B_USMC_Sniper_M40A3"]]],
    ["m_m107", "inf", "Снайпер M107 (КМП США)", "man", 58, "man", [["CUP_B_USMC_Sniper_M107"]]],
    ["m_spot", "inf", "Наблюдатель КМП США", "man", 35, "man", [["CUP_B_USMC_Spotter", "B_spotter_F"]]],
    ["m_uav", "inf", "Оператор БПЛА", "man", 40, "man", [["CUP_B_FR_Soldier_UAV", "B_soldier_UAV_F"]]],
    ["m_eod", "inf", "Специалист по взрывчатке", "man", 40, "man", [["B_soldier_exp_F"]]],
    ["m_recon", "inf", "Разведчик со снаряжением", "man", 42, "man", [["B_recon_F"]]],
    ["m_wire", "inf", "Связист 3CB (офицер группы)", "man", 40, "man", [["UK3CB_BAF_SC_MTP", "B_Soldier_SL_F"]]],
    ["m_cupeng", "inf", "Инженер КМП США", "man", 42, "man", [["CUP_B_USMC_Engineer", "B_engineer_F"]]],
    ["s_marine", "inf", "Огневая группа КМП США (6)", "man", 185, "squad", ["CUP_B_USMC_Soldier_TL", "CUP_B_USMC_Soldier_GL", "CUP_B_USMC_Soldier_AR", "CUP_B_USMC_Soldier_LAT", "CUP_B_USMC_Medic", "CUP_B_USMC_Soldier"]],
    ["s_medevac", "inf", "Медицинская группа (3)", "man", 95, "squad", ["CUP_B_USMC_Medic", "B_medic_F", "B_Soldier_F"]],
    ["s_observe", "inf", "Снайперская пара (2)", "man", 83, "squad", ["CUP_B_USMC_Sniper_M40A3", "CUP_B_USMC_Spotter"]],
    ["s_eng", "inf", "Группа инженеров и сапёров (4)", "man", 130, "squad", ["CUP_B_USMC_Engineer", "B_engineer_F", "B_soldier_exp_F", "B_Soldier_F"]],
    ["v_hmmwv", "veh", "HMMWV с M2", "light", 225, "crew", [["CUP_B_M1151_M2_USMC"]]],
    ["v_stryker", "veh", "Stryker M1126 (M2)", "light", 610, "crew", [["CUP_B_M1126_ICV_M2_Woodland"]]],
    ["v_amb", "veh", "Санитарный Stryker M1133", "eng", 280, "veh", [["CUP_B_M1133_MEV_Woodland"]]],
    ["v_aav", "veh", "Амфибия AAV-7A1", "light", 650, "crew", [["CUP_B_AAV_USMC"]]],
    ["v_bradley", "veh", "БМП M2 Bradley", "light", 750, "crew", [["CUP_B_M2Bradley_USA_W"]]],
    ["a_med", "air", "UH-60M · санитарный", "air", 710, "air", [["CUP_B_UH60M_Unarmed_FFV_MEV_US"]]],
    ["a_ah64", "air", "AH-64D Apache", "air", 1450, "air", [["CUP_B_AH64D_DL_USA"]]],
    ["a_av8", "air", "AV-8B Harrier II", "air", 1400, "air", [["CUP_B_AV8B_DYN_USMC"]]],
    ["a_scalp_baf", "air", "Typhoon RAF · SCALP / Storm Shadow", "air", 2450, "air", [["pook_EF2000_BAF"]]],
    ["a_scalp_ger", "air", "Eurofighter (коалиция) · SCALP", "air", 2450, "air", [["pook_EF2000_GER"]]],
    ["t_pook_nas", "sta", "POOK · NASAMS, пусковая", "static", 1400, "static", [["pook_NASAMS_US", "pook_NASAMS_BASE"]]],
    ["t_pook_hawk", "sta", "POOK · MIM-23 HAWK, пусковая", "static", 1250, "static", [["pook_MIM23_US", "pook_MIM23_root"]]],
    ["t_pook_meads", "sta", "POOK · MEADS, пусковая", "static", 2300, "static", [["pook_MEADS_GER", "pook_MEADS_base"]]],
    ["t_pook_radar53", "sta", "POOK · Patriot AN/MPQ-53, РЛС", "static", 800, "static", [["POOK_ANMPQ53_US", "POOK_ANMPQ53_Base"]]],
    ["t_pook_radar64", "sta", "POOK · NASAMS AN/MPQ-64 Sentinel, РЛС", "static", 680, "static", [["POOK_ANMPQ64_US", "pook_ANMPQ64_base"]]],
    ["t_pook_radar61", "sta", "POOK · HAWK AN/MPQ-61, РЛС", "static", 620, "static", [["pook_ANMPQ61_US", "pook_ANMPQ61_root"]]],
    ["t_pook_radar50", "sta", "POOK · HAWK AN/MPQ-50, обзорная РЛС", "static", 580, "static", [["pook_ANMPQ50_US", "pook_ANMPQ50_root"]]],

    ["r_hq",    "com", "КШМ (точка возрождения и снабжения)", "light", 600, "hq",    [["CUP_B_M113A3_HQ_olive_USA", "CUP_B_LAV25_HQ_green", "B_Truck_01_box_F"]]],
    ["r_mob",   "com", "Передвижная радиостанция",  "eng", 250, "radio", [["CUP_B_LAV25_HQ_green", "CUP_B_M1130_CV_M2_Woodland", "B_Truck_01_box_F"]]],
    ["r_mast",  "com", "Полевая мачта OE-349",      "eng", 120, "mast",  [["pook_OE349", "Land_TTowerSmall_2_F"]]],
    ["r_relay", "com", "Переносной ретранслятор",   "eng", 70, "relay", [["OmniDirectionalAntenna_01_olive_F", "Land_TTowerSmall_1_F"]]],
    ["r_fpvrelay", "com", "Ретранслятор FPV",       "eng", 70, "relay", [["FPV_Retranslator"]]],
    ["r_pack",  "com", "Ранцевая рация (себе)",     "eng", 15, "pack",  [["tf_rt1523g_green", "UK3CB_BAF_B_Bergen_MTP_Radio_H_A", "B_RadioBag_01_wdl_F"]]],
    ["r_hand",  "com", "Носимая рация (себе)",      "eng", 5, "hand",   [[]]],
    ["l_depot", "com", "Склад боекомплекта (точка на карте)", "eng", 300, "depot", [[]]]
];

NF_fnc_shopItem = {
    private _k = _this;
    if (!isNil "NF_catalogItems" && {_k in NF_catalogItems}) exitWith {NF_catalogItems get _k};
    if (_k find "cfg_" == 0 && {count _k <= 180} && {!isNil "NF_fnc_catalogEntry"}) exitWith {[configFile >> "CfgVehicles" >> (_k select [4])] call NF_fnc_catalogEntry};
    private _i = NF_shop findIf { (_x select 0) == _k };
    if (_i < 0) then { [] } else { NF_shop select _i }
};

// SCALP из POOK EF-2000: планер и допустимый пилон проверяются до оплаты.
NF_shopPylonCache = createHashMap;
NF_fnc_shopScalpPylons = {
    private _type = _this;
    if (_type in NF_shopPylonCache) exitWith {NF_shopPylonCache get _type};
    if !(isClass (configFile >> "CfgVehicles" >> _type)) exitWith {[]};
    private _pylons = _type getCompatiblePylonMagazines 0;
    private _slots = [];
    {if ("EF2K_SCALP_mag1x" in _x) then {_slots pushBack (_forEachIndex + 1)}} forEach _pylons;
    NF_shopPylonCache set [_type,_slots];
    _slots
};
NF_fnc_shopCanBuy = {
    params ["_item"];
    _item params ["_key","","","","","_kind","_list"];
    if (_kind in ["depot","hand","squad"]) exitWith {true};
    private _cls = [(_list select 0)] call NF_fnc_firstClass;
    _cls != "" && {(_key find "a_scalp_" != 0) || {(_cls call NF_fnc_shopScalpPylons) isNotEqualTo []}}
};
NF_fnc_shopFit = {
    params ["_v","_key"];
    if (isNull _v) exitWith {false};
    if (_key find "a_scalp_" != 0) exitWith {true};
    private _slots = (typeOf _v) call NF_fnc_shopScalpPylons;
    {_v setPylonLoadout [_x,"EF2K_SCALP_mag1x",false,[]]} forEach (_slots select [0,2]);
    "EF2K_SCALP_mag1x" in (getPylonMagazines _v)
};

// ответ сервера клиенту
NF_fnc_shopReply = {
    params [["_ok", false, [false]], ["_text", "", [""]]];
    if (!hasInterface) exitWith {};
    if (isNil "NF_fnc_menuNote") then { systemChat _text } else { [_text, _ok] call NF_fnc_menuNote };
};

// клиент: выдать рацию себе
NF_fnc_shopGear = {
    params ["_u", "_kind", "_cls"];
    if (!local _u) exitWith {};
    if (_kind == "pack") then {
        _u addBackpack _cls;      // прежний рюкзак движок кладёт на землю вместе с содержимым
    } else {
        _u linkItem "ItemRadio";
    };
};

// ключи сохранённых КШМ: на клиенте видны через переменные машины
NF_fnc_hqDeployed = { _this getVariable ["NF_hq", false] && {_this getVariable ["NF_hqOn", false]} && {alive _this} };

// ================= сервер =================
if (isServer) then {
    NF_hqs = [];                   // КШМ (объекты)
    NF_mySquads = [];              // отдельные отряды игрока (группы)
    NF_logAuto = createHashMap;    // сторона → список пулов для автозаказа снабжения
    NF_shopLast = createHashMap;
    NF_shopActive = 0;
    publicVariable "NF_hqs"; publicVariable "NF_mySquads"; publicVariable "NF_logAuto";

    // позиция → [название зоны, центр] или []: где можно получать купленное
    NF_fnc_shopZone = {
        params ["_p", "_side"];
        private _c = NF_shop_cfg;
        private _b = _side call NF_fnc_basePos;
        if (_p distance2D _b < (_c get "baseR")) exitWith { ["база", _b] };
        private _hq = NF_hqs findIf { !isNull _x && {_x call NF_fnc_hqDeployed} && {_x distance2D _p < (_c get "hqR")} };
        if (_hq >= 0) exitWith { ["КШМ", getPosATL (NF_hqs select _hq)] };
        if (!isNil "NF_fnc_nearestDepot") then {
            ([_p, _side] call NF_fnc_nearestDepot) params ["_d", "_dist"];
            if (!(_d isEqualType objNull) && {_dist < (_c get "depotR")}) then { [format ["склад №%1", _d get "id"], _d get "pos"] } else { [] }
        } else { [] }
    };

    NF_fnc_shopSpot = {
        params ["_c", "_cls", ["_min", 12], ["_max", 110]];
        private _p = [];
        for "_i" from 1 to 12 do {
            private _q = _c getPos [_min + random (_max - _min), random 360];
            private _e = _q findEmptyPosition [0, 25, _cls];
            if (_e isNotEqualTo [] && {!surfaceIsWater _e} && {((surfaceNormal _e) select 2) > 0.92} && {isNil "NF_fnc_onRunway" || {!([_e] call NF_fnc_onRunway)}}) exitWith { _p = _e };
        };
        if (_p isEqualTo []) then {
            private _e = _c findEmptyPosition [_min, _max + 60, _cls];
            if (_e isNotEqualTo [] && {!surfaceIsWater _e} && {((surfaceNormal _e) select 2) > 0.88} && {isNil "NF_fnc_onRunway" || {!([_e] call NF_fnc_onRunway)}}) then { _p = _e };
        };
        _p
    };

    // [генерал, группа, категория, цена] — передать группу генералу (регистрация в ядре войны)
    NF_fnc_shopToGen = {
        params ["_gen", "_grp", "_cat", "_price"];
        if !(call NF_fnc_warOn) exitWith { false };
        if !(_gen in A3W_gens) exitWith { false };
        private _cars = [];
        { if (vehicle _x != _x) then { _cars pushBackUnique vehicle _x } } forEach units _grp;
        private _o = A3W_gens get _gen;
        if (!isNil "A3W_fnc_genStats" && {!isNil "A3W_fnc_catCount"}) then {
            ([_gen] call A3W_fnc_genStats) params ["", "_men", "_nv"];
            private _addMen = { alive _x } count units _grp;
            private _cap = (_o getOrDefault ["caps", createHashMap]) getOrDefault [_cat, -1];
            private _addCat = if (_cat == "infantry") then { _addMen } else { count _cars };
            if (_men + _addMen > (_o getOrDefault ["unitCap", A3W_unitCap]) || {_nv + count _cars > (_o getOrDefault ["vehCap", A3W_vehCap])}
                || {_cap >= 0 && {([_gen, _cat] call A3W_fnc_catCount) + _addCat > _cap}}) then { _o = createHashMap };
        };
        if (count _o == 0) exitWith { false };
        private _id = A3W_nextGid;
        A3W_nextGid = A3W_nextGid + 1;
        { _grp setVariable _x } forEach [["A3W_gen", _gen, true], ["A3W_id", _id, true], ["A3W_cat", _cat, true], ["A3W_task", "idle", true], ["NF_mine", nil, true]];
        private _vs = [];
        { _x setVariable ["A3W_gen", _gen]; if (vehicle _x != _x) then { _vs pushBackUnique vehicle _x } } forEach units _grp;
        { _x setVariable ["A3W_gen", _gen]; _x setVariable ["A3W_price", _price]; _x setVariable ["A3W_cat", _cat]; ((A3W_gens get _gen) get "vehs") pushBack _x } forEach _vs;
        A3W_groups set [_id, _grp];
        [[_gen], format ["Группа игрока передала вам подкрепление: G%1 (%2)", _id, _cat]] call A3W_fnc_event;
        true
    };
    NF_fnc_shopGenOf = {
        params ["_pool", "_side"];
        private _n = switch (_pool) do { case "man": { 1 }; case "eng": { 1 }; case "light": { 2 }; case "heavy": { 2 }; case "air": { 3 }; case "arty": { 4 }; case "mlrs": { 4 }; default { 3 }; };
        format ["%1%2", ["W", "E"] select (_side == "EAST"), _n]
    };

    // сторона → [позиция, курс] начала полосы её базы, если там свободно; курс взлёта — против ilsDirection
    NF_fnc_shopRunway = {
        params ["_side"];
        private _b = _side call NF_fnc_basePos;
        private _w = configFile >> "CfgWorlds" >> worldName;
        private _res = [];
        private _bd = 2500;
        {
            private _ip = getArray (_x >> "ilsPosition");
            private _id = getArray (_x >> "ilsDirection");
            if (count _ip >= 2 && {count _id >= 3} && {(_ip select 0) isEqualType 0} && {(_id select 0) isEqualType 0}) then {
                private _d = [_ip select 0, _ip select 1, 0] distance2D _b;
                if (_d < _bd) then { _bd = _d; _res = [[_ip select 0, _ip select 1, 0.3], (-(_id select 0)) atan2 (-(_id select 2))] };
            };
        } forEach ([_w] + ("true" configClasses (_w >> "SecondaryAirports")));
        if (_res isNotEqualTo [] && {((_res select 0) nearEntities [["AllVehicles"], 45]) findIf { !(_x isKindOf "CAManBase") } >= 0}) then { _res = [] };
        _res
    };

    NF_fnc_shopCrew = {
        params ["_v", "_side"];
        createVehicleCrew _v;
        if (crew _v isEqualTo []) exitWith { grpNull };
        private _g = createGroup [_side call NF_fnc_sideObj, true];
        [(crew _v), "joinSilent", _g] call NF_fnc_netCall;
        [_g, "addVehicle", _v] call NF_fnc_netCall;
        _g
    };

    // отряд игрока: учёт и имя
    NF_fnc_shopOwn = {
        params ["_g", "_name"];
        NF_mySeq = (missionNamespace getVariable ["NF_mySeq", 0]) + 1;
        _g setGroupIdGlobal [format ["Свой-%1 %2", NF_mySeq, _name]];
        _g setVariable ["NF_mine", true, true];
        NF_mySquads pushBack _g;
        publicVariable "NF_mySquads";
    };

    // [сторона] → группа одного из находящихся в игре игроков этой стороны
    NF_fnc_shopSidePlayerGroup = {
        params [["_side", "", [""]]];
        private _players = (call NF_fnc_utilPlayers) select { alive _x && {(_x call NF_fnc_sideStr) == _side} };
        if (_players isEqualTo []) then { grpNull } else { group (_players select 0) }
    };

    // проверка доступа: [юнит] → "" или причина
    NF_fnc_shopDeny = {
        params ["_pl"];
        if (isNull _pl || {!alive _pl} || {!isPlayer _pl}) exitWith { "нет доступа" };
        if (isRemoteExecuted && {owner _pl != remoteExecutedOwner}) exitWith { "нет доступа" };
        if (NF_winner != "") exitWith { "война окончена" };

        ""
    };

    // покупка: [игрок, ключ, куда ("team" | "own" | "gen"), точка на карте]
    NF_fnc_shopBuy = {
        NF_shopActive = NF_shopActive + 1;
        private _caught = false;
        try {_this call NF_fnc_shopBuyPerform} catch {_caught = true};
        NF_shopActive = (NF_shopActive - 1) max 0;
        if (_caught) then {["SHOP","Ошибка внутри покупки."] call NF_fnc_log};
    };
    NF_fnc_shopBuyPerform = {
        params [["_pl", objNull, [objNull]], ["_key", "", [""]], ["_dest", "own", [""]], ["_at", [], [[]]]];
        if (!isServer) exitWith {};
        private _say = { params ["_ok", "_t"]; [_ok, _t] remoteExec ["NF_fnc_shopReply", _pl] };
        private _why = [_pl] call NF_fnc_shopDeny;
        if (_why != "") exitWith { [false, _why] call _say };
        private _it = _key call NF_fnc_shopItem;
        if (_it isEqualTo []) exitWith { [false, "нет такой позиции"] call _say };
        if !([_it] call NF_fnc_shopCanBuy) exitWith {[false,"Модификация или совместимые пилоны этого образца не загружены."] call _say};
        _it params ["", "", "_title", "_pool", "_price", "_kind", "_list"];
        private _uid = getPlayerUID _pl;
        // функция идёт по кадрам: проверка и отметка времени — одним куском, иначе двойной щелчок пройдёт дважды
        private _fast = false;
        isNil {
            _fast = time - (NF_shopLast getOrDefault [_uid, -10]) < (NF_shop_cfg get "buyGap");
            if (!_fast) then { NF_shopLast set [_uid, time] };
        };
        if (_fast) exitWith { [false, "не так быстро"] call _say };
        private _side = _pl call NF_fnc_sideStr;
        private _have = [_side, _pool] call NF_fnc_poolGet;
        private _pname = _pool call NF_fnc_econName;
        if (_have < _price) exitWith { [false, format ["мало очков «%1»: нужно %2, есть %3. Закажите рейс во вкладке «Логистика».", _pname, _price, floor _have]] call _say };
        if ((missionNamespace getVariable ["NF_perfPlyBlock", false]) && {_kind in ["man", "squad", "crew", "static", "air"]}) exitWith { [false, "на карте предел ИИ: покупки откроются после потерь"] call _say };
        private _pos = getPosATL _pl;

        // склад БК — через общий модуль складов (сам проверяет место и списывает)
        if (_kind == "depot") exitWith {
            if (count _at < 2) exitWith { [false, "укажите точку на карте"] call _say };
            private _g = ["W1", "E1"] select (_side == "EAST");
            private _r = [_g, [_at select 0, _at select 1]] call NF_fnc_depotBuild;
            [(_r select 0) == "ok", _r select 1] call _say;
        };
        // антенны ставятся там, где стоит игрок
        if (_kind in ["mast", "relay", "prop"]) exitWith {
            if ((_pos call NF_fnc_ownerAt) != _side) exitWith { [false, "ставить можно только на своей территории"] call _say };
            private _foe = (_side call NF_fnc_enemyOf) call NF_fnc_sideObj;
            private _fr = NF_shop_cfg get "buildFoe";
            if ((_pos nearEntities [["CAManBase", "LandVehicle"], _fr]) findIf { side (group _x) == _foe && {alive _x} } >= 0) exitWith { [false, "рядом противник"] call _say };
            if (_kind == "mast") then {
                private _near = NF_netMobiles findIf { (_x get "kind") == "mast" && {alive (_x get "obj")} && {(_x get "obj") distance2D _pos < (NF_shop_cfg get "mastGap")} };
                if (_near >= 0) exitWith { _why = format ["ближе %1 м уже стоит мачта", NF_shop_cfg get "mastGap"] };
                if ({ (_x get "kind") == "mast" && {alive (_x get "obj")} } count NF_netMobiles >= (NF_shop_cfg get "mastMax")) then { _why = "больше мачт ставить нельзя" };
            };
            if (_why != "") exitWith { [false, _why] call _say };
            private _cls = [_list select 0] call NF_fnc_firstClass;
            if (_cls == "") exitWith { [false, "нет подходящего класса в модах"] call _say };
            private _p = _pos getPos [[5, 8] select (_kind == "mast"), getDir _pl];
            private _o = createVehicle [_cls, [_p select 0, _p select 1, 0], [], 0, "CAN_COLLIDE"];
            if (isNull _o) exitWith { [false, "не удалось поставить"] call _say };
            [_o, "setDir", (getDir _pl)] call NF_fnc_netCall;
            [_o, "setPosATL", [_p select 0, _p select 1, 0]] call NF_fnc_netCall;
            NF_shopLast set [_uid, time];
            [_side, _pool, -_price, "меню: " + _title] call NF_fnc_poolAdd;
            // первые секунды физика ставит мачту на грунт: без защиты она ломалась о соседние объекты
            [_o, "allowDamage", false] call NF_fnc_netCall;
            [_o] spawn { params ["_o"]; sleep 8; if (!isNull _o) then { [_o, "allowDamage", true] call NF_fnc_netCall } };
            if (_kind in ["mast", "relay"]) then {
                private _n = { (_x get "kind") == _kind } count NF_netMobiles;
                [_kind, _side, _o, format ["%1 %2", ["Ретранслятор", "Мачта"] select (_kind == "mast"), _n + 1]] call NF_fnc_netAdd;
                [] call NF_fnc_netRebuild;
            };
            [true, format ["%1: установлено, −%2 %3", _title, _price, _pname]] call _say;
        };

        private _zone = [_pos, _side] call NF_fnc_shopZone;
        if (_zone isEqualTo []) exitWith { [false, "получить купленное можно у базы, своего склада БК или развёрнутой КШМ"] call _say };
        if (_kind == "air" && {(_zone select 0) != "база"}) exitWith { [false, "авиация — только на базе"] call _say };
        if (_kind == "pack" || {_kind == "hand"}) exitWith {
            private _cls = if (_kind == "pack") then { [_list select 0] call NF_fnc_firstClass } else { "" };
            if (_kind == "pack" && {_cls == ""}) exitWith { [false, "нет подходящего класса ранцевой рации"] call _say };
            NF_shopLast set [_uid, time];
            [_side, _pool, -_price, "меню: " + _title] call NF_fnc_poolAdd;
            [_pl, _kind, _cls] remoteExec ["NF_fnc_shopGear", _pl];
            [true, format ["%1 выдана", _title]] call _say;
        };

        // очки списываются до создания: бойцы появляются по кадрам, и другая покупка не потратит тот же остаток
        private _paid = false;
        isNil {
            if (([_side, _pool] call NF_fnc_poolGet) >= _price) then {
                [_side, _pool, -_price, "меню: " + _title] call NF_fnc_poolAdd;
                _paid = true;
            };
        };
        if (!_paid) exitWith { [false, format ["мало очков «%1»", _pname]] call _say };
        private _warm = [_list select 0] call { params ["_l"]; if (_l isEqualType []) then { [_l] call NF_fnc_firstClass } else { "" } };
        if (canSuspend && {!isNil "NF_fnc_warm"} && {_kind in ["veh", "crew", "air", "static", "hq", "radio"]}) then { if (_warm call NF_fnc_warm) then { sleep 0.5 } };
        private _c = _zone select 1;
        private _grp = grpNull;
        private _veh = objNull;
        private _cat = "infantry";
        if (_kind in ["man","squad","crew","static","air"] && {missionNamespace getVariable ["NF_perfPlyBlock",false]}) exitWith {
            [_side,_pool,_price,"возврат: бюджет ИИ"] call NF_fnc_poolAdd;
            [false,"Лимит активного ИИ. Покупка этого экипажа временно недоступна."] call _say;
        };
        if (_kind == "man") then {
            private _cls = [_list select 0] call NF_fnc_firstClass;
            if (_cls == "") exitWith { _why = "нет подходящего класса в модах" };
            if (_dest == "team" && {({ alive _x } count units (group _pl)) >= (NF_shop_cfg get "teamMax")}) exitWith { _why = format ["в группе уже %1 бойцов", NF_shop_cfg get "teamMax"] };
            private _p = [_pos, _cls, 4, 25] call NF_fnc_shopSpot;
            if (_p isEqualTo []) then { _p = _pos };
            if (_dest == "team") then {
                private _u = [group _pl, [_cls, _p, [], 2, "NONE"]] call NF_fnc_utilCreateMan;
                if (isNull _u) exitWith { _why = "не удалось создать бойца" };
                if (!isMultiplayer) then { [_u] remoteExec ["addSwitchableUnit", _pl] };
            } else {
                _grp = createGroup [_side call NF_fnc_sideObj, true];
                if (isNull _grp || {isNull ([_grp, [_cls, _p, [], 2, "NONE"]] call NF_fnc_utilCreateMan)}) then { _why = "не удалось создать бойца" };
            };
        };
        if (_kind == "squad") then {
            if (_dest == "own" && {({ ({ alive _x } count units _x) > 0 } count NF_mySquads) >= (NF_shop_cfg get "squadMax")}) exitWith { _why = format ["у вас уже %1 отрядов", NF_shop_cfg get "squadMax"] };
            if (_dest == "team" && {({ alive _x } count units (group _pl)) + count _list > (NF_shop_cfg get "teamMax")}) exitWith { _why = "отряд не помещается в вашу группу: возьмите его отдельным или передайте генералу" };
            private _p = [_pos, "B_Soldier_F", 8, 40] call NF_fnc_shopSpot;
            if (_p isEqualTo []) then { _p = _pos };
            private _made = [];
            _grp = createGroup [_side call NF_fnc_sideObj, true];
            { private _cl = [[_x, "B_Soldier_F"]] call NF_fnc_firstClass; private _u = [_grp, [_cl, _p, [], 6, "NONE"]] call NF_fnc_utilCreateMan; if (isNull _u) then { _why = "не удалось создать полный состав" } else { _made pushBack _u; if (_dest == "team" && {!isMultiplayer}) then { [_u] remoteExec ["addSwitchableUnit", _pl] } } } forEach _list;
            if (_why != "") then { { deleteVehicle _x } forEach _made } else {
                if (_dest == "team") then {[_made, "joinSilent", group _pl] call NF_fnc_netCall; _grp = group _pl};
            };
        };
        if (_kind in ["veh", "crew", "air", "static", "hq", "radio"]) then {
            if (_dest != "gen" && {_kind in ["crew", "static"]} && {({ ({ alive _x } count units _x) > 0 } count NF_mySquads) >= (NF_shop_cfg get "squadMax") * 2}) exitWith { _why = "слишком много своих отрядов" };
            private _cls = [_list select 0] call NF_fnc_firstClass;
            if (_cls == "") exitWith { _why = "нет подходящего класса в модах" };
            private _boat = _cls isKindOf "Ship";
            private _p = if (_boat) then {[_c,_cls] call NF_fnc_catalogWater} else {if (_kind == "static") then {[_pos,_cls,8,45] call NF_fnc_shopSpot} else {[_c,_cls,15,[110,220] select (_kind == "air")] call NF_fnc_shopSpot}};
            if (_p isEqualTo []) exitWith { _why = if (_boat) then {"В пределах 2,4 км нет свободной акватории. Получите судно у прибрежного склада или КШМ."} else {"Нет свободного места, отойдите в сторону."} };
            private _isPlane = _kind == "air" && {_cls isKindOf "Plane"} && {getNumber (configFile >> "CfgVehicles" >> _cls >> "isUav") == 0};
            private _rw = if (_isPlane && {_dest == "team"}) then { [_side] call NF_fnc_shopRunway } else { [] };
            if (_isPlane && {_dest == "team"} && {_rw isEqualTo []}) exitWith { _why = "полоса занята или не найдена: возьмите самолёт отрядом или передайте генералу" };
            if (_isPlane && {_dest == "team"}) exitWith {
                _veh = createVehicle [_cls, _rw select 0, [], 0, "CAN_COLLIDE"];
                if (isNull _veh) exitWith {_why = "не удалось создать самолёт"};
                [_veh, "setDir", (_rw select 1)] call NF_fnc_netCall;
                [_veh, "setPosATL", (_rw select 0)] call NF_fnc_netCall;
                _veh setVariable ["A3W_price", _price];
                if !([_veh,_key] call NF_fnc_shopFit) then {
                    if (!isNull _veh) then {deleteVehicle _veh};
                    _why = "машина или её игровой комплект подвески не созданы";
                };
            };
            if (_isPlane) then {
                _veh = createVehicle [_cls, [_p select 0, _p select 1, 600], [], 0, "FLY"];
                [_veh, "setVelocityModelSpace", [0, 110, 0]] call NF_fnc_netCall;
            } else {
                _veh = createVehicle [_cls, _p, [], 0, "NONE"];
                [_veh, "setDir", (getDir _pl)] call NF_fnc_netCall;
                if (!_boat) then {[_veh, "setVectorUp", (surfaceNormal _p)] call NF_fnc_netCall};
            };
            if (isNull _veh) exitWith { _why = "не удалось создать технику" };
            if !([_veh,_key] call NF_fnc_shopFit) exitWith {deleteVehicle _veh; _why = "игровой комплект подвески недоступен"};
            _cat = switch (_pool) do { case "heavy": { "armor" }; case "light": { if (_veh isKindOf "Tank" || {_veh isKindOf "Wheeled_APC_F"}) then { "armor" } else { "vehicle" } }; case "eng": { "vehicle" };
                case "arty": { "artillery" }; case "mlrs": { "artillery" }; case "air": { if (unitIsUAV _veh) then { "uav" } else { ["heli", "plane"] select (_veh isKindOf "Plane") } };
                default { if (_key == "t_radar" || {_key find "t_pook_radar" == 0}) then { "radar" } else { if (_key in ["t_sting", "t_aven", "t_lavad", "t_nas", "t_pac2", "t_pac3"] || {_key find "t_pook_" == 0}) then { "air_defense" } else { "static" } } }; };
            private _isUav = unitIsUAV _veh;
            if (_isUav || {_isPlane} || {_kind == "air" && {_dest == "own"}} || {_kind in ["crew", "static"]} || {_dest == "gen" && {!(_kind in ["hq", "radio"])}}) then { _grp = [_veh, _side] call NF_fnc_shopCrew };
            if (_kind in ["crew", "static"] && {isNull _grp}) exitWith { deleteVehicle _veh; _why = "у этой техники нет экипажа в моде" };
            if (_dest == "team" && {!isNull _grp}) then {
                if (({ alive _x } count units (group _pl)) + count units _grp > (NF_shop_cfg get "teamMax")) exitWith {
                    _why = "экипаж не помещается в вашу группу: возьмите машину отдельным отрядом";
                    { _veh deleteVehicleCrew _x } forEach (crew _veh);
                    deleteVehicle _veh;
                };
                [(units _grp), "joinSilent", group _pl] call NF_fnc_netCall;
                [group _pl, "addVehicle", _veh] call NF_fnc_netCall;
                _grp = group _pl;
            };
            if (_why != "") exitWith {};
            if (_isPlane) then { [_veh, "engineOn", true] call NF_fnc_netCall; [_veh, "flyInHeight", 500] call NF_fnc_netCall; [_veh, "setVelocityModelSpace", [0, 110, 0]] call NF_fnc_netCall };
            _veh setVariable ["NF_cat", _cat];
            _veh setVariable ["A3W_price", _price];
            if (_kind == "hq") then {
                _veh setVariable ["NF_hq", true, true];
                _veh setVariable ["NF_hqOn", false, true];
                _veh setVariable ["NF_hqSide", _side, true];
                NF_hqs pushBack _veh;
                _veh addEventHandler ["Deleted", { params ["_v"]; if (isServer && {_v getVariable ["NF_hqOn", false]}) then { [_v] call NF_fnc_hqPack } }];
                publicVariable "NF_hqs";
                private _r = ["hq", _side, _veh, format ["КШМ %1", count NF_hqs]] call NF_fnc_netAdd;
                _r set ["deployed", false];
            };
            if (_kind == "radio") then {
                private _r = ["mobile", _side, _veh, format ["Радиостанция игрока %1", NF_netSeq + 1]] call NF_fnc_netAdd;
                _r set ["deployed", false];
            };
        };
        if (_why != "") exitWith { [_side, _pool, _price, "возврат: " + _title] call NF_fnc_poolAdd; [false, _why] call _say };
        if (!isNull _veh) then {_veh setVariable ["NF_shopKey",_key]};
        private _tail = "";
        if (!isNull _grp && {_grp != NF_playerGroup}) then {
            if (_dest == "gen") then {
                private _gen = [_pool, _side] call NF_fnc_shopGenOf;
                if ([_gen, _grp, _cat, _price] call NF_fnc_shopToGen) then { _tail = format [" — передано генералу %1", _gen] } else { [_grp, _title] call NF_fnc_shopOwn; _tail = " — генерал не принял (лимит или нет связи), отряд ваш" };
            } else { [_grp, _title] call NF_fnc_shopOwn; _tail = " — под вашим командованием (вкладка «Отряды»)" };
        };
        if (!isNil "NF_fnc_econSync") then { call NF_fnc_econSync };
        publicVariable "NF_pools";
        ["SHOP", format ["%1: %2 за %3 %4 (%5)%6", name _pl, _title, _price, _pool, _zone select 0, _tail]] call NF_fnc_log;
        [true, format ["%1: получено (%2), −%3 %4%5", _title, _zone select 0, _price, _pname, _tail]] call _say;
    };

    // КШМ: развернуть или свернуть
    NF_fnc_hqToggle = {
        params [["_pl", objNull, [objNull]], ["_v", objNull, [objNull]]];
        if (!isServer || {isNull _v} || {!alive _v} || {!(_v getVariable ["NF_hq", false])} || {_pl distance _v > 12}) exitWith {};
        private _why = [_pl] call NF_fnc_shopDeny;
        if (_why == "" && {(_v getVariable ["NF_hqSide", ""]) != (_pl call NF_fnc_sideStr)}) then { _why = "это КШМ противника" };
        if (_why != "") exitWith { [false, _why] remoteExec ["NF_fnc_shopReply", _pl] };
        private _on = _v getVariable ["NF_hqOn", false];
        private _side = _v getVariable ["NF_hqSide", "WEST"];
        if (!_on) then {
            if (abs (speed _v) > 1) exitWith { [false, "остановите КШМ"] remoteExec ["NF_fnc_shopReply", _pl] };
            if (((getPosATL _v) call NF_fnc_ownerAt) == (_side call NF_fnc_enemyOf)) exitWith { [false, "КШМ нельзя развернуть на земле противника"] remoteExec ["NF_fnc_shopReply", _pl] };
            _v setVariable ["NF_hqFuel", fuel _v];
            _v setVariable ["NF_hqOn", true, true];
            [_v, 0] remoteExec ["setFuel", _v];
            private _props = [];
            {
                _x params ["_list", "_dist", "_dir"];
                private _cls = [_list] call NF_fnc_firstClass;
                if (_cls != "") then {
                    private _p = _v getPos [_dist, (getDir _v) + _dir];
                    private _o = createVehicle [_cls, [_p select 0, _p select 1, 0], [], 0, "CAN_COLLIDE"];
                    [_o, "setDir", (getDir _v)] call NF_fnc_netCall;
                    _props pushBack _o;
                };
            } forEach [[["OmniDirectionalAntenna_01_olive_F", "Land_TTowerSmall_1_F"], 6, 150], [["SatelliteAntenna_01_Olive_F"], 7, 100], [["Land_PortableGenerator_01_F"], 5, 200], [["CamoNet_BLUFOR_open_F"], 0, 0]];
            _v setVariable ["NF_hqProps", _props];
            private _id = [missionNamespace, _v, format ["КШМ (%1)", (getPosATL _v) call NF_fnc_placeName]] call BIS_fnc_addRespawnPosition;
            _v setVariable ["NF_hqResp", _id];
            private _mk = format ["nf_hq_%1", _v getVariable ["NF_netSt", "0"]];
            deleteMarker _mk;
            createMarker [_mk, getPosATL _v];
            _mk setMarkerType "b_hq"; _mk setMarkerColor "ColorWEST"; _mk setMarkerText "КШМ";
            _v setVariable ["NF_hqMk", _mk];
            [true, "КШМ развёрнута: точка возрождения, снабжения и узел связи"] remoteExec ["NF_fnc_shopReply", _pl];
        } else {
            [_v] call NF_fnc_hqPack;
            [true, "КШМ свёрнута, можно ехать"] remoteExec ["NF_fnc_shopReply", _pl];
        };
        private _st = NF_netMobiles findIf { (_x get "obj") isEqualTo _v };
        if (_st >= 0) then { (NF_netMobiles select _st) set ["deployed", _v getVariable ["NF_hqOn", false]] };
        [] call NF_fnc_netRebuild;
        ["SHOP", format ["КШМ %1: %2", ["свёрнута", "развёрнута"] select (_v getVariable ["NF_hqOn", false]), (getPosATL _v) call NF_fnc_placeName]] call NF_fnc_log;
    };
    NF_fnc_hqPack = {
        params ["_v"];
        _v setVariable ["NF_hqOn", false, true];
        if (alive _v) then { [_v, _v getVariable ["NF_hqFuel", 0.8]] remoteExec ["setFuel", _v] };
        { deleteVehicle _x } forEach (_v getVariable ["NF_hqProps", []]);
        _v setVariable ["NF_hqProps", []];
        private _id = _v getVariable ["NF_hqResp", []];
        if (_id isNotEqualTo []) then { _id call BIS_fnc_removeRespawnPosition; _v setVariable ["NF_hqResp", []] };
        private _mk = _v getVariable ["NF_hqMk", ""];
        if (_mk != "") then { deleteMarker _mk; _v setVariable ["NF_hqMk", ""] };
    };

    // место возрождения: развёрнутая КШМ, ближайшая к точке гибели, иначе база
    NF_fnc_spawnPoint = {
        params ["_side", "_from"];
        private _best = _side call NF_fnc_basePos;
        private _bd = _best distance2D _from;
        { if (!isNull _x && {_x call NF_fnc_hqDeployed} && {(_x distance2D _from) < _bd}) then { _bd = _x distance2D _from; _best = getPosATL _x } } forEach NF_hqs;
        private _p = _best findEmptyPosition [6, 40, "B_Soldier_F"];
        if (_p isEqualTo []) then { _p = _best getPos [10, random 360] };
        [_p select 0, _p select 1, 0]
    };

    // переброска группы игрока между базой и КШМ
    NF_fnc_redeploy = {
        params [["_pl", objNull, [objNull]], ["_to", objNull, [objNull]]];
        private _why = [_pl] call NF_fnc_shopDeny;
        private _side = _pl call NF_fnc_sideStr;
        if (_why == "") then {
            private _z = [getPosATL _pl, _side] call NF_fnc_shopZone;
            if (_z isEqualTo [] || {!((_z select 0) in ["база", "КШМ"])}) then { _why = "переброска — только от базы или развёрнутой КШМ" };
        };
        if (_why == "" && {!isNull _to} && {!(_to call NF_fnc_hqDeployed)}) then { _why = "КШМ не развёрнута" };
        if (_why != "") exitWith { [false, _why] remoteExec ["NF_fnc_shopReply", _pl] };
        private _c = if (isNull _to) then { _side call NF_fnc_basePos } else { getPosATL _to };
        private _from = getPosATL _pl;
        private _go = (units (group _pl)) select { alive _x && {vehicle _x == _x} && {_x distance2D _from < 300} };
        {
            if (true) then {
                private _p = _c findEmptyPosition [8, 50, "B_Soldier_F"];
                if (_p isEqualTo []) then { _p = _c getPos [12, random 360] };
                [_x, _p] remoteExec ["setPosATL", _x];
            };
        } forEach _go;
        [true, "группа переброшена"] remoteExec ["NF_fnc_shopReply", _pl];
    };

    // приказ своему отряду: [игрок, группа, приказ, точка]
    NF_fnc_squadOrder = {
        params [["_pl", objNull, [objNull]], ["_g", grpNull, [grpNull]], ["_cmd", "", [""]], ["_at", [], [[]]]];
        private _why = [_pl] call NF_fnc_shopDeny;
        if (_why == "" && {!(_g in NF_mySquads)}) then { _why = "это не ваш отряд" };
        if (_why == "" && {!(_pl call NF_fnc_commOk)} && {(leader _g) distance2D _pl > 600}) then { _why = "нет связи с отрядом: нужна связь со штабом или расстояние до 600 м" };
        if (_why != "") exitWith { [false, _why] remoteExec ["NF_fnc_shopReply", _pl] };
        if (_cmd == "gen") exitWith {
            private _v = vehicle leader _g;
            private _cat = _v getVariable ["NF_cat", ""];
            if (_cat == "" || {_v == leader _g}) then { _cat = if (_v == leader _g) then { "infantry" } else { if (_v isKindOf "Air") then { ["heli", "plane"] select (_v isKindOf "Plane") } else { ["vehicle", "armor"] select (_v isKindOf "Tank") } } };
            private _gen = format ["%1%2", ["W", "E"] select ((_pl call NF_fnc_sideStr) == "EAST"), switch (_cat) do { case "infantry": { 1 }; case "heli": { 3 }; case "plane": { 3 }; case "uav": { 3 }; case "air_defense": { 3 }; case "radar": { 3 }; case "artillery": { 4 }; case "static": { 4 }; default { 2 } }];
            private _ok = [_gen, _g, _cat, _v getVariable ["A3W_price", 200]] call NF_fnc_shopToGen;
            if (_ok) then { NF_mySquads = NF_mySquads - [_g]; publicVariable "NF_mySquads" };
            [_ok, ["генерал не принял: лимит армии или нет связи", format ["отряд передан генералу %1", _gen]] select _ok] remoteExec ["NF_fnc_shopReply", _pl];
        };
        if (_cmd == "follow") then { _at = getPosATL _pl };
        if (_cmd == "hold") then { _at = getPosATL leader _g };
        if !(count _at >= 2 && {(_at select 0) isEqualType 0} && {(_at select 1) isEqualType 0}) exitWith { [false, "нужна точка на карте"] remoteExec ["NF_fnc_shopReply", _pl] };
        for "_i" from ((count waypoints _g) - 1) to 0 step -1 do { deleteWaypoint [_g, _i] };
        private _w = _g addWaypoint [[_at select 0, _at select 1, 0], 0];
        switch (_cmd) do {
            case "attack": { _w setWaypointType "SAD"; [_g, "setBehaviour", "AWARE"] call NF_fnc_netCall; [_g, "setCombatMode", "RED"] call NF_fnc_netCall };
            case "hold": { _w setWaypointType "HOLD"; [_g, "setCombatMode", "YELLOW"] call NF_fnc_netCall };
            default { _w setWaypointType "MOVE"; [_g, "setBehaviour", "AWARE"] call NF_fnc_netCall; [_g, "setCombatMode", "YELLOW"] call NF_fnc_netCall };
        };
        [_g, "setCurrentWaypoint", _w] call NF_fnc_netCall;
        [true, format ["%1: приказ принят", groupId _g]] remoteExec ["NF_fnc_shopReply", _pl];
    };

    // логистика: [игрок, действие, ключ]
    NF_fnc_logAction = {
        params [["_pl", objNull, [objNull]], ["_act", "", [""]], ["_key", "", [""]]];
        private _why = [_pl] call NF_fnc_shopDeny;
        if (_why == "" && {!(_pl call NF_fnc_commOk)}) then { _why = "нет связи со штабом" };
        if (_why != "") exitWith { [false, _why] remoteExec ["NF_fnc_shopReply", _pl] };
        private _side = _pl call NF_fnc_sideStr;
        switch (_act) do {
            case "flight": {
                private _r = [_side, _key] call NF_fnc_supplyRequest;
                [(_r select 0) == "ok", _r select 1] remoteExec ["NF_fnc_shopReply", _pl];
            };
            case "auto": {
                private _l = +(NF_logAuto getOrDefault [_side, []]);
                if (_key in _l) then { _l = _l - [_key] } else { _l pushBack _key };
                NF_logAuto set [_side, _l];
                publicVariable "NF_logAuto";
                [true, format ["автозаказ: %1", if (_l isEqualTo []) then { "выключен" } else { (_l apply { _x call NF_fnc_econName }) joinString ", " }]] remoteExec ["NF_fnc_shopReply", _pl];
            };
            case "truck": {
                private _g = ["W1", "E1"] select (_side == "EAST");
                private _r = [_g, group _pl] call NF_fnc_ammoTruck;
                [(_r select 0) == "ok", _r select 1] remoteExec ["NF_fnc_shopReply", _pl];
            };
            case "rearm": {
                private _g = ["W1", "E1"] select (_side == "EAST");
                private _r = [_g, group _pl] call NF_fnc_rearm;
                if (isNil "_r") then { _r = ["error", "пополнять нечего"] };
                [(_r select 0) == "ok", _r select 1] remoteExec ["NF_fnc_shopReply", _pl];
            };
        };
    };

    [] spawn {
        waitUntil { time > 5 && {!isNil "NF_fnc_supplyRequest"} };
        while {NF_winner == ""} do {
            sleep 15;
            // потерянные КШМ и погибшие отряды
            { if (!isNull _x && {!alive _x} && {_x getVariable ["NF_hqOn", false]}) then { [_x] call NF_fnc_hqPack; ["Штаб", "КШМ уничтожена."] call NF_fnc_notify } } forEach NF_hqs;
            private _hq = NF_hqs select { !isNull _x && {alive _x} };
            if (count _hq != count NF_hqs) then { NF_hqs = _hq; publicVariable "NF_hqs" };
            private _sq = NF_mySquads select { !isNull _x && {({ alive _x } count units _x) > 0} };
            if (count _sq != count NF_mySquads) then { NF_mySquads = _sq; publicVariable "NF_mySquads" };
            // автозаказ снабжения: самый пустой из отмеченных пулов, если он ниже порога и рейса нет в очереди
            {
                private _side = _x;
                private _pg = [_side] call NF_fnc_shopSidePlayerGroup;
                private _best = "";
                private _bf = NF_shop_cfg get "autoLow";
                {
                    private _f = ([_side, _x] call NF_fnc_poolGet) / (((NF_econ get "start") getOrDefault [_x, 1]) max 1);
                    if (_f < _bf) then { _bf = _f; _best = _x };
                } forEach _y;
                if (_best != "" && {(NF_supply getOrDefault [_side, createHashMap]) getOrDefault ["queue", []] isEqualTo []}) then { [_side, _best] call NF_fnc_supplyRequest };
            } forEach NF_logAuto;
        };
    };
};
