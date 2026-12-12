// «Южный крест · Фронт» — самолёты снабжения. Только сервер. Контракт — docs/SOUTHERN_CROSS_FRONT.md.
// Очки пулов (лимиты и БК) пополняет транспортный самолёт: он появляется в воздухе со стороны своего тыла (WEST — с запада/с моря,
// EAST — с востока), садится на аэродром базы, стоит unloadTime секунд (в это время уязвим), после чего очки начисляются, а самолёт улетает.
// Один рейс и один пул на сторону одновременно; остальные заявки — в очереди.
// Состояния рейса: inbound → landing → unloading → outbound. Очки начисляются только за физическую доставку.
if (!isServer) exitWith {};

// ---------------------------------------------------------------- настройки
NF_supply_cfg = createHashMapFromArray [
    ["step",          5],             // с: шаг цикла рейсов
    ["spawnDist",     [9000, 12000]], // м: появление самолёта — 9–12 км от базы со стороны своего тыла
    ["spawnAlt",      600],           // м над землёй/водой при появлении и на подлёте
    ["speed",         130],           // м/с при появлении
    ["airportMax",    3500],          // м: аэродром карты считается аэродромом базы, если его точка посадки не дальше
    ["landCmdDelay",  8],             // с после появления: приказ на посадку (ИИ экипажа уже работает)
    ["arrivalTimeout",  720],         // с: не сумевший приземлиться рейс отменяется (страховка: раньше срабатывает запасная посадка)
    ["landMax",       210],           // с: заход на посадку дольше этого — запасная посадка у базы
    ["forceLandAfter", 390],          // с от вылета: рейс всё ещё не на стоянке — запасная посадка/сброс у базы
    ["apronRadius",   2400],          // м от базы или точки посадки: стоящий здесь борт считается севшим (весь аэродром)
    ["leaveDist",     12000],         // м: точка ухода после разгрузки (в сторону тыла)
    ["leaveAlt",      800],           // м: высота ухода
    ["groundTimeout", 240],           // с после разгрузки: всё ещё на земле — самолёт убирается
    ["deleteTimeout", 420],           // с после разгрузки: самолёт убирается в любом случае («ушёл за горизонт»)
    ["markerEvery",   30],            // с: обновление подписи маркера разгрузки
    ["etaMin",        14],            // мин: ожидаемое время рейса с разгрузкой (для текста)
    // 12.12.2026: снабжение по земле. Самолёт — только если у базы стороны есть аэродром и карта не меньше airMinWorld;
    // иначе грузовик выезжает с края карты за базой, едет к базе, разгружается и уезжает обратно. Параметр лобби SX_supply:
    // 0 — авто, 1 — только самолёт (без ВПП — запасная посадка у базы), 2 — только грузовик.
    ["airMinWorld",   10000],         // м: карта меньше — самолётом не возим
    ["edgeMargin",    250],           // м от края карты: точка выезда грузовика
    ["roadSearch",    500],           // м: дорога рядом с точкой выезда
    ["arriveDist",    90],            // м до базы: грузовик приехал
    ["stuckTime",     150],           // с без продвижения на 50 м — грузовик переставляется ближе по дороге
    ["groundMax",     1500],          // с от выезда: всё ещё не доехал — ставится у базы (груз не теряется)
    ["groundSpeedEta", 8],            // м/с: средняя скорость для оценки времени в пути
    ["homeDist",      150],           // м: вернувшийся к точке выезда грузовик убирается
    ["groundDelete",  900],           // с после разгрузки: грузовик убирается в любом случае
    ["trucks", createHashMapFromArray [
        ["WEST", ["B_Truck_01_ammo_F", "CUP_B_MTVR_Ammo_USMC", "rhsusf_M977A4_AMMO_usarmy_wd", "B_T_Truck_01_ammo_F", "B_Truck_01_transport_F", "C_Van_01_box_F"]],
        ["EAST", ["O_Truck_03_ammo_F", "O_Truck_02_Ammo_F", "CUP_O_Ural_Reammo_RU", "rhs_gaz66_ammo_msv", "O_T_Truck_03_ammo_ghex_F", "O_Truck_02_transport_F", "C_Van_01_box_F"]],
        ["GUER", ["I_Truck_02_ammo_F", "I_E_Truck_02_Ammo_F", "I_Truck_02_transport_F", "C_Van_01_box_F"]]
    ]],
    ["landShield",    true],         // на выравнивании и пробеге (ниже 60 м, до стоянки) самолёт не получает урон:
                                     // техника на полосе и ошибки ИИ не должны срывать рейс; на стоянке он уязвим
    // классы самолётов: первый существующий (NF_fnc_firstClass)
    ["planes", createHashMapFromArray [
        ["WEST", ["CUP_B_C130J_Cargo_GB", "CUP_B_C130J_GB", "CUP_B_C130J_Cargo_USMC", "CUP_B_C130J_USMC", "RHS_C130J", "B_T_VTOL_01_vehicle_F"]],
        ["EAST", ["Flex_CUP_IAF_C130J_Cargo", "CUP_O_C130J_Cargo_TKA", "CUP_O_C130J_TKA", "pook_IL76_RU", "pook_IL76_CIV", "O_T_VTOL_02_vehicle_dynamicLoadout_F"]]
    ]],
    // слова, по которым заявка относится к пулам БК, а не к пулам лимитов
    ["ammoWords", ["бк", "боекомплект", "боеприпас", "снаряд", "патрон", "ammo", "munition"]],
    // вольные названия → ключ пула: [ключ, [подстроки]]; порядок важен (первое совпадение). Строка заявки приводится
    // к строчным буквам, «ё» → «е».
    ["aliases", [
        ["static", ["стац", "static", "пво", "про ", "зрк", "зенит", "sam", "air def", "anti-air", "antiair"]],
        ["mlrs",   ["рсзо", "mlrs", "ракет", "rocket", "missile", "пусков", "launcher"]],
        ["arty",   ["арт", "arty", "artil", "гауб", "сау", "миномет", "howitz", "mortar"]],
        ["heavy",  ["тяж", "heavy", "танк", "tank", "mbt"]],
        ["light",  ["легк", "light", "бтр", "бмп", "apc", "ifv", "бронемаш", "колес", "wheeled"]],
        ["man",    ["пехот", "жив", "infantry", "личн", "солдат", "бойц", "люд", "troop", "soldier", "personnel", "man", "men"]],
        ["eng",    ["инж", "eng", "грузов", "logist", "truck", "снабж", "ремонт"]],
        ["air",    ["авиа", "avia", "air", "самол", "вертол", "plane", "heli", "jet", "бпла", "uav", "дрон", "drone"]],
        ["heavy",  ["брон", "armor", "armour", "бт"]]
    ]],
    ["ammoAliases", [
        ["a_ad",     ["пво", "зрк", "зенит", "противовозд", "противоракет", "air def", "air_def", "anti-air", "antiair", "sam"]],
        ["a_arty",   ["арт", "arty", "artil", "рсзо", "mlrs", "гауб", "сау", "миномет", "howitz", "mortar", "ракет", "rocket", "missile", "снаряд"]],
        ["a_air",    ["авиа", "avia", "air", "самол", "вертол", "plane", "heli", "jet", "бпла", "uav", "дрон", "drone"]],
        ["a_ground", ["назем", "ground", "танк", "tank", "брон", "armor", "armour", "бт", "бмп", "техник", "land", "vehicle", "пехот", "infantry", "патрон"]],
        ["a_ad",     ["про", "ad"]]
    ]]
];

// ---------------------------------------------------------------- состояние
// NF_supply: сторона → hashmap: queue — [[gen, ключ пула], ...]; count — сколько рейсов уже было; flight — hashmap текущего
// рейса (ключа нет — рейса нет): key, gen, n, t0, state, plane, grp, airport (ID или -1), tState, tPark, marker.
if (isNil "NF_supply") then {
    NF_supply = createHashMap;
    { NF_supply set [_x, createHashMapFromArray [["queue", []], ["count", 0]]] } forEach (NF_mcfg get "sides");
};
if (isNil "NF_supplyLeaving") then { NF_supplyLeaving = [] };      // улетающие самолёты: [самолёт, когда убрать, позиция базы]

