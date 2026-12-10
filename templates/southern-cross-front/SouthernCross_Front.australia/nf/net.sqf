// «Южный крест · Фронт» — радиосеть: частоты, рации, узлы связи, распространение радиоволн, покрытие и последствия потери связи.
// Грузится ПЕРЕД radio.sqf (сервер, HC и клиент).
// Опорные узлы строятся у главной базы и городов NF_towns своей стороны. Уровень связи учитывает расстояние, прямую видимость
// над рельефом (один луч terrainIntersectASL), погоду SX_wx и глушилки SX_jammers. Кэш по клеткам 640 м на 20 с.
if (!isNil "NF_netLoaded") exitWith {};
NF_netLoaded = true;

NF_net_cfg = createHashMapFromArray [
    ["qMin",          0.10],     // качество ниже — связи нет
    ["qLink",         0.20],     // качество, с которым станции держат магистральную линию между собой
    ["qLow",          0.25],     // порог слабой связи: ниже группа получает приказы с задержкой и не делится целями
    ["penalties",     true],     // включить мягкие последствия плохой связи (< qLow) для групп ИИ
    ["orderDelay",    25],       // с: задержка выполнения маршрута при уровне связи ниже qLow
    ["snr0",          4],        // дБ: запас над шумом, при котором качество = 0
    ["snrSpan",       24],       // дБ: от нуля до отличного качества
    ["maxDist",       42000],    // м: предел рассмотрения станций на карте 40 км
    ["nodeRadius",    7200],     // м: уверенный радиус прямой связи подразделения до опорного узла на равнине
    ["linkRadius",    16000],    // м: рабочая дальность радиорелейной/УКВ линии между высокими узлами
    ["step",          400],      // м: шаг отсчётов рельефа (для тонкой модели игрока)
    ["tick",          20],       // с: пересчёт состава сети и проверка связи групп на сервере
    ["cacheCell",     640],      // м: размер клетки кэша уровня связи (64×64 клетки на 40960 м)
    ["cacheTTL",      20],       // с: время жизни записи в кэше уровня связи
    ["radioman",      15],       // м: ранцем радиста своей группы можно пользоваться с такого расстояния
    ["mobiles",       4],        // передвижных радиостанций у стороны на старте (простор Австралии больше)
    ["townNodes",     14],       // макс. опорных узлов у городов на сторону (16 секторов + крупные тыловые города)
    ["mobileCost",    150],      // очков eng: замена потерянной передвижной станции
    ["mobileRespawn", 900],      // с: через столько сторона заменяет потерянную станцию
    ["deployTime",    60],       // с стоянки: мачта поднята
    ["jamRadius",     1500],     // м: радиус подавления чужой станцией РЭБ / глушилкой из SX_jammers
    ["jamNear",       5],        // дБ фоновых помех РЭБ на земле противника у фронта (если нет явных глушилок)
    ["jamDeep",       13],       // дБ фоновых помех РЭБ в глубине земли противника
    ["dfChance",      0.45],     // вероятность пеленга передачи игрока противником при хорошем приёме
    ["dfQ",           0.35],     // качество приёма у противника, с которого возможен пеленг
    ["mobileWest",    ["CUP_B_M113A3_HQ_olive_USA", "CUP_B_LAV25_HQ_green", "CUP_B_M1130_CV_M2_Woodland", "B_Truck_01_box_F"]],
    ["mobileEast",    ["rhs_gaz66_r142_msv", "CUP_O_BRDM2_HQ_RUS", "Flex_CUP_IAF_BTR90_HQ", "O_Truck_03_device_F"]]
];

// диапазоны: ключ → [название, от МГц, до МГц, шум дБм, мин. эффективная высота антенны м, дБ за «глубокий лес», дБ грозовых помех]
NF_netBands = createHashMapFromArray [
    ["HF", ["КВ", 2, 30, -102, 9, 1, 9]],
    ["VL", ["УКВ-1 (30–88)", 30, 88, -104, 3, 4, 4]],
    ["FM", ["ЧМ-вещание", 88, 108, -97, 2.5, 5, 2]],
    ["VA", ["Авиационный АМ", 108, 137, -105, 2, 6, 4]],
    ["VH", ["УКВ-2 (137–174)", 137, 174, -113, 1.8, 7, 1]],
    ["UH", ["ДМВ (225–400)", 225, 400, -116, 1.2, 10, 0]],
    ["U4", ["ДМВ (400–470)", 400, 470, -114, 1.2, 12, 0]]
];

// частоты: [ключ, МГц, сторона ("" — гражданские), диапазон, название, режим, канал radio.sqf]
// режим: "open" — открытая речь, "enc" — шифр (чужой слышит только факт передачи)
NF_netFreqs = [
    // коалиция (Запад)
    ["W_cmd", 46.250, "WEST", "VL", "Командная сеть коалиции",      "enc",  "cmd"],
    ["W_inf", 38.700, "WEST", "VL", "Пехота",                       "open", "inf"],
    ["W_arm", 41.150, "WEST", "VL", "Бронетехника",                 "open", "arm"],
    ["W_air", 251.000,"WEST", "UH", "Авиация (наведение)",          "open", "air"],
    ["W_art", 52.450, "WEST", "VL", "Артиллерия (огневая сеть)",    "enc",  "art"],
    ["W_log", 64.300, "WEST", "VL", "Тыл и снабжение",              "open", "log"],
    ["W_hf",  7.850,  "WEST", "HF", "КВ: дальняя связь штаба",      "enc",  "cmd"],
    ["W_sqd", 311.500,"WEST", "UH", "Внутригрупповая",              "open", "sqd"],
    ["W_gur", 47.950, "WEST", "VL", "ГУР · Warhammer (защищённая)", "enc",  "gur"],
    // Восточный блок
    ["E_cmd", 33.150, "EAST", "VL", "Командная сеть противника",    "enc",  "cmd"],
    ["E_inf", 36.400, "EAST", "VL", "Пехота противника",            "open", "inf"],
    ["E_arm", 39.800, "EAST", "VL", "Бронетехника противника",      "open", "arm"],
    ["E_air", 282.500,"EAST", "UH", "Авиация противника",           "open", "air"],
    ["E_art", 44.850, "EAST", "VL", "Артиллерия противника",        "enc",  "art"],
    ["E_log", 57.200, "EAST", "VL", "Тыл противника",               "open", "log"],
    // гражданские и служебные каналы Австралии
    ["C_fm",    98.400, "", "FM", "Радио Южного Креста",            "open", "civ"],
    ["C_news",  102.700,"", "FM", "Перт FM: сводки и новости",      "open", "civ2"],
    ["C_dip",   106.300,"", "FM", "Вестник Содружества",            "open", "dip"],
    ["C_sth",   91.700, "", "FM", "Голос Юга (Аделаида)",           "open", "sth"],
    ["C_mnt",   89.100, "", "FM", "Волна Аутбэка (свободный эфир)", "open", "mnt"],
    ["C_guard", 121.500,"", "VA", "Аварийная авиационная",          "open", "guard"],
    ["C_atc",   118.700,"", "VA", "Перт-вышка (диспетчер)",         "open", "atc"],
    ["C_mar",   156.800,"", "VH", "Морской канал 16",               "open", "mar"],
    ["C_pol",   164.800,"", "VH", "Полиция штата",                  "open", "pol"],
    ["C_res",   168.425,"", "VH", "Спасатели и пожарная служба",    "open", "res"],
    ["C_cb",    27.185, "", "HF", "Си-Би: трасса Налларбор",        "open", "cb"],
    ["C_rc",    5.200,  "", "HF", "Королевская авиамедслужба",      "open", "rc"],
    ["C_pmr",   446.006,"", "U4", "Гражданские рации UHF CB",       "open", "pmr"]
];

// рации игрока: [ключ, название, мощность дБм, усиление дБ, высота м, диапазоны, дежурных каналов]
NF_netDevices = createHashMapFromArray [
    ["none", ["нет рации",                    0, -30, 1.5, [], 0]],
    ["hand", ["носимая, 5 Вт",               39, -11, 1.7, ["VL", "FM", "VA", "VH", "UH", "U4"], 3]],
    ["pack", ["ранцевая радиста, 20 Вт",     45, -2,  2.8, ["HF", "VL", "FM", "VA", "VH", "UH", "U4"], 6]],
    ["veh",  ["возимая, 50 Вт",              48, 2,   3.4, ["HF", "VL", "FM", "VA", "VH", "UH", "U4"], 8]]
];

// станции: вид → [название, мощность дБм, усиление дБ, высота антенны м]
NF_netKinds = createHashMapFromArray [
    ["tower",  ["вышка связи",              52, 7, 55]],
    ["base",   ["узел связи базы",          52, 7, 35]],
    ["town",   ["опорный узел сектора",     49, 5, 25]],
    ["mobile", ["передвижная радиостанция", 48, 4, 25]],
    ["march",  ["радиостанция на марше",    47, 0, 4]],
    ["hq",     ["КШМ",                      48, 4, 18]],
    ["mast",   ["полевая мачта",            48, 5, 25]],
    ["relay",  ["ретранслятор",             45, 3, 15]]
];

