// War Architect · единая модель ПВО, ПРО и средств противодействия авиации. Таблица — aw\aw_airdata.sqf (её собирает
// tools\build-air-data.js из справочников реальных ТТХ data\realworld). Грузится на КАЖДОЙ машине.
//
// Что делает:
//   1) ПВО/ПРО по ракетам (сервер, раз в adStep с, только пока в воздухе есть цели). Пуск крылатой, баллистической,
//      аэробаллистической, противорадиолокационной ракеты замечает машина-владелец снаряда и сообщает серверу. Сервер по
//      таблице определяет класс цели; батарея противника, которая цель видит и достаёт, стреляет: вероятность из таблицы ×
//      РЛС × скорость × манёвр × ложные цели × загрузка каналов × край зоны. С батареи стартует перехватчик, цель
//      взрывается в воздухе (или перехватчик промахивается). Каналы и боезапас ограничены.
//   2) РЛС. Комплексу с РЛС нужна живая включённая РЛС: своя (Тор, Бук, Панцирь) или батарейная не дальше adLinkRadius.
//      Без неё — только оптика: дальность в разы меньше, сектор adOpticalSector вдоль ствола, один канал, а баллистика,
//      аэробаллистика и гиперзвук не перехватываются вовсе. Ослепшей пусковой выключается её собственная РЛС и приём
//      чужих целей (у владельца машины), поэтому и сам движок Arma стреляет с неё только по тому, что видит глазами.
//   3) Авиация. Батарея с работающей РЛС передаёт замеченные аппараты своей стороне (reportRemoteTarget) — стреляет по ним
//      движок. Дроны и барражирующие боеприпасы сбивает сам модуль (adScriptTargets).
//   4) Средства противодействия. Аппарату из таблицы выдаётся реальный запас ловушек; станция помех, буксируемая ложная
//      цель, DIRCM («Витебск») и ИК-прожектор с вероятностью из таблицы срывают захват подлетающей ракеты — по типу её
//      головки (радиолокационная / инфракрасная). Считает машина-владелец ракеты (setMissileTarget — локальная команда).
//   5) Баланс. Реальные дальности → игровые через AW_fnc_adGameM: до adKneeKm как в жизни, дальше × adBalance, не больше
//      adMaxKm. Ракета из таблицы, пущенная дальше своей игровой дальности (или дальше захвата головки), цель теряет.
//
// Что берётся у аддонов ACW (если они загружены; без них модуль работает, но проще):
//   ACW Guidance — тип головки неизвестной ракеты (ACWG_fnc_ammoInfo); уход РЛС от противорадиолокационных ракет (модуль его
//     не повторяет, а только видит: РЛС молчит — батарея слепа); возврат РЛС в эфир (ACWG_radarRestore); добор ловушек
//     (модуль выдаёт запас по таблице и ставит ACWG_hooked, чтобы запас не выдавался дважды); повторный захват цели
//     современной головкой после срыва — он же работает и против помех этого модуля.
//   ACW Pook Air Defense — игровая дальность РЛС из конфига (ACW_detectionRange), чтобы скрипт и движок видели одинаково.
//   NeroMissileProfiles — траектория ракеты, которой нет в таблице (CfgNeroMissileProfiles).
//
// Для сценария:
//   _obj setVariable ["AW_adOff", true, true]      — РЛС или пусковая выключена (false — включить обратно)
//   _plane setVariable ["AW_adCm", ["ecm_jammer", "towed_decoy", "dircm", "ir_jammer"], true] — свой набор средств аппарата
//   AW_adOnIntercept = { params ["_sam", "_target", "_hit", "_posASL", "_class", "_name"]; ... }  — сервер, после каждого исхода
//   [] call AW_fnc_adStatus                        — сводка в RPT (сервер): батареи, РЛС, цели
// Отладка: строки "AW|AD|..." в RPT.

if (isNil "AW_cfg") then { AW_cfg = createHashMap };
{
    _x params ["_k", "_v"];
    if !(_k in AW_cfg) then { AW_cfg set [_k, _v] };
} forEach [
    ["adEnabled",       true],
    // баланс расстояний: игровая = adKneeKm + (реальная − adKneeKm) × adBalance, не больше adMaxKm (всё в км)
    ["adBalance",       0.1],
    ["adKneeKm",        4],
    ["adMaxKm",         40],
    ["adAddonRanges",   true],      // дальность РЛС из ACW Pook Air Defense (ACW_detectionRange), если она там задана
    // сервер
    ["adStep",          2],         // с: шаг, пока в воздухе есть цели
    ["adIdleStep",      6],         // с: шаг, когда целей нет
    ["adScanStep",      20],        // с: пересчёт списка батарей и РЛС
    ["adLinkRadius",    3000],      // м: РЛС батареи не дальше этого от пусковой
    ["adOpticalSector", 60],        // градусов: сектор обзора пусковой без РЛС
    ["adTrackClasses",  ["cruise_subsonic", "cruise_supersonic", "ballistic_short", "aeroballistic", "hypersonic", "arm"]], // по каким ракетам работает ПВО ("agm" — добавить ракеты «воздух — земля»)
    ["adScriptTargets", ["drone"]], // какие аппараты сбивает сам модуль: "drone", "helicopter", "aircraft" (остальных — движок)
    ["adCueAircraft",   true],      // батарея с РЛС передаёт замеченные аппараты своей стороне
    ["adMaxOnTarget",   2],         // перехватчиков по одной цели одновременно
    ["adSalvoHard",     2],         // ракет в залпе по баллистике, аэробаллистике, гиперзвуку
    ["adLaunchGap",     4],         // с между пусками одной пусковой
    ["adReadyDefault",  8],         // ракет на пусковой, если в таблице не указано
    ["adRearm",         240],       // с на перезарядку после расхода
    ["adInterceptorSpeed", 950],    // м/с
    ["adInterceptorMaxTime", 25],   // с: предел полёта перехватчика
    ["adInterceptorClasses", ["ammo_Missile_mim145", "M_Titan_AA_long", "M_Titan_AA"]], // если у пусковой нет своей ракеты
    ["adBlast",         "HelicopterExploBig"],
    ["adBlastSmall",    "HelicopterExploSmall"],
    ["adNotify",        true],      // сообщение стороне батареи о перехвате (нужен AW_fnc_notifySide из aw_init)
    // у владельца объекта
    ["adLocalStep",     5],         // с: шаг обслуживания своих машин
    ["adRadarForceOn",  true],      // отдельные РЛС батарей держать включёнными
    ["adBlindRadarOff", true],      // ослепшей пусковой выключать её РЛС и приём чужих целей
    ["adCountermeasures", true],    // помехи, буксируемые цели, DIRCM против подлетающих ракет
    ["adCmStock",       true],      // выдать реальный запас ловушек
    ["adCmRangeIr",     2500],      // м до цели: с этой дальности работает DIRCM и ИК-прожектор
    ["adCmRangeRadar",  6000],      // м до цели: с этой дальности работает станция помех и буксируемая цель
    ["adMissileBalance", true],     // ограничивать дальность пуска и захвата ракет из таблицы
    ["adLog",           true]
];