// ---------------------------------------------------------------- аэродромы карты
// расстояние от точки до отрезка (всё в плоскости)
NF_fnc_supplySegDist = {
    params ["_p", "_a", "_b"];
    private _abx = (_b select 0) - (_a select 0);
    private _aby = (_b select 1) - (_a select 1);
    private _l2 = _abx * _abx + _aby * _aby;
    private _t = 0;
    if (_l2 > 0) then {
        _t = ((((_p select 0) - (_a select 0)) * _abx + ((_p select 1) - (_a select 1)) * _aby) / _l2) max 0;
        _t = _t min 1;
    };
    [(_a select 0) + _abx * _t, (_a select 1) + _aby * _t] distance2D _p
};

// аэродромы из конфига карты: [ID, [x,y] точки посадки, [dx,dy] направление пробега, длина полосы, рулёжка [[x,y],...], стоянка [x,y] или []]
// ID 0 — основной (ilsPosition мира), 1, 2, … — классы SecondaryAirports по порядку (те же ID принимает landAt)
NF_fnc_supplyScanAirports = {
    private _out = [];
    private _w = configFile >> "CfgWorlds" >> worldName;
    private _read = {
        params ["_cfg", "_id"];
        private _p = getArray (_cfg >> "ilsPosition");
        if (count _p < 2) exitWith {};
        if !((_p select 0) isEqualType 0 && {(_p select 1) isEqualType 0}) exitWith {};
        if ((_p select 0) == 0 && {(_p select 1) == 0}) exitWith {};
        // ilsDirection смотрит от точки посадки навстречу заходящему самолёту; пробег — в обратную сторону
        private _d = getArray (_cfg >> "ilsDirection");
        private _dir = [0, 1];
        if (count _d >= 3 && {(_d select 0) isEqualType 0} && {(_d select 2) isEqualType 0}) then {
            private _len2 = sqrt (((_d select 0) ^ 2) + ((_d select 2) ^ 2));
            if (_len2 > 0) then { _dir = [-(_d select 0) / _len2, -(_d select 2) / _len2] };
        };
        private _taxi = [];
        {
            private _a = (getArray (_cfg >> _x)) select { _x isEqualType 0 };
            for "_i" from 0 to ((count _a) - 2) step 2 do { _taxi pushBack [_a select _i, _a select (_i + 1)] };
        } forEach ["ilsTaxiOff", "ilsTaxiIn"];
        // длина полосы — по самой дальней точке рулёжки вдоль оси (не короче 1200 м)
        private _len = 1200;
        {
            private _t = ((_x select 0) - (_p select 0)) * (_dir select 0) + ((_x select 1) - (_p select 1)) * (_dir select 1);
            if (_t + 150 > _len) then { _len = _t + 150 };
        } forEach _taxi;
        // стоянка — конец схода с полосы (туда ИИ сам ставит самолёт после посадки)
        private _off = (getArray (_cfg >> "ilsTaxiOff")) select { _x isEqualType 0 };
        private _park = [];
        if (count _off >= 2) then { _park = [_off select ((count _off) - 2), _off select ((count _off) - 1)] };
        _out pushBack [_id, [_p select 0, _p select 1], _dir, _len, _taxi, _park];
    };
    [_w, 0] call _read;
    { [_x, _forEachIndex + 1] call _read } forEach ("true" configClasses (_w >> "SecondaryAirports"));
    // страховка по таблице SX_airports карты australia, если аэродром не прочитался из конфига
    if (!isNil "SX_airports") then {
        {
            _x params ["_aid", "", "_apos"];
            if ((_out findIf { (_x select 0) == _aid }) < 0 && {count _apos >= 2}) then {
                _out pushBack [_aid, [_apos select 0, _apos select 1], [0, 1], 1500, [], []];
            };
        } forEach SX_airports;
    };
    _out
};

// [позиция, запас м] → точка на ВПП или рулёжке любого аэродрома карты? (используют и склады БК: не строить на полосе)
NF_fnc_onRunway = {
    params ["_p", ["_m", 60]];
    private _hit = false;
    {
        _x params ["", "_a", "_dir", "_len", "_taxi"];
        private _a0 = [(_a select 0) - (_dir select 0) * 150, (_a select 1) - (_dir select 1) * 150];
        private _b0 = [(_a select 0) + (_dir select 0) * _len, (_a select 1) + (_dir select 1) * _len];
        if (([_p, _a0, _b0] call NF_fnc_supplySegDist) < _m) then { _hit = true };
        if (!_hit) then {
            for "_i" from 0 to ((count _taxi) - 2) do {
                if (([_p, _taxi select _i, _taxi select (_i + 1)] call NF_fnc_supplySegDist) < (_m * 0.6)) exitWith { _hit = true };
            };
        };
        if (_hit) exitWith {};
    } forEach (missionNamespace getVariable ["NF_supplyAirports", []]);
    _hit
};

// сторона → запись ближайшего к её базе аэродрома (не дальше airportMax) или []
NF_fnc_supplyAirportOf = {
    private _base = _this call NF_fnc_basePos;
    private _best = [];
    private _bd = NF_supply_cfg get "airportMax";
    {
        private _d = (_x select 1) distance2D _base;
        if (_d <= _bd) then { _bd = _d; _best = _x };
    } forEach NF_supplyAirports;
    _best
};

NF_supplyAirports = call NF_fnc_supplyScanAirports;

// ---------------------------------------------------------------- разбор заявки
// строка → строчные буквы (в том числе кириллица), «ё» → «е»
NF_fnc_supplyNorm = {
    private _a = (toArray _this) apply {
        private _c = _x;
        if (_c >= 1040 && {_c <= 1071}) then { _c = _c + 32 };
        if (_c == 1025 || {_c == 1105}) then { _c = 1077 };
        _c
    };
    toLower (toString _a)
};

// вольное название пула → ключ пула или ""
NF_fnc_supplyKey = {
    params [["_raw", "", [""]]];
    private _n = _raw call NF_fnc_supplyNorm;
    private _all = (NF_econ get "limitPools") + (NF_econ get "ammoPools");
    // точный ключ среди слов заявки
    private _tok = _n splitString " ,.;:()[]/""'";
    private _i = _tok findIf { _x in _all };
    if (_i >= 0) exitWith { _tok select _i };
    private _isAmmo = ((NF_supply_cfg get "ammoWords") findIf { (_n find _x) >= 0 }) >= 0;
    private _table = NF_supply_cfg get (["aliases", "ammoAliases"] select _isAmmo);
    private _j = _table findIf {
        private _words = _x select 1;
        (_words findIf { (_n find _x) >= 0 }) >= 0
    };
    if (_j < 0) then { "" } else { (_table select _j) select 0 }
};

// id генерала или "WEST"/"EAST" → сторона ("" — неизвестно)
NF_fnc_supplySideOf = {
    private _g = _this;
    if (_g in (NF_mcfg get "sides")) exitWith { _g };
    if (isNil "A3W_gens") exitWith { "" };
    if !(_g in A3W_gens) exitWith { "" };
    (A3W_gens get _g) getOrDefault ["sideStr", ""]
};

// текущее значение пула стороны (0, если экономика не загружена)
NF_fnc_supplyPool = {
    params ["_side", "_key"];
    if (isNil "NF_fnc_poolGet") exitWith { 0 };
    private _v = [_side, _key] call NF_fnc_poolGet;
    if (isNil "_v") then { 0 } else { _v }
};