// станции сети: [id, вид, сторона, позиция земли ASL, имя, в сети (bool), объект]
if (isNil "NF_netStations") then { NF_netStations = [] };
if (isNil "NF_netLevelCache") then { NF_netLevelCache = createHashMap };

// ================= погода, глушилки и быстрый уровень связи =================

// → [множитель погоды 0..1, причина ("" если ясно)] по состоянию SX_wx и движка
NF_fnc_netWeatherMod = {
    private _wx = missionNamespace getVariable ["SX_wx", []];
    private _wName = "";
    private _dust = false;
    private _storm = (lightnings > 0.35 && {overcast > 0.65});
    private _rainVal = rain;

    if (_wx isEqualType createHashMap) then {
        _wName = toLower (str (_wx getOrDefault ["kind", _wx getOrDefault ["state", _wx getOrDefault ["name", ""]]]));
        if ((_wx getOrDefault ["dust", false]) isEqualTo true) then { _dust = true };
        if ((_wx getOrDefault ["storm", false]) isEqualTo true) then { _storm = true };
        private _wr = _wx getOrDefault ["rain", -1];
        if (_wr isEqualType 0 && {_wr >= 0}) then { _rainVal = _rainVal max _wr };
    } else {
        if (_wx isEqualType [] && {_wx isNotEqualTo []}) then {
            private _s0 = _wx param [0, ""];
            if (_s0 isEqualType "") then { _wName = toLower _s0 };
            {
                if (_x isEqualType "") then {
                    private _lx = toLower _x;
                    if ((_lx find "dust") >= 0 || {(_lx find "sand") >= 0} || {(_lx find "пыл") >= 0} || {(_lx find "бур") >= 0}) then { _dust = true };
                    if ((_lx find "storm") >= 0 || {(_lx find "thunder") >= 0} || {(_lx find "гроз") >= 0}) then { _storm = true };
                };
            } forEach _wx;
        } else {
            if (_wx isEqualType "") then { _wName = toLower _wx };
        };
    };

    if (!_dust && {_wName != ""}) then {
        if ((_wName find "dust") >= 0 || {(_wName find "sand") >= 0} || {(_wName find "пыл") >= 0} || {(_wName find "песч") >= 0}) then { _dust = true };
    };
    if (!_storm && {_wName != ""}) then {
        if ((_wName find "storm") >= 0 || {(_wName find "thunder") >= 0} || {(_wName find "гроз") >= 0}) then { _storm = true };
    };

    if (_storm) exitWith { [0.70, "грозовые разряды"] };
    if (_dust) exitWith { [0.80, "пыльная буря"] };
    if (_rainVal > 0.5) exitWith { [0.85, "сильный ливень"] };
    [1.0, ""]
};

// [позиция, сторона] → чужая активная глушилка в радиусе jamRadius (1500 м)?
NF_fnc_netHasJammer = {
    params [["_pos", [0, 0, 0]], ["_side", ""]];
    if (isNil "SX_jammers") exitWith { false };
    private _jList = missionNamespace getVariable ["SX_jammers", []];
    if (_jList isEqualType createHashMap) then { _jList = values _jList };
    if !(_jList isEqualType []) exitWith { false };
    private _r = NF_net_cfg get "jamRadius";
    (_jList findIf {
        private _ok = false;
        if (_x isEqualType objNull) then {
            if (!isNull _x && {alive _x} && {(_x distance2D _pos) <= _r} && {_x getVariable ["SX_jamActive", true]}) then {
                private _js = _x getVariable ["SX_side", _x call NF_fnc_sideStr];
                _ok = (_js != "" && {_js != "CIV"} && {_js != _side});
            };
        } else {
            if (_x isEqualType createHashMap) then {
                private _jo = _x getOrDefault ["obj", objNull];
                private _jp = if (!isNull _jo) then { getPosATL _jo } else { _x getOrDefault ["pos", []] };
                private _on = (_x getOrDefault ["active", _x getOrDefault ["on", true]]) && {isNull _jo || {alive _jo}};
                private _js = _x getOrDefault ["side", if (!isNull _jo) then { _jo call NF_fnc_sideStr } else { "" }];
                private _jr = _x getOrDefault ["radius", _r];
                if (_on && {count _jp >= 2} && {(_jp distance2D _pos) <= _jr} && {_js != ""} && {_js != "CIV"} && {_js != _side}) then { _ok = true };
            } else {
                if (_x isEqualType [] && {count _x >= 2}) then {
                    private _e0 = _x select 0;
                    if (_e0 isEqualType objNull) then {
                        private _js = _x param [1, _e0 call NF_fnc_sideStr];
                        if (!isNull _e0 && {alive _e0} && {(_e0 distance2D _pos) <= _r} && {_js != ""} && {_js != "CIV"} && {_js != _side}) then { _ok = true };
                    } else {
                        if (_e0 isEqualType [] && {count _e0 >= 2}) then {
                            private _js = _x param [1, ""];
                            private _on = _x param [2, true];
                            if (_on && {(_e0 distance2D _pos) <= _r} && {_js != ""} && {_js != "CIV"} && {_js != _side}) then { _ok = true };
                        };
                    };
                };
            };
        };
        _ok
    }) >= 0
};

// [pos (объект или координаты), sideStr] call NF_fnc_netLevel → [уровень 0..1, "причина словами"]
// Расчёт без покадровой нагрузки: лучший из узлов своей стороны в сети + логарифмическое затухание + один луч terrainIntersectASL
// (узел +25 м, точка +2 м; закрыт рельефом — ×0,35) + погода SX_wx + помехи SX_jammers (×0,3). Кэш по клеткам 640 м на 20 с.
NF_fnc_netLevel = {
    params [["_pos", [0, 0, 0], [[], objNull]], ["_sideStr", "", ["", sideUnknown, objNull, grpNull]]];
    if (_pos isEqualType objNull) then {
        if (isNull _pos) exitWith { _pos = [] };
        if (_sideStr isEqualTo "") then { _sideStr = _pos call NF_fnc_sideStr };
        _pos = getPosATL (vehicle _pos);
    };
    if !(_sideStr isEqualType "") then { _sideStr = _sideStr call NF_fnc_sideStr };
    _sideStr = toUpper _sideStr;
    if (count _pos < 2) exitWith { [0, "неизвестные координаты"] };
    if (_sideStr in ["", "CIV"]) then { _sideStr = "*" };

    private _cell = NF_net_cfg get "cacheCell";
    private _cx = floor ((_pos select 0) / _cell);
    private _cy = floor ((_pos select 1) / _cell);
    // высота над землёй для воздушных целей (выше 25 м кэшируем отдельно по эшелону 100 м)
    private _agl = if (count _pos >= 3) then { (_pos select 2) max 0 } else { 0 };
    private _altBin = if (_agl > 25) then { ceil (_agl / 100) } else { 0 };
    private _sig = missionNamespace getVariable ["NF_netSig2", 0];
    private _ckey = format ["%1_%2_%3_%4_%5", _sideStr, _cx, _cy, _altBin, _sig];

    private _now = time;
    private _hit = NF_netLevelCache getOrDefault [_ckey, []];
    if (_hit isNotEqualTo [] && {(_now - (_hit select 0)) < (NF_net_cfg get "cacheTTL")}) exitWith {
        +(_hit select 1)
    };

    private _sts = if (_sideStr == "*") then {
        NF_netStations
    } else {
        // для зелёных (GUER), если своих станций нет, связь идёт только у своих опорных точек или не выше базовой
        NF_netStations select { (_x select 2) == _sideStr && {_x select 5} }
    };
    if (_sts isEqualTo []) exitWith {
        private _res = [0, "нет доступных узлов связи"];
        NF_netLevelCache set [_ckey, [_now, _res]];
        +_res
    };

    private _px = _pos select 0;
    private _py = _pos select 1;
    private _terrZ = (getTerrainHeightASL [_px, _py]) max 0;
    private _ptASL = [_px, _py, _terrZ + 2 + _agl];
    // подъём точки над равниной расширяет радиогоризонт и дальность прямой связи
    private _elevBonus = (1 + ((_terrZ + _agl) / 450)) min 2.2;
    private _rRef = (NF_net_cfg get "nodeRadius") * _elevBonus;
    private _maxD = NF_net_cfg get "maxDist";

    // кандидаты: берём до 4 ближайших по расстоянию узлов, чтобы пускать луч рельефа максимум 4 раза на клетку в 20 с
    private _cands = [];
    {
        private _sp = _x select 3;
        private _d = _sp distance2D [_px, _py];
        if (_d <= _maxD) then { _cands pushBack [_d, _x] };
    } forEach _sts;

    if (_cands isEqualTo []) exitWith {
        private _res = [0, "слишком далеко от узлов связи"];
        NF_netLevelCache set [_ckey, [_now, _res]];
        +_res
    };
    _cands sort true;
    if (count _cands > 4) then { _cands resize 4 };

    (call NF_fnc_netWeatherMod) params ["_wxMul", "_wxWhy"];
    private _jammed = if (_sideStr != "*") then { [[_px, _py, 0], _sideStr] call NF_fnc_netHasJammer } else { false };
    private _jamMul = if (_jammed) then { 0.30 } else { 1.0 };

    private _bestLvl = -1;
    private _bestD = 1e9;
    private _bestBlocked = false;
    private _bestName = "";

    {
        _x params ["_d", "_st"];
        _st params ["", "_kind", "", "_sp", "_nm"];
        private _kindBoost = switch (_kind) do {
            case "tower": { 1.30 };
            case "base":  { 1.25 };
            case "town":  { 1.00 };
            case "march": { 0.55 };
            default       { 0.95 };
        };
        private _rEff = _rRef * _kindBoost;
        // логарифмическое затухание: вблизи узла ~1.0, на границе радиуса ~0.55, дальше плавный спад до 0 к ~3.2 радиуса
        private _km = (_d max 80) / 1000;
        private _rKm = (_rEff max 1000) / 1000;
        private _lvl = 1 - 0.45 * ((ln (1 + _km * 2.4)) / (ln (1 + _rKm * 2.4)));
        if (_d > _rEff) then {
            _lvl = _lvl - 0.38 * (log (_d / _rEff));
        };
        _lvl = (_lvl max 0) min 1;

        private _blocked = false;
        if (_lvl > 0.04 && {_d > 180}) then {
            // один луч между антенной узла на высоте 25 м (или выше у мачты/вышки) и точкой на высоте 2 м
            private _antH = ((NF_netKinds getOrDefault [_kind, ["", 48, 4, 25]]) select 3) max 25;
            private _nodeASL = [_sp select 0, _sp select 1, ((_sp select 2) max ((getTerrainHeightASL _sp) max 0)) + _antH];
            _blocked = terrainIntersectASL [_nodeASL, _ptASL];
            if (_blocked) then { _lvl = _lvl * 0.35 };
        };

        _lvl = ((_lvl * _wxMul * _jamMul) max 0) min 1;
        if (_lvl > _bestLvl) then {
            _bestLvl = _lvl;
            _bestD = _d;
            _bestBlocked = _blocked;
            _bestName = _nm;
        };
    } forEach _cands;

    _bestLvl = (round (_bestLvl * 100)) / 100;
    private _reasons = [];
    if (_jammed) then { _reasons pushBack "подавление РЭБ противника" };
    if (_bestBlocked) then { _reasons pushBack "закрыто рельефом" };
    if (_bestD > _rRef * 1.15) then {
        _reasons pushBack format ["удаление %1 км от узла «%2»", (round (_bestD / 100)) / 10, _bestName];
    };
    if (_wxWhy != "") then { _reasons pushBack _wxWhy };

    private _why = if (_bestLvl >= 0.70 && {_reasons isEqualTo []}) then {
        format ["уверенная связь через «%1» (%2 км)", _bestName, (round (_bestD / 100)) / 10]
    } else {
        if (_reasons isEqualTo []) then {
            format ["рабочая связь через «%1» (%2 км)", _bestName, (round (_bestD / 100)) / 10]
        } else {
            _reasons joinString ", "
        };
    };

    if (count NF_netLevelCache > 2048) then { NF_netLevelCache = createHashMap };
    private _res = [_bestLvl, _why];
    NF_netLevelCache set [_ckey, [_now, _res]];
    +_res
};