if (isNil "AW_fnc_log") then { AW_fnc_log = { params ["_tag", "_text"]; diag_log text format ["AW|%1|%2", _tag, _text] } };
if !(AW_cfg get "adEnabled") exitWith { ["AD", "модуль выключен (adEnabled = false)"] call AW_fnc_log };
if (isNil "AW_airData") then {
    if (fileExists "aw\aw_airdata.sqf") then { call compile preprocessFileLineNumbers "aw\aw_airdata.sqf" };
};
if (isNil "AW_airData") exitWith { ["AD", "нет таблицы aw\aw_airdata.sqf — модуль не запущен"] call AW_fnc_log };
if (!isNil "AW_adStarted") exitWith {};
AW_adStarted = true;

AW_adNone = createHashMap;
AW_adRowCache = createHashMap;
AW_adClassCache = createHashMap;
AW_adAmmoCache = createHashMap;
AW_adWatch = [];

AW_fnc_adLog = { if (AW_cfg get "adLog") then { ["AD", _this] call AW_fnc_log } };

// ---------- баланс ----------
// [реальные км] → игровые метры
AW_fnc_adGameM = {
    params ["_km"];
    if (_km <= 0) exitWith { 0 };
    private _knee = AW_cfg get "adKneeKm";
    private _g = if (_km <= _knee) then { _km } else { _knee + (_km - _knee) * (AW_cfg get "adBalance") };
    (_g min (AW_cfg get "adMaxKm")) * 1000
};

// ---------- таблица ----------
// [имя класса, "aircraft" | "missiles" | "systems" | "radars"] → строка таблицы (HashMap) или пустой HashMap
AW_fnc_adRow = {
    params ["_cls", "_table"];
    private _key = _table + "|" + _cls;
    private _hit = AW_adRowCache get _key;
    if (!isNil "_hit") exitWith { _hit };
    private _lc = toLower _cls;
    private _n = count _lc;
    private _row = AW_adNone;
    {
        _x params ["_mode", "_text", "_idx"];
        private _ok = switch (_mode) do {
            case 0: { _lc isEqualTo _text };
            case 1: { (_lc find _text) == 0 };
            case 2: { _n >= count _text && {(_lc select [_n - count _text]) isEqualTo _text} };
            default { (_lc find _text) >= 0 };
        };
        if (_ok) exitWith { _row = (AW_airData get _table) select _idx };
    } forEach (AW_airData get (_table + "Match"));
    AW_adRowCache set [_key, _row];
    _row
};

// [класс машины] → [ракет «земля — воздух» в вооружении, есть ли активная РЛС] (для машин, которых нет в таблице)
AW_fnc_adScanClass = {
    params ["_cls"];
    private _hit = AW_adRowCache get ("scan|" + _cls);
    if (!isNil "_hit") exitWith { _hit };
    private _cfg = configFile >> "CfgVehicles" >> _cls;
    private _weaponsOf = {
        params ["_c"];
        private _w = getArray (_c >> "weapons");
        { _w append ([_x] call _weaponsOf) } forEach ("true" configClasses (_c >> "Turrets"));
        _w
    };
    private _aa = 0;
    {
        private _mags = getArray (configFile >> "CfgWeapons" >> _x >> "magazines");
        if (_mags isNotEqualTo []) then {
            private _ammo = configFile >> "CfgAmmo" >> getText (configFile >> "CfgMagazines" >> (_mags select 0) >> "ammo");
            if (toLower getText (_ammo >> "simulation") == "shotmissile" && {getNumber (_ammo >> "airLock") == 2}) then { _aa = _aa + 1 };
        };
    } forEach ([_cfg] call _weaponsOf);
    private _radar = ("toLower getText (_x >> 'componentType') == 'activeradarsensorcomponent'" configClasses (_cfg >> "Components" >> "SensorsManagerComponent" >> "Components")) isNotEqualTo [];
    AW_adRowCache set ["scan|" + _cls, [_aa, _radar]];
    [_aa, _radar]
};

// [класс машины] → [роль "sam" | "radar" | "air" | "", строка таблицы]
AW_fnc_adClass = {
    params ["_cls"];
    private _hit = AW_adClassCache get _cls;
    if (!isNil "_hit") exitWith { _hit };
    private _res = ["", AW_adNone];
    if (_cls isKindOf "Air") then {
        _res = ["air", [_cls, "aircraft"] call AW_fnc_adRow];
    } else {
        if (_cls isKindOf "LandVehicle" || {_cls isKindOf "Ship"}) then {
            private _row = [_cls, "systems"] call AW_fnc_adRow;
            if (count _row > 0) then { _res = ["sam", _row] } else {
                _row = [_cls, "radars"] call AW_fnc_adRow;
                if (count _row > 0) then { _res = ["radar", _row] } else {
                    ([_cls] call AW_fnc_adScanClass) params ["_aa", "_radar"];
                    if (_aa > 0) then {
                        _res = ["sam", (AW_airData get "generic") select ([1, 0] select _radar)];
                    } else {
                        if (_radar) then { _res = ["radar", AW_adNone] };
                    };
                };
            };
        };
    };
    AW_adClassCache set [_cls, _res];
    _res
};

