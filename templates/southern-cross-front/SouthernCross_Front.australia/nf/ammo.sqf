// «Напф: линия фронта» — склады БК, грузовики снабжения, пополнение, захват складов. Только сервер.
// Контракт — docs/NAPF_FRONT.md, разделы 6 и 7. Пополнение техники платится из общих пулов БК стороны (a_ground, a_ad,
// a_arty, a_air): у своего склада, у главной базы или из грузовика снабжения миссии. Бесплатного пополнения от машин и
// ящиков с боеприпасами нет (noFreeAmmo). Приказ rearm ядра войны эта логика заменяет (NF_fnc_rearm).
if (!isServer) exitWith {};

// ---------------------------------------------------------------- настройки
NF_ammo_cfg = createHashMapFromArray [
    // склады
    ["mainDist",        [120, 200]],  // м: главный склад — на таком удалении от позиции базы
    ["fwdDist",         [150, 300]],  // м: передовой склад — от центра сектора
    ["buildGap",        1600],        // м: новый склад не ближе к другому своему складу
    ["buildMax",        5],           // своих складов без главного
    ["keyBlast",        0.8],         // сумма урона от взрывов рядом с ключевым ящиком, после которой склад уничтожен
    // пополнение
    ["depotRange",      600],         // м: машина группы не дальше от своего склада
    ["baseRange",       700],         // м: …или от позиции главной базы
    ["planeBaseRange",  4000],        // м: самолёты генералов не садятся — пополняются в воздухе у базы (как в ядре)
    ["heliBaseRange",   700],         // м: вертолёты
    ["truckRange",      150],         // м: …или от грузовика снабжения миссии с грузом для этой группы
    ["rearmCool",       120],         // с: пауза между пополнениями одной группы
    ["minSpent",        0.02],        // израсходовано меньше этой доли — машина считается полной
    ["defPrice",        300],         // цена машины без метки A3W_price
    ["fracByType",      true],        // доля боезапаса — среднее по типам магазинов (false — сумма патронов / сумма полных:
                                      // тогда пулемётные ленты прячут расход снарядов и ракет)
    ["skipMags", ["flare", "chaff", "cmlauncher", "laserdesignator", "laserbatter", "fake", "mastersafe", "horn", "smoke"]],
    // грузовики снабжения
    ["truckMax",        3],           // активных грузовиков на сторону
    ["truckArrive",     150],         // м: прибыл к группе
    ["truckServe",      500],         // м: машины группы не дальше этого от грузовика получают БК
    ["truckUnload",     30],          // с: разгрузка у группы
    ["truckRetarget",   60],          // с: обновление точки, если группа движется
    ["truckTimeout",    1800],        // с: не доехал — груз возвращается, грузовик убирается
    ["truckBackTimeout", 1200],       // с: обратный путь
    // захват
    ["capStep",         20],          // с: шаг цикла складов
    ["capRadius",       120],         // м: противник у склада
    ["capClear",        200],         // м: своих в этом радиусе нет
    ["capMin",          2],           // бойцов противника для захвата
    ["seeRange",        1500],        // м: склад противника «замечен», если рядом была своя группа
    // движок не пополняет бесплатно: у техники армий генералов с transportAmmo > 0 запас обнуляется
    ["noFreeAmmo",      true],
    ["noFreeStep",      60],          // с
    // объекты склада (ваниль): ключевой ящик — его уничтожение уничтожает склад
    ["keyBox", createHashMapFromArray [
        ["WEST", ["Box_NATO_AmmoVeh_F", "B_supplyCrate_F"]],
        ["EAST", ["Box_East_AmmoVeh_F", "O_supplyCrate_F", "Box_NATO_AmmoVeh_F"]]
    ]],
    ["net", createHashMapFromArray [["WEST", "CamoNet_BLUFOR_open_F"], ["EAST", "CamoNet_OPFOR_open_F"]]],
    // декор: [класс, [удаление м, угол от оси склада], поворот]
    ["decor", [
        ["Land_Cargo20_military_green_F", [10, 90], 0],
        ["Land_PaperBox_closed_F", [3.2, 200], 15],
        ["Land_PaperBox_closed_F", [3.6, 155], 80],
        ["Land_Pallet_MilBoxes_F", [4, 20], 0]
    ]],
    // грузовики боеприпасов: первый существующий класс
    ["trucks", createHashMapFromArray [
        ["WEST", ["CUP_B_MTVR_Ammo_BAF_WOOD", "CUP_B_MTVR_Ammo_USMC", "rhsusf_M977A4_AMMO_usarmy_wd", "B_Truck_01_ammo_F"]],
        ["EAST", ["CUP_O_Ural_Reammo_RU", "CUP_O_Kamaz_Reammo_RU", "rhs_gaz66_ammo_msv", "O_Truck_03_ammo_F"]]
    ]]
];

// ---------------------------------------------------------------- состояние
// NF_depots: массив hashmap — id, side, pos [x,y,0], objs, marker, main, alive; дополнительно ready (объекты поставлены),
// key (ключевой ящик), seenBy (стороны, которые знают о складе).
if (isNil "NF_depots") then { NF_depots = [] };
if (isNil "NF_depotSeq") then { NF_depotSeq = 0 };
// NF_trucks: массив hashmap активных грузовиков — id, side, gen, grp (кому везёт), gid, pool, load, from, state
// (out → unload → back → done), t0, veh, crew.
if (isNil "NF_trucks") then { NF_trucks = [] };
if (isNil "NF_truckSeq") then { NF_truckSeq = 0 };
// NF_depotHooks: массив { params ["_depot", "_event", "_side", "_oldSide"]; } — "built" | "captured" | "destroyed"
if (isNil "NF_depotHooks") then { NF_depotHooks = [] };
NF_ammoTA = createHashMap;                      // класс → есть ли у него transportAmmo (кэш)

// ---------------------------------------------------------------- пулы (экономика может быть не загружена)
NF_fnc_ammoPool = {
    params ["_side", "_key"];
    if (isNil "NF_fnc_poolGet") exitWith { 0 };
    private _v = [_side, _key] call NF_fnc_poolGet;
    if (isNil "_v") then { 0 } else { _v }
};
NF_fnc_ammoPay = {
    params ["_side", "_key", "_amount", "_why"];
    if (isNil "NF_fnc_poolAdd") exitWith {};
    [_side, _key, _amount, _why] call NF_fnc_poolAdd;
};
NF_fnc_ammoName = { (NF_econ get "names") getOrDefault [_this, _this] };

NF_fnc_depotHook = {
    params ["_d", "_event", "_side", ["_old", ""]];
    { [_d, _event, _side, _old] call _x } forEach (missionNamespace getVariable ["NF_depotHooks", []]);
};

// ---------------------------------------------------------------- боезапас машины
// машина → ключ пула БК ("" — не пополняется)
NF_fnc_ammoPoolSafe = {
    private _v = _this;
    if (!isNil "NF_fnc_ammoPoolOf") exitWith {
        private _k = _v call NF_fnc_ammoPoolOf;
        if (isNil "_k") then { "" } else { _k }
    };
    // запасной разбор, если economy.sqf не загружен
    if (_v isKindOf "Air") exitWith { "a_air" };
    private _cat = _v getVariable ["A3W_cat", ""];
    if (_cat in ["air_defense", "radar"]) exitWith { "a_ad" };
    if (_cat in ["artillery", "missile"] || {getNumber (configOf _v >> "artilleryScanner") > 0}) exitWith { "a_arty" };
    "a_ground"
};

// группа → живые машины её бойцов (без повторов)
NF_fnc_ammoVehs = {
    private _vs = [];
    {
        private _v = vehicle _x;
        if (alive _x && {_v != _x} && {alive _v}) then { _vs pushBackUnique _v };
    } forEach (units _this);
    _vs
};