// ================= детальное распространение для раций игрока =================

// [точка A (ASL земли), высота антенны A, точка B, высота B, частота МГц, диапазон] → потери дБ
NF_fnc_netLoss = {
    params ["_a", "_ha", "_b", "_hb", "_f", "_band"];
    private _d = (_a distance2D _b) max 25;
    private _km = _d / 1000;
    private _hMin = (NF_netBands get _band) select 4;
    private _fsl = 32.45 + 20 * log _km + 20 * log _f;
    // высота антенны над землёй: у летящего борта — вместе с высотой полёта
    private _ea = (((_a select 2) - ((getTerrainHeightASL _a) max 0)) max 0) + _ha;
    private _eb = (((_b select 2) - ((getTerrainHeightASL _b) max 0)) max 0) + _hb;
    private _pe = 116 + 38 * log _km - 20 * log ((_ea max _hMin) * (_eb max _hMin));
    private _loss = _fsl max _pe;
    // дифракция на рельефе: сначала быстрый луч прямой видимости, и только при пересечении — оценка главной преграды
    private _za = (_a select 2) + _ha;
    private _zb = (_b select 2) + _hb;
    if (_d > 250 && {terrainIntersectASL [[_a select 0, _a select 1, _za], [_b select 0, _b select 1, _zb]]}) then {
        private _n = ((ceil (_d / (NF_net_cfg get "step"))) max 4) min 18;
        private _lam = 300 / _f;
        private _vMax = 0.2;
        private _ax = _a select 0;
        private _ay = _a select 1;
        private _dx = (_b select 0) - _ax;
        private _dy = (_b select 1) - _ay;
        for "_i" from 1 to (_n - 1) do {
            private _t = _i / _n;
            private _h = ((getTerrainHeightASL [_ax + _dx * _t, _ay + _dy * _t]) max 0) - (_za + (_zb - _za) * _t);
            if (_h > 0) then {
                private _d1 = _d * _t;
                private _d2 = _d - _d1;
                private _v = _h * sqrt (2 * _d / (_lam * _d1 * _d2));
                if (_v > _vMax) then { _vMax = _v };
            };
        };
        private _w = _vMax - 0.1;
        _loss = _loss + (((6.9 + 20 * log (sqrt (_w * _w + 1) + _w)) max 8) min 32);
    };
    _loss
};

// [передатчик ASL, P дБм, G дБ, h, приёмник ASL, G, h, частота, диапазон, доп. потери] → качество 0..1
NF_fnc_netQ = {
    params ["_a", "_p", "_ga", "_ha", "_b", "_gb", "_hb", "_f", "_band", ["_extra", 0]];
    if ((_a distance2D _b) > (NF_net_cfg get "maxDist")) exitWith { 0 };
    private _bd = NF_netBands get _band;
    private _rx = _p + _ga + _gb - ([_a, _ha, _b, _hb, _f, _band] call NF_fnc_netLoss) - _extra;
    private _noise = (_bd select 3) + (_bd select 6) * (lightnings * overcast);
    private _q = (((_rx - _noise - (NF_net_cfg get "snr0")) / (NF_net_cfg get "snrSpan")) max 0) min 1;
    (call NF_fnc_netWeatherMod) params ["_wxMul"];
    _q * _wxMul
};

// юнит или объект → позиция земли под ним ASL (для антенны высота добавляется отдельно); в воздухе — сама позиция
NF_fnc_netPos = {
    getPosASL (vehicle _this)
};

// юнит → дБ потерь от леса и зданий вокруг (только для живой точки)
NF_fnc_netClutter = {
    params ["_u", "_band"];
    if (vehicle _u != _u) exitWith { 0 };
    private _veg = (NF_netBands get _band) select 5;
    private _n = count (nearestTerrainObjects [_u, ["TREE"], 25, false, true]);
    private _x = _veg * ((_n / 25) min 1);
    if (insideBuilding _u > 0.6) then { _x = _x + _veg * 0.8 + 3 };
    _x
};

// [позиция, сторона] → дБ помех РЭБ противника (глушилки SX_jammers, War Kit или территория противника)
NF_fnc_netJam = {
    params ["_p", "_side"];
    private _db = 0;
    if ([_p, _side] call NF_fnc_netHasJammer) then { _db = _db + 18 };
    if (missionNamespace getVariable ["BFW_ewOn", false]) exitWith {
        _db + ([[_p select 0, _p select 1, ((getTerrainHeightASL _p) max 0) + 2], "VHF", [sideUnknown, SX_sideW, SX_sideE] select ((["", "WEST", "EAST"] find _side) max 0)] call BFW_fnc_ewJam)
    };
    private _o = missionNamespace getVariable ["NF_netOwner", []];
    if (_o isEqualTo []) exitWith { _db };
    private _cell = NF_mcfg get "cell";
    private _n = floor (worldSize / _cell);
    private _foe = [0, 2, 1] select ((["", "WEST", "EAST"] find _side) max 0);
    if (_foe == 0) exitWith { _db };
    private _ix = floor ((_p select 0) / _cell);
    private _iy = floor ((_p select 1) / _cell);
    private _at = {
        params ["_x1", "_y1"];
        if (_x1 < 0 || {_y1 < 0} || {_x1 >= _n} || {_y1 >= _n}) exitWith { 0 };
        _o param [_y1 * _n + _x1, 0]
    };
    if (([_ix, _iy] call _at) != _foe) exitWith { _db };
    private _deep = ([[3, 0], [-3, 0], [0, 3], [0, -3]] findIf { private _v = [_ix + (_x select 0), _iy + (_x select 1)] call _at; _v != _foe && {_v != 0} }) < 0;
    _db + (NF_net_cfg get (["jamNear", "jamDeep"] select _deep))
};

// класс рюкзака → это рация? (TFAR: tf_hasLRradio; запасной признак — имя класса)
NF_fnc_netIsPack = {
    private _c = _this;
    if (_c == "") exitWith { false };
    if (isNil "NF_netPackCache") then { NF_netPackCache = createHashMap };
    private _hit = NF_netPackCache getOrDefault [_c, -1];
    if (_hit isEqualType true) exitWith { _hit };
    private _cfg = configFile >> "CfgVehicles" >> _c;
    private _l = toLower _c;
    private _r = getNumber (_cfg >> "tf_hasLRradio") > 0
        || {(["rt1523", "anprc155", "anarc", "mr3000", "mr6000", "bussole", "radio", "_lr"] findIf { (_l find _x) >= 0 }) >= 0};
    NF_netPackCache set [_c, _r];
    _r
};