// [класс боеприпаса] → HashMap: use, track, cls, ad, ci, seeker, fam, rangeM, seekM, lobl, limit, man, pen, mach, rcs, name
AW_fnc_adAmmo = {
    params ["_ammo"];
    private _hit = AW_adAmmoCache get _ammo;
    if (!isNil "_hit") exitWith { _hit };
    private _coef = AW_airData get "coef";
    private _cfg = configFile >> "CfgAmmo" >> _ammo;
    private _row = [_ammo, "missiles"] call AW_fnc_adRow;
    private _info = createHashMapFromArray [["use", false], ["track", false], ["cls", ""], ["ad", ""], ["ci", -1], ["seeker", "inertial"], ["fam", "none"],
        ["rangeM", 0], ["seekM", 0], ["lobl", false], ["limit", false], ["man", 1], ["pen", false], ["mach", 0], ["rcs", _coef get "rcsMissile"], ["name", _ammo]];
    if (count _row > 0) then {
        { _info set [_x, _row get _x] } forEach ["cls", "ad", "seeker", "fam", "lobl", "man", "pen", "mach", "rcs", "name"];
        _info set ["rangeM", [_row get "rangeKm"] call AW_fnc_adGameM];
        _info set ["seekM", [_row get "seekKm"] call AW_fnc_adGameM];
        _info set ["limit", (_row get "cls") in ["aam_short", "aam_medium", "aam_long", "agm", "arm"]];
    } else {
        if (toLower getText (_cfg >> "simulation") == "shotmissile") then {
            // головка: у ACW Guidance разбор точнее, без него — по признакам захвата в конфиге
            private _fam = "none";
            if (!isNil "ACWG_fnc_ammoInfo") then {
                private _f = ([_ammo] call ACWG_fnc_ammoInfo) select 1;
                if (_f in ["radar", "ir", "arm"]) then { _fam = _f };
            } else {
                private _wls = getNumber (_cfg >> "weaponLockSystem");
                if (isText (_cfg >> "weaponLockSystem")) then {
                    _wls = 0;
                    { _wls = _wls + parseNumber _x } forEach ((getText (_cfg >> "weaponLockSystem")) splitString "+ ");
                };
                if ((floor (_wls / 8)) mod 2 == 1) then { _fam = "radar" } else {
                    if ((floor (_wls / 2)) mod 2 == 1 || {getNumber (_cfg >> "irLock") > 0}) then { _fam = "ir" };
                };
            };
            _info set ["fam", _fam];
            _info set ["seeker", switch (_fam) do { case "radar": { "radar_active" }; case "ir": { "ir" }; case "arm": { "radar_passive" }; default { "inertial" } }];
            // класс цели: профиль NeroMissileProfiles, крылатая ракета по наследованию, противорадиолокационная по головке
            private _traj = getText (configFile >> "CfgNeroMissileProfiles" >> _ammo >> "trajectory");
            private _ad = "";
            if (_traj == "aeroballistic") then { _ad = "aeroballistic" };
            if (_traj == "nativeBallistic") then { _ad = "ballistic_short" };
            if (_ad == "" && {_traj == "nativeCruise" || {_ammo isKindOf ["ammo_Missile_CruiseBase", configFile >> "CfgAmmo"]}}) then {
                _ad = ["cruise_subsonic", "cruise_supersonic"] select (getNumber (_cfg >> "maxSpeed") > 420);
            };
            if (_ad == "" && {_fam == "arm"}) then { _ad = "cruise_supersonic" };
            _info set ["ad", _ad];
            _info set ["cls", ["arm", _ad] select (_fam != "arm")];
            _info set ["mach", (getNumber (_cfg >> "maxSpeed")) / 340];
        };
    };
    private _ci = (AW_airData get "classes") find (_info get "ad");
    _info set ["ci", _ci];
    _info set ["track", _ci >= 0 && {(_info get "cls") in (AW_cfg get "adTrackClasses")}];
    _info set ["use", (_info get "track") || {(_info get "fam") in ["ir", "radar"]} || {(_info get "limit") && {(_info get "rangeM") > 0}}];
    AW_adAmmoCache set [_ammo, _info];
    _info
};

// ---------- средства противодействия ----------
// [аппарат, тип головки] → [вероятность срыва захвата, участвовала ли буксируемая цель]
AW_fnc_adCmChance = {
    params ["_ac", "_seeker"];
    private _row = ([typeOf _ac] call AW_fnc_adClass) select 1;
    private _suite = _ac getVariable "AW_adCm";
    if (isNil "_suite") then { _suite = if (count _row > 0) then { _row getOrDefault ["cm", []] } else { [] } };
    if (_suite isEqualTo []) exitWith { [0, false] };
    private _eff = (AW_airData get "coef") get "cmEffect";
    private _miss = 1;
    private _towed = false;
    {
        private _p = (_eff getOrDefault [_x, AW_adNone]) getOrDefault [_seeker, 0];
        if (_x == "towed_decoy" && {_p > 0}) then {
            if ((_ac getVariable ["AW_adDecoys", _row getOrDefault ["decoys", 1]]) > 0) then { _towed = true } else { _p = 0 };
        };
        _miss = _miss * (1 - _p);
    } forEach _suite;
    [1 - _miss, _towed]
};

// у владельца аппарата: реальный запас ловушек и счётчик буксируемых целей (один раз на аппарат)
AW_fnc_adCmStock = {
    params ["_v"];
    _v setVariable ["AW_adCmSet", true];
    private _row = ([typeOf _v] call AW_fnc_adClass) select 1;
    if (count _row == 0) exitWith {};
    if ((_row get "decoys") > 0 && {isNil { _v getVariable "AW_adDecoys" }}) then { _v setVariable ["AW_adDecoys", _row get "decoys", true] };
    private _goal = _row get "exp";
    if (!(AW_cfg get "adCmStock") || {_goal <= 0}) exitWith {};
    private _rows = (magazinesAllTurrets _v) select {
        toLower getText (configFile >> "CfgAmmo" >> getText (configFile >> "CfgMagazines" >> (_x select 0) >> "ammo") >> "simulation") == "shotcm"
    };
    if (_rows isEqualTo []) exitWith {};
    _v setVariable ["ACWG_hooked", true];       // запас задан по таблице — общий добор ACW Guidance поверх него не нужен
    private _total = 0;
    { _total = _total + (_x select 2) } forEach _rows;
    (_rows select 0) params ["_mag", "_path"];
    private _per = (getNumber (configFile >> "CfgMagazines" >> _mag >> "count")) max 1;
    private _added = 0;
    while { _total < _goal && {_added < 12} } do {
        _v addMagazineTurret [_mag, _path];
        _total = _total + _per;
        _added = _added + 1;
    };
    if (_added > 0) then { (format ["%1: ловушек %2 (по таблице %3, добавлено магазинов %4)", typeOf _v, _total, _goal, _added]) call AW_fnc_adLog };
};

