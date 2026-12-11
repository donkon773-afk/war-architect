// «Южный крест · Фронт» — экономика: общие пулы очков стороны. Только сервер.
// Пулы лимитов (на покупку): man, light, heavy, arty, mlrs, eng, air, static. Пулы БК (на пополнение): a_ground, a_ad, a_arty, a_air.
// Ядро войны по-прежнему считает очки у генерала, поэтому здесь:
//   — перед покупкой ядро спрашивает A3W_missionBuyCheck: хватает ли нужного пула стороны;
//   — после покупки A3W_missionBought списывает цену из пула;
//   — раз в 5 с и сразу после покупки очки каждого генерала выставляются равными сумме пулов его роли,
//     чтобы проверка «мало очков» в ядре не мешала и генерал видел в сводке свой запас.
// Пулы пополняют самолёты снабжения (supply.sqf) и захват складов (ammo.sqf) через NF_fnc_poolAdd.
if (!isServer) exitWith {};

NF_econ_cfg = createHashMapFromArray [
    ["syncEvery",  5],       // с: как часто очки генералов подгоняются под пулы
    ["pubEvery",   15],      // с: как часто NF_pools рассылается клиентам (HUD)
    ["lowShare",   0.25],    // пометка «мало»: в пуле меньше этой доли стартового запаса
    ["textMax",    400],     // символов в NF_fnc_econText, не больше
    // роль генерала → пулы лимитов, из которых он покупает
    ["roles", createHashMapFromArray [
        ["infantry", ["man", "light", "eng", "static"]],
        ["armor",    ["light", "heavy", "eng"]],
        ["air",      ["air", "static"]],
        ["fires",    ["arty", "mlrs", "static"]]
    ]],
    ["roleByDigit", ["infantry", "armor", "air", "fires"]],   // роли нет в NF_genRoles — по последней цифре id (W1…W4)
    // РСЗО: подстроки в имени класса или названии машины (нижний регистр)
    ["mlrsWords",  ["mlrs", "grad", "bm21", "bm-21", "himars", "m270", "tos", "uragan", "smerch", "rm70", "mrl", "phl", "град", "ураган", "смерч", "рсзо"]],
    // не основной танк, хотя и в разделе «Танки»: БМП, БМД, БТР
    ["ifvWords",   ["bmp", "bmd", "btr", "ifv", "apc", "бмп", "бмд", "бтр", "bradley", "warrior", "marder", "m113", "mtlb", "mt-lb", "zbd", "zbl"]],
    ["tankArmor",  550],     // запасной признак основного танка: isKindOf "Tank" и броня не меньше этого
    // скриптовые пусковые и комплексы ПВО: подстроки в имени класса (нижний регистр)
    ["adWords",    ["pook_sa", "pook_s300", "sa20", "sa21", "96k6", "92n6", "s300", "s400", "patriot", "nasams", "hq9", "hq16", "hq17", "pantsir", "tunguska", "shilka", "zsu", "sam_", "_aa_"]],
    // оружие, которое не делает машину вооружённой (подстроки имён классов оружия)
    ["noWeapon",   ["horn", "smoke", "flare", "laserdesignator", "fake", "dummy"]]
];

// ---------- пулы ----------

// сторона → пул → число; старт из NF_econ "start"
NF_pools = createHashMap;
{
    private _sideKey = _x;
    private _m = createHashMap;
    // своя стартовая раскладка стороны из сценария конструктора (NF_econSide: сторона → пул → очки), иначе общая
    private _own = (missionNamespace getVariable ["NF_econSide", createHashMap]) getOrDefault [_sideKey, createHashMap];
    { _m set [_x, (_own getOrDefault [_x, _y]) + (NF_econ get "bonus")] } forEach (NF_econ get "start");
    NF_pools set [_sideKey, _m];
} forEach (NF_mcfg get "sides");
NF_poolCache = createHashMap;                // "класс|категория" → пул лимитов
NF_ammoCache = createHashMap;                // класс → пул БК по конфигу