// юнит → носимая рация в слоте рации?
NF_fnc_netHasHand = {
    private _u = _this;
    ((assignedItems _u) findIf {
        private _c = configFile >> "CfgWeapons" >> _x;
        _x == "ItemRadio" || {getNumber (_c >> "tf_radio") > 0} || {getNumber (_c >> "tf_prototype") > 0} || {_x isKindOf ["ItemRadio", configFile >> "CfgWeapons"]}
    }) >= 0
};

// юнит → ключ его лучшей рации: "veh" | "pack" | "hand" | "none"
NF_fnc_netDevice = {
    private _u = _this;
    if (isNull _u || {!alive _u}) exitWith { "none" };
    private _v = vehicle _u;
    if (_v != _u && {!(_v isKindOf "StaticWeapon")} && {!(_v isKindOf "Quadbike_01_base_F")} && {getNumber (configOf _v >> "side") in [0, 1, 2]}) exitWith { "veh" };
    if ((backpack _u) call NF_fnc_netIsPack) exitWith { "pack" };
    private _r = NF_net_cfg get "radioman";
    if (((units group _u) findIf { alive _x && {_x != _u} && {_x distance _u < _r} && {(backpack _x) call NF_fnc_netIsPack} }) >= 0) exitWith { "pack" };
    if (_u call NF_fnc_netHasHand) exitWith { "hand" };
    "none"
};

// ключ частоты → запись или []
NF_netFreqIndex = createHashMapFromArray (NF_netFreqs apply { [_x select 0, _x] });
NF_fnc_netFreq = { NF_netFreqIndex getOrDefault [_this, []] };
// сторона + канал radio.sqf → ключ частоты
NF_fnc_netKeyOf = {
    params ["_side", "_ch"];
    private _i = NF_netFreqs findIf { (_x select 6) == _ch && {(_x select 2) == _side || {(_x select 2) == ""}} };
    if (_i < 0) then { "" } else { (NF_netFreqs select _i) select 0 }
};
// МГц → «46,250»
NF_fnc_netMHz = {
    private _t = round (_this * 1000);
    private _s = str (_t mod 1000);
    while { count _s < 3 } do { _s = "0" + _s };
    format ["%1,%2", floor (_t / 1000), _s]
};

// [юнит, сторона станций, частота, диапазон, только в сети, направление: true — приём юнитом, false — приём станцией] → [качество, станция]
NF_fnc_netBest = {
    params ["_u", "_side", "_f", "_band", ["_onlineOnly", true], ["_rx", true]];
    private _dev = NF_netDevices get (_u call NF_fnc_netDevice);
    if !(_band in (_dev select 4)) exitWith { [0, []] };
    private _pos = _u call NF_fnc_netPos;
    private _cl = ([_u, _band] call NF_fnc_netClutter) + (if (_side == (_u call NF_fnc_sideStr)) then { [_pos, _side] call NF_fnc_netJam } else { 0 });
    private _maxD = NF_net_cfg get "maxDist";
    // отбираем не более 6 ближайших подходящих станций, не перебирая всю карту трассами рельефа
    private _cands = [];
    {
        _x params ["", "", "_s", "_sp", "", "_on"];
        if ((_side == "*" || {_s == _side}) && {_on || {!_onlineOnly}}) then {
            private _d = _sp distance2D _pos;
            if (_d <= _maxD) then { _cands pushBack [_d, _x] };
        };
    } forEach NF_netStations;
    _cands sort true;
    if (count _cands > 6) then { _cands resize 6 };

    private _best = 0;
    private _st = [];
    {
        private _rec = _x select 1;
        _rec params ["", "_kind", "", "_sp"];
        (NF_netKinds getOrDefault [_kind, ["", 48, 4, 25]]) params ["", "_p", "_g", "_h"];
        private _q = if (_rx) then {
            [_sp, _p, _g, _h, _pos, _dev select 2, _dev select 3, _f, _band, _cl] call NF_fnc_netQ
        } else {
            [_pos, _dev select 1, _dev select 2, _dev select 3, _sp, _g, _h, _f, _band, _cl] call NF_fnc_netQ
        };
        if (_q > _best) then { _best = _q; _st = _rec };
    } forEach _cands;
    [_best, _st]
};

// юнит → качество двусторонней связи со штабом 0..1 (для ИИ — быстрый кэшированный расчёт NF_fnc_netLevel; для игрока — с учётом его рации)
NF_fnc_netComm = {
    private _u = _this;
    if (isNull _u || {!alive _u}) exitWith { 0 };
    private _side = _u call NF_fnc_sideStr;
    if (!isPlayer _u) exitWith { ([_u, _side] call NF_fnc_netLevel) select 0 };
    private _up = ([_u, _side, 46, "VL", true, false] call NF_fnc_netBest) select 0;
    private _hf = ([_u, _side, 7.85, "HF", true, false] call NF_fnc_netBest) select 0;
    _up max _hf
};