// ---------- пуск: у владельца снаряда ----------
AW_fnc_adFired = {
    params ["_shooter", "_weapon", "_muzzle", "_mode", "_ammo", "_magazine", "_proj"];
    private _info = AW_adAmmoCache get _ammo;
    if (isNil "_info") then { _info = [_ammo] call AW_fnc_adAmmo };
    if !(_info get "use") exitWith {};
    if (isNull _proj || {!local _proj}) exitWith {};
    if (_info get "track") then {
        private _rep = [_proj, _ammo, side group (effectiveCommander _shooter)];
        if (isServer) then { _rep call AW_fnc_adTrack } else { AW_adReport = _rep; publicVariableServer "AW_adReport" };
    };
    // тип головки зенитной ракеты, которой нет в таблице ракет, — по комплексу, который её пустил
    private _seeker = _info get "seeker";
    if ((_info get "cls") == "") then {
        ([typeOf (vehicle _shooter)] call AW_fnc_adClass) params ["_role", "_row"];
        if (_role == "sam" && {count _row > 0}) then { _seeker = _row get "guid" };
    };
    if (_seeker in ["ir", "ir_imaging", "radar_semi_active", "radar_active", "command"] || {_info get "limit"}) then {
        // [ракета, сведения, точка пуска, время пуска, головка, стрелок, пуск проверен, дальность исчерпана, помехи отработали]
        AW_adWatch pushBack [_proj, _info, getPosASL _shooter, time, _seeker, _shooter, false, false, false];
        if (isNil "AW_adWatchLoop" || {scriptDone AW_adWatchLoop}) then { AW_adWatchLoop = [] spawn AW_fnc_adWatchRun };
    };
};

// у владельца ракеты, раз в 0,5 с, пока есть свои ракеты в воздухе: баланс дальности и помехи цели
AW_fnc_adWatchRun = {
    while { AW_adWatch isNotEqualTo [] } do {
        private _keep = [];
        {
            _x params ["_m", "_info", "_from", "_t0", "_seeker", "_shooter", "_checked", "_spent", "_cmDone"];
            if (!isNull _m && {time - _t0 < 240}) then {
                _keep pushBack _x;
                if (time - _t0 >= 0.6) then {
                    private _tgt = missileTarget _m;
                    private _range = _info get "rangeM";
                    private _balance = (AW_cfg get "adMissileBalance") && {_info get "limit"} && {_range > 0};
                    // 1) пуск: цель дальше игровой дальности ракеты или дальше захвата головки, которой нужен захват до пуска
                    if (!_checked) then {
                        _x set [6, true];
                        if (_balance && {!isNull _tgt}) then {
                            private _d = _from distance (getPosASL _tgt);
                            private _seek = _info get "seekM";
                            private _lim = if ((_info get "lobl") && {_seek > 0}) then { _range min _seek } else { _range };
                            if (_d > _lim) then {
                                _m setMissileTarget objNull;
                                _tgt = objNull;
                                (format ["%1: цель в %2 м, игровая дальность %3 м — захват снят", _info get "name", round _d, round _lim]) call AW_fnc_adLog;
                                if (hasInterface && {player in (crew (vehicle _shooter))}) then {
                                    systemChat format ["%1: цель дальше дальности ракеты (%2 км из %3 км)", _info get "name", (round (_d / 100)) / 10, (round (_lim / 100)) / 10];
                                };
                            };
                        };
                    };
                    // 2) полёт: дальность исчерпана — ракета больше не наводится
                    if (_balance && {!_spent} && {(_from distance (getPosASL _m)) > _range * 1.15}) then {
                        _x set [7, true];
                        _m setMissileTarget objNull;
                        _tgt = objNull;
                    };
                    // 3) помехи цели: один бросок на ракету, когда она подошла на дальность работы средства
                    if (!_cmDone && {AW_cfg get "adCountermeasures"} && {!isNull _tgt} && {_tgt isKindOf "Air"} && {alive _tgt}) then {
                        private _near = AW_cfg get (["adCmRangeRadar", "adCmRangeIr"] select (_seeker in ["ir", "ir_imaging"]));
                        if ((_m distance _tgt) < _near) then {
                            _x set [8, true];
                            ([_tgt, _seeker] call AW_fnc_adCmChance) params ["_p", "_towed"];
                            if (_p > 0 && {(random 1) < _p}) then {
                                _m setMissileTarget objNull;
                                if (_towed && {(random 1) < 0.5}) then {
                                    _tgt setVariable ["AW_adDecoys", ((_tgt getVariable ["AW_adDecoys", 1]) - 1) max 0, true];
                                };
                                (format ["%1 сорвал захват ракеты %2 (%3, вероятность %4)", typeOf _tgt, _info get "name", _seeker, (round (_p * 100)) / 100]) call AW_fnc_adLog;
                            };
                        };
                    };
                };
            };
        } forEach AW_adWatch;
        AW_adWatch = _keep;
        sleep 0.5;
    };
};