// ключ пула → название
NF_fnc_econName = { (NF_econ get "names") getOrDefault [_this, _this] };

// [sideStr, key] → сколько очков в пуле
NF_fnc_poolGet = {
    params [["_side", "", [""]], ["_key", "", [""]]];
    (NF_pools getOrDefault [toUpper _side, createHashMap]) getOrDefault [_key, 0]
};

// [sideStr, key, ±amount, reason] → новое значение (0..предел пула)
NF_fnc_poolAdd = {
    params [["_side", "", [""]], ["_key", "", [""]], ["_amount", 0, [0]], ["_reason", "", [""]]];
    _side = toUpper _side;
    private _m = NF_pools getOrDefault [_side, createHashMap];
    if !(_key in _m) exitWith {
        ["ECON", format ["ошибка: нет пула %1 у стороны %2 (%3)", _key, _side, _reason]] call NF_fnc_log;
        0
    };
    private _old = _m get _key;
    private _new = ((_old + _amount) max 0) min ((NF_econ get "max") getOrDefault [_key, 1e9]);
    _m set [_key, _new];
    ["ECON", format ["%1 %2: %3 → %4 (%5%6; %7)", _side, _key, round _old, round _new, ["", "+"] select (_amount >= 0), round _amount, _reason]] call NF_fnc_log;
    _new
};

// ---------- классификация ----------

// класс техники → есть ли настоящее оружие (гудки, дымы, ловушки и целеуказатели не в счёт)
NF_fnc_econIsArmed = {
    private _cfg = configFile >> "CfgVehicles" >> _this;
    private _weapons = [];
    _weapons append (getArray (_cfg >> "weapons"));
    { _weapons append (getArray (_x >> "weapons")) } forEach (configProperties [_cfg >> "Turrets", "isClass _x", true]);
    private _skip = NF_econ_cfg get "noWeapon";
    (_weapons findIf {
        private _w = toLower _x;
        (_skip findIf { (_w find _x) >= 0 }) < 0
    }) >= 0
};

// класс артиллерии → это РСЗО? (по названию или по боеприпасам: ракета или реактивный снаряд)
NF_fnc_econIsMlrs = {
    private _cls = _this;
    private _cfg = configFile >> "CfgVehicles" >> _cls;
    private _name = toLower (_cls + " " + getText (_cfg >> "displayName"));
    if (((NF_econ_cfg get "mlrsWords") findIf { (_name find _x) >= 0 }) >= 0) exitWith { true };
    private _turrets = configProperties [_cfg >> "Turrets", "isClass _x", true];
    private _inner = [];
    { _inner append (configProperties [_x >> "Turrets", "isClass _x", true]) } forEach _turrets;     // вложенные башни
    private _mags = [];
    _mags append (getArray (_cfg >> "magazines"));
    { _mags append (getArray (_x >> "magazines")) } forEach (_turrets + _inner);
    _mags = _mags arrayIntersect _mags;
    (_mags findIf {
        private _ammo = getText (configFile >> "CfgMagazines" >> _x >> "ammo");
        (toLower (getText (configFile >> "CfgAmmo" >> _ammo >> "simulation"))) in ["shotrocket", "shotmissile"]
    }) >= 0
};

// класс машины → машина снабжения (боеприпасы, топливо, ремонт; в том числе по правилам ACE)?
NF_fnc_econIsSupply = {
    private _cfg = configFile >> "CfgVehicles" >> _this;
    (["transportAmmo", "transportFuel", "transportRepair", "ace_rearm_defaultSupply", "ace_refuel_fuelCargo", "ace_repair_canRepair"] findIf { getNumber (_cfg >> _x) > 0 }) >= 0
};