// [gen, poolKey] → ["ok"|"error", текст]. Вызывается из приказов (unscheduled): только проверка и постановка в очередь.
NF_fnc_supplyRequest = {
    params [["_gen", "", [""]], ["_poolKey", "", [""]]];
    private _side = _gen call NF_fnc_supplySideOf;
    if (_side == "" || {!(_side in NF_supply)}) exitWith { ["error", "supply: неизвестный генерал или сторона (война не запущена?)"] };
    private _all = (NF_econ get "limitPools") + (NF_econ get "ammoPools");
    private _key = [_poolKey] call NF_fnc_supplyKey;
    if (_key == "") exitWith {
        ["error", format ["supply: класс «%1» не распознан. Допустимые: %2", _poolKey, _all joinString ", "]]
    };
    private _names = NF_econ get "names";
    private _name = _names getOrDefault [_key, _key];
    private _s = NF_supply get _side;
    private _q = _s get "queue";
    private _busy = "flight" in _s;
    private _dupFlight = false;
    if (_busy) then {
        private _f = _s get "flight";
        _dupFlight = ((_f get "key") == _key) && {(_f get "state") in ["inbound", "landing", "unloading"]};
    };
    if (_dupFlight) exitWith {
        ["error", format ["supply: рейс №%1 уже везёт «%2» — повторная заявка не нужна, дождитесь начисления", (_s get "flight") get "n", _name]]
    };
    if ((_q findIf { (_x select 1) == _key }) >= 0) exitWith {
        ["error", format ["supply: «%1» уже в очереди снабжения — повтор не принят", _name]]
    };
    private _qMax = NF_econ get "supplyQueue";
    if (count _q >= _qMax) exitWith {
        ["error", format ["supply: очередь снабжения полна (%1): %2 — дождитесь рейсов", _qMax, (_q apply { _x select 1 }) joinString ", "]]
    };
    private _max = (NF_econ get "max") getOrDefault [_key, 1e9];
    private _cur = [_side, _key] call NF_fnc_supplyPool;
    if (_cur >= _max) exitWith {
        ["error", format ["supply: пул «%1» полон (%2 из %3) — рейс не нужен", _name, round _cur, _max]]
    };
    _q pushBack [_gen, _key];
    private _ahead = (count _q) - 1 + ([0, 1] select _busy);
    private _eta = NF_supply_cfg get "etaMin";
    private _add = round (((NF_econ get "delivery") getOrDefault [_key, 0]) * ((missionNamespace getVariable ["NF_econIncome", createHashMap]) getOrDefault [_side, 1]));
    ["SUPPLY", format ["%1: заявка %2 на «%3» (%4), впереди %5", _side, _gen, _name, _key, _ahead]] call NF_fnc_log;
    if (_ahead == 0) exitWith {
        ["ok", format ["supply: заявка принята, рейс №%1 (%2, +%3 очков), ожидаемое время ~%4 мин", (_s get "count") + 1, _name, _add, _eta]]
    };
    ["ok", format ["supply: заявка на «%1» в очереди, перед вами %2; ожидаемое время ~%3 мин", _name, _ahead, _eta * (_ahead + 1)]]
};

// ---------------------------------------------------------------- вспомогательное для рейса
// одна путевая точка группе (выполняется у владельца группы), прежние снимаются ([] — только снять)
NF_fnc_supplyWpLocal = {
    params [["_g", grpNull, [grpNull]], ["_p", [], [[]]]];
    if (isNull _g || {!local _g}) exitWith {};
    for "_i" from ((count waypoints _g) - 1) to 0 step -1 do { deleteWaypoint [_g, _i] };
    if (_p isEqualTo []) exitWith {};
    private _w = _g addWaypoint [[_p select 0, _p select 1, 0], 0];
    _w setWaypointType "MOVE";
    _w setWaypointBehaviour "CARELESS";
    _w setWaypointCombatMode "BLUE";
    _g setCurrentWaypoint _w;
};
NF_fnc_supplyWp = {
    params [["_g", grpNull, [grpNull]], ["_p", [], [[]]]];
    if (isNull _g) exitWith {};
    if (!isNil "SX_fnc_ownerDo") then {
        [_g, "NF_fnc_supplyWpLocal", [_g, _p]] call SX_fnc_ownerDo;
    } else {
        [_g, _p] call NF_fnc_supplyWpLocal;
    };
};

// сторона → направление «в свой тыл»: WEST приходит с запада/с моря (265°), EAST — с востока (90°)
NF_fnc_supplyRearDir = {
    private _s = toUpper _this;
    if (_s == "WEST") exitWith { 265 };
    if (_s == "EAST") exitWith { 90 };
    private _base = _s call NF_fnc_basePos;
    private _enemy = (_s call NF_fnc_enemyOf) call NF_fnc_basePos;
    _enemy getDir _base
};

// убрать самолёт вместе с экипажем
NF_fnc_supplyRemove = {
    private _plane = _this;
    if (isNull _plane) exitWith {};
    private _grp = _plane getVariable ["NF_supplyGrp", grpNull];
    { _plane deleteVehicleCrew _x } forEach (crew _plane);
    deleteVehicle _plane;
    // экипаж, оказавшийся снаружи (вышел из самолёта), тоже убирается
    if (!isNull _grp) then { { deleteVehicle _x } forEach (units _grp) };
};

// маркер разгрузки: [сторона, рейс] — создать или обновить подпись
NF_fnc_supplyMark = {
    params ["_side", "_f"];
    private _plane = _f get "plane";
    if (isNull _plane) exitWith {};
    private _mk = _f get "marker";
    if (_mk == "") then {
        _mk = format ["nf_supply_%1_%2", _side, _f get "n"];
        createMarker [_mk, getPosATL _plane];
        _mk setMarkerType (_f getOrDefault ["mtype", ["o_plane", "b_plane"] select (_side == "WEST")]);
        _mk setMarkerColor (["ColorEAST", "ColorWEST"] select (_side == "WEST"));
        _mk setMarkerSize [0.8, 0.8];
        _f set ["marker", _mk];
    };
    private _left = ((NF_econ get "unloadTime") - (time - (_f get "tPark"))) max 0;
    _mk setMarkerPos (getPosATL _plane);
    _mk setMarkerText format ["Снабжение: %1, осталось %2 мин", (NF_econ get "names") getOrDefault [_f get "key", _f get "key"], ceil (_left / 60)];
    _f set ["tMark", time];
};

// ---------------------------------------------------------------- этапы рейса
// рейс потерян: [сторона, рейс, как («сбит» | «уничтожен на аэродроме»)]
NF_fnc_supplyLost = {
    params ["_side", "_f", "_how"];
    private _name = (NF_econ get "names") getOrDefault [_f get "key", _f get "key"];
    private _noun = _f getOrDefault ["noun", "самолёт"];   // «самолёт» | «грузовик» (наземное снабжение)
    private _txt = format ["Снабжение: %4 рейса №%1 с грузом «%2» %3 — очки не получены, заявку нужно подать заново", _f get "n", _name, _how, _noun];
    [_side, _txt] call NF_fnc_eventSide;
    if (_how in ["сбит","уничтожен на аэродроме","уничтожен в пути","уничтожен на разгрузке"]) then {
        [_side call NF_fnc_enemyOf, format ["Уничтожен %2 снабжения противника (вёз «%1»)", _name, _noun]] call NF_fnc_eventSide;
    };
    if (_side == "WEST") then { ["Снабжение", format ["Наш %3 снабжения (%1) %2. Очки не получены.", _name, _how, _noun]] call NF_fnc_notify }
    else { ["Снабжение противника", format ["%3 снабжения противника (%1) %2.", _name, _how, ["Самолёт", "Грузовик"] select (_noun == "грузовик")]] call NF_fnc_notify };
    ["SUPPLY", format ["%1: рейс №%2 (%3) потерян — %4", _side, _f get "n", _f get "key", _how]] call NF_fnc_log;
    private _mk = _f get "marker";
    if (_mk != "") then { deleteMarker _mk };
    // уцелевший экипаж сбитого самолёта через минуту убирается (в армии генералов он не числится)
    private _grp = _f get "grp";
    if (!isNull _grp) then {
        [_grp] spawn {
            params ["_g"];
            sleep 60;
            if (!isNull _g) then { { deleteVehicle _x } forEach (units _g) };
        };
    };
    (NF_supply get _side) deleteAt "flight";
};