// машина → доля боезапаса 0..1. Полный запас — магазины из конфига машины и башен плюс подвеска; текущий —
// magazinesAllTurrets и пилоны. Ловушки, дымы и лазеры не считаются.
NF_fnc_ammoFrac = {
    private _v = _this;
    private _skip = NF_ammo_cfg get "skipMags";
    private _full = createHashMap;                // тип магазина → полное число выстрелов
    private _cur = createHashMap;
    private _add = {
        params ["_mag", ["_pre", ""]];
        if (_mag == "") exitWith {};
        private _m = toLower _mag;
        if ((_skip findIf { (_m find _x) >= 0 }) >= 0) exitWith {};
        private _c = getNumber (configFile >> "CfgMagazines" >> _mag >> "count");
        if (_c > 0) then { _full set [_pre + _m, (_full getOrDefault [_pre + _m, 0]) + _c] };
    };
    { [_x] call _add } forEach (getArray (configOf _v >> "magazines"));
    {
        private _tc = [_v, _x] call BIS_fnc_turretConfig;
        { [_x] call _add } forEach (getArray (_tc >> "magazines"));
    } forEach (allTurrets [_v, false]);
    {
        private _m = toLower (_x select 0);
        if (_m in _full) then { _cur set [_m, (_cur getOrDefault [_m, 0]) + (_x select 2)] };
    } forEach (magazinesAllTurrets _v);
    {
        private _mag = _x param [3, ""];
        if (_mag isEqualType "" && {_mag != ""}) then {
            private _k = "p:" + (toLower _mag);
            private _before = _full getOrDefault [_k, 0];
            [_mag, "p:"] call _add;
            if ((_full getOrDefault [_k, 0]) > _before) then { _cur set [_k, (_cur getOrDefault [_k, 0]) + ((_x param [4, 0]) max 0)] };
        };
    } forEach (getAllPylonsInfo _v);
    if (count _full == 0) exitWith { 1 };
    private _sumF = 0;
    private _sumC = 0;
    private _avg = 0;
    {
        private _c = (_cur getOrDefault [_x, 0]) min _y;
        _sumF = _sumF + _y;
        _sumC = _sumC + _c;
        _avg = _avg + (_c / _y);
    } forEach _full;
    if (NF_ammo_cfg get "fracByType") then { _avg / (count _full) } else { _sumC / _sumF }
};

// [машина, носители группы] → [[переменная, осталось, полный запас], ...] — ракеты скриптового слоя (war_missiles.sqf):
// A3WM_left у носителя крылатых/баллистических ракет, A3WM_shots у батареи ПВО/ПРО
NF_fnc_ammoScripted = {
    params ["_v", "_cars"];
    private _out = [];
    private _i = _cars findIf { (_x select 0) isEqualTo _v };
    if (_i >= 0) then {
        private _cap = (_cars select _i) param [2, 1];
        if (_cap > 0) then { _out pushBack ["A3WM_left", _v getVariable ["A3WM_left", _cap], _cap] };
    };
    if (!isNil "A3WM_fnc_match" && {!isNil "A3WM_sams"} && {!isNil "A3WM_systems"}) then {
        private _k = [typeOf _v, A3WM_sams] call A3WM_fnc_match;
        if (_k isEqualType "" && {_k != ""} && {_k in A3WM_systems}) then {
            private _cap = (A3WM_systems get _k) param [3, 0];
            if (_cap > 0) then { _out pushBack ["A3WM_shots", _v getVariable ["A3WM_shots", _cap], _cap] };
        };
    };
    _out
};

// [машина, носители группы] → [пул, цена полного пополнения (0 — не нужно), доля боезапаса, скриптовые запасы]
// цена = цена машины × доля пула (носитель ракет — rearmCarrier) × израсходованная доля
NF_fnc_ammoCost = {
    params ["_v", "_cars"];
    private _pool = _v call NF_fnc_ammoPoolSafe;
    if (_pool == "") exitWith { ["", 0, 1, []] };
    private _frac = _v call NF_fnc_ammoFrac;
    private _spent = 1 - _frac;
    private _scr = [_v, _cars] call NF_fnc_ammoScripted;
    { _spent = _spent max (1 - ((_x select 1) / (_x select 2))) } forEach _scr;
    _spent = (_spent max 0) min 1;
    if (_spent < (NF_ammo_cfg get "minSpent")) exitWith { [_pool, 0, _frac, _scr] };
    private _isCar = (_cars findIf { (_x select 0) isEqualTo _v }) >= 0;
    private _rate = if (_isCar) then { NF_econ get "rearmCarrier" } else { (NF_econ get "rearmRate") getOrDefault [_pool, 0.12] };
    private _price = _v getVariable ["A3W_price", NF_ammo_cfg get "defPrice"];
    if !(_price isEqualType 0) then { _price = NF_ammo_cfg get "defPrice" };
    [_pool, ceil ((_price * _rate * _spent) max 1), _frac, _scr]
};

// носители ракет группы (пусто, если ракетный слой не загружен)
NF_fnc_ammoCarriers = {
    if (isNil "A3WM_fnc_carriersOf") exitWith { [] };
    private _c = _this call A3WM_fnc_carriersOf;
    if (isNil "_c") then { [] } else { _c }
};

// [группа, машины, пул ("" — любой)] → очков на полное пополнение
NF_fnc_ammoNeed = {
    params ["_grp", "_vehs", ["_only", ""]];
    private _cars = _grp call NF_fnc_ammoCarriers;
    private _sum = 0;
    {
        private _c = [_x, _cars] call NF_fnc_ammoCost;
        if ((_c select 0) != "" && {_only == "" || {(_c select 0) == _only}}) then { _sum = _sum + (_c select 1) };
    } forEach _vehs;
    _sum
};

// Пополнить машины группы. [группа, машины, сторона, бюджет, пул бюджета, ремонт?]
//   бюджет < 0 — платит пул стороны; бюджет ≥ 0 — груз грузовика (только машины, чей пул = пул бюджета).
//   Очков не хватает — машина пополняется на сколько хватило.
// → [потрачено, hashmap пул → потрачено, машин полностью, машин частично, пустые пулы, остаток бюджета]
NF_fnc_ammoApply = {
    params ["_grp", "_vehs", "_side", ["_budget", -1], ["_bPool", ""], ["_repair", false]];
    private _cars = _grp call NF_fnc_ammoCarriers;
    private _by = createHashMap;
    private _total = 0;
    private _nFull = 0;
    private _nPart = 0;
    private _empty = [];
    {
        private _v = _x;
        ([_v, _cars] call NF_fnc_ammoCost) params ["_pool", "_cost", "_frac", "_scr"];
        if (_pool == "" || {_cost <= 0}) then { continue };
        if (_budget >= 0 && {_pool != _bPool}) then { continue };
        private _have = if (_budget >= 0) then { _budget } else { [_side, _pool] call NF_fnc_ammoPool };
        _have = floor _have;
        if (_have < 1) then { _empty pushBackUnique _pool; continue };
        private _pay = _cost min _have;
        private _share = _pay / _cost;
        if (_share >= 0.999) then {
            [_v, "setVehicleAmmo", 1] call NF_fnc_netCall;
            { _v setVariable [_x select 0, nil] } forEach _scr;
            // подвеска крылатых ракет ядра (Ту-22/95/160 и т. п.) — как в rearm ядра
            if (_v isKindOf "Air" && {!isNil "A3W_fnc_cruiseMags"} && {!isNil "A3W_fnc_cruisePayload"}) then {
                private _cm = [typeOf _v] call A3W_fnc_cruiseMags;
                if (!isNil "_cm" && {_cm isEqualType []} && {(_cm param [0, 0]) > 0}) then { [_v, 6] call A3W_fnc_cruisePayload };
            };
            _nFull = _nFull + 1;
        } else {
            [_v, "setVehicleAmmo", ((_frac + _share * (1 - _frac)) min 1)] call NF_fnc_netCall;
            {
                _x params ["_var", "_left", "_cap"];
                _v setVariable [_var, (_left + floor (_share * (_cap - _left))) min _cap];
            } forEach _scr;
            _nPart = _nPart + 1;
        };
        // ракеты на пилонах носителя — столько, сколько теперь числится
        if (!isNil "A3WM_fnc_dress" && {!isNil { _v getVariable "A3WM_hung" }}) then { [_v] call A3WM_fnc_dress };
        if (_budget >= 0) then { _budget = _budget - _pay } else { [_side, _pool, -_pay, "пополнение БК"] call NF_fnc_ammoPay };
        _by set [_pool, (_by getOrDefault [_pool, 0]) + _pay];
        _total = _total + _pay;
    } forEach _vehs;
    if (_total > 0 || {_repair}) then {
        {
            [_x, "setFuel", 1] call NF_fnc_netCall;
            if (_repair) then { [_x, "setDamage", 0] call NF_fnc_netCall };
        } forEach _vehs;
    };
    [_total, _by, _nFull, _nPart, _empty, _budget]
};