// ---------- обслуживание своих машин: у владельца ----------
AW_fnc_adLocalStep = {
    {
        private _v = _x;
        if (local _v && {alive _v}) then {
            ([typeOf _v] call AW_fnc_adClass) params ["_role", "_row"];
            if (_role == "air" && {!(_v getVariable ["AW_adCmSet", false])}) then { [_v] call AW_fnc_adCmStock };
            if (_role == "radar" || {_role == "sam"}) then {
                private _crewed = ((crew _v) findIf { alive _x }) >= 0;
                // у класса есть РЛС как датчик движка? (без неё isVehicleRadarOn всегда false и судить по нему нельзя)
                private _sensor = ([typeOf _v] call AW_fnc_adScanClass) select 1;
                private _forced = _v getVariable ["AW_adRadarOn", 0];
                // отдельная РЛС батареи работает постоянно; после ухода от ПРР её вернёт в эфир ACW Guidance
                if (_role == "radar" && {_sensor} && {AW_cfg get "adRadarForceOn"} && {_crewed} && {_forced == 0}) then {
                    _forced = time + 4;
                    _v setVariable ["AW_adRadarOn", _forced];
                    _v setVariable ["ACWG_radarRestore", 1];
                    _v setVehicleRadar 1;
                };
                // РЛС молчит: принудительно включённая — не излучает; остальные — пока прячутся от ПРР
                private _silent = _sensor && {!(isVehicleRadarOn _v)} && {time >= _forced};
                if (_silent isNotEqualTo (_v getVariable ["AW_adEmcon", false])) then { _v setVariable ["AW_adEmcon", _silent, true] };
                // ослепшая пусковая: своя РЛС и приём чужих целей выключены, пока сервер не вернёт ей РЛС батареи
                if (_role == "sam" && {AW_cfg get "adBlindRadarOff"} && {(_row getOrDefault ["radar", ""]) == "external"}) then {
                    private _blind = _v getVariable ["AW_adBlind", false];
                    private _applied = _v getVariable ["AW_adBlindOn", false];
                    if (_blind) then {
                        if (!_applied) then {
                            _v setVariable ["AW_adBlindOn", true];
                            _v setVariable ["AW_adHadLink", vehicleReceiveRemoteTargets _v];
                            _v setVehicleReceiveRemoteTargets false;
                        };
                        if (isVehicleRadarOn _v) then { _v setVehicleRadar 2 };
                    } else {
                        if (_applied) then {
                            _v setVariable ["AW_adBlindOn", false];
                            _v setVehicleReceiveRemoteTargets (_v getVariable ["AW_adHadLink", true]);
                            _v setVehicleRadar (_v getVariable ["ACWG_radarRestore", 0]);
                        };
                    };
                };
            };
        };
    } forEach vehicles;
};

// без CBA: обработчик Fired всем машинам и бойцам (обработчик не переезжает с машиной, поэтому вешается на каждой машине сети)
AW_fnc_adHook = {
    {
        if !(_x getVariable ["AW_adEH", false]) then {
            _x setVariable ["AW_adEH", true];
            _x addEventHandler ["Fired", { _this call AW_fnc_adFired }];
        };
    } forEach (vehicles + allUnits);
};

// ---------- сервер ----------
// [снаряд, класс боеприпаса, сторона] → цель в учёт
AW_fnc_adTrack = {
    params [["_proj", objNull, [objNull]], ["_ammo", "", [""]], ["_side", sideUnknown, [sideUnknown]]];
    if (isNull _proj || {_ammo == ""}) exitWith {};
    private _info = [_ammo] call AW_fnc_adAmmo;
    if !(_info get "track") exitWith {};
    AW_adThreats pushBack createHashMapFromArray [["o", _proj], ["kind", "missile"], ["side", _side], ["cls", _info get "ad"], ["ci", _info get "ci"],
        ["rcs", _info get "rcs"], ["man", _info get "man"], ["pen", _info get "pen"], ["mach", _info get "mach"], ["name", _info get "name"],
        ["eng", 0], ["by", []], ["done", false], ["t0", time]];
    (format ["цель: %1 (%2), сторона %3", _info get "name", _info get "ad", _side]) call AW_fnc_adLog;
};

// [аппарат] → запись цели (хранится на аппарате)
AW_fnc_adAirThreat = {
    params ["_v"];
    private _t = _v getVariable "AW_adThr";
    if (isNil "_t") then {
        private _row = ([typeOf _v] call AW_fnc_adClass) select 1;
        private _cls = if (count _row > 0) then { _row get "ad" } else {
            if (unitIsUAV _v) then { "drone" } else { ["aircraft", "helicopter"] select (_v isKindOf "Helicopter") }
        };
        private _coef = AW_airData get "coef";
        private _rcs = if (count _row > 0) then { _row get "rcs" } else { _coef get (["rcsAir", "rcsHeli", "rcsDrone"] select (["aircraft", "helicopter", "drone"] find _cls)) };
        _t = createHashMapFromArray [["o", _v], ["kind", "air"], ["side", sideUnknown], ["cls", _cls], ["ci", (AW_airData get "classes") find _cls],
            ["rcs", _rcs], ["man", 1], ["pen", false], ["mach", 0], ["name", if (count _row > 0) then { _row get "name" } else { typeOf _v }],
            ["eng", 0], ["by", []], ["done", false], ["t0", time]];
        _v setVariable ["AW_adThr", _t];
    };
    _t set ["side", side group ((crew _v) select 0)];
    _t
};

// [РЛС или пусковая со своей РЛС] → работает ли РЛС
AW_fnc_adRadarOk = {
    params ["_r"];
    alive _r && {!(_r getVariable ["AW_adOff", false])} && {!(_r getVariable ["AW_adEmcon", false])} && {((crew _r) findIf { alive _x }) >= 0}
};

// [машина с РЛС, её строка таблицы] → игровая дальность обнаружения, м
AW_fnc_adRadarM = {
    params ["_v", "_row"];
    private _m = if (AW_cfg get "adAddonRanges") then { getNumber (configOf _v >> "ACW_detectionRange") } else { 0 };
    if (_m <= 0) then {
        private _km = _row getOrDefault ["km", _row getOrDefault ["radarKm", 0]];
        _m = if (_km > 0) then { [_km] call AW_fnc_adGameM } else { _row getOrDefault ["radarM", 0] };
    };
    if (_m <= 0) then { _m = AW_airData get "genericRadarM" };
    _m
};

// пересчёт списков батарей и РЛС (раз в adScanStep с)
AW_fnc_adScan = {
    private _sams = [];
    private _radars = [];
    {
        if (alive _x) then {
            private _role = ([typeOf _x] call AW_fnc_adClass) select 0;
            if (_role == "sam") then { _sams pushBack _x };
            if (_role == "radar") then { _radars pushBack _x };
        };
    } forEach vehicles;
    AW_adSams = _sams;
    AW_adRadars = _radars;
    // связь с РЛС пересчитывается и тогда, когда в воздухе никого нет: пусковая должна ослепнуть заранее
    { [_x] call AW_fnc_adSamState } forEach _sams;
};