// Самолёт должен стоять у базы или у точки аэродрома, назначенной картой.
NF_fnc_supplyOnApron = {
    params ["_side","_plane"];
    if (isNull _plane || {!alive _plane} || {!isTouchingGround _plane} || {abs (speed _plane) >= 5}) exitWith {false};
    private _base = _side call NF_fnc_basePos;
    // весь аэродром базы: после пробега борт может встать у дальнего торца полосы (до ~1,5 км от точки посадки и от базы)
    private _r = NF_supply_cfg getOrDefault ["apronRadius", 1800];
    if (_plane distance2D _base <= _r) exitWith {true};
    private _ap = _side call NF_fnc_supplyAirportOf;
    _ap isNotEqualTo [] && {_plane distance2D (_ap select 1) < _r}
};

// Запасная посадка у базы (если у базы нет ВПП или пилот ИИ не сумел сесть вовремя):
// борт ставится на сухое ровное место вне полосы у базы и встаёт на обычную разгрузку — груз не пропадает.
NF_fnc_supplyForceLand = {
    params ["_side", "_f", ["_why", ""]];
    private _plane = _f get "plane";
    if (isNull _plane || {!alive _plane}) exitWith { [_side, _f, "сбит"] call NF_fnc_supplyLost };
    private _base = _side call NF_fnc_basePos;
    private _was = getPosATL _plane;
    ["SUPPLY", format ["%1: рейс №%2 — запасная посадка (%3): был в [%4,%5], высота %6 м, скорость %7 км/ч, на земле %8, до базы %9 м",
        _side, _f get "n", _why, round (_was select 0), round (_was select 1), round (_was select 2), round (speed _plane), isTouchingGround _plane, round (_plane distance2D _base)]] call NF_fnc_log;
    private _p = [];
    if (!isNil "SX_fnc_landPos") then {
        for "_i" from 0 to 7 do {
            private _cand = _base getPos [120 + _i * 60, _i * 45];
            private _lp = [_cand, 220, 18, 0.14] call SX_fnc_landPos;
            if (_lp isNotEqualTo [] && {!([_lp, 45] call NF_fnc_onRunway)}) exitWith { _p = _lp };
        };
        if (_p isEqualTo []) then { _p = [_base, 600, 14, 0.2] call SX_fnc_landPos };
    };
    if (_p isEqualTo []) then {
        _p = [_base, 40, 500, 18, 0, 0.15, 0, [], [_base, _base]] call BIS_fnc_findSafePos;
    };
    if (count _p < 2 || {surfaceIsWater [_p select 0, _p select 1]}) then { _p = _base };
    [_f get "grp", []] call NF_fnc_supplyWp;
    [_plane, "allowDamage", false] call NF_fnc_netCall;
    [_plane, "setVelocity", [0, 0, 0]] call NF_fnc_netCall;
    [_plane, "action", ["LandGear", _plane]] call NF_fnc_netCall;
    [_plane, "setPosATL", [_p select 0, _p select 1, 0.5]] call NF_fnc_netCall;
    [_plane, "setVectorUp", (surfaceNormal _p)] call NF_fnc_netCall;
    [_plane, "setVelocity", [0, 0, 0]] call NF_fnc_netCall;
    [_plane, "engineOn", false] call NF_fnc_netCall;
    [_plane] spawn { params ["_pl"]; sleep 6; if (!isNull _pl) then { [_pl, "setVelocity", [0, 0, 0]] call NF_fnc_netCall; [_pl, "allowDamage", true] call NF_fnc_netCall } };
    _f set ["shield", false];
    _f set ["forced", true];
    [_side, _f] call NF_fnc_supplyPark;
};
NF_fnc_supplyPark = {
    params ["_side", "_f"];
    private _plane = _f get "plane";
    private _drv = driver _plane;
    // после запасной посадки урон включит сама NF_fnc_supplyForceLand через 6 с (борт ещё оседает на грунт)
    if !(_f getOrDefault ["forced", false]) then { [_plane, "allowDamage", true] call NF_fnc_netCall };
    // стоянка: двигатель выключен, бак пуст (ИИ не уедет и не взлетит), экипаж на борту
    [_plane, "engineOn", false] call NF_fnc_netCall;
    [_plane, "setFuel", 0] call NF_fnc_netCall;
    _plane allowCrewInImmobile true;
    if (!isNull _drv) then { [_drv, "disableAI", "MOVE"] call NF_fnc_netCall };
    _plane setVariable ["NF_supplyUnloading", true, true];
    _f set ["state", "unloading"];
    _f set ["tPark", time];
    _f set ["tState", time];
    [_side, _f] call NF_fnc_supplyMark;
    private _name = (NF_econ get "names") getOrDefault [_f get "key", _f get "key"];
    private _pp = getPosATL _plane;
    private _where = if (!isNil "SX_fnc_placeText") then { [_pp] call SX_fnc_placeText } else { _pp call NF_fnc_placeName };
    private _min = ceil ((NF_econ get "unloadTime") / 60);
    [_side, format ["Снабжение: рейс №%1 («%2») сел (%3), разгрузка %4 мин — до её конца самолёт уязвим", _f get "n", _name, _where, _min]] call NF_fnc_eventSide;
    if (_side == "WEST") then { ["Снабжение", format ["Самолёт снабжения (%1) сел (%2). Разгрузка %3 мин.", _name, _where, _min]] call NF_fnc_notify };
    ["SUPPLY", format ["%1: рейс №%2 (%3) на стоянке [%4,%5] (%6), разгрузка %7 с", _side, _f get "n", _f get "key", round (_pp select 0), round (_pp select 1), _where, NF_econ get "unloadTime"]] call NF_fnc_log;
};

// груз физически доставлен: начислить очки в пул, сообщить стороне, снять маркер разгрузки (самолёт и грузовик)
NF_fnc_supplyCredit = {
    params ["_side", "_f"];
    private _key = _f get "key";
    private _name = (NF_econ get "names") getOrDefault [_key, _key];
    private _amt = round (((NF_econ get "delivery") getOrDefault [_key, 0]) * ((missionNamespace getVariable ["NF_econIncome", createHashMap]) getOrDefault [_side, 1]));
    private _new = -1;
    if (!isNil "NF_fnc_poolAdd") then {
        private _r = [_side, _key, _amt, "рейс снабжения"] call NF_fnc_poolAdd;
        if (!isNil "_r") then { _new = _r };
    };
    private _now = if (_new < 0) then { "?" } else { str (round _new) };
    private _txt = format ["Снабжение: рейс №%1 разгружен — +%2 в пул «%3» (%4), теперь %5", _f get "n", _amt, _name, _key, _now];
    [_side, _txt] call NF_fnc_eventSide;
    if (_side == "WEST") then { ["Снабжение", format ["Рейс №%1 разгружен: +%2 — %3.", _f get "n", _amt, _name]] call NF_fnc_notify };
    ["SUPPLY", format ["%1: рейс №%2 доставил %3 в %4 (теперь %5)", _side, _f get "n", _amt, _key, _now]] call NF_fnc_log;
    private _mk = _f get "marker";
    if (_mk != "") then { deleteMarker _mk; _f set ["marker", ""] };
};

// разгрузка окончена: начислить очки и отправить самолёт обратно
NF_fnc_supplyDeliver = {
    params ["_side", "_f"];
    if ((_f get "state") != "unloading" || {time - (_f get "tPark") < (NF_econ get "unloadTime")} ||
        {!([_side, _f get "plane"] call NF_fnc_supplyOnApron)}) exitWith {};
    _f set ["state","outbound"];
    [_side, _f] call NF_fnc_supplyCredit;
    private _plane = _f get "plane";
    if (isNull _plane || {!alive _plane}) exitWith { (NF_supply get _side) deleteAt "flight" };
    // вылет: заправка, двигатель, точка в тылу
    _plane setVariable ["NF_supplyUnloading", false, true];
    [_plane, "setFuel", 1] call NF_fnc_netCall;
    private _drv = driver _plane;
    if (!isNull _drv) then { [_drv, "enableAI", "MOVE"] call NF_fnc_netCall };
    [_plane, "engineOn", true] call NF_fnc_netCall;
    private _base = _side call NF_fnc_basePos;
    private _out = _base getPos [NF_supply_cfg get "leaveDist", _side call NF_fnc_supplyRearDir];
    [_f get "grp", _out] call NF_fnc_supplyWp;
    [_plane, "flyInHeight", (NF_supply_cfg get "leaveAlt")] call NF_fnc_netCall;
    _f set ["state", "outbound"];
    _f set ["tState", time];
};