// класс бронетехники → основной танк?
NF_fnc_econIsTank = {
    private _cls = _this;
    private _cfg = configFile >> "CfgVehicles" >> _cls;
    private _name = toLower (_cls + " " + getText (_cfg >> "displayName"));
    private _sub = toLower (getText (_cfg >> "editorSubcategory"));                  // EdSubcat_Tanks, rhs_EdSubcat_tank
    private _ifv = ((NF_econ_cfg get "ifvWords") findIf { (_name find _x) >= 0 }) >= 0;
    if ((_sub find "tank") >= 0 && {!_ifv}) exitWith { true };
    if !(_cls isKindOf "Tank") exitWith { false };
    private _armor = getNumber (_cfg >> "armor");
    // танки модов со своей подкатегорией и бронёй ниже 550 (HAFM Leopard 1A4 — 415): гусеничная машина без десанта
    _armor >= (NF_econ_cfg get "tankArmor") || {!_ifv && {_armor >= 350} && {getNumber (_cfg >> "transportSoldier") == 0}}
};

// [class, cat] → ключ пула лимитов (кэш по классу и категории)
NF_fnc_poolOf = {
    params [["_class", "", [""]], ["_cat", "", [""]]];
    private _lc = toLower _class;
    _cat = toLower _cat;
    if (_cat == "" && {!isNil "A3W_catalog"}) then {
        _cat = toLower ((A3W_catalog getOrDefault [_lc, ["", ""]]) param [1, ""]);
    };
    private _key = _lc + "|" + _cat;
    private _hit = NF_poolCache getOrDefault [_key, ""];
    if (_hit != "") exitWith { _hit };
    private _isGrp = (_lc select [0, 4]) == "grp:";                                  // готовая группа пехоты из CfgGroups
    private _has = !_isGrp && {isClass (configFile >> "CfgVehicles" >> _class)};
    if (_cat == "") then {
        // категории нет ни в вызове, ни в каталоге — по типу класса
        _cat = switch (true) do {
            case (_isGrp): { "infantry" };
            case (!_has): { "vehicle" };
            case (_class isKindOf "Man"): { "infantry" };
            case (_class isKindOf "Air"): { "plane" };
            case (_class isKindOf "StaticWeapon"): { "static" };
            case (_class isKindOf "Tank"): { "armor" };
            default { "vehicle" };
        };
    };
    private _pool = switch (true) do {
        case (_cat == "infantry"): { "man" };
        case (_cat in ["heli", "plane", "uav"]): { "air" };
        case (_cat in ["air_defense", "radar", "static"]): { "static" };
        case (_cat == "missile"): { "mlrs" };
        case (_cat == "artillery"): { ["arty", "mlrs"] select (_has && {_class call NF_fnc_econIsMlrs}) };
        case (_cat == "vehicle"): { ["light", "eng"] select (_has && {_class call NF_fnc_econIsSupply}) };
        case (_cat == "armor"): { ["light", "heavy"] select (_has && {_class call NF_fnc_econIsTank}) };
        default { "light" };                                                         // hq и прочее
    };
    NF_poolCache set [_key, _pool];
    _pool
};