// ================= клиент: качество приёма по сетям и карта покрытия =================
if (hasInterface) then {
    NF_netRx = createHashMap;      // ключ частоты → качество приёма
    NF_netLinkQ = 0;               // качество связи со штабом
    NF_netVia = "";                // через какую станцию
    NF_netReason = "";             // пояснение текущего уровня связи
    NF_netDev = "none";
    [] spawn {
        waitUntil { !isNull player && {time > 1} && {!isNil "NF_fnc_sideStr"} };
        private _sig = "";
        private _force = 0;
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            private _u = player;
            NF_netDev = _u call NF_fnc_netDevice;
            private _now = str [(getPosASL (vehicle _u)) apply { round (_x / 25) }, NF_netDev, missionNamespace getVariable ["NF_netSig2", 0]];
            if (_now != _sig || {time > _force}) then {
                _sig = _now;
                _force = time + 20;
                private _side = _u call NF_fnc_sideStr;
                private _up = [_u, _side, 46, "VL", true, false] call NF_fnc_netBest;
                private _hf = [_u, _side, 7.85, "HF", true, false] call NF_fnc_netBest;
                private _b = if ((_hf select 0) > (_up select 0)) then { _hf } else { _up };
                NF_netLinkQ = _b select 0;
                NF_netVia = if ((_b select 1) isEqualTo []) then { "" } else { (_b select 1) select 4 };
                NF_netReason = ([_u, _side] call NF_fnc_netLevel) select 1;
                private _done = createHashMap;
                private _m = createHashMap;
                {
                    _x params ["_k", "_f", "_s", "_band"];
                    private _g = _s + _band;
                    if !(_g in _done) then {
                        private _q = ([_u, ["*", _s] select (_s != ""), _f, _band, _s == _side, true] call NF_fnc_netBest) select 0;
                        _done set [_g, _q];
                    };
                    _m set [_k, _done get _g];
                } forEach NF_netFreqs;
                NF_netRx = _m;
            };
            sleep 5;
        };
    };

    // ---------------- карта покрытия: слои рисуются на карте игрока без перебора воды и пустыни вне станций
    NF_netLayers = [
        ["выключена", "", 0, "", ""],
        ["связь подразделений со штабом (опорная сеть)", "VL", 46, "own", "lvl"],
        ["связь вашей рации со штабом, УКВ 46 МГц", "VL", 46, "own", "dev"],
        ["связь вашей рации со штабом, КВ 7,85 МГц", "HF", 7.85, "own", "dev"],
        ["авиация и группа, ДМВ 251 МГц", "UH", 251, "own", "lis"],
        ["гражданское радио, ЧМ 98,4 МГц", "FM", 98.4, "*", "lis"],
        ["где слышны сети противника, УКВ 36 МГц", "VL", 36.4, "foe", "lis"],
        ["где противник может вас запеленговать", "VL", 46, "foe", "dev"]
    ];
    NF_netLayer = 0;
    NF_netCells = [];
    NF_netCovKey = "";
    NF_netCovH = scriptNull;

    // пересчитать слой (scheduled): считаем только сушу в окрестности узлов, а не пустой океан 40×40 км
    NF_fnc_netCoverage = {
        (NF_netLayers select NF_netLayer) params ["_name", "_band", "_f", "_who", "_mode"];
        private _side = player call NF_fnc_sideStr;
        private _foeSide = _side call NF_fnc_enemyOf;
        private _sts = NF_netStations select {
            switch (_who) do {
                case "own": { (_x select 2) == _side && {_x select 5} };
                case "foe": { (_x select 2) == _foeSide && {_mode != "dev" || {_x select 5}} };
                default { true };
            }
        };
        private _devKey = if (NF_netDev == "none") then { "hand" } else { NF_netDev };
        private _dev = NF_netDevices get _devKey;
        private _has = (_mode == "lvl") || {_band in (_dev select 4)};
        private _cell = NF_mcfg get "cell";
        private _n = floor (worldSize / _cell);
        private _reach = if (_band == "HF") then { 36000 } else { 18000 };
        private _out = [];
        private _land = 0;
        for "_ix" from 0 to (_n - 1) do {
            for "_iy" from 0 to (_n - 1) do {
                private _c = [(_ix + 0.5) * _cell, (_iy + 0.5) * _cell];
                if (!surfaceIsWater _c) then {
                    _land = _land + 1;
                    private _q = 0;
                    if (_has && {_sts findIf { ((_x select 3) distance2D _c) <= _reach } >= 0}) then {
                        if (_mode == "lvl") then {
                            _q = ([_c, _side] call NF_fnc_netLevel) select 0;
                        } else {
                            private _pos = [_c select 0, _c select 1, (getTerrainHeightASL _c) max 0];
                            private _jam = if (_who == "own") then { [_c, _side] call NF_fnc_netJam } else { 0 };
                            {
                                if (_q < 0.95 && {((_x select 3) distance2D _c) <= _reach}) then {
                                    (NF_netKinds getOrDefault [_x select 1, ["", 48, 4, 25]]) params ["", "_p", "_g", "_h"];
                                    private _v = if (_mode == "dev") then {
                                        [_pos, _dev select 1, _dev select 2, _dev select 3, _x select 3, _g, _h, _f, _band, _jam] call NF_fnc_netQ
                                    } else {
                                        [_x select 3, _p, _g, _h, _pos, _dev select 2, _dev select 3, _f, _band, _jam] call NF_fnc_netQ
                                    };
                                    _q = _q max _v;
                                };
                            } forEach _sts;
                        };
                    };
                    if (_who == "foe" && {_mode == "dev"} && {_q < (NF_net_cfg get "dfQ")}) then { _q = 0 };
                    if (_q >= (NF_net_cfg get "qMin")) then { _out pushBack [_c, _q] };
                };
            };
            uiSleep 0.02;
        };
        private _isFoe = _who == "foe";
        private _half = _cell / 2;
        NF_netCells = _out apply {
            _x params ["_c", "_q"];
            private _col = if (_isFoe) then { [1, 0.35 * (1 - _q), 0.1, 0.12 + 0.3 * _q] } else { [1 - _q, 0.35 + 0.5 * _q, 0.1, 0.16 + 0.26 * _q] };
            [_c, _half, _half, 0, _col, "#(rgb,8,8,3)color(1,1,1,1)"]
        };
        private _good = { (_x select 1) >= 0.5 } count _out;
        private _any = count _out;
        NF_netCovText = format ["%1 · узлов %2 · уверенно %3%5 суши, слабая связь ещё %4%5", _name, count _sts,
            round (100 * _good / (_land max 1)), round (100 * (_any - _good) / (_land max 1)), "%"];
        systemChat ("Покрытие: " + NF_netCovText);
    };

    NF_fnc_netLayerNext = {
        params [["_i", -1, [0]]];
        if (!scriptDone NF_netCovH) then { terminate NF_netCovH };
        NF_netLayer = if (_i < 0) then { (NF_netLayer + 1) mod (count NF_netLayers) } else { _i };
        NF_netCells = [];
        NF_netCovKey = "";
        systemChat format ["Карта покрытия: %1", (NF_netLayers select NF_netLayer) select 0];
    };

    NF_fnc_netDraw = {
        if (NF_netLayer == 0) exitWith {};
        private _ctrl = _this;
        private _half = (NF_mcfg get "cell") / 2;
        (ctrlPosition _ctrl) params ["_left", "_top", "_width", "_height"];
        (_ctrl ctrlMapScreenToWorld [_left, _top]) params ["_west", "_north"];
        (_ctrl ctrlMapScreenToWorld [_left + _width, _top + _height]) params ["_east", "_south"];
        {
            (_x select 0) params ["_px", "_py"];
            if (_px >= _west - _half && {_px <= _east + _half} && {_py >= _south - _half} && {_py <= _north + _half}) then {
                _ctrl drawRectangle _x;
            };
        } forEach NF_netCells;
        private _side = player call NF_fnc_sideStr;
        {
            _x params ["", "_kind", "_s", "_sp", "_nm", "_on"];
            if (_s == _side && {_kind != "tower"}) then {
                _ctrl drawIcon ["\A3\ui_f\data\map\markers\nato\b_installation.paa", [[0.6, 0.6, 0.6, 1], [0.2, 0.7, 1, 1]] select _on,
                    _sp, 18, 18, 0, _nm + (["  (вне сети)", ""] select _on), 1, 0.035, "RobotoCondensed", "right"];
            };
        } forEach NF_netStations;
    };

    [] spawn {
        waitUntil { !isNull player && {time > 2} && {!isNil "NF_mcfg"} };
        waitUntil { sleep 1; !isNull ((findDisplay 12) displayCtrl 51) };
        ((findDisplay 12) displayCtrl 51) ctrlAddEventHandler ["Draw", { (_this select 0) call NF_fnc_netDraw }];
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            sleep 4;
            if (NF_netLayer > 0) then {
                private _key = str [NF_netLayer, NF_netDev, NF_netStations apply { [_x select 0, _x select 1, _x select 2, (_x select 3) apply { round (_x / 150) }, _x select 5] }];
                if (_key != NF_netCovKey) then {
                    NF_netCovKey = _key;
                    if (!scriptDone NF_netCovH) then { terminate NF_netCovH };
                    NF_netCovH = [] spawn NF_fnc_netCoverage;
                    waitUntil { sleep 1; scriptDone NF_netCovH || {NF_netCovKey == ""} };
                };
            };
        };
    };
};

// ================= локальное наложение задержки приказа (выполняется у владельца группы через SX_fnc_ownerDo) =================
NF_fnc_netDelayLocal = {
    params [["_g", grpNull, [grpNull]], ["_delay", 25, [0]], ["_wpSig", "", [""]]];
    if (isNull _g || {!local _g}) exitWith {};
    if (_g getVariable ["NF_netDelaying", false]) exitWith {};
    // в бою под огнём бойцы не замирают посреди поля — задержка касается только походных перестроений
    if ((behaviour (leader _g)) == "COMBAT") exitWith {};
    [_g, _delay, _wpSig] spawn {
        params ["_g", "_delay", "_wpSig"];
        if (isNull _g || {!local _g}) exitWith {};
        _g setVariable ["NF_netDelaying", true];
        private _prev = speedMode _g;
        if (_prev == "") then { _prev = "NORMAL" };
        _g setSpeedMode "LIMITED";
        private _ldr = leader _g;
        // Отряды игроков (High Command, «Мои отряды») не останавливаем doStop: остановленный так командир игнорирует
        // следующие приказы High Command и Зевса, пока его не отпустят (та же ошибка, что была в покупных отрядах ЮК).
        // Для них задержка — только медленный шаг.
        private _playerSquad = (_g getVariable ["SX_hcOwner", ""]) != "" || {_g in (missionNamespace getVariable ["NF_mySquads", []])};
        if (!_playerSquad && {!isNull _ldr} && {alive _ldr} && {vehicle _ldr == _ldr}) then { doStop _ldr };
        private _until = time + (_delay min 45);
        waitUntil {
            sleep 3;
            isNull _g || {!local _g} || {time >= _until} || {(behaviour (leader _g)) == "COMBAT"}
        };
        if (!isNull _g && {local _g}) then {
            _g setSpeedMode _prev;
            private _l2 = leader _g;
            if (!isNull _l2 && {alive _l2}) then {
                // Вернуть командира под управление маршрута: doFollow на себя снимает doStop, setCurrentWaypoint заново
                // выдаёт текущую точку. Прежний doMove оставлял командира «остановленным» для следующих приказов.
                private _cw = currentWaypoint _g;
                _l2 doFollow _l2;
                if (_cw >= 0 && {_cw < count (waypoints _g)}) then { _g setCurrentWaypoint [_g, _cw] };
            };
        };
        if (!isNull _g) then {
            _g setVariable ["NF_netDelaying", false];
            _g setVariable ["NF_netAckWp", _wpSig, true];
        };
    };
};