// ---------------------------------------------------------------- снабжение по земле (грузовик)
// сторона → "air" | "ground". Параметр лобби SX_supply: 0 авто, 1 самолёт, 2 грузовик.
NF_fnc_supplyMode = {
    private _side = _this;
    private _p = if (!isNil "SX_fnc_param") then { ["SX_supply", 0] call SX_fnc_param } else { 0 };
    if (_p == 2) exitWith { "ground" };
    if ([(NF_supply_cfg get "planes") getOrDefault [_side, []]] call NF_fnc_firstClass == "") exitWith { "ground" };
    if (_p == 1) exitWith { "air" };
    // авто: самолёт только на большой карте и только если у базы есть аэродром
    if (worldSize < (NF_supply_cfg get "airMinWorld")) exitWith { "ground" };
    if ((_side call NF_fnc_supplyAirportOf) isEqualTo []) exitWith { "ground" };
    "air"
};

// сторона → [точка выезда у края карты за базой (на дороге, если есть), направление на базу]
NF_fnc_supplyEdgePoint = {
    private _side = _this;
    private _base = _side call NF_fnc_basePos;
    private _enemy = _side call NF_fnc_enemyOf;
    private _m = NF_supply_cfg get "edgeMargin";
    private _ws = worldSize;
    private _in = { params ["_p"]; (_p select 0) > _m && {(_p select 1) > _m} && {(_p select 0) < _ws - _m} && {(_p select 1) < _ws - _m} };
    private _rear = _side call NF_fnc_supplyRearDir;
    private _best = [];
    {
        private _dir = _rear + _x;
        // идём от базы в тыл шагами по 200 м до края карты; последняя сухая точка — кандидат
        private _last = [];
        for "_d" from 200 to (_ws * 1.5) step 200 do {
            private _p = _base getPos [_d, _dir];
            if !([_p] call _in) exitWith {};
            if (!surfaceIsWater _p) then { _last = _p };
        };
        if (_last isNotEqualTo [] && {isNil "NF_fnc_ownerAt" || {(_last call NF_fnc_ownerAt) != _enemy}}) exitWith { _best = _last };
    } forEach [0, 25, -25, 50, -50, 80, -80, 110, -110];
    if (_best isEqualTo []) then { _best = _base getPos [400, _rear] };
    // ближайшая дорога: грузовик выезжает на трассу, а не из кустов
    private _roads = _best nearRoads (NF_supply_cfg get "roadSearch");
    if (_roads isNotEqualTo []) then {
        _roads = [_roads, [], { _x distance2D _best }, "ASCEND"] call BIS_fnc_sortBy;
        _best = getPosATL (_roads select 0);
    };
    [[_best select 0, _best select 1, 0], _best getDir _base]
};

// новый наземный рейс: [сторона, рейс]. Состояния: inbound (едет) → unloading (стоит у базы) → outbound (уехал, слот свободен).
NF_fnc_supplyLaunchGround = {
    params ["_side", "_f"];
    _f set ["mode", "ground"];
    _f set ["noun", "грузовик"];
    _f set ["mtype", ["o_support", "b_support"] select (_side == "WEST")];
    private _name = (NF_econ get "names") getOrDefault [_f get "key", _f get "key"];
    private _cls = [(NF_supply_cfg get "trucks") getOrDefault [_side, []]] call NF_fnc_firstClass;
    if (_cls == "") exitWith { [_side, _f, "отменён: отсутствует класс грузовика"] call NF_fnc_supplyLost };
    (_side call NF_fnc_supplyEdgePoint) params ["_pos", "_dir"];
    private _truck = createVehicle [_cls, _pos, [], 0, "NONE"];
    if (isNull _truck) exitWith { [_side, _f, "отменён: грузовик не создан"] call NF_fnc_supplyLost };
    [_truck, "setDir", _dir] call NF_fnc_netCall;
    private _grp = createGroup [_side call NF_fnc_sideObj, true];
    if (!isNil "SX_fnc_noHC") then { [_grp] call SX_fnc_noHC };
    createVehicleCrew _truck;
    private _crew = crew _truck;
    if (_crew isEqualTo [] && {!isNull _grp}) then {
        private _dc = [[["O_Soldier_F", "O_crew_F"], ["B_Soldier_F", "B_crew_F"]] select (_side == "WEST")] call NF_fnc_firstClass;
        if (_dc != "") then {
            private _u = [_grp, [_dc, _pos, [], 0, "NONE"]] call NF_fnc_utilCreateMan;
            if (!isNull _u) then { [_u, "moveInDriver", _truck] call NF_fnc_netCall };
        };
        _crew = crew _truck;
    };
    if (_crew isEqualTo [] || {isNull _grp}) exitWith {
        _truck call NF_fnc_supplyRemove;
        if (!isNull _grp) then { deleteGroup _grp };
        [_side, _f, "отменён: водитель недоступен"] call NF_fnc_supplyLost;
    };
    private _old = group (_crew select 0);
    [_crew, "joinSilent", _grp] call NF_fnc_netCall;
    if (!isNull _old && {!(_old isEqualTo _grp)} && {(units _old) isEqualTo []}) then { deleteGroup _old };
    _grp deleteGroupWhenEmpty true;
    [_grp, "setBehaviour", "CARELESS"] call NF_fnc_netCall;
    [_grp, "setCombatMode", "BLUE"] call NF_fnc_netCall;
    [_grp, "setSpeedMode", "FULL"] call NF_fnc_netCall;
    _grp setVariable ["lambs_danger_disableGroupAI", true, true];
    {
        [_x, "allowFleeing", 0] call NF_fnc_netCall;
        [_x, "disableAI", "AUTOCOMBAT"] call NF_fnc_netCall;
        _x setVariable ["lambs_danger_disableAI", true, true];
    } forEach (units _grp);
    _truck setVariable ["NF_supplyPlane", _side, true];       // тот же признак, что у самолёта: «транспорт снабжения стороны»
    _truck setVariable ["NF_supplyGrp", _grp];
    _truck lock 2;
    private _base = _side call NF_fnc_basePos;
    [_grp, _base] call NF_fnc_supplyWp;
    _f set ["plane", _truck];
    _f set ["grp", _grp];
    _f set ["home", _pos];
    _f set ["bestD", _truck distance2D _base];
    _f set ["tProg", time];
    _f set ["state", "inbound"];
    private _min = ceil ((((_truck distance2D _base) / (NF_supply_cfg get "groundSpeedEta")) + (NF_econ get "unloadTime")) / 60);
    private _where = if (!isNil "SX_fnc_placeText") then { [_pos] call SX_fnc_placeText } else { _pos call NF_fnc_placeName };
    [_side, format ["Снабжение: грузовик рейса №%1 («%2») выехал от края карты (%3), у базы через ~%4 мин — прикройте дорогу", _f get "n", _name, _where, _min]] call NF_fnc_eventSide;
    if (_side == "WEST") then { ["Снабжение", format ["Грузовик снабжения (%1) выехал (%2), у базы через ~%3 мин.", _name, _where, _min]] call NF_fnc_notify };
    ["SUPPLY", format ["%1: рейс №%2 (%3) — грузовик %4 из [%5,%6], до базы %7 м", _side, _f get "n", _f get "key", _cls,
        round (_pos select 0), round (_pos select 1), round (_truck distance2D _base)]] call NF_fnc_log;
};