// ---------------------------------------------------------------- склады
// [позиция, сторона] → [склад (hashmap) или objNull, расстояние] среди живых складов стороны (главный тоже)
NF_fnc_nearestDepot = {
    params ["_pos", "_side"];
    private _best = objNull;
    private _bd = 1e9;
    {
        if ((_x get "alive") && {_x get "ready"} && {(_x get "side") == _side}) then {
            private _d = (_x get "pos") distance2D _pos;
            if (_d < _bd) then { _bd = _d; _best = _x };
        };
    } forEach NF_depots;
    [_best, _bd]
};

// [центр, мин, макс] → [x,y] ровного места на суше: не на дороге и не на полосе аэродрома
NF_fnc_depotSpot = {
    params ["_c", "_r0", "_r1"];
    private _out = [];
    private _bad = {
        private _q = _this;
        if (surfaceIsWater _q) exitWith { true };
        if (isOnRoad _q) exitWith { true };
        if ((_q nearRoads 14) isNotEqualTo []) exitWith { true };
        if (isNil "NF_fnc_onRunway") exitWith { false };
        [_q, 70] call NF_fnc_onRunway
    };
    for "_i" from 1 to 5 do {
        private _p = [_c, _r0, _r1, 9, 0, 0.2, 0, [], [[0, 0, 0], [0, 0, 0]]] call BIS_fnc_findSafePos;
        if (count _p >= 2 && {!(_p isEqualTo [0, 0, 0])}) then {
            if !([_p select 0, _p select 1, 0] call _bad) then { _out = [_p select 0, _p select 1] };
        };
        if (_out isNotEqualTo []) exitWith {};
    };
    // запасной перебор по кругу
    if (_out isEqualTo []) then {
        private _a0 = random 360;
        for "_k" from 0 to 17 do {
            private _q = _c getPos [_r0 + (_r1 - _r0) * (0.3 + 0.4 * (_k mod 2)), _a0 + _k * 20];
            if !([_q select 0, _q select 1, 0] call _bad) exitWith { _out = [_q select 0, _q select 1] };
        };
    };
    _out
};

// новый склад (пока без объектов): [сторона, [x,y], главный?] → hashmap
NF_fnc_depotNew = {
    params ["_side", "_pos", "_main"];
    NF_depotSeq = NF_depotSeq + 1;
    private _d = createHashMapFromArray [["id", NF_depotSeq], ["side", _side], ["pos", [_pos select 0, _pos select 1, 0]], ["objs", []],
        ["marker", ""], ["main", _main], ["alive", true], ["ready", false], ["key", objNull], ["seenBy", [_side]], ["built", time]];
    NF_depots pushBack _d;
    _d
};

// маркер склада: тип и цвет — по владельцу
NF_fnc_depotMark = {
    params ["_d"];
    private _mk = _d get "marker";
    if (_mk == "") then {
        _mk = format ["nf_depot_%1", _d get "id"];
        createMarker [_mk, _d get "pos"];
        _d set ["marker", _mk];
    };
    private _w = (_d get "side") == "WEST";
    _mk setMarkerPosLocal (_d get "pos");
    _mk setMarkerTypeLocal (["o_support", "b_support"] select _w);
    _mk setMarkerColorLocal (["ColorEAST", "ColorWEST"] select _w);
    _mk setMarkerSizeLocal [0.7, 0.7];
    _mk setMarkerText format ["Склад БК №%1%2", _d get "id", ["", " (главный)"] select (_d get "main")];
};

// объекты склада: ключевой ящик (с симуляцией — его можно уничтожить), маскировочная сеть и декор (симуляция выключена)
NF_fnc_depotObjects = {
    params ["_d"];
    private _side = _d get "side";
    private _p = _d get "pos";
    private _cfg = NF_ammo_cfg;
    private _dir = random 360;
    private _objs = [];
    private _mk = {
        params ["_cls", "_off", "_rot", "_sim"];
        if (_cls == "" || {!isClass (configFile >> "CfgVehicles" >> _cls)}) exitWith { objNull };
        private _q = _p getPos [_off select 0, _dir + (_off select 1)];
        private _o = createVehicle [_cls, [_q select 0, _q select 1, 0], [], 0, "CAN_COLLIDE"];
        if (isNull _o) exitWith { objNull };
        [_o, "setDir", (_dir + _rot)] call NF_fnc_netCall;
        [_o, "setPosATL", [_q select 0, _q select 1, 0]] call NF_fnc_netCall;
        [_o, "setVectorUp", (surfaceNormal _q)] call NF_fnc_netCall;
        if (!_sim) then { _o enableSimulationGlobal false };
        _objs pushBack _o;
        _o
    };
    private _keyCls = [(_cfg get "keyBox") getOrDefault [_side, ["Box_NATO_AmmoVeh_F"]]] call NF_fnc_firstClass;
    private _key = [_keyCls, [0, 0], 0, true] call _mk;
    if (!isNull _key) then {
        _key setAmmoCargo 0;                         // иначе ящик пополняет технику рядом бесплатно
        _key setVariable ["NF_depot", _d get "id", true];
        _key addEventHandler ["Explosion", {
            params ["_o", "_dmg"];
            _o setVariable ["NF_blast", (_o getVariable ["NF_blast", 0]) + _dmg];
        }];
    };
    [(_cfg get "net") getOrDefault [_side, "CamoNet_BLUFOR_open_F"], [0, 0], 0, false] call _mk;
    { [_x select 0, _x select 1, _x select 2, false] call _mk } forEach (_cfg get "decor");
    _d set ["objs", _objs];
    _d set ["key", _key];
    _d set ["ready", !isNull _key];
    if (isNull _key) then {
        _d set ["alive", false];
        ["AMMO", format ["склад №%1: ключевой ящик не создан — склад не работает", _d get "id"]] call NF_fnc_log;
    };
};

// поставить склад целиком: [сторона, [x,y], главный?] → hashmap
NF_fnc_depotMake = {
    params ["_side", "_pos", "_main"];
    private _d = [_side, _pos, _main] call NF_fnc_depotNew;
    [_d] call NF_fnc_depotObjects;
    if (_d get "alive") then { [_d] call NF_fnc_depotMark };
    ["AMMO", format ["%1: склад БК №%2%3 у [%4,%5] (%6), объектов %7", _side, _d get "id", ["", " (главный)"] select _main,
        round (_pos select 0), round (_pos select 1), (_d get "pos") call NF_fnc_placeName, count (_d get "objs")]] call NF_fnc_log;
    _d
};