// [пусковая] → [строка, сторона, режим "radar" | "optical" | "native", дальность обнаружения м, дальность поражения м,
//               каналов, владелец каналов, точка обзора ASL, направление сектора или -1, пусковая] либо [] (пусковая не боеспособна)
AW_fnc_adSamState = {
    params ["_sam"];
    private _crew = (crew _sam) select { alive _x };
    if (!alive _sam || {_crew isEqualTo []} || {_sam getVariable ["AW_adOff", false]}) exitWith { [] };
    private _row = ([typeOf _sam] call AW_fnc_adClass) select 1;
    private _side = side group (_crew select 0);
    private _rangeM = _row get "rangeM";
    if (_rangeM <= 0) then { _rangeM = [_row get "rangeKm"] call AW_fnc_adGameM };
    private _optM = _row get "optM";
    if (_optM <= 0) then { _optM = [_row get "optKm"] call AW_fnc_adGameM };
    private _eye = (getPosASL _sam) vectorAdd [0, 0, 3];
    private _type = _row get "radar";
    if (_type == "none") exitWith { [_row, _side, "native", _optM, _rangeM min _optM, 1, _sam, _eye, -1, _sam] };
    private _radar = objNull;
    private _detM = 0;
    if (_type == "own") then {
        if ([_sam] call AW_fnc_adRadarOk) then { _radar = _sam; _detM = [_sam, _row] call AW_fnc_adRadarM };
    } else {
        private _link = AW_cfg get "adLinkRadius";
        {
            if ((_x distance2D _sam) <= _link && {[_x] call AW_fnc_adRadarOk}) then {
                private _rs = side group ((crew _x) select 0);
                if (_rs == _side || {(_side getFriend _rs) >= 0.6}) then {
                    private _m = [_x, ([typeOf _x] call AW_fnc_adClass) select 1] call AW_fnc_adRadarM;
                    if (_m > _detM) then { _detM = _m; _radar = _x };
                };
            };
        } forEach AW_adRadars;
    };
    private _blind = isNull _radar;
    if (_blind isNotEqualTo (_sam getVariable ["AW_adBlind", false])) then {
        _sam setVariable ["AW_adBlind", _blind, true];
        (format ["%1 у %2: %3", typeOf _sam, mapGridPosition _sam, ["РЛС есть — полный обзор", "РЛС нет — только оптика"] select _blind]) call AW_fnc_adLog;
    };
    if (_blind) exitWith {
        private _dir = _sam weaponDirection (currentWeapon _sam);
        if (vectorMagnitude _dir < 0.5) then { _dir = vectorDir _sam };
        [_row, _side, "optical", _optM, _rangeM min _optM, 1, _sam, _eye, ((_dir select 0) atan2 (_dir select 1) + 360) % 360, _sam]
    };
    [_row, _side, "radar", _detM, _rangeM, (_row get "ch") max 1, _radar, (getPosASL _radar) vectorAdd [0, 0, (AW_airData get "coef") get "antenna"], -1, _sam]
};

// [состояние пусковой, цель] → видит ли батарея цель
AW_fnc_adSees = {
    params ["_st", "_thr"];
    _st params ["_row", "_side", "_mode", "_detM", "_rangeM", "_ch", "_pool", "_eye", "_dir"];
    private _o = _thr get "o";
    private _p = getPosASL _o;
    private _lim = _detM;
    if (_mode == "radar") then {
        private _coef = AW_airData get "coef";
        _lim = _lim * ((((_thr get "rcs") / (_coef get "rcsRef")) ^ 0.25) min (_coef get "rcsMax"));
        // радиогоризонт: низколетящую цель РЛС видит поздно (реальные км → игровые м)
        private _alt = ((getPosATL _o) select 2) max 0;
        _lim = _lim min ([4.12 * (sqrt (_coef get "antenna") + sqrt _alt)] call AW_fnc_adGameM);
    };
    if ((_eye distance _p) > _lim) exitWith { false };
    if (_dir >= 0 && {abs ((((_eye getDir _p) - _dir + 540) % 360) - 180) > (AW_cfg get "adOpticalSector") / 2}) exitWith { false };
    !(terrainIntersectASL [_eye, _p])
};

// [состояние пусковой, цель] → вероятность поражения одной ракетой (0 — стрелять нельзя или бесполезно)
AW_fnc_adPk = {
    params ["_st", "_thr"];
    _st params ["_row", "_side", "_mode", "_detM", "_rangeM", "_ch", "_pool", "_eye", "_dir", "_sam"];
    private _ci = _thr get "ci";
    if (_ci < 0) exitWith { 0 };
    private _coef = AW_airData get "coef";
    private _pk = (_row get "pk") select _ci;
    if (_mode != "radar" && {_ci in (_coef get "hard")}) exitWith { 0 };
    if (_mode == "optical") then { _pk = _pk * ((_coef get "noRadar") select _ci) };
    if (_pk <= 0) exitWith { 0 };
    private _o = _thr get "o";
    private _d = (getPosASL _sam) distance (getPosASL _o);
    if (_d > _rangeM || {_d < 300}) exitWith { 0 };
    private _alt = (getPosATL _o) select 2;
    private _altMax = _row get "altMax";
    if ((_altMax > 0 && {_alt > _altMax}) || {_alt < (_row get "altMin")}) exitWith { 0 };
    // скорость: с сервера скорость чужого снаряда видна не всегда — тогда берём табличную
    private _v = vectorMagnitude (velocity _o);
    private _mach = if (_v > 30) then { _v / 340 } else { _thr get "mach" };
    private _vmax = _row get "vmax";
    if (_vmax > 0 && {_mach * 340 > _vmax}) exitWith { 0 };
    if (_mach > 0) then {
        _pk = _pk * (((1 - (_coef get "speedPenalty") * (_mach / ((_coef get "refMach") select _ci) - 1)) max (_coef get "speedMin")) min (_coef get "speedMax"));
    };
    _pk = _pk * (_thr get "man");
    if (_thr get "pen") then { _pk = _pk * (_coef get "penaids") };
    if ((_thr get "kind") == "air") then { _pk = _pk * (1 - (([_o, _row get "guid"] call AW_fnc_adCmChance) select 0)) };
    private _share = _d / _rangeM;
    private _edge = _coef get "edgeStart";
    if (_share > _edge) then { _pk = _pk * (1 - (1 - (_coef get "edgeFactor")) * (_share - _edge) / (1 - _edge)) };
    private _busy = (_pool getVariable ["AW_adBusy", []]) select { _x > time };
    _pool setVariable ["AW_adBusy", _busy];
    if (count _busy >= _ch) exitWith { 0 };
    _pk = _pk * (1 - (_coef get "saturation") * ((count _busy) / _ch));
    (_pk max 0) min (_coef get "pkMax")
};