// грузовик у базы: стоп, разгрузка (уязвим)
NF_fnc_supplyParkGround = {
    params ["_side", "_f"];
    private _truck = _f get "plane";
    [_truck, "setVelocity", [0, 0, 0]] call NF_fnc_netCall;
    [_truck, "engineOn", false] call NF_fnc_netCall;
    private _drv = driver _truck;
    if (!isNull _drv) then { [_drv, "disableAI", "MOVE"] call NF_fnc_netCall };
    _f set ["state", "unloading"];
    _f set ["tPark", time];
    _f set ["tState", time];
    [_side, _f] call NF_fnc_supplyMark;
    private _name = (NF_econ get "names") getOrDefault [_f get "key", _f get "key"];
    private _min = ceil ((NF_econ get "unloadTime") / 60);
    [_side, format ["Снабжение: грузовик рейса №%1 («%2») у базы, разгрузка %3 мин — до её конца он уязвим", _f get "n", _name, _min]] call NF_fnc_eventSide;
    if (_side == "WEST") then { ["Снабжение", format ["Грузовик снабжения (%1) у базы. Разгрузка %2 мин.", _name, _min]] call NF_fnc_notify };
    ["SUPPLY", format ["%1: рейс №%2 (%3) — грузовик у базы, разгрузка %4 с", _side, _f get "n", _f get "key", NF_econ get "unloadTime"]] call NF_fnc_log;
};

// один шаг наземного рейса
NF_fnc_supplyTickGround = {
    params ["_side", "_f"];
    private _s = NF_supply get _side;
    private _truck = _f get "plane";
    private _base = _side call NF_fnc_basePos;
    private _cfg = NF_supply_cfg;
    switch (_f get "state") do {
        case "inbound": {
            if (isNull _truck || {!alive _truck}) exitWith { [_side, _f, "уничтожен в пути"] call NF_fnc_supplyLost };
            private _d = _truck distance2D _base;
            if (_d < (_cfg get "arriveDist") || {_d < 250 && {speed _truck < 1}}) exitWith { [_side, _f] call NF_fnc_supplyParkGround };
            // продвижение: каждые 50 м ближе — отметка; застрял — переставить ближе по дороге
            if (_d < (_f get "bestD") - 50) then { _f set ["bestD", _d]; _f set ["tProg", time] };
            private _age = time - (_f get "t0");
            if (_age > (_cfg get "groundMax")) exitWith {
                // страховка: груз не теряется — грузовик ставится у базы
                private _p = _base findEmptyPosition [20, 120, typeOf _truck];
                if (_p isEqualTo []) then { _p = _base getPos [40, random 360] };
                [_truck, "setPos", _p] call NF_fnc_netCall;
                ["SUPPLY", format ["%1: рейс №%2 — грузовик не доехал за %3 с, поставлен у базы", _side, _f get "n", round _age]] call NF_fnc_log;
                [_side, _f] call NF_fnc_supplyParkGround;
            };
            if (time - (_f get "tProg") > (_cfg get "stuckTime")) then {
                _f set ["tProg", time];
                private _ahead = _truck getPos [(400 min (_d - 150)) max 0, _truck getDir _base];
                private _roads = _ahead nearRoads 250;
                private _p = if (_roads isNotEqualTo []) then { getPosATL (([_roads, [], { _x distance2D _ahead }, "ASCEND"] call BIS_fnc_sortBy) select 0) } else { _ahead findEmptyPosition [0, 80, typeOf _truck] };
                if (_p isNotEqualTo []) then {
                    [_truck, "setPos", _p] call NF_fnc_netCall;
                    [_truck, "setDir", _p getDir _base] call NF_fnc_netCall;
                    ["SUPPLY", format ["%1: рейс №%2 — грузовик застрял (%3 м до базы), переставлен ближе", _side, _f get "n", round _d]] call NF_fnc_log;
                };
                [_f get "grp", _base] call NF_fnc_supplyWp;
            };
        };
        case "unloading": {
            if (isNull _truck || {!alive _truck}) exitWith { [_side, _f, "уничтожен на разгрузке"] call NF_fnc_supplyLost };
            if (isEngineOn _truck) then { [_truck, "engineOn", false] call NF_fnc_netCall };
            if (time - (_f get "tPark") < (NF_econ get "unloadTime")) exitWith {
                if (time - (_f get "tMark") >= (_cfg get "markerEvery")) then { [_side, _f] call NF_fnc_supplyMark };
            };
            [_side, _f] call NF_fnc_supplyCredit;
            // обратно к точке выезда; слот стороны сразу свободен, грузовик уберёт сторож NF_supplyLeaving
            private _drv = driver _truck;
            if (!isNull _drv) then { [_drv, "enableAI", "MOVE"] call NF_fnc_netCall };
            [_truck, "engineOn", true] call NF_fnc_netCall;
            [_f get "grp", _f get "home"] call NF_fnc_supplyWp;
            NF_supplyLeaving pushBack [_truck, time + (_cfg get "groundDelete"), _base, _f get "home"];
            _s deleteAt "flight";
            ["SUPPLY", format ["%1: рейс №%2 завершён — грузовик уезжает, слот свободен, в очереди %3", _side, _f get "n", count (_s get "queue")]] call NF_fnc_log;
        };
        default { _s deleteAt "flight" };
    };
};