// стартовые склады: главный у базы и передовые у городов (вызывается из цикла, один раз)
NF_fnc_depotInit = {
    if (NF_depots isNotEqualTo []) exitWith {};
    private _cfg = NF_ammo_cfg;
    {
        private _side = _x;
        private _base = _side call NF_fnc_basePos;
        (_cfg get "mainDist") params ["_a", "_b"];
        private _p = [_base, _a, _b] call NF_fnc_depotSpot;
        if (_p isEqualTo []) then { private _g = _base getPos [(_a + _b) / 2, random 360]; _p = [_g select 0, _g select 1] };
        sleep 0.01;
        isNil { [_side, _p, true] call NF_fnc_depotMake };
        (_cfg get "fwdDist") params ["_fa", "_fb"];
        private _sectors = NF_towns select { (_x select 2) == _side && {_x select 3} };
        private _ranked = _sectors apply {
            private _town = _x;
            private _dist = [_town select 1, _side] call NF_fnc_frontDist;   // функция ждёт [позиция, сторона]
            [_dist, _town]
        };
        _ranked sort true;
        private _count = (count _ranked) min 2;
        for "_i" from 0 to (_count - 1) do {
            private _town = (_ranked select _i) select 1;
            private _tp = _town select 1;
            private _c = [_tp select 0, _tp select 1, 0];
            private _q = [_c, _fa, _fb] call NF_fnc_depotSpot;
            if (_q isEqualTo []) then { private _g = _c getPos [(_fa + _fb) / 2, random 360]; _q = [_g select 0, _g select 1] };
            sleep 0.01;
            isNil { [_side, _q, false] call NF_fnc_depotMake };
        };
    } forEach (NF_mcfg get "sides");
};

// [gen, [x,y]] → ["ok"|"error", текст]. Вызывается из приказов (unscheduled); объекты ставит spawn.
NF_fnc_depotBuild = {
    params [["_gen", "", [""]], ["_pos", [], [[]]]];
    if (isNil "A3W_gens") exitWith { ["error", "depot: война не запущена"] };
    if !(_gen in A3W_gens) exitWith { ["error", "depot: неизвестный генерал"] };
    private _side = (A3W_gens get _gen) getOrDefault ["sideStr", ""];
    if (count _pos < 2) exitWith { ["error", "depot: нужна точка at [x,y]"] };
    if !((_pos select 0) isEqualType 0 && {(_pos select 1) isEqualType 0}) exitWith { ["error", "depot: нужна точка at [x,y]"] };
    private _p = [_pos select 0, _pos select 1, 0];
    private _cfg = NF_ammo_cfg;
    if (surfaceIsWater _p) exitWith { ["error", "depot: точка в воде — склад ставится на суше"] };
    private _own = _side;
    if (!isNil "NF_fnc_ownerAt") then { _own = _p call NF_fnc_ownerAt };
    if (_own != _side) exitWith { ["error", "depot: точка не на своей территории"] };
    private _dead = false;
    if (!isNil "NF_fnc_isDead") then { _dead = _p call NF_fnc_isDead };
    if (_dead) exitWith { ["error", "depot: точка в мёртвой зоне у линии фронта — стройте глубже в своём тылу"] };
    private _mine = NF_depots select { (_x get "alive") && {(_x get "side") == _side} };
    private _gap = _cfg get "buildGap";
    private _near = _mine findIf { ((_x get "pos") distance2D _p) < _gap };
    if (_near >= 0) exitWith { ["error", format ["depot: ближе %1 м уже есть свой склад №%2", _gap, (_mine select _near) get "id"]] };
    private _max = _cfg get "buildMax";
    if (({ !(_x get "main") } count _mine) >= _max) exitWith { ["error", format ["depot: у стороны уже %1 складов (предел)", _max]] };
    private _cost = NF_econ get "depotCost";
    private _have = [_side, "eng"] call NF_fnc_ammoPool;
    if (_have < _cost) exitWith {
        ["error", format ["depot: в пуле «%1» %2 очков, нужно %3 — закажите снабжение supply(class ""eng"")", "eng" call NF_fnc_ammoName, floor _have, _cost]]
    };
    [_side, "eng", -_cost, "склад БК"] call NF_fnc_ammoPay;
    private _d = [_side, _p, false] call NF_fnc_depotNew;
    [_d] spawn {
        params ["_d"];
        // ровное место рядом с заказанной точкой
        private _q = [_d get "pos", 0, 50] call NF_fnc_depotSpot;
        isNil {
            if (_q isNotEqualTo []) then { _d set ["pos", [_q select 0, _q select 1, 0]] };
            [_d] call NF_fnc_depotObjects;
            if (_d get "alive") then {
                [_d] call NF_fnc_depotMark;
                [_d, "built", _d get "side"] call NF_fnc_depotHook;
            };
        };
    };
    private _txt = format ["склад БК №%1 строится у [%2,%3] (%4)", _d get "id", round (_p select 0), round (_p select 1), _p call NF_fnc_placeName];
    [_side, format ["Построен %1", _txt]] call NF_fnc_eventSide;
    ["AMMO", format ["%1 (%2): %3, списано %4 из eng", _side, _gen, _txt, _cost]] call NF_fnc_log;
    ["ok", format ["depot: %1; списано %2 из пула eng (осталось %3)", _txt, _cost, floor (_have - _cost)]]
};

// склад уничтожен
NF_fnc_depotKill = {
    params ["_d"];
    private _side = _d get "side";
    _d set ["alive", false];
    private _key = _d get "key";
    if (!isNull _key && {alive _key}) then { [_key, "setDamage", 1] call NF_fnc_netCall };
    private _mk = _d get "marker";
    if (_mk != "") then { deleteMarker _mk; _d set ["marker", ""] };
    private _where = (_d get "pos") call NF_fnc_placeName;
    [_side, format ["Склад БК №%1 (%2) уничтожен — пополнение там больше невозможно", _d get "id", _where]] call NF_fnc_eventSide;
    [_side call NF_fnc_enemyOf, format ["Склад БК противника №%1 (%2) уничтожен", _d get "id", _where]] call NF_fnc_eventSide;
    ["AMMO", format ["%1: склад №%2 (%3) уничтожен", _side, _d get "id", _where]] call NF_fnc_log;
    [_d, "destroyed", _side] call NF_fnc_depotHook;
};

// склад захвачен: [склад, новая сторона]
NF_fnc_depotCapture = {
    params ["_d", "_to"];
    private _from = _d get "side";
    private _share = NF_econ get "captureShare";
    private _min = NF_econ get "captureMin";
    private _got = 0;
    {
        private _have = [_from, _x] call NF_fnc_ammoPool;
        private _amt = round ((_share * _have) max _min);
        [_from, _x, -(_amt min _have), "склад захвачен противником"] call NF_fnc_ammoPay;
        [_to, _x, _amt, "захват склада БК"] call NF_fnc_ammoPay;
        _got = _got + _amt;
    } forEach (NF_econ get "ammoPools");
    _d set ["side", _to];
    (_d get "seenBy") pushBackUnique _to;
    (_d get "seenBy") pushBackUnique _from;
    [_d] call NF_fnc_depotMark;
    private _where = (_d get "pos") call NF_fnc_placeName;
    [_to, format ["Захвачен склад БК противника №%1 (%2): +%3 очков БК (по всем пулам БК), склад теперь наш", _d get "id", _where, _got]] call NF_fnc_eventSide;
    [_from, format ["Противник захватил наш склад БК №%1 (%2): потеряна часть очков БК — отбейте или уничтожьте склад", _d get "id", _where]] call NF_fnc_eventSide;
    if (_to == "WEST") then {
        ["Склад БК", format ["Склад противника №%1 (%2) захвачен: +%3 очков БК.", _d get "id", _where, _got]] call NF_fnc_notify;
    } else {
        ["Склад БК", format ["Противник захватил наш склад №%1 (%2).", _d get "id", _where]] call NF_fnc_notify;
    };
    ["AMMO", format ["склад №%1 (%2): %3 → %4, +%5 очков БК", _d get "id", _where, _from, _to, _got]] call NF_fnc_log;
    [_d, "captured", _to, _from] call NF_fnc_depotHook;
};