// техника (объект или класс) → ключ пула БК; "" — пехота и безоружные машины
NF_fnc_ammoPoolOf = {
    private _v = _this;
    private _cls = if (_v isEqualType "") then { _v } else { typeOf _v };
    if (_cls == "" || {_cls isKindOf "Man"}) exitWith { "" };
    if (_cls isKindOf "Air") exitWith { "a_air" };
    private _cat = "";
    if (_v isEqualType objNull) then {
        _cat = if (isNil "A3W_fnc_catOf") then { _v getVariable ["A3W_cat", ""] } else { [_v] call A3W_fnc_catOf };
    };
    if (_cat in ["air_defense", "radar"]) exitWith { "a_ad" };
    // по конфигу класса (кэш): ПВО, артиллерия, вооружённая наземная машина
    private _byCfg = NF_ammoCache getOrDefault [_cls, "?"];
    if (_byCfg == "?") then {
        private _cfg = configFile >> "CfgVehicles" >> _cls;
        private _name = toLower _cls;
        _byCfg = switch (true) do {
            case (_cls isKindOf "StaticAAWeapon"): { "a_ad" };
            case ((toLower (getText (_cfg >> "editorSubcategory"))) == "edsubcat_aas"): { "a_ad" };
            case (((NF_econ_cfg get "adWords") findIf { (_name find _x) >= 0 }) >= 0): { "a_ad" };
            case (getNumber (_cfg >> "artilleryScanner") > 0): { "a_arty" };
            case (_cls call NF_fnc_econIsArmed): { "a_ground" };
            default { "" };
        };
        NF_ammoCache set [_cls, _byCfg];
    };
    if (_byCfg == "a_ad") exitWith { "a_ad" };
    if (_cat in ["artillery", "missile"]) exitWith { "a_arty" };
    _byCfg
};

// ---------- роли и очки генералов ----------

// id генерала → роль ("infantry"|"armor"|"air"|"fires"; "" — роль неизвестна)
NF_fnc_econRole = {
    private _id = _this;
    if !(_id isEqualType "") exitWith { "" };
    if (_id == "") exitWith { "" };
    private _roles = missionNamespace getVariable ["NF_genRoles", createHashMap];
    if (_roles isEqualType []) then { _roles = createHashMapFromArray _roles };       // на случай массива пар
    private _r = "";
    if (_roles isEqualType createHashMap) then { _r = _roles getOrDefault [_id, ""] };
    if !(_r isEqualType "") then { _r = "" };
    _r = toLower _r;
    if !(_r in (NF_econ_cfg get "roles")) then {
        _r = "";
        private _d = parseNumber (_id select [(count _id) - 1, 1]);
        private _byDigit = NF_econ_cfg get "roleByDigit";
        if (_d >= 1 && {_d <= count _byDigit}) then { _r = _byDigit select (_d - 1) };
    };
    _r
};

// id генерала → пулы лимитов его роли (роль неизвестна — все)
NF_fnc_econRolePools = {
    private _r = _this call NF_fnc_econRole;
    if (_r == "") then { +(NF_econ get "limitPools") } else { +((NF_econ_cfg get "roles") get _r) }
};

// очки каждого генерала в ядре = сумма пулов лимитов его роли
NF_fnc_econSync = {
    if !(call NF_fnc_warOn) exitWith {};
    if (time < (missionNamespace getVariable ["NF_econHold", -1])) exitWith {};      // очередь поставок проводит покупку
    {
        if (_x in A3W_gens) then {
            private _g = A3W_gens get _x;
            private _side = _g getOrDefault ["sideStr", ""];
            private _sum = 0;
            { _sum = _sum + ([_side, _x] call NF_fnc_poolGet) } forEach (_x call NF_fnc_econRolePools);
            _g set ["points", _sum];
        };
    } forEach (missionNamespace getVariable ["A3W_genIds", []]);
};

// ---------- крючки ядра (unscheduled: без sleep) ----------

// перед покупкой: "" — можно, иначе текст отказа
A3W_missionBuyCheck = {
    params [["_gen", "", [""]], ["_class", "", [""]], ["_n", 1, [0]]];
    if (missionNamespace getVariable ["NF_perfBuyBlock", false]) exitWith {
        "покупки временно закрыты: на карте исчерпан общий бюджет ИИ — воюйте тем, что есть, покупка откроется после потерь"
    };
    if (isNil "A3W_gens" || {isNil "A3W_catalog"}) exitWith { "" };
    if !(_gen in A3W_gens) exitWith { "" };
    private _ent = A3W_catalog getOrDefault [toLower _class, []];
    if (count _ent < 3) exitWith { "" };                                             // нет в каталоге — откажет ядро
    _ent params ["_cname", "_cat", "_price"];
    private _g = A3W_gens get _gen;
    // цена единицы — как в ядре: цена каталога × множитель категории у этого генерала
    private _unit = round (_price * ((_g getOrDefault ["mult", createHashMap]) getOrDefault [_cat, 1]));
    private _need = _unit * (((round _n) max 1) min 5);
    private _pool = [_cname, _cat] call NF_fnc_poolOf;
    private _have = [_g getOrDefault ["sideStr", ""], _pool] call NF_fnc_poolGet;
    if (_have >= _need) exitWith { "" };
    format ["мало очков лимита «%1»: нужно %2, есть %3 — закажите снабжение: supply(class ""%4"")", _pool call NF_fnc_econName, _need, floor _have, _pool]
};