// [пусковая, цель, попадёт?, ракет в залпе, строка таблицы] — полёт перехватчика и исход (сервер, scheduled)
AW_fnc_adIntercept = {
    params ["_sam", "_thr", "_hit", "_n", "_row"];
    private _o = _thr get "o";
    private _from = (getPosASL _sam) vectorAdd [0, 0, 6];
    private _p = _from;
    private _reached = false;
    private _z = objNull;
    if (_row get "gun") then {
        // пушка: очередь долетает за 1–3 с, снаряды рисует сам движок, если стреляет
        sleep (1 + (((_from distance (getPosASL _o)) / 900) min 3));
        _reached = !isNull _o;
    } else {
        // перехватчик — настоящая ракета пусковой (или запасная из настроек); ведёт её короткая серия шагов по 0,1 с
        private _cls = "";
        {
            private _a = getText (configFile >> "CfgMagazines" >> (_x select 0) >> "ammo");
            if (_cls == "" && {toLower getText (configFile >> "CfgAmmo" >> _a >> "simulation") == "shotmissile"}) then { _cls = _a };
        } forEach (magazinesAllTurrets _sam);
        if (_cls == "") then {
            private _spare = (AW_cfg get "adInterceptorClasses") select { isClass (configFile >> "CfgAmmo" >> _x) };
            if (_spare isNotEqualTo []) then { _cls = _spare select 0 };
        };
        if (_cls != "") then {
            _z = createVehicle [_cls, ASLToATL _p, [], 0, "CAN_COLLIDE"];
            if (!isNull _z) then { _z setPosASL _p; _z setVectorDirAndUp [[0, 0, 1], [0, -1, 0]] };
        };
        private _spd = AW_cfg get "adInterceptorSpeed";
        private _t0 = time;
        private _last = time;
        while { !isNull _o && {time - _t0 < (AW_cfg get "adInterceptorMaxTime")} && {!_reached} } do {
            sleep 0.1;
            if (!isNull _o) then {
                private _dt = ((time - _last) max 0.02) min 0.3;
                _last = time;
                private _tp = getPosASL _o;
                private _v = ((_spd * ((time - _t0) / 1.5)) max 150) min _spd;
                private _step = _v * _dt;
                if ((_p distance _tp) <= (_step + 40)) then { _reached = true } else {
                    private _dir = _p vectorFromTo _tp;
                    if (time - _t0 < 0.6) then { _dir = vectorNormalized (_dir vectorAdd [0, 0, 2]) };
                    _p = _p vectorAdd (_dir vectorMultiply _step);
                    if (!isNull _z) then { _z setPosASL _p; _z setVectorDir _dir; _z setVelocity (_dir vectorMultiply _v) };
                };
            };
        };
    };
    private _at = if (isNull _o) then { _p } else { getPosASL _o };
    if (!isNull _z) then { deleteVehicle _z };
    _thr set ["eng", ((_thr get "eng") - 1) max 0];
    if (!_reached) exitWith {
        (format ["%1: перехватчик не догнал цель %2", _row get "name", _thr get "name"]) call AW_fnc_adLog;
    };
    if (_hit) then {
        _thr set ["done", true];
        if ((_thr get "kind") == "air") then {
            // аппарат: дрон уничтожен, пилотируемая машина получает тяжёлое повреждение
            if ((_thr get "cls") == "drone") then { _o setDamage 1 } else { _o setDamage (((damage _o) + 0.5 + random 0.5) min 1) };
            _o setVariable ["AW_adThr", nil];
        } else {
            deleteVehicle _o;
        };
        private _e = createVehicle [AW_cfg get "adBlast", ASLToATL _at, [], 0, "CAN_COLLIDE"];
        if (!isNull _e) then { _e setPosASL _at; triggerAmmo _e };
    } else {
        _thr set ["by", (_thr get "by") - [_sam]];      // после промаха пусковая может стрелять по этой цели снова
        private _miss = _at vectorAdd [40 - random 80, 40 - random 80, 25];
        private _e = createVehicle [AW_cfg get "adBlastSmall", ASLToATL _miss, [], 0, "CAN_COLLIDE"];
        if (!isNull _e) then { _e setPosASL _miss; triggerAmmo _e };
    };
    (format ["%1 у %2: %3 — %4 (%5), ракет %6", _row get "name", mapGridPosition _sam, ["промах", "перехват"] select _hit, _thr get "name", _thr get "cls", _n]) call AW_fnc_adLog;
    if (_hit && {AW_cfg get "adNotify"} && {!isNil "AW_fnc_notifySide"} && {alive _sam}) then {
        private _crew = (crew _sam) select { alive _x };
        if (_crew isNotEqualTo []) then { [side group (_crew select 0), format ["ПВО (%1) сбила цель: %2", _row get "name", _thr get "name"]] call AW_fnc_notifySide };
    };
    if (!isNil "AW_adOnIntercept") then { [_sam, [_o, objNull] select _hit, _hit, _at, _thr get "cls", _thr get "name"] call AW_adOnIntercept };
};