// [позиция, сторона, радиус] → рядом есть группа этой стороны (армии генералов или группа игрока)?
NF_fnc_ammoGroupNear = {
    params ["_p", "_side", "_r"];
    private _hit = (allPlayers findIf {
        isPlayer _x && {!(_x isKindOf "HeadlessClient_F")} && {([_x] call NF_fnc_sideStr) == _side}
            && {_x distance2D _p < _r}
    }) >= 0;
    if (!_hit && {call NF_fnc_warOn} && {!isNil "A3W_groups"}) then {
        private _gens = _side call NF_fnc_gensOf;
        {
            if (!isNull _y && {(_y getVariable ["A3W_gen", ""]) in _gens} && {alive (leader _y)} && {((leader _y) distance2D _p) < _r}) exitWith { _hit = true };
        } forEach A3W_groups;
    };
    _hit
};

// [позиция, радиус, сторона (side)] → число живых бойцов стороны на земле рядом (пешие и экипажи наземной техники)
NF_fnc_ammoCountNear = {
    params ["_p", "_r", "_sideObj"];
    private _n = 0;
    {
        private _c = if (_x isKindOf "CAManBase") then { [_x] } else { crew _x };
        { if (alive _x && {!captive _x} && {(lifeState _x) != "INCAPACITATED"} && {(side group _x) == _sideObj}) then { _n = _n + 1 } } forEach _c;
    } forEach (_p nearEntities [["CAManBase", "LandVehicle"], _r]);
    _n
};

// Атомарна проверка одного склада; между складами планировщик отдаёт кадр.
NF_fnc_ammoCheckDepot = {
    params ["_d"];
    private _cfg = NF_ammo_cfg;
    if (!(_d get "alive") || {!(_d get "ready")}) exitWith {};
    private _side = _d get "side";
    private _enemy = _side call NF_fnc_enemyOf;
    private _key = _d get "key";
    private _lost = isNull _key;
    if (!_lost) then { _lost = !alive _key || {damage _key >= 0.85} || {(_key getVariable ["NF_blast", 0]) >= (_cfg get "keyBlast")} };
    if (_lost) exitWith { [_d] call NF_fnc_depotKill };
    private _p = _d get "pos";
    if !(_enemy in (_d get "seenBy")) then {
        if ([_p, _enemy, _cfg get "seeRange"] call NF_fnc_ammoGroupNear) then { (_d get "seenBy") pushBack _enemy };
    };
    if (_d get "main") exitWith {};
    if (([_p, _cfg get "capRadius", _enemy call NF_fnc_sideObj] call NF_fnc_ammoCountNear) >= (_cfg get "capMin")) then {
        if (([_p, _cfg get "capClear", _side call NF_fnc_sideObj] call NF_fnc_ammoCountNear) == 0) then { [_d, _enemy] call NF_fnc_depotCapture };
    };
};
NF_fnc_depotTick = {
    {
        isNil { [_x] call NF_fnc_ammoCheckDepot };
        sleep 0.01;
    } forEach (+NF_depots);
};

// сторона → текст для сводки (≤ 350 символов)
NF_fnc_depotsText = {
    private _side = _this;
    private _own = [];
    private _foe = [];
    {
        private _d = _x;
        if (_d get "alive") then {
            private _p = _d get "pos";
            if ((_d get "side") == _side) then {
                if (_d get "main") then { _own pushBack format ["№%1 главный (база)", _d get "id"] }
                else { _own pushBack format ["№%1 %2", _d get "id", _p call NF_fnc_placeName] };
            } else {
                if (_side in (_d get "seenBy")) then {
                    _foe pushBack format ["№%1 [%2,%3]", _d get "id", round ((_p select 0) / 10) * 10, round ((_p select 1) / 10) * 10];
                };
            };
        };
    } forEach NF_depots;
    private _tr = { (_x get "side") == _side && {(_x get "state") != "done"} } count NF_trucks;
    private _txt = format ["Склады БК: %1; грузовиков в пути: %2.", if (_own isEqualTo []) then { "нет" } else { _own joinString ", " }, _tr];
    if (_foe isNotEqualTo []) then { _txt = _txt + " Известные склады противника: " + (_foe joinString ", ") + "." };
    _txt select [0, 350]
};

// ---------------------------------------------------------------- пополнение по приказу rearm
// [группа, машины, сторона] → [источник "base"|"depot"|"truck"|"", подпись, запись грузовика или пустой hashmap]
NF_fnc_ammoSource = {
    params ["_grp", "_vehs", "_side"];
    private _cfg = NF_ammo_cfg;
    private _base = _side call NF_fnc_basePos;
    private _out = ["", "", createHashMap];
    {
        private _v = _x;
        private _br = _cfg get "baseRange";
        if (_v isKindOf "Air") then { _br = _cfg get (["heliBaseRange", "planeBaseRange"] select (_v isKindOf "Plane")) };
        if ((_v distance2D _base) <= _br) exitWith { _out = ["base", "у главной базы", createHashMap] };
        ([getPosATL _v, _side] call NF_fnc_nearestDepot) params ["_d", "_dist"];
        if (_dist <= (_cfg get "depotRange")) exitWith { _out = ["depot", format ["у склада БК №%1", _d get "id"], createHashMap] };
    } forEach _vehs;
    if ((_out select 0) == "") then {
        private _tr = _cfg get "truckRange";
        private _i = NF_trucks findIf {
            private _tv = _x get "veh";
            (_x get "state") in ["out", "unload"] && {(_x get "grp") isEqualTo _grp} && {(_x get "load") >= 1} && {!isNull _tv} && {alive _tv}
                && {(_vehs findIf { (_x distance2D _tv) <= _tr }) >= 0}
        };
        if (_i >= 0) then { _out = ["truck", "из грузовика снабжения", NF_trucks select _i] };
    };
    _out
};