// новый рейс: [сторона, gen, ключ пула]
NF_fnc_supplyLaunch = {
    params ["_side", "_gen", "_key"];
    private _s = NF_supply get _side;
    private _n = (_s get "count") + 1;
    _s set ["count", _n];
    private _name = (NF_econ get "names") getOrDefault [_key, _key];
    private _f = createHashMapFromArray [["key", _key], ["gen", _gen], ["n", _n], ["t0", time], ["tState", time], ["state", "inbound"],
        ["plane", objNull], ["grp", grpNull], ["airport", -1], ["landCmd", false], ["shield", false], ["still", 0], ["marker", ""], ["tMark", 0], ["tPark", 0]];
    _s set ["flight", _f];
    if ((_side call NF_fnc_supplyMode) == "ground") exitWith { [_side, _f] call NF_fnc_supplyLaunchGround };
    private _base = _side call NF_fnc_basePos;
    private _cls = [(NF_supply_cfg get "planes") getOrDefault [_side, []]] call NF_fnc_firstClass;
    if (_cls == "") exitWith {
        [_side,_f,"отменён: отсутствует класс транспорта"] call NF_fnc_supplyLost;
    };
    // точка появления: в тылу (WEST — с запада/с моря, EAST — с востока), в пределах карты и не над территорией врага
    private _rear = _side call NF_fnc_supplyRearDir;
    private _enemy = _side call NF_fnc_enemyOf;
    (NF_supply_cfg get "spawnDist") params ["_d0", "_d1"];
    private _dist = _d0 + random (_d1 - _d0);
    private _ws = worldSize max 40960;
    private _clamp = {
        params ["_pt"];
        [((_pt select 0) max 600) min (_ws - 600), ((_pt select 1) max 600) min (_ws - 600)]
    };
    private _pos = [_base getPos [_dist, _rear]] call _clamp;
    if (!isNil "NF_fnc_ownerAt") then {
        {
            private _c = [_base getPos [_dist, _rear + _x]] call _clamp;
            if ((surfaceIsWater _c) || {(_c call NF_fnc_ownerAt) != _enemy}) exitWith { _pos = _c };
        } forEach [0, 20, -20, 40, -40, 65, -65, 90, -90];
    };
    private _alt = NF_supply_cfg get "spawnAlt";
    private _spd = NF_supply_cfg get "speed";
    private _plane = createVehicle [_cls, [_pos select 0, _pos select 1, _alt], [], 0, "FLY"];
    if (isNull _plane) exitWith {
        [_side,_f,"отменён: транспорт не создан"] call NF_fnc_supplyLost;
    };
    [_plane, "setDir", (_pos getDir _base)] call NF_fnc_netCall;
    [_plane, "setPosASL", [_pos select 0, _pos select 1, ((getTerrainHeightASL _pos) max 0) + _alt]] call NF_fnc_netCall;
    [_plane, "setVelocityModelSpace", [0, _spd, 0]] call NF_fnc_netCall;
    // экипаж — в группу нужной стороны; группу оставляем на сервере (не отдаём HC)
    private _grp = createGroup [_side call NF_fnc_sideObj, true];
    if (!isNil "SX_fnc_noHC") then { [_grp] call SX_fnc_noHC };
    createVehicleCrew _plane;
    private _crew = crew _plane;
    if (_crew isEqualTo [] && {!isNull _grp}) then {
        private _pc = [[["O_Pilot_F", "O_helipilot_F"], ["B_Pilot_F", "B_Helipilot_F"]] select (_side == "WEST")] call NF_fnc_firstClass;
        if (_pc != "") then {
            private _u = [_grp, [_pc, [_pos select 0, _pos select 1, 0], [], 0, "NONE"]] call NF_fnc_utilCreateMan;
            if (!isNull _u) then { [_u, "moveInDriver", _plane] call NF_fnc_netCall };
        };
        _crew = crew _plane;
    };
    if (_crew isEqualTo [] || {isNull _grp}) exitWith {
        { deleteVehicle _x } forEach (units _grp);
        _plane call NF_fnc_supplyRemove;
        if (!isNull _grp) then {deleteGroup _grp};
        [_side,_f,"отменён: экипаж недоступен"] call NF_fnc_supplyLost;
    };
    private _old = group (_crew select 0);
    [_crew, "joinSilent", _grp] call NF_fnc_netCall;
    if (!isNull _old && {!(_old isEqualTo _grp)} && {(units _old) isEqualTo []}) then { deleteGroup _old };
    if (!isNil "SX_fnc_noHC") then { [_grp] call SX_fnc_noHC };
    _grp deleteGroupWhenEmpty true;
    [_grp, "setBehaviour", "CARELESS"] call NF_fnc_netCall;
    [_grp, "setCombatMode", "BLUE"] call NF_fnc_netCall;
    [_grp, "setSpeedMode", "NORMAL"] call NF_fnc_netCall;
    _grp setVariable ["lambs_danger_disableGroupAI", true, true];
    _grp setVariable ["NF_supplyPlane", _side, true];
    {
        [_x, "allowFleeing", 0] call NF_fnc_netCall;
        [_x, "setCaptive", false] call NF_fnc_netCall;
        [_x, "disableAI", "AUTOCOMBAT"] call NF_fnc_netCall;
        [_x, "disableAI", "AUTOTARGET"] call NF_fnc_netCall;
        _x setVariable ["lambs_danger_disableAI", true, true];
    } forEach (units _grp);
    [_plane, "setCaptive", false] call NF_fnc_netCall;
    [_plane, "engineOn", true] call NF_fnc_netCall;
    [_plane, "flyInHeight", _alt] call NF_fnc_netCall;
    [_plane, "setVelocityModelSpace", [0, _spd, 0]] call NF_fnc_netCall;
    _plane setVariable ["NF_supplyPlane", _side, true];
    _plane setVariable ["NF_supplyGrp", _grp];
    _plane lock 2;                                   // экипаж не выходит, игрок не садится
    // до приказа на посадку (через несколько секунд) — курс на базу
    [_grp, _base] call NF_fnc_supplyWp;
    private _ap = _side call NF_fnc_supplyAirportOf;
    _f set ["plane", _plane];
    _f set ["grp", _grp];
    _f set ["airport", if (_ap isEqualTo []) then { -1 } else { _ap select 0 }];
    _f set ["state", "inbound"];
    [_side, format ["Снабжение: рейс №%1 («%2») вылетел, прибытие через несколько минут — прикройте аэродром", _n, _name]] call NF_fnc_eventSide;
    ["SUPPLY", format ["%1: рейс №%2 (%3) вылетел — %4 из [%5,%6], до базы %7 м, аэродром %8", _side, _n, _key, _cls,
        round (_pos select 0), round (_pos select 1), round _dist, _f get "airport"]] call NF_fnc_log;
};

// один шаг рейса стороны (вызывается без прерываний)
NF_fnc_supplyTick = {
    private _side = _this;
    private _s = NF_supply get _side;
    if !("flight" in _s) exitWith {
        private _q = _s get "queue";
        if (_q isNotEqualTo []) then {
            private _r = _q deleteAt 0;
            [_side, _r select 0, _r select 1] call NF_fnc_supplyLaunch;
        };
    };
    private _f = _s get "flight";
    if ((_f getOrDefault ["mode", "air"]) == "ground") exitWith { [_side, _f] call NF_fnc_supplyTickGround };
    private _state = _f get "state";
    private _plane = _f get "plane";
    private _base = _side call NF_fnc_basePos;
    private _age = time - (_f get "t0");
    private _cfg = NF_supply_cfg;
    switch (_state) do {
        case "inbound";
        case "landing": {
            if (isNull _plane || {!alive _plane}) exitWith { [_side, _f, "сбит"] call NF_fnc_supplyLost };
            private _d = _plane distance2D _base;
            private _h = (getPosATL _plane) select 2;
            // При смене владельца борт получает приказ заново; после вылета его не повторяем.
            if ((!(_f get "landCmd") || {(_f getOrDefault ["landOwner", -1]) != owner _plane}) && {_age >= (_cfg get "landCmdDelay")}) then {
                _f set ["landCmd", true];
                _f set ["landOwner", owner _plane];
                private _ap = _f get "airport";
                if (_ap >= 0) then {
                    [_f get "grp", []] call NF_fnc_supplyWp;
                    [_plane, "landAt", _ap] call NF_fnc_netCall;
                    ["SUPPLY", format ["%1: рейс №%2 — приказ на посадку, аэродром %3, до базы %4 м", _side, _f get "n", _ap, round _d]] call NF_fnc_log;
                } else {
                    [_f get "grp", _base] call NF_fnc_supplyWp;
                    [_plane, "flyInHeight", 220] call NF_fnc_netCall;
                    ["SUPPLY", format ["%1: рейс №%2 — у базы нет ВПП, подлёт к базе (%3 м) для запасной посадки", _side, _f get "n", round _d]] call NF_fnc_log;
                };
            };
            // если у базы нет аэродрома (база генерала переехала в поле) — при подлёте на 1400 м сразу ставим борт у базы
            if ((_f get "airport") < 0 && {_f get "landCmd"} && {_d < 1400}) exitWith {
                [_side, _f, "у базы нет ВПП"] call NF_fnc_supplyForceLand;
            };
            if (_state == "inbound" && {_f get "landCmd"} && {_d < 3800} && {_h < 320}) then {
                _f set ["state", "landing"];
                _f set ["tState", time];
                ["SUPPLY", format ["%1: рейс №%2 заходит на посадку (%3 м до базы, высота %4 м)", _side, _f get "n", round _d, round _h]] call NF_fnc_log;
            };
            if ((_cfg get "landShield") && {(_f get "state") == "landing"} && {_h < 60} && {!(_f get "shield")}) then {
                _f set ["shield", true];
                [_plane, "allowDamage", false] call NF_fnc_netCall;
            };
            // ушёл на второй круг — защита снимается до следующего захода
            if ((_f get "shield") && {_h > 150}) then {
                _f set ["shield", false];
                [_plane, "allowDamage", true] call NF_fnc_netCall;
            };
            // сел и стоит два шага подряд — на разгрузку
            if ([_side,_plane] call NF_fnc_supplyOnApron) then { _f set ["still",(_f get "still")+1] } else { _f set ["still",0] };
            if ((_f get "still") >= 2) exitWith { [_side,_f] call NF_fnc_supplyPark };
            // телеметрия захода раз в 30 с — чтобы по журналу было видно, что делает пилот
            if (time - (_f getOrDefault ["tTele", 0]) >= 30) then {
                _f set ["tTele", time];
                ["SUPPLY", format ["%1: рейс №%2 %3: до базы %4 м, высота %5 м, скорость %6 км/ч, на земле %7", _side, _f get "n", _f get "state", round _d, round _h, round (speed _plane), isTouchingGround _plane]] call NF_fnc_log;
            };
            // сел и катится: ИИ рулит по полосе и стоянке бесконечно — через 30 с на земле тормозим там, где стоит
            if (isTouchingGround _plane && {_h < 5} && {_d < 3200}) then {
                if ((_f getOrDefault ["tGround", -1]) < 0) then { _f set ["tGround", time] };
            } else { _f set ["tGround", -1] };
            if ((_f getOrDefault ["tGround", -1]) >= 0 && {time - (_f get "tGround") > 30} && {abs (speed _plane) < 70}) exitWith {
                [_plane, "setVelocity", [0, 0, 0]] call NF_fnc_netCall;
                _f set ["forced", false];
                [_side, _f] call NF_fnc_supplyPark;
            };
            // не сел сам: заход длится дольше landMax либо весь рейс дольше forceLandAfter — запасная посадка у базы (груз не теряется)
            private _slow = (_f get "state") == "landing" && {time - (_f get "tState") > (_cfg getOrDefault ["landMax", 210])};
            if (_slow || {_age > (_cfg getOrDefault ["forceLandAfter", 420])}) exitWith {
                [_side, _f, ["рейс дольше нормы", "затянувшийся заход"] select _slow] call NF_fnc_supplyForceLand;
            };
            if (_age > (_cfg get "arrivalTimeout")) then {
                _plane call NF_fnc_supplyRemove;
                [_side,_f,"не смог сесть"] call NF_fnc_supplyLost;
            };
        };
        case "unloading": {
            if (isNull _plane || {!alive _plane}) exitWith { [_side, _f, "уничтожен на аэродроме"] call NF_fnc_supplyLost };
            if (isEngineOn _plane) then { [_plane, "engineOn", false] call NF_fnc_netCall };
            if (fuel _plane > 0) then { [_plane, "setFuel", 0] call NF_fnc_netCall };
            if !([_side,_plane] call NF_fnc_supplyOnApron) exitWith { _f set ["tPark",time] };
            private _left = (NF_econ get "unloadTime") - (time - (_f get "tPark"));
            if (_left <= 0) exitWith { [_side, _f] call NF_fnc_supplyDeliver };
            if (time - (_f get "tMark") >= (_cfg get "markerEvery")) then { [_side, _f] call NF_fnc_supplyMark };
        };
        case "outbound": {
            private _t = time - (_f get "tState");
            private _gone = isNull _plane || {!alive _plane};
            if (!_gone && {_t > (_cfg get "groundTimeout")} && {isTouchingGround _plane}) then {
                _plane call NF_fnc_supplyRemove;
                _gone = true;
                ["SUPPLY", format ["%1: рейс №%2 — самолёт не взлетел за %3 с, убран", _side, _f get "n", round _t]] call NF_fnc_log;
            };
            private _up = false;
            if (!_gone) then { _up = !(isTouchingGround _plane) && {((getPosATL _plane) select 2) > 40} };
            if (_gone || {_up}) then {
                // слот стороны свободен; улетающий самолёт уберёт сторож NF_supplyLeaving
                if (!_gone) then { NF_supplyLeaving pushBack [_plane, (_f get "tState") + (_cfg get "deleteTimeout"), _base] };
                _s deleteAt "flight";
                ["SUPPLY", format ["%1: рейс №%2 завершён (%3), слот свободен, в очереди %4", _side, _f get "n", ["самолёта нет", "самолёт взлетел"] select _up, count (_s get "queue")]] call NF_fnc_log;
            };
        };
        default { _s deleteAt "flight" };
    };
};