// ================= сервер: опорные узлы у городов, передвижные станции и последствия потери связи =================
if (isServer) then {
    NF_netMobiles = [];            // hashmap: id, kind, side, obj, name, tStop, deployed, lostAt
    NF_netSeq = 0;
    NF_netLinkCache = createHashMap;

    // [вид ("mobile"|"hq"|"mast"|"relay"), сторона, объект, имя] → запись станции
    NF_fnc_netAdd = {
        params ["_kind", "_side", "_obj", "_name"];
        NF_netSeq = NF_netSeq + 1;
        private _r = createHashMapFromArray [["id", format ["S%1", NF_netSeq]], ["kind", _kind], ["side", _side], ["obj", _obj],
            ["name", _name], ["tStop", time], ["deployed", _kind in ["mast", "relay"]], ["auto", false]];
        NF_netMobiles pushBack _r;
        _obj setVariable ["NF_netSt", _r get "id", true];
        ["NET", format ["%1: станция %2 «%3» (%4) у %5", _side, _r get "id", _name, _kind, (getPosATL _obj) call NF_fnc_placeName]] call NF_fnc_log;
        _r
    };

    // собрать список опорных узлов: главные базы, города NF_towns своей стороны, живые вышки и передвижные станции
    NF_fnc_netRebuild = {
        if (!isNil "NF_gOwner" && {NF_gOwner isNotEqualTo (missionNamespace getVariable ["NF_netOwner", []])}) then {
            NF_netOwner = +NF_gOwner;
            publicVariable "NF_netOwner";
        };
        private _list = [];
        private _bases = createHashMap;
        {
            private _b = _x call NF_fnc_basePos;
            _bases set [_x, _b];
            _list pushBack [format ["B_%1", _x], "base", _x, [_b select 0, _b select 1, (getTerrainHeightASL _b) max 0], "Узел связи базы", true, objNull];
        } forEach ["WEST", "EAST"];

        // опорные узлы у городов своей стороны (все захваченные секторы ядра + ключевые города до лимита townNodes на сторону,
        // без перебора всей карты и без дублей рядом с главной базой или вышками)
        private _maxTown = NF_net_cfg get "townNodes";
        private _cntSide = createHashMapFromArray [["WEST", 0], ["EAST", 0]];
        {
            _x params ["_tName", "_tp", "_defOwner", ["_isCore", false]];
            private _own = if (!isNil "NF_fnc_ownerAt") then { _tp call NF_fnc_ownerAt } else { _defOwner };
            if !(_own in ["WEST", "EAST"]) then { _own = _defOwner };
            if (_own in ["WEST", "EAST"]) then {
                private _bPos = _bases get _own;
                private _curN = _cntSide get _own;
                // секторы ядра включаем всегда; прочие города — если не превышен лимит и они не сливаются с уже добавленным узлом
                if ((_tp distance2D _bPos) > 1200 && {_isCore || {_curN < _maxTown}}) then {
                    private _tooClose = (_list findIf { (_x select 2) == _own && {((_x select 3) distance2D _tp) < 2800} }) >= 0;
                    if (!_tooClose || {_isCore}) then {
                        _cntSide set [_own, _curN + 1];
                        _list pushBack [
                            format ["TN_%1", _forEachIndex],
                            "town",
                            _own,
                            [_tp select 0, _tp select 1, (getTerrainHeightASL _tp) max 0],
                            format ["Узел «%1»", _tName],
                            false,
                            objNull
                        ];
                    };
                };
            };
        } forEach NF_towns;

        // высотные вышки связи (если созданы модулем мира/фронта)
        {
            if (_x get "alive") then {
                private _p = _x get "pos";
                _list pushBack [format ["T_%1", _x get "id"], "tower", _x get "side", [_p select 0, _p select 1, (getTerrainHeightASL _p) max 0], _x get "name", false, objNull];
            };
        } forEach (missionNamespace getVariable ["NF_towers", []]);

        // передвижные радиостанции, КШМ, мачты и ретрансляторы
        {
            private _o = _x get "obj";
            if (!isNull _o && {alive _o}) then {
                private _k = _x get "kind";
                if (_k in ["mobile", "hq"] && {!(_x get "deployed")}) then { _k = "march" };
                _list pushBack [_x get "id", _k, _x get "side", getPosASL _o, _x get "name", false, _o];
            };
        } forEach NF_netMobiles;

        (call NF_fnc_netWeatherMod) params ["_wxMul"];
        private _wxKey = round (_wxMul * 20);
        private _inputs = [_wxKey, _list apply { [_x select 0, _x select 1, _x select 2, (_x select 3) apply { round (_x / 50) }] }];
        if (_inputs isEqualTo (missionNamespace getVariable ["NF_netGraphInputs", []])) exitWith {};
        NF_netGraphInputs = _inputs;

        // обход в ширину от главной базы стороны: опорные узлы у городов и ретрансляторы строят цепочку на всю ширину фронта
        private _maxD = NF_net_cfg get "maxDist";
        private _linkR = NF_net_cfg get "linkRadius";
        {
            private _s = _x;
            private _mine = [];
            { if ((_x select 2) == _s) then { _mine pushBack _forEachIndex } } forEach _list;
            private _front = _mine select { (_list select _x) select 5 };
            private _rest = _mine - _front;
            while { _front isNotEqualTo [] && {_rest isNotEqualTo []} } do {
                private _next = [];
                {
                    private _a = _list select _x;
                    {
                        if !(_x in _next) then {
                            private _b = _list select _x;
                            private _d = (_a select 3) distance2D (_b select 3);
                            if (_d < _maxD) then {
                                private _key = str [_a select 1, (_a select 3) apply { round (_x / 100) }, _b select 1, (_b select 3) apply { round (_x / 100) }, _wxKey];
                                private _q = NF_netLinkCache getOrDefault [_key, -1];
                                if (_q < 0) then {
                                    (NF_netKinds getOrDefault [_a select 1, ["", 48, 4, 25]]) params ["", "_pa", "_ga", "_ha"];
                                    (NF_netKinds getOrDefault [_b select 1, ["", 48, 4, 25]]) params ["", "_pb", "_gb", "_hb"];
                                    _q = [_a select 3, _pa min _pb, _ga, _ha, _b select 3, _gb, _hb, 46, "VL"] call NF_fnc_netQ;
                                    // проводные/тропосферные линии между тыловыми городскими узлами держат связь до linkRadius, если нет глушилки
                                    if (_q < (NF_net_cfg get "qLink") && {_d <= _linkR} && {(_a select 1) in ["base", "town", "tower"]} && {(_b select 1) in ["base", "town", "tower"]}) then {
                                        if !([_b select 3, _s] call NF_fnc_netHasJammer) then { _q = NF_net_cfg get "qLink" };
                                    };
                                    if (count NF_netLinkCache > 3000) then { NF_netLinkCache = createHashMap };
                                    NF_netLinkCache set [_key, _q];
                                };
                                if (_q >= (NF_net_cfg get "qLink")) then { _next pushBack _x };
                            };
                        };
                    } forEach _rest;
                } forEach _front;
                { (_list select _x) set [5, true] } forEach _next;
                _rest = _rest - _next;
                _front = _next;
            };
        } forEach ["WEST", "EAST"];

        private _sig = str (_list apply { [_x select 0, _x select 1, _x select 2, (_x select 3) apply { round (_x / 50) }, _x select 5] });
        if (_sig != (missionNamespace getVariable ["NF_netSig", ""])) then {
            NF_netSig = _sig;
            NF_netStations = _list;
            publicVariable "NF_netStations";
            NF_netSig2 = (missionNamespace getVariable ["NF_netSig2", 0]) + 1;
            publicVariable "NF_netSig2";
            NF_netLevelCache = createHashMap;
        };
    };

    // место для передвижной станции стороны: свой тыл у городов, 2–7 км от фронта, повыше, вдали от других станций
    NF_fnc_netSpot = {
        params ["_side"];
        private _best = [];
        private _bs = -1e9;
        private _base = _side call NF_fnc_basePos;
        private _others = (NF_netMobiles select { (_x get "side") == _side && {alive (_x get "obj")} }) apply { getPosATL (_x get "obj") };
        private _myTowns = NF_towns select {
            private _tp = _x select 1;
            private _own = if (!isNil "NF_fnc_ownerAt") then { _tp call NF_fnc_ownerAt } else { _x select 2 };
            _own == _side
        };
        if (_myTowns isEqualTo []) then { _myTowns = NF_towns };
        for "_i" from 1 to 50 do {
            private _t = selectRandom _myTowns;
            private _p = (_t select 1) getPos [300 + random 2400, random 360];
            if (!surfaceIsWater _p && {isNil "NF_fnc_ownerAt" || {(_p call NF_fnc_ownerAt) == _side}} && {isNil "NF_fnc_isDead" || {!(_p call NF_fnc_isDead)}}) then {
                private _fd = if (!isNil "NF_fnc_frontDist") then { [_p, _side] call NF_fnc_frontDist } else { 3500 };
                if (_fd > 1800 && {_fd < 8500} && {((surfaceNormal _p) select 2) > 0.95}) then {
                    private _sc = (getTerrainHeightASL _p) * 2;
                    { _sc = _sc - ((5500 - (_x distance2D _p)) max 0) * 0.3 } forEach _others;
                    if (_sc > _bs) then {
                        private _e = [_p, 90, 8, 0.22] call SX_fnc_landPos;
                        if (_e isNotEqualTo []) then { _bs = _sc; _best = _e };
                    };
                };
            };
        };
        if (_best isEqualTo []) then {
            private _fb = [_base getPos [450, random 360], 250, 8, 0.25] call SX_fnc_landPos;
            _best = if (_fb isNotEqualTo []) then { _fb } else { _base getPos [450, random 360] };
        };
        [_best select 0, _best select 1, 0]
    };

    // передвижная станция ИИ: [сторона, номер] → запись или пустой HashMap
    NF_fnc_netSpawnMobile = {
        params ["_side", "_n"];
        private _list = NF_net_cfg get (["mobileWest", "mobileEast"] select (_side == "EAST"));
        private _rot = [];
        { _rot pushBack (_list select ((_forEachIndex + _n) mod ((count _list) - 1))) } forEach (_list select [0, (count _list) - 1]);
        private _cls = [_rot + [_list select ((count _list) - 1)]] call NF_fnc_firstClass;
        if (_cls == "") exitWith { createHashMap };
        private _p = [_side] call NF_fnc_netSpot;
        private _v = createVehicle [_cls, _p, [], 0, "NONE"];
        if (isNull _v) exitWith { createHashMap };
        [_v, "setVectorUp", surfaceNormal _p] call NF_fnc_netCall;
        createVehicleCrew _v;
        if (crew _v isEqualTo []) exitWith { deleteVehicle _v; createHashMap };
        private _g = createGroup [_side call NF_fnc_sideObj, true];
        private _crew = (crew _v) select [0, 2];
        { if !(_x in _crew) then { _v deleteVehicleCrew _x } } forEach (crew _v);
        [_crew, "joinSilent", _g] call NF_fnc_netCall;
        _g setGroupIdGlobal [format ["Узел связи %1-%2", ["К", "В"] select (_side == "EAST"), _n + 1]];
        _g setVariable ["NF_net", true, true];
        [_g, "setBehaviour", "SAFE"] call NF_fnc_netCall;
        [_g, "setCombatMode", "GREEN"] call NF_fnc_netCall;
        _v setVehicleLock "UNLOCKED";
        private _r = ["mobile", _side, _v, format ["Радиостанция %1-%2", ["К", "В"] select (_side == "EAST"), _n + 1]] call NF_fnc_netAdd;
        _r set ["auto", true];
        _r set ["crewGroup", _g];
        _r set ["n", _n];
        _r set ["deployed", true];
        _r
    };

    // переезд маршрута выполняется у владельца группы
    NF_fnc_netMoveGroupLocal = {
        params [["_g", grpNull, [grpNull]], ["_to", [0, 0, 0], [[]]]];
        if (isNull _g || {!local _g}) exitWith {};
        for "_i" from ((count waypoints _g) - 1) to 0 step -1 do { deleteWaypoint [_g, _i] };
        private _w = _g addWaypoint [_to, 0];
        _w setWaypointType "MOVE";
        _w setWaypointSpeed "NORMAL";
    };

    // шаг передвижных станций: развёртывание, отход от фронта, замена потерь
    NF_fnc_netMobilesTick = {
        {
            private _r = _x;
            private _o = _r get "obj";
            if (isNull _o || {!alive _o}) then {
                if !("lostAt" in _r) then {
                    _r set ["lostAt", time];
                    private _s = _r get "side";
                    [_s, format ["СВЯЗЬ: уничтожена %1 — зона покрытия сети сократилась", _r get "name"]] call NF_fnc_eventSide;
                    if (_s == "WEST") then { ["Связь", format ["Потеряна %1.", _r get "name"]] call NF_fnc_notify };
                    ["NET", format ["%1: потеряна %2", _s, _r get "name"]] call NF_fnc_log;
                };
            } else {
                private _drv = effectiveCommander _o;
                if (!isNull _drv && {alive _drv}) then {
                    private _cs = _drv call NF_fnc_sideStr;
                    if (_cs in ["WEST", "EAST"] && {_cs != (_r get "side")}) then {
                        [_r get "side", format ["СВЯЗЬ: противник захватил %1", _r get "name"]] call NF_fnc_eventSide;
                        _r set ["side", _cs];
                        [_cs, format ["СВЯЗЬ: захвачена радиостанция противника «%1»", _r get "name"]] call NF_fnc_eventSide;
                        ["NET", format ["%1 захвачена стороной %2", _r get "name", _cs]] call NF_fnc_log;
                    };
                };
                if ((_r get "kind") == "mobile") then {
                    if (abs (speed _o) > 3) then { _r set ["tStop", time]; _r set ["deployed", false] };
                    if (!(_r get "deployed") && {time - (_r get "tStop") > (NF_net_cfg get "deployTime")}) then { _r set ["deployed", true] };
                    if ((_r get "auto") && {!isPlayer (driver _o)} && {time > (_r getOrDefault ["tMove", 0])}) then {
                        private _p = getPosATL _o;
                        private _own = if (!isNil "NF_fnc_ownerAt") then { _p call NF_fnc_ownerAt } else { _r get "side" };
                        private _fd = if (!isNil "NF_fnc_frontDist") then { [_p, _r get "side"] call NF_fnc_frontDist } else { 2500 };
                        if (_own != (_r get "side") || {_fd < 1400}) then {
                            _r set ["tMove", time + 420];
                            private _g = group (driver _o);
                            if (!isNull _g && {_g isEqualTo (_r getOrDefault ["crewGroup", grpNull])} && {isNil { _g getVariable "A3W_gen" }}) then {
                                private _to = [_r get "side"] call NF_fnc_netSpot;
                                [_g, "NF_fnc_netMoveGroupLocal", [_g, _to]] call SX_fnc_ownerDo;
                                ["NET", format ["%1 меняет позицию: фронт близко, едет к %2", _r get "name", _to call NF_fnc_placeName]] call NF_fnc_log;
                            };
                        };
                    };
                };
            };
        } forEach NF_netMobiles;

        {
            private _r = _x;
            if ("lostAt" in _r && {_r get "auto"} && {time - (_r get "lostAt") > (NF_net_cfg get "mobileRespawn")}) then {
                private _s = _r get "side";
                private _cost = NF_net_cfg get "mobileCost";
                if (!isNil "NF_fnc_poolGet" && {([_s, "eng"] call NF_fnc_poolGet) >= _cost}) then {
                    private _new = [_s, _r get "n"] call NF_fnc_netSpawnMobile;
                    if (count _new == 0) then {
                        _r set ["lostAt", time];
                    } else {
                        [_s, "eng", -_cost, "замена передвижной радиостанции"] call NF_fnc_poolAdd;
                        _r set ["auto", false];
                        private _wreck = _r get "obj";
                        if (!isNull _wreck && {(call NF_fnc_utilPlayers) findIf { _x distance2D _wreck < 400 } < 0}) then { deleteVehicle _wreck };
                    };
                };
            };
        } forEach (NF_netMobiles select { true });
        NF_netMobiles = NF_netMobiles select { !("lostAt" in _x) || {_x get "auto"} };
    };

    // мягкие последствия слабой связи (< qLow = 0,25): группа ИИ не делится целями по сети и с задержкой принимает новые приказы;
    // при восстановлении связи (>= qLow) может обменяться контактами с соседней своей группой в сети.
    NF_fnc_netEffectsTick = {
        if !(NF_net_cfg getOrDefault ["penalties", true]) exitWith {};
        private _qLow = NF_net_cfg get "qLow";
        private _delay = NF_net_cfg get "orderDelay";
        private _onlineGroups = createHashMapFromArray [["WEST", []], ["EAST", []]];

        {
            private _g = _x;
            private _ldr = leader _g;
            if (!isNull _ldr && {alive _ldr} && {!isPlayer _ldr} && {((units _g) findIf { isPlayer _x }) < 0}) then {
                private _s = _g call NF_fnc_sideStr;
                if (_s in ["WEST", "EAST"] && {!(_g getVariable ["NF_net", false])}) then {
                    ([_ldr, _s] call NF_fnc_netLevel) params ["_lvl", "_why"];
                    private _wasCut = _g getVariable ["NF_netCut", false];
                    _g setVariable ["NF_netLvl", _lvl];
                    _g setVariable ["NF_netWhy", _why];

                    if (_lvl < _qLow) then {
                        if (!_wasCut) then {
                            _g setVariable ["NF_netCut", true, true];
                            _g setVariable ["NF_netNoShare", true, true];
                        };
                        // проверяем, сменился ли текущий пункт маршрута (пришёл новый приказ сверху)
                        private _cw = currentWaypoint _g;
                        if (_cw >= 0 && {_cw < count (waypoints _g)}) then {
                            private _wp = waypointPosition [_g, _cw];
                            if ((_wp distance2D [0, 0, 0]) > 10 && {(_wp distance2D _ldr) > 120}) then {
                                private _wpSig = format ["%1_%2_%3", _cw, round ((_wp select 0) / 80), round ((_wp select 1) / 80)];
                                if (_wpSig != (_g getVariable ["NF_netAckWp", ""])) then {
                                    _g setVariable ["NF_netAckWp", _wpSig, true];
                                    [_g, "NF_fnc_netDelayLocal", [_g, _delay, _wpSig]] call SX_fnc_ownerDo;
                                };
                            };
                        };
                    } else {
                        if (_wasCut) then {
                            _g setVariable ["NF_netCut", false, true];
                            _g setVariable ["NF_netNoShare", false, true];
                        };
                        (_onlineGroups get _s) pushBack [_g, _ldr];
                    };
                };
            };
        } forEach allGroups;

        // обмен разведанными целями между группами в устойчивой связи (без передачи от отрезанных групп)
        {
            private _arr = _onlineGroups get _x;
            {
                _x params ["_g", "_ldr"];
                private _tgt = _ldr findNearestEnemy _ldr;
                if (!isNull _tgt && {alive _tgt} && {(_ldr knowsAbout _tgt) >= 1.5}) then {
                    private _shared = 0;
                    {
                        _x params ["_g2", "_l2"];
                        if (_g2 != _g && {_shared < 2} && {(_l2 distance2D _tgt) < 3500} && {(_g2 knowsAbout _tgt) < 1.2}) then {
                            [_g2, "reveal", [_tgt, 1.6]] call NF_fnc_netCall;
                            _shared = _shared + 1;
                        };
                    } forEach _arr;
                };
            } forEach _arr;
        } forEach ["WEST", "EAST"];
    };

    // Передача игрока: [юнит, ключ частоты, текст, режим разговора]
    NF_fnc_netTx = {
        params [["_u", objNull, [objNull]], ["_key", "", [""]], ["_text", "", [""]], ["_rp", false, [false]]];
        if (!isServer || {isNull _u} || {!alive _u}) exitWith {};
        if (isRemoteExecuted && {owner _u != remoteExecutedOwner}) exitWith {};
        private _receipt = {
            params ["_ok", "_message"];
            if (!isNil "NF_fnc_rpRecord") then { [_u, _key, "Рация", _message, "receipt", 1] call NF_fnc_rpRecord };
            [_ok, _message] remoteExecCall ["NF_fnc_radioReply", _u];
        };
        private _rec = _key call NF_fnc_netFreq;
        if (_rec isEqualTo []) exitWith { [false, "на этой частоте вас никто не слышит"] call _receipt };
        _text = [trim _text, 200] call NF_fnc_radioCut;
        if (_text == "") exitWith {};
        // «Штаб, приём» на внутригрупповой: штаб её не слышит — передаём на командной и предупреждаем
        private _low = _text call NF_fnc_talkLower;
        if (_key == "W_sqd" && {(["штаб", "диспетчер", "эвак"] findIf { (_low find _x) >= 0 }) >= 0} && {"VL" in ((NF_netDevices get (_u call NF_fnc_netDevice)) select 4)}) then {
            _key = "W_cmd";
            _rec = _key call NF_fnc_netFreq;
            ["W_cmd"] remoteExecCall ["NF_fnc_radioListen", _u];
            [true, "Штаб не слышит внутригрупповую: передаю на командной, 46,250 МГц. Ответ придёт там."] call _receipt;
        };
        private _contact = if (!isNil "NF_fnc_rpContactOn") then { _key call NF_fnc_rpContactOn } else { false };
        private _contactTag = if (_contact isEqualType [] && {_contact isNotEqualTo []}) then { _contact param [0, "radio"] } else { "radio" };
        private _desk = _key in ["W_cmd", "W_hf", "W_log", "W_air"] && {!isNil "NF_fnc_hqIntent"} && {(_text call NF_fnc_hqIntent) != ""};
        if (!isNil "NF_fnc_rpRecord") then {
            [_u, _key, name _u, _text, if (_desk) then { "hqdesk" } else { _contactTag }, 0] call NF_fnc_rpRecord;
        };
        _rec params ["", "_f", "_fs", "_band", "_nm", "_enc", "_ch"];
        private _side = _u call NF_fnc_sideStr;
        private _dev = _u call NF_fnc_netDevice;
        if (_dev == "none") exitWith { [false, "нет рации: нужна носимая рация, ранец радиста или военная машина"] call _receipt };
        if !(_band in ((NF_netDevices get _dev) select 4)) exitWith {
            [false, format ["ваша рация (%1) не работает в диапазоне %2", (NF_netDevices get _dev) select 0, (NF_netBands get _band) select 0]] call _receipt
        };
        // пеленг: противник слышит передачу на своих станциях
        private _foe = _side call NF_fnc_enemyOf;
        private _qe = ([_u, _foe, _f, _band, true, false] call NF_fnc_netBest) select 0;
        if (_qe >= (NF_net_cfg get "dfQ") && {random 1 < (NF_net_cfg get "dfChance") * _qe}) then {
            private _err = 150 + 500 * (1 - _qe);
            private _p = (getPosATL _u) getPos [random _err, random 360];
            [_foe, format ["РАДИОПЕЛЕНГ: передача противника на %1 МГц, район [%2,%3] (точность ~%4 м)", _f call NF_fnc_netMHz, (round ((_p select 0) / 50)) * 50, (round ((_p select 1) / 50)) * 50, round _err]] call NF_fnc_eventSide;
            if (_side == "WEST" && {!isNil "NF_fnc_ambAlert"}) then { [_p] call NF_fnc_ambAlert };
            ["NET", format ["пеленг передачи %1 на %2 МГц, ошибка до %3 м", name _u, _f call NF_fnc_netMHz, round _err]] call NF_fnc_log;
        };
        // частота ГУР: передача уходит группе «Warhammer» (sx\gur.sqf), её ответы приходят на эту же частоту
        if (_ch == "gur") exitWith {
            if (isNil "SX_fnc_pmcNet" || {(missionNamespace getVariable ["SX_gurChan", 0]) <= 0}) exitWith {
                [false, "на частоте ГУР никто не отвечает: группа «Warhammer» ещё не на связи"] call _receipt;
            };
            [_side, _ch, name _u, _text, "", _key] call NF_fnc_radioEmit;
            [_u, "wh", _text, [], objNull] call SX_fnc_pmcNet;
            [true, format ["передано группе ГУР «Warhammer», %1 МГц. Ответ придёт на этой же частоте.", _f call NF_fnc_netMHz]] call _receipt;
        };
        if (_ch == "sqd" && {_fs == _side}) exitWith {
            private _lis = (units group _u) select { _x != _u && {alive _x} && {isPlayer _x} && {_band in ((NF_netDevices get (_x call NF_fnc_netDevice)) select 4)} };
            if (_lis isNotEqualTo []) then { [[dayTime, _side, _ch, name _u, _text]] remoteExec ["NF_fnc_radioRecv", _lis] };
            private _ai = (units group _u) select { _x != _u && {alive _x} && {!isPlayer _x} && {_x call NF_fnc_netHasHand || {(backpack _x) call NF_fnc_netIsPack}} };
            private _ownOk = if (!isNil "NF_fnc_rpOwn") then { [_u] call NF_fnc_rpOwn } else { true };
            if (_ai isEqualTo [] || {!_ownOk}) exitWith {
                [true, ["передано в канал группы", "в группе никто не слышит: ни у кого нет рации"] select (_lis isEqualTo [])] call _receipt;
            };
            [_u, _text, _ai] call NF_fnc_sqdAsk;
        };
        // своя сеть или аварийная: доходит ли до станций своей стороны
        private _q = ([_u, _side, _f, _band, true, false] call NF_fnc_netBest) select 0;
        if (_fs == _foe) exitWith { [true, "передано на частоте противника. Ответа, скорее всего, не будет, а запеленговать могут."] call _receipt };
        if (_q < (NF_net_cfg get "qMin")) exitWith {
            private _why = ([_u, _side] call NF_fnc_netLevel) select 1;
            [false, format ["вас не слышат на %1 МГц (%2): смените место, частоту КВ или рацию", _f call NF_fnc_netMHz, _why]] call _receipt
        };
        if (!_rp && {_fs == ""} && {_ch != "guard"}) exitWith { [true, format ["передано в открытый эфир: %1. Военные вас здесь не ждут.", _nm]] call _receipt };
        private _got = if (_q < 0.55) then { [_text, 0.25 + _q] call NF_fnc_radioGarble } else { _text };
        if (_side == "WEST" && {_key in ["W_cmd", "W_hf", "W_log", "W_air"]} && {!isNil "NF_fnc_hqIntent"} && {(_got call NF_fnc_hqIntent) != ""}) exitWith {
            [_side, _ch, name _u, _text, "", _key] call NF_fnc_radioEmit;
            [true, "Штаб принял передачу. Диспетчер отвечает на этой же частоте."] remoteExecCall ["NF_fnc_radioReply", _u];
            [_u, _key, _got] spawn NF_fnc_hqRequest;
        };
        if (_rp) exitWith {
            if (!isNil "NF_fnc_rpRadioAsk" && {isNil "NF_fnc_rpOwn" || {[_u] call NF_fnc_rpOwn}}) then {
                [_u, _key, _got, _text] spawn NF_fnc_rpRadioAsk;
            };
        };
        private _to = switch (_ch) do { case "inf": { "W1" }; case "arm": { "W2" }; case "air": { "W3" }; case "art": { "W4" }; default { "ALL" }; };
        if (_side == "EAST") then { if (_to != "ALL") then { _to = "E" + (_to select [1]) } };
        [_u, _to, (["", "АВАРИЙНЫЙ КАНАЛ 121,5: "] select (_ch == "guard")) + _got, true, _key] call NF_fnc_playerMsg;
    };

    [] spawn {
        waitUntil { time > 2 && {!isNil "NF_mcfg"} && {!isNil "NF_towns"} };
        private _t0 = time;
        waitUntil { sleep 1; !isNil "NF_fnc_ownerAt" || {time - _t0 > 20} };
        for "_i" from 0 to ((NF_net_cfg get "mobiles") - 1) do {
            { [_x, _i] call NF_fnc_netSpawnMobile; sleep 0.5 } forEach ["WEST", "EAST"];
        };
        [] call NF_fnc_netRebuild;
        private _on = { _x select 5 } count NF_netStations;
        ["NET", format ["узлов %1, в сети %2; передвижных: WEST %3, EAST %4", count NF_netStations, _on,
            { (_x get "side") == "WEST" } count NF_netMobiles, { (_x get "side") == "EAST" } count NF_netMobiles]] call NF_fnc_log;
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            sleep (NF_net_cfg get "tick");
            [] call NF_fnc_netMobilesTick;
            [] call NF_fnc_netRebuild;
            [] call NF_fnc_netEffectsTick;
        };
    };
};