// [gen, grp] → ["ok"|"error", текст]. Заменяет rearm ядра. Вызывается из приказов (unscheduled).
NF_fnc_rearm = {
    params [["_gen", "", [""]], ["_grp", grpNull, [grpNull]]];
    if (isNull _grp) exitWith { ["error", "rearm: группа не найдена"] };
    if (isNil "A3W_gens") exitWith { ["error", "rearm: война не запущена"] };
    if !(_gen in A3W_gens) exitWith { ["error", "rearm: неизвестный генерал"] };
    private _side = (A3W_gens get _gen) getOrDefault ["sideStr", ""];
    private _id = _grp getVariable ["A3W_id", 0];
    private _cfg = NF_ammo_cfg;
    private _vehs = _grp call NF_fnc_ammoVehs;
    if (_vehs isEqualTo []) exitWith { ["error", "пехоте пополнение не требуется"] };
    private _wait = (_grp getVariable ["NF_rearmT", 0]) - time;
    if (_wait > 0) exitWith { ["error", format ["G%1: пополнение ещё идёт — rearm снова через %2 с", _id, ceil _wait]] };
    ([_grp, _vehs, _side] call NF_fnc_ammoSource) params ["_src", "_where", "_truck"];
    if (_src == "") exitWith {
        ([getPosATL (_vehs select 0), _side] call NF_fnc_nearestDepot) params ["_nd", "_ndist"];
        private _hint = if (_nd isEqualType objNull) then { "своих складов нет" } else {
            format ["ближайший склад №%1 в %2 м, [%3,%4]", _nd get "id", round _ndist, round ((_nd get "pos") select 0), round ((_nd get "pos") select 1)]
        };
        ["error", format ["G%1: пополнение — у своего склада БК (до %2 м), у главной базы (до %3 м, самолёты — до %4 м) или из грузовика снабжения; %5. Дайте move к складу или вызовите грузовик: ammo(g %1)",
            _id, _cfg get "depotRange", _cfg get "baseRange", _cfg get "planeBaseRange", _hint]]
    };
    private _fromTruck = _src == "truck";
    private _needFix = (_vehs findIf { damage _x > 0.05 || {fuel _x < 0.9} || {!canMove _x} }) >= 0;
    private _res = if (_fromTruck) then {
        [_grp, _vehs, _side, _truck get "load", _truck get "pool", false] call NF_fnc_ammoApply
    } else {
        [_grp, _vehs, _side, -1, "", true] call NF_fnc_ammoApply
    };
    _res params ["_total", "_by", "_nFull", "_nPart", "_empty", "_left"];
    if (_fromTruck) then { _truck set ["load", _left max 0] };
    // ничего не пополнено
    if (_total <= 0 && {_empty isNotEqualTo []}) exitWith {
        private _k = _empty select 0;
        if (_fromTruck) then {
            ["error", format ["G%1: грузовик снабжения пуст — вызовите новый: ammo(g %1)", _id]]
        } else {
            ["error", format ["G%1: пул %2 пуст — закажите снабжение supply(class ""%3"")", _id, _k call NF_fnc_ammoName, _k]]
        }
    };
    if (_total <= 0 && {_fromTruck || {!_needFix}}) exitWith {
        ["error", format ["G%1: боекомплект полный — пополнение не требуется", _id]]
    };
    // успех (в том числе только ремонт и заправка у склада или базы)
    _grp setVariable ["NF_rearmT", time + (_cfg get "rearmCool")];
    _grp setVariable ["A3W_task", "rearm: пополнено", true];
    _grp setVariable ["A3WI_rtb", false];
    _grp setVariable ["A3WI_fm", []];
    // все машины пополнены полностью — запасы ракетного слоя сбрасывает он сам (носители и батареи ПВО/ПРО)
    if (!_fromTruck && {_nPart == 0} && {_empty isEqualTo []} && {!isNil "A3WM_fnc_rearm"}) then { _grp call A3WM_fnc_rearm };
    private _parts = [];
    {
        if (_fromTruck) then {
            _parts pushBack format ["%1 −%2 (в грузовике осталось %3)", _x call NF_fnc_ammoName, _y, floor (_left max 0)];
        } else {
            _parts pushBack format ["%1 −%2 (остаток пула %3)", _x call NF_fnc_ammoName, _y, floor ([_side, _x] call NF_fnc_ammoPool)];
        };
    } forEach _by;
    private _txt = if (_total > 0) then {
        format ["G%1: пополнено %2 — машин полностью %3, частично %4; %5", _id, _where, _nFull, _nPart, _parts joinString "; "]
    } else {
        format ["G%1: боекомплект полный; техника отремонтирована и заправлена %2", _id, _where]
    };
    if (_total > 0 && {!_fromTruck}) then { _txt = _txt + "; ремонт и заправка выполнены" };
    if (_nPart > 0 || {_empty isNotEqualTo []}) then {
        private _k = if (_empty isNotEqualTo []) then { _empty select 0 } else { (keys _by) param [0, "a_ground"] };
        _txt = _txt + (if (_fromTruck) then { ". Груза не хватило на полное пополнение — вызовите ещё грузовик или идите к складу" }
            else { format [". Очков не хватило на полное пополнение — закажите снабжение supply(class ""%1"")", _k] });
    };
    ["AMMO", format ["%1 %2 G%3: rearm %4, потрачено %5 %6, полностью %7, частично %8, пустые пулы %9", _side, _gen, _id, _src, _total, _by toArray false, _nFull, _nPart, _empty]] call NF_fnc_log;
    ["ok", _txt]
};

// ---------------------------------------------------------------- грузовики снабжения
// Поставить одну путевую точку у владельца группы; [] — только снять прежние.
NF_fnc_ammoWpLocal = {
    params ["_g", "_p"];
    if (isNull _g || {!local _g}) exitWith {};
    for "_i" from ((count waypoints _g) - 1) to 0 step -1 do { deleteWaypoint [_g, _i] };
    if (_p isEqualTo []) exitWith {};
    private _w = _g addWaypoint [[_p select 0, _p select 1, 0], 0];
    _w setWaypointType "MOVE";
    _w setWaypointBehaviour "CARELESS";
    _w setWaypointCombatMode "GREEN";
    _w setWaypointSpeed "FULL";
    _w setWaypointCompletionRadius 30;
    [_g, "setCurrentWaypoint", _w] call NF_fnc_netCall;
};
NF_fnc_ammoWp = {
    params ["_g", "_p"];
    if (isNull _g) exitWith {};
    [_g, "NF_fnc_ammoWpLocal", [_g, _p]] call SX_fnc_ownerDo;
};

// создать грузовик у склада: [запись] → [машина, группа экипажа] (objNull — не вышло)
NF_fnc_truckSpawn = {
    params ["_t"];
    private _side = _t get "side";
    private _from = _t get "from";
    private _cls = [(NF_ammo_cfg get "trucks") getOrDefault [_side, []]] call NF_fnc_firstClass;
    if (_cls == "") exitWith { [objNull, grpNull] };
    // место: ближайшая свободная дорога у склада (не полоса), иначе свободное ровное место
    private _p = [];
    private _roads = (_from nearRoads 120) apply { [_x distance2D _from, _x] };
    _roads sort true;
    {
        private _rp = getPosATL (_x select 1);
        private _rw = false;
        if (!isNil "NF_fnc_onRunway") then { _rw = [_rp, 50] call NF_fnc_onRunway };
        if (!_rw && {(_x select 0) > 12} && {(_rp nearEntities [["LandVehicle", "Air"], 10]) isEqualTo []}) exitWith { _p = _rp };
    } forEach _roads;
    if (_p isEqualTo []) then { _p = _from findEmptyPosition [8, 120, _cls] };
    if (_p isEqualTo []) then { _p = _from getPos [20, random 360] };
    private _veh = createVehicle [_cls, [_p select 0, _p select 1, 0], [], 0, "NONE"];
    if (isNull _veh) exitWith { [objNull, grpNull] };
    private _grp = createGroup [_side call NF_fnc_sideObj, true];
    if (canSuspend) then { sleep 0.01 };
    createVehicleCrew _veh;
    private _crew = crew _veh;
    if (_crew isEqualTo [] || {isNull _grp}) exitWith {
        { _veh deleteVehicleCrew _x } forEach _crew;
        deleteVehicle _veh;
        [objNull, grpNull]
    };
    private _old = group (_crew select 0);
    [_crew, "joinSilent", _grp] call NF_fnc_netCall;
    if (!isNull _old && {!(_old isEqualTo _grp)} && {(units _old) isEqualTo []}) then { deleteGroup _old };
    _grp deleteGroupWhenEmpty true;
    [_grp, "setBehaviour", "CARELESS"] call NF_fnc_netCall;
    [_grp, "setCombatMode", "GREEN"] call NF_fnc_netCall;
    [_grp, "setSpeedMode", "FULL"] call NF_fnc_netCall;
    _grp setVariable ["lambs_danger_disableGroupAI", true, true];
    _grp setVariable ["NF_supplyTruck", true, true];
    { [_x, "allowFleeing", 0] call NF_fnc_netCall; _x setVariable ["lambs_danger_disableAI", true, true] } forEach (units _grp);
    _veh setAmmoCargo 0;                             // груз считает миссия, движок бесплатно не пополняет
    [_veh, "setUnloadInCombat", [false, false]] call NF_fnc_netCall;
    _veh setVariable ["NF_supplyTruck", true, true];
    _veh setVariable ["NF_truckId", _t get "id", true];
    _t set ["veh", _veh];
    _t set ["crew", _grp];
    [_veh, _grp]
};

// убрать грузовик с экипажем
NF_fnc_truckRemove = {
    params ["_t"];
    private _veh = _t get "veh";
    private _cg = _t getOrDefault ["crew", grpNull];
    if (!isNull _veh) then {
        { _veh deleteVehicleCrew _x } forEach (crew _veh);
        if (alive _veh) then { deleteVehicle _veh };
    };
    if (!isNull _cg) then { { deleteVehicle _x } forEach (units _cg) };
};