// улетающие самолёты: убрать по времени или за дальностью
NF_fnc_supplyLeavingTick = {
    private _keep = [];
    private _far = (NF_supply_cfg get "leaveDist") - 800;
    {
        _x params ["_plane", "_tDel", "_base", ["_home", []]];
        if (!isNull _plane && {alive _plane}) then {
            // самолёт — ушёл далеко от базы; грузовик — вернулся к точке выезда у края карты
            private _done = if (_home isEqualTo []) then { (_plane distance2D _base) > _far } else { (_plane distance2D _home) < (NF_supply_cfg get "homeDist") };
            if (time > _tDel || {_done}) then { _plane call NF_fnc_supplyRemove } else { _keep pushBack _x };
        };
    } forEach NF_supplyLeaving;
    NF_supplyLeaving = _keep;
};

// ---------------------------------------------------------------- тексты и доступ для других модулей
// сторона → текст для сводки (≤ 300 символов)
NF_fnc_supplyText = {
    private _side = _this;
    private _s = NF_supply getOrDefault [_side, createHashMap];
    private _names = NF_econ get "names";
    private _all = (NF_econ get "limitPools") + (NF_econ get "ammoPools");
    private _un = NF_econ get "unloadTime";
    private _txt = "";
    if ("flight" in _s) then {
        private _f = _s get "flight";
        private _what = switch (_f get "state") do {
            case "inbound": { format ["в пути, очки через ~%1 мин", ceil (((_un + 240 - (time - (_f get "t0"))) max 120) / 60)] };
            case "landing": { format ["садится, очки через ~%1 мин", ceil ((_un + 90) / 60)] };
            case "unloading": { format ["на разгрузке, ещё %1 мин", ceil (((_un - (time - (_f get "tPark"))) max 0) / 60)] };
            default { "разгружен, улетает" };
        };
        _txt = format ["Снабжение: рейс №%1 (%2) %3", _f get "n", _names getOrDefault [_f get "key", _f get "key"], _what];
    } else {
        // подсказка: пул, заполненный меньше всех
        private _best = _all select 0;
        private _br = 2;
        {
            private _m = (NF_econ get "max") getOrDefault [_x, 1];
            private _r = ([_side, _x] call NF_fnc_supplyPool) / (_m max 1);
            if (_r < _br) then { _br = _r; _best = _x };
        } forEach _all;
        _txt = format ["Снабжение: рейсов нет — можно заказать: supply(class ""%1"")", _best];
    };
    private _q = _s getOrDefault ["queue", []];
    if (_q isNotEqualTo []) then { _txt = _txt + "; в очереди: " + ((_q apply { _x select 1 }) joinString ", ") };
    _txt = _txt + ". Классы: " + (_all joinString " ") + ".";
    _txt select [0, 300]
};

// сторона → самолёт текущего рейса (objNull — рейса или самолёта нет)
NF_fnc_supplyPlane = {
    private _s = NF_supply getOrDefault [_this, createHashMap];
    if ("flight" in _s) then { (_s get "flight") getOrDefault ["plane", objNull] } else { objNull }
};

// сторона → состояние рейса: "inbound" | "landing" | "unloading" | "outbound" | "" (рейса нет)
NF_fnc_supplyState = {
    private _s = NF_supply getOrDefault [_this, createHashMap];
    if ("flight" in _s) then { (_s get "flight") getOrDefault ["state", ""] } else { "" }
};

// ---------------------------------------------------------------- цикл
["SUPPLY", format ["аэродромы карты %1: %2", worldName, NF_supplyAirports apply { [_x select 0, (_x select 1) apply { round _x }] }]] call NF_fnc_log;
{
    private _ap = _x call NF_fnc_supplyAirportOf;
    ["SUPPLY", format ["%1: аэродром базы — %2; снабжение — %3 (карта %4 м)", _x, if (_ap isEqualTo []) then { "нет ВПП рядом" } else { format ["ID %1, %2 м от базы", _ap select 0, round ((_ap select 1) distance2D (_x call NF_fnc_basePos))] },
        ["самолётом", "грузовиком от края карты"] select ((_x call NF_fnc_supplyMode) == "ground"), round worldSize]] call NF_fnc_log;
} forEach (NF_mcfg get "sides");

if (!isNil "NF_supplyLoop") then { terminate NF_supplyLoop };
NF_supplyLoop = [] spawn {
    sleep 3;
    while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
        {
            private _sd = _x;
            isNil { _sd call NF_fnc_supplyTick };
        } forEach (NF_mcfg get "sides");
        isNil { call NF_fnc_supplyLeavingTick };
        sleep (NF_supply_cfg get "step");
    };
};