// шаг сервера → сколько целей в учёте (0 — можно спать дольше)
AW_fnc_adTick = {
    AW_adThreats = AW_adThreats select { !isNull (_x get "o") && {!(_x get "done")} && {time - (_x get "t0") < 1200} };
    private _targets = AW_adThreats select { true };
    private _script = AW_cfg get "adScriptTargets";
    private _cue = AW_cfg get "adCueAircraft";
    private _air = [];
    if (_cue || {_script isNotEqualTo []}) then {
        {
            if (alive _x && {_x isKindOf "Air"} && {((getPosATL _x) select 2) > 8} && {((crew _x) findIf { alive _x }) >= 0}) then {
                private _t = [_x] call AW_fnc_adAirThreat;
                _air pushBack _t;
                if ((_t get "cls") in _script && {!(_t get "done")}) then { _targets pushBack _t };
            };
        } forEach vehicles;
    };
    if (_targets isEqualTo [] && {_air isEqualTo []}) exitWith { 0 };
    private _coef = AW_airData get "coef";
    private _maxOn = AW_cfg get "adMaxOnTarget";
    {
        private _sam = _x;
        private _st = [_sam] call AW_fnc_adSamState;
        if (_st isNotEqualTo []) then {
            _st params ["_row", "_side", "_mode"];
            // целеуказание движку: только батарея с работающей РЛС делится тем, что видит
            if (_cue && {_mode == "radar"}) then {
                {
                    private _o = _x get "o";
                    private _key = format ["AW_adCue%1", _side];
                    if ((_side getFriend (_x get "side")) < 0.6 && {time > (_o getVariable [_key, 0])} && {[_st, _x] call AW_fnc_adSees}) then {
                        _o setVariable [_key, time + 8];
                        _side reportRemoteTarget [_o, 12];
                    };
                } forEach _air;
            };
            // перехват: одна цель за шаг на пусковую
            if (time >= (_sam getVariable ["AW_adNext", 0])) then {
                private _ready = _row get "ready";
                if (_ready <= 0) then { _ready = AW_cfg get "adReadyDefault" };
                private _shots = _sam getVariable ["AW_adShots", 0];
                if (_shots >= _ready && {time >= (_sam getVariable ["AW_adRearmAt", 0])}) then { _shots = 0; _sam setVariable ["AW_adShots", 0] };
                if ((_row get "gun") || {_shots < _ready}) then {
                    private _fired = false;
                    {
                        private _thr = _x;
                        if (!_fired && {(_thr get "eng") < _maxOn} && {!(_sam in (_thr get "by"))} && {(_side getFriend (_thr get "side")) < 0.6} && {[_st, _thr] call AW_fnc_adSees}) then {
                            private _pk = [_st, _thr] call AW_fnc_adPk;
                            if (_pk > 0) then {
                                _fired = true;
                                private _n = 1;
                                if (!(_row get "gun") && {(_thr get "ci") in (_coef get "hard")}) then { _n = ((AW_cfg get "adSalvoHard") min (_ready - _shots)) max 1 };
                                private _hit = (random 1) < (1 - ((1 - _pk) ^ _n));
                                private _pool = _st select 6;
                                private _eta = (((getPosASL _sam) distance (getPosASL (_thr get "o"))) / (AW_cfg get "adInterceptorSpeed")) + 3;
                                _pool setVariable ["AW_adBusy", (_pool getVariable ["AW_adBusy", []]) + [time + _eta]];
                                _thr set ["eng", (_thr get "eng") + 1];
                                (_thr get "by") pushBack _sam;
                                _sam setVariable ["AW_adNext", time + (AW_cfg get "adLaunchGap")];
                                if !(_row get "gun") then {
                                    _sam setVariable ["AW_adShots", _shots + _n];
                                    if (_shots + _n >= _ready) then { _sam setVariable ["AW_adRearmAt", time + (AW_cfg get "adRearm")] };
                                };
                                (format ["%1 у %2 стреляет по %3 (%4): режим %5, вероятность одной ракетой %6, ракет %7", _row get "name", mapGridPosition _sam,
                                    _thr get "name", _thr get "cls", _mode, (round (_pk * 100)) / 100, _n]) call AW_fnc_adLog;
                                [_sam, _thr, _hit, _n, _row] spawn AW_fnc_adIntercept;
                            };
                        };
                    } forEach _targets;
                };
            };
        };
    } forEach AW_adSams;
    count _targets
};

// сводка в RPT (сервер)
AW_fnc_adStatus = {
    if (!isServer) exitWith { "AW_fnc_adStatus вызывается на сервере" };
    call AW_fnc_adScan;
    private _modes = createHashMapFromArray [["radar", 0], ["optical", 0], ["native", 0], ["off", 0]];
    {
        private _st = [_x] call AW_fnc_adSamState;
        private _m = if (_st isEqualTo []) then { "off" } else { _st select 2 };
        _modes set [_m, (_modes get _m) + 1];
    } forEach AW_adSams;
    private _text = format ["батарей: с РЛС %1, только оптика %2, без РЛС по штату %3, не боеспособны %4; РЛС %5 (работают %6); ракет в учёте %7; баланс %8 / колено %9 км / потолок %10 км",
        _modes get "radar", _modes get "optical", _modes get "native", _modes get "off", count AW_adRadars, { [_x] call AW_fnc_adRadarOk } count AW_adRadars,
        count AW_adThreats, AW_cfg get "adBalance", AW_cfg get "adKneeKm", AW_cfg get "adMaxKm"];
    ["AD", _text] call AW_fnc_log;
    _text
};

// ---------- запуск ----------
// пуски: с CBA — один обработчик на все классы, без него — Fired каждой машине и бойцу раз в 10 с
if (isClass (configFile >> "CfgPatches" >> "cba_xeh")) then {
    ["All", "fired", { _this call AW_fnc_adFired }] call CBA_fnc_addClassEventHandler;
} else {
    [] spawn { while { true } do { call AW_fnc_adHook; sleep 10 } };
};

// свои машины: ловушки, РЛС, слепые пусковые
[] spawn {
    sleep 3;
    while { true } do {
        if !(missionNamespace getVariable ["AW_hold", false]) then { call AW_fnc_adLocalStep };
        sleep (AW_cfg get "adLocalStep");
    };
};

if (isServer) then {
    AW_adThreats = [];
    AW_adSams = [];
    AW_adRadars = [];
    "AW_adReport" addPublicVariableEventHandler { (_this select 1) call AW_fnc_adTrack };
    [] spawn {
        sleep 5;
        private _nextScan = 0;
        while { true } do {
            private _n = 0;
            if !(missionNamespace getVariable ["AW_hold", false]) then {
                if (time >= _nextScan) then { _nextScan = time + (AW_cfg get "adScanStep"); call AW_fnc_adScan };
                _n = call AW_fnc_adTick;
            };
            sleep (AW_cfg get (["adIdleStep", "adStep"] select (_n > 0)));
        };
    };
};

(format ["модуль ПВО/ПРО готов: баланс %1 (колено %2 км, потолок %3 км), ЛА %4, ракет %5, комплексов %6, РЛС %7; ACW Guidance %8, CBA %9",
    AW_cfg get "adBalance", AW_cfg get "adKneeKm", AW_cfg get "adMaxKm", count (AW_airData get "aircraft"), count (AW_airData get "missiles"),
    count (AW_airData get "systems"), count (AW_airData get "radars"), !isNil "ACWG_fnc_ammoInfo", isClass (configFile >> "CfgPatches" >> "cba_xeh")]) call AW_fnc_adLog;