// вернуть остаток груза в пул стороны: [запись] → сколько вернули
NF_fnc_truckRefund = {
    params ["_t"];
    private _load = floor ((_t get "load") max 0);
    if (_load > 0) then { [_t get "side", _t get "pool", _load, "груз грузовика возвращён"] call NF_fnc_ammoPay };
    _t set ["load", 0];
    _load
};

// грузовик у группы: пополнить её машины из груза → потрачено
NF_fnc_truckServe = {
    params ["_t"];
    private _grp = _t get "grp";
    private _veh = _t get "veh";
    if (isNull _veh || {isNull _grp}) exitWith { 0 };
    private _r = NF_ammo_cfg get "truckServe";
    private _vehs = (_grp call NF_fnc_ammoVehs) select { (_x distance2D _veh) <= _r };
    private _used = 0;
    private _nFull = 0;
    private _nPart = 0;
    if (_vehs isNotEqualTo []) then {
        private _res = [_grp, _vehs, _t get "side", _t get "load", _t get "pool", false] call NF_fnc_ammoApply;
        _used = _res select 0;
        _nFull = _res select 2;
        _nPart = _res select 3;
        _t set ["load", (_res select 5) max 0];
        if (_used > 0) then { _grp setVariable ["NF_rearmT", time + (NF_ammo_cfg get "rearmCool")] };
    };
    private _name = (_t get "pool") call NF_fnc_ammoName;
    private _txt = if (_used > 0) then {
        format ["Грузовик снабжения прибыл к G%1: пополнено на %2 очков «%3» (машин полностью %4, частично %5), в грузовике осталось %6 — вернётся в пул",
            _t get "gid", _used, _name, _nFull, _nPart, floor (_t get "load")]
    } else {
        format ["Грузовик снабжения прибыл к G%1, но пополнять нечего (машины далеко или боекомплект полный) — груз %2 вернётся в пул", _t get "gid", floor (_t get "load")]
    };
    [[_t get "gen"], _txt] call A3W_fnc_event;
    ["AMMO", format ["%1: грузовик №%2 у G%3 — потрачено %4 (%5), осталось %6", _t get "side", _t get "id", _t get "gid", _used, _t get "pool", floor (_t get "load")]] call NF_fnc_log;
    _used
};

// сценарий грузовика (spawn): создать → доехать → пополнить → вернуться и исчезнуть
NF_fnc_truckRun = {
    params ["_t"];
    private _cfg = NF_ammo_cfg;
    private _side = _t get "side";
    private _grp = _t get "grp";
    private _from = _t get "from";
    private _name = (_t get "pool") call NF_fnc_ammoName;
    private _veh = objNull;
    private _cg = grpNull;
    private _r = [_t] call NF_fnc_truckSpawn;
    _veh = _r select 0;
    _cg = _r select 1;
    if (isNull _veh) exitWith {
        // грузовик не создан: груз и плата за вызов возвращаются
        isNil {
            [_t] call NF_fnc_truckRefund;
            [_side, "eng", NF_econ get "truckCost", "грузовик снабжения не выехал"] call NF_fnc_ammoPay;
            _t set ["state", "done"];
        };
        [_side, format ["Грузовик снабжения к G%1 не выехал (нет машины) — очки возвращены", _t get "gid"]] call NF_fnc_eventSide;
        ["AMMO", format ["%1: грузовик №%2 не создан — возврат", _side, _t get "id"]] call NF_fnc_log;
    };
    ["AMMO", format ["%1: грузовик №%2 (%3) выехал к G%4 от [%5,%6], груз %7 %8", _side, _t get "id", typeOf _veh, _t get "gid",
        round (_from select 0), round (_from select 1), _t get "load", _t get "pool"]] call NF_fnc_log;
    // --- к группе
    private _why = "";
    private _tRe = 0;
    private _dest = [];
    while {NF_winner == ""} do {
        sleep 5;
        if (isNull _veh) exitWith { _why = "lost" };
        if (!alive _veh || {((crew _veh) findIf { alive _x }) < 0}) exitWith { _why = "lost" };
        private _alive = if (isNull _grp) then { [] } else { (units _grp) select { alive _x } };
        if (_alive isEqualTo []) exitWith { _why = "nogroup" };
        if (time - (_t get "t0") > (_cfg get "truckTimeout")) exitWith { _why = "timeout" };
        private _tv = vehicle (_alive select 0);
        if ((_veh distance2D _tv) < (_cfg get "truckArrive")) exitWith { _why = "arrived" };
        if (time > _tRe) then {
            _tRe = time + (_cfg get "truckRetarget");
            private _p = getPosATL _tv;
            if (_dest isEqualTo [] || {(_dest distance2D _p) > 60}) then {
                _dest = _p;
                isNil { [_cg, _p] call NF_fnc_ammoWp };
            };
        };
    };
    if (_why == "lost") exitWith {
        private _lost = floor (_t get "load");
        isNil { _t set ["load", 0]; _t set ["state", "done"] };
        [_side, format ["Грузовик снабжения (к G%1) уничтожен, потеряно %2 очков БК («%3»)", _t get "gid", _lost, _name]] call NF_fnc_eventSide;
        [_side call NF_fnc_enemyOf, "Уничтожен грузовик снабжения противника"] call NF_fnc_eventSide;
        ["AMMO", format ["%1: грузовик №%2 уничтожен в пути, потеряно %3 %4", _side, _t get "id", _lost, _t get "pool"]] call NF_fnc_log;
        sleep 60;
        if (!isNull _cg) then { { deleteVehicle _x } forEach (units _cg) };
    };
    if (_why == "timeout") exitWith {
        private _back = 0;
        isNil { _back = [_t] call NF_fnc_truckRefund; _t set ["state", "done"]; [_t] call NF_fnc_truckRemove };
        [[_t get "gen"], format ["Грузовик снабжения не доехал до G%1 за %2 мин — убран, груз %3 возвращён в пул «%4»", _t get "gid", round ((_cfg get "truckTimeout") / 60), _back, _name]] call A3W_fnc_event;
        ["AMMO", format ["%1: грузовик №%2 не доехал — возврат %3 %4", _side, _t get "id", _back, _t get "pool"]] call NF_fnc_log;
    };
    if (_why == "arrived") then {
        isNil { _t set ["state", "unload"]; [_cg, []] call NF_fnc_ammoWp };
        sleep (_cfg get "truckUnload");
        if (!isNull _veh && {alive _veh}) then { isNil { [_t] call NF_fnc_truckServe } };
    } else {
        [[_t get "gen"], format ["Группа G%1 потеряна — грузовик снабжения возвращается, груз вернётся в пул", _t get "gid"]] call A3W_fnc_event;
    };
    // --- обратно к складу
    isNil { _t set ["state", "back"]; [_cg, _from] call NF_fnc_ammoWp };
    private _tb = time + (_cfg get "truckBackTimeout");
    private _home = true;
    while {NF_winner == ""} do {
        sleep 5;
        if (isNull _veh) exitWith { _home = false };
        if (!alive _veh || {((crew _veh) findIf { alive _x }) < 0}) exitWith { _home = false };
        if ((_veh distance2D _from) < 120 || {time > _tb}) exitWith {};
    };
    if (_home) then {
        private _back = 0;
        isNil { _back = [_t] call NF_fnc_truckRefund; _t set ["state", "done"]; [_t] call NF_fnc_truckRemove };
        ["AMMO", format ["%1: грузовик №%2 вернулся, в пул %3 возвращено %4", _side, _t get "id", _t get "pool", _back]] call NF_fnc_log;
    } else {
        private _lost = floor (_t get "load");
        isNil { _t set ["load", 0]; _t set ["state", "done"] };
        if (_lost > 0) then {
            [_side, format ["Грузовик снабжения уничтожен на обратном пути, потеряно %1 очков БК («%2»)", _lost, _name]] call NF_fnc_eventSide;
        };
        ["AMMO", format ["%1: грузовик №%2 уничтожен на обратном пути, потеряно %3 %4", _side, _t get "id", _lost, _t get "pool"]] call NF_fnc_log;
        sleep 60;
        if (!isNull _cg) then { { deleteVehicle _x } forEach (units _cg) };
    };
};