// после удачной покупки: списать цену из пула стороны
A3W_missionBought = {
    params [["_gen", "", [""]], ["_class", "", [""]], ["_cost", 0, [0]], ["_ids", [], [[]]]];
    if (isNil "A3W_gens" || {isNil "A3W_catalog"}) exitWith {};
    if !(_gen in A3W_gens) exitWith {};
    private _ent = A3W_catalog getOrDefault [toLower _class, []];
    private _pool = [_ent param [0, _class], _ent param [1, ""]] call NF_fnc_poolOf;
    private _side = (A3W_gens get _gen) getOrDefault ["sideStr", ""];
    [_side, _pool, -_cost, format ["покупка %1: %2, группы %3", _gen, _class, _ids]] call NF_fnc_poolAdd;
    call NF_fnc_econSync;
};

// ---------- сводка ----------

// id генерала → «Лимиты (роль …): живая сила [man] 900/1800, …. Боекомплект: …» (только пулы его роли и все пулы БК)
NF_fnc_econText = {
    private _gen = _this;
    if (isNil "A3W_gens") exitWith { "" };
    if !(_gen isEqualType "") exitWith { "" };
    if !(_gen in A3W_gens) exitWith { "" };
    private _side = (A3W_gens get _gen) getOrDefault ["sideStr", ""];
    private _low = NF_econ_cfg get "lowShare";
    private _one = {
        private _v = [_side, _this] call NF_fnc_poolGet;
        format ["%1 [%2] %3/%4%5", _this call NF_fnc_econName, _this, round _v, (NF_econ get "max") getOrDefault [_this, 0],
            ["", " (мало)"] select (_v < _low * ((NF_econ get "start") getOrDefault [_this, 0]))]
    };
    private _role = _gen call NF_fnc_econRole;
    private _txt = format ["Лимиты (роль %1): %2. Боекомплект: %3.",
        if (_role == "") then { "общая" } else { _role },
        ((_gen call NF_fnc_econRolePools) apply { _x call _one }) joinString ", ",
        ((NF_econ get "ammoPools") apply { _x call _one }) joinString ", "];
    // обрезка по символам (toArray — по символам, а не по байтам)
    private _chars = toArray _txt;
    private _max = NF_econ_cfg get "textMax";
    if (count _chars > _max) then { _txt = (toString (_chars select [0, _max - 1])) + "…" };
    _txt
};

["ECON", format ["пулы созданы для сторон %1: %2", NF_mcfg get "sides", (NF_econ get "limitPools") + (NF_econ get "ammoPools")]] call NF_fnc_log;

// ---------- цикл: подгонка очков и рассылка пулов ----------

// один цикл: при повторной загрузке файла прежний завершается
if (!isNil "NF_econH") then { terminate NF_econH };
NF_econH = [] spawn {
    private _step = (NF_econ_cfg get "syncEvery") max 5;
    private _pubAt = 0;
    while { true } do {
        isNil { call NF_fnc_econSync };                                              // атомарно: ядро в этот момент не покупает
        if (time >= _pubAt) then {
            _pubAt = time + (NF_econ_cfg get "pubEvery");
            publicVariable "NF_pools";
        };
        sleep _step;
    };
};