// [gen, grp] → ["ok"|"error", текст]. Вызов грузовика снабжения к группе. Вызывается из приказов (unscheduled).
NF_fnc_ammoTruck = {
    params [["_gen", "", [""]], ["_grp", grpNull, [grpNull]]];
    if (isNull _grp) exitWith { ["error", "ammo: группа не найдена"] };
    if (isNil "A3W_gens") exitWith { ["error", "ammo: война не запущена"] };
    if !(_gen in A3W_gens) exitWith { ["error", "ammo: неизвестный генерал"] };
    private _side = (A3W_gens get _gen) getOrDefault ["sideStr", ""];
    private _id = _grp getVariable ["A3W_id", 0];
    private _cfg = NF_ammo_cfg;
    private _vehs = _grp call NF_fnc_ammoVehs;
    if (_vehs isEqualTo []) exitWith { ["error", format ["G%1: грузовик снабжения нужен только технике — пехоте пополнение не требуется", _id]] };
    if ((_vehs findIf { !(_x isKindOf "Plane") }) < 0) exitWith {
        ["error", format ["G%1: самолёты пополняются у главной базы (до %2 м): rtb, затем rearm", _id, _cfg get "planeBaseRange"]]
    };
    private _active = NF_trucks select { (_x get "state") != "done" };
    if ((_active findIf { (_x get "grp") isEqualTo _grp }) >= 0) exitWith { ["error", format ["G%1: грузовик снабжения уже в пути — повтор не нужен", _id]] };
    private _max = _cfg get "truckMax";
    if (({ (_x get "side") == _side } count _active) >= _max) exitWith { ["error", format ["ammo: у стороны уже %1 грузовика в пути (предел) — дождитесь возвращения", _max]] };
    // пул БК группы — по первой машине, которой есть что пополнять
    private _cars = _grp call NF_fnc_ammoCarriers;
    private _pool = "";
    {
        private _c = [_x, _cars] call NF_fnc_ammoCost;
        if ((_c select 0) != "" && {(_c select 1) > 0}) exitWith { _pool = _c select 0 };
    } forEach _vehs;
    if (_pool == "") exitWith { ["error", format ["G%1: боекомплект полный — грузовик не нужен", _id]] };
    private _cost = NF_econ get "truckCost";
    private _eng = [_side, "eng"] call NF_fnc_ammoPool;
    if (_eng < _cost) exitWith {
        ["error", format ["ammo: в пуле «%1» %2 очков, вызов грузовика стоит %3 — закажите снабжение supply(class ""eng"")", "eng" call NF_fnc_ammoName, floor _eng, _cost]]
    };
    private _have = floor ([_side, _pool] call NF_fnc_ammoPool);
    if (_have < 1) exitWith { ["error", format ["G%1: пул %2 пуст — закажите снабжение supply(class ""%3"")", _id, _pool call NF_fnc_ammoName, _pool]] };
    private _load = (NF_econ get "truckLoad") min _have;
    // откуда: ближайший к группе живой склад стороны или главная база
    private _lp = getPosATL (_vehs select 0);
    private _from = _side call NF_fnc_basePos;
    private _fromTxt = "с главной базы";
    ([_lp, _side] call NF_fnc_nearestDepot) params ["_dep", "_dd"];
    if (!(_dep isEqualType objNull) && {_dd < (_from distance2D _lp)}) then {
        _from = +(_dep get "pos");
        _fromTxt = format ["со склада №%1", _dep get "id"];
    };
    [_side, "eng", -_cost, "вызов грузовика снабжения"] call NF_fnc_ammoPay;
    [_side, _pool, -_load, "груз грузовика снабжения"] call NF_fnc_ammoPay;
    NF_truckSeq = NF_truckSeq + 1;
    private _t = createHashMapFromArray [["id", NF_truckSeq], ["side", _side], ["gen", _gen], ["grp", _grp], ["gid", _id], ["pool", _pool],
        ["load", _load], ["from", _from], ["state", "out"], ["t0", time], ["veh", objNull], ["crew", grpNull]];
    NF_trucks pushBack _t;
    [_t] spawn NF_fnc_truckRun;
    private _dist = round (_from distance2D _lp);
    ["AMMO", format ["%1 %2: грузовик №%3 к G%4 %5 (%6 м), груз %7 %8, плата %9 eng", _side, _gen, _t get "id", _id, _fromTxt, _dist, _load, _pool, _cost]] call NF_fnc_log;
    ["ok", format ["G%1: грузовик снабжения выехал %2 (%3 м), везёт %4 очков «%5»; вызов — %6 из пула eng. Пополнит сам, когда подъедет на %7 м: группе лучше стоять на месте",
        _id, _fromTxt, _dist, _load, _pool call NF_fnc_ammoName, _cost, _cfg get "truckArrive"]]
};

// ---------------------------------------------------------------- без бесплатных боеприпасов
// у техники армий генералов с transportAmmo > 0 запас боеприпасов для других машин обнуляется
NF_fnc_ammoNoFree = {
    if !(NF_ammo_cfg get "noFreeAmmo") exitWith {};
    if !(call NF_fnc_warOn) exitWith {};
    private _vehs = [];
    { { if (!isNull _x) then { _vehs pushBackUnique _x } } forEach ((A3W_gens get _x) getOrDefault ["vehs", []]) } forEach (missionNamespace getVariable ["A3W_genIds", []]);
    if (!isNil "A3W_groups") then {
        { if (!isNull _x) then { { private _v = vehicle _x; if (_v != _x) then { _vehs pushBack _v } } forEach units _x } } forEach (values A3W_groups);
    };
    private _n = 0;
    {
        if (alive _x) then {
            private _cls = typeOf _x;
            private _ta = NF_ammoTA getOrDefault [_cls, -1];
            if (_ta < 0) then {
                _ta = [0, 1] select (getNumber (configOf _x >> "transportAmmo") > 0);
                NF_ammoTA set [_cls, _ta];
            };
            if (_ta > 0 && {!(_x getVariable ["NF_ammoCargo0", false])}) then { _x setVariable ["NF_ammoCargo0", true]; _n = _n + 1 };
            if (_ta > 0 && {getAmmoCargo _x > 0}) then { _x setAmmoCargo 0 };
        };
    } forEach (_vehs arrayIntersect _vehs);
    if (_n > 0) then { ["AMMO", format ["бесплатное пополнение отключено ещё у %1 машин (transportAmmo)", _n]] call NF_fnc_log };
};

// ---------------------------------------------------------------- цикл
if (!isNil "NF_ammoLoop") then { terminate NF_ammoLoop };
NF_ammoLoop = [] spawn {
    sleep 2;
    call NF_fnc_depotInit;
    ["AMMO", format ["складов на старте: %1", count NF_depots]] call NF_fnc_log;
    private _tNo = 0;
    private _warWas = false;
    while {NF_winner == ""} do {
        sleep (NF_ammo_cfg get "capStep");
        call NF_fnc_depotTick;
        private _war = call NF_fnc_warOn;
        if (time > _tNo || {_war && {!_warWas}}) then {
            _tNo = time + (NF_ammo_cfg get "noFreeStep");
            call NF_fnc_ammoNoFree;
            isNil {
                NF_trucks = NF_trucks select { (_x get "state") != "done" };
            };
        };
        _warWas = _war;
    };
};
