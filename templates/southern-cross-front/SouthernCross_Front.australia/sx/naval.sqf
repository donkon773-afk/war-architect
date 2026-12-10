// «Южный крест · Фронт» — флот сторон WEST и EAST (у зелёных флота нет).
// Грузится на всех машинах (функции команд у владельца доступны везде); автомат флота ведёт только сервер.
// При выключенной подсистеме SX_naval выходит сразу, но объявляет пустые публичные точки для безопасных вызовов.

if (isNil "SX_navalShips") then { SX_navalShips = [] };
if (isNil "SX_navalRespawns") then { SX_navalRespawns = [] };
if (isNil "SX_navalLastCruise") then {
    SX_navalLastCruise = createHashMapFromArray [["WEST", -999], ["EAST", -999]];
};

if !("naval" call SX_fnc_on) exitWith {
    SX_fnc_navalRequest = { ["error", "флот отключён в настройках миссии"] };
    SX_fnc_navalLanding = { ["error", "флот отключён в настройках миссии"] };
    SX_fnc_navalOrder   = { ["error", "флот отключён в настройках миссии"] };
    SX_fnc_navalStatus  = { "флот в операции не задействован" };
};

if (isNil "SX_nav_cfg") then {
    SX_nav_cfg = createHashMapFromArray [
        ["shipClasses", createHashMapFromArray [
            // SX_fnc_navSpawnUnit чередует загруженные классы (берёт тот, которого у стороны меньше всего),
            // при равенстве — по порядку списка. Отсутствующие в модах классы пропускаются.
            // WEST: фрегат ANZAC (CUP Vehicles), OPV Arafura (ADF Re-Cut), MEKO (hafm_naval); дальше HAFM Navy v2.
            // EAST: фрегат IAF ((CUP) Iranian Armed Forces), Type 22 (VME PLA), канонерка HAFM; дальше HAFM Navy v2.
            // Чужие по стороне классы (Type 22 — INDFOR) годятся: экипаж переходит в группу EAST (проверено на сервере 04.12.2026).
            // HAFM_Naval_Russen_IND с экипажем EAST на сервере не трогался с места (проверка 04.12.2026), в список не включён.
            ["WEST", ["CUP_B_Frigate_ANZAC", "adfrc_arafura", "HAFM_Naval_MEKO", "HAFM_FREMM", "HAFM_ABurke", "HAFM_MEKO_HN", "HAFM_Naval_Russen"]],
            ["EAST", ["Flex_CUP_IAF_Frigate", "vme_Type22", "HAFM_Naval_GunBoat", "HAFM_BUYAN", "HAFM_Admiral", "HAFM_052D"]]
        ]],
        ["boatClasses", createHashMapFromArray [
            ["WEST", ["HAFM_CB90_BLU", "HAFM_GunBoat_BLU", "B_Boat_Armed_01_minigun_F"]],
            ["EAST", ["O_Boat_Armed_01_hmg_F"]]
        ]],
        ["names", createHashMapFromArray [
            ["WEST", ["Перт", "Суон", "Анзак", "Стерлинг", "Дарвин", "Кимберли"]],
            ["EAST", ["Аделаида", "Торренс", "Спенсер", "Флиндерс", "Виктория", "Тасман"]]
        ]],
        ["boatNames", createHashMapFromArray [
            ["WEST", ["Катер З-1", "Катер З-2", "Катер З-3", "Катер З-4", "Катер З-5", "Катер З-6"]],
            ["EAST", ["Катер В-1", "Катер В-2", "Катер В-3", "Катер В-4", "Катер В-5", "Катер В-6"]]
        ]],
        ["cruiseClasses", ["HAFM_FREMM", "HAFM_BUYAN", "HAFM_Admiral", "HAFM_ABurke", "HAFM_052D"]],
        ["cruiseMax",     8],
        ["shellsMax",     24],
        ["cruiseRange",   30000],
        ["cruiseCD",      90],
        ["gunRange",      8000],
        ["standoff",      6000],
        ["shipSpeedKmh",  40],
        ["shipSpacing",   3500],
        ["stuckTime",     90],
        ["stuckDist",     50],
        ["rearmDist",     1500],
        ["rearmInterval", 300],
        ["respawnDelay",  1200],
        ["bightAnchor",   [15467, 11892, 0]]
    ];
};

// ---------------- автопоиск кораблей и катеров в CfgVehicles загруженных модов ----------------
// Ручные списки shipClasses / boatClasses (с катерами DLC из sx\dlcships.sqf) остаются главными.
// Найденное складывается в shipAuto / boatAuto и идёт в дело по режиму autoMode:
//   "fallback" — только если у стороны нет ни одного загруженного класса из ручного списка этого вида (по умолчанию);
//   "mix"      — в хвост ручного списка (флот разнороднее; при равном числе единиц ручные классы идут первыми);
//   "off"      — автопоиск выключен.
// Отбор: scope 2, simulation shipx, наследник Ship, не БПЛА, есть экипаж и оружие (горн не считается).
// Корабль — mapSize от autoShipMinSize, катер — меньше и с местами десанта от autoBoatMinCargo.
// Сторона из конфига: 1 → WEST, 0 → EAST, 2 (INDFOR) → той стороне, у которой найдено меньше (экипаж переходит в её группу).
{
    _x params ["_k", "_v"];
    if !(_k in SX_nav_cfg) then { SX_nav_cfg set [_k, _v] };
} forEach [
    ["autoMode",         "fallback"],
    ["autoShipMinSize",  35],
    ["autoBoatMinCargo", 4],
    ["autoMax",          8],
    ["autoExclude",      ["HAFM_Naval_Russen_IND"]],
    ["shipAuto",         createHashMapFromArray [["WEST", []], ["EAST", []]]],
    ["boatAuto",         createHashMapFromArray [["WEST", []], ["EAST", []]]]
];

// [конфиг машины или башни] → есть ли настоящее оружие (на корне или в любой вложенной башне)
SX_fnc_navCfgArmed = {
    params ["_c"];
    if (((getArray (_c >> "weapons")) findIf { ((toLower _x) find "horn") < 0 && {(toLower _x) != "fakeweapon"} }) >= 0) exitWith { true };
    private _r = false;
    {
        if ([_x] call SX_fnc_navCfgArmed) exitWith { _r = true };
    } forEach ("true" configClasses (_c >> "Turrets"));
    _r
};

// один раз на сервере: заполнить shipAuto / boatAuto
SX_fnc_navAutoScan = {
    if (!isServer || {(SX_nav_cfg get "autoMode") == "off"}) exitWith {};
    private _known = [];
    { { _known append _y } forEach (SX_nav_cfg get _x) } forEach ["shipClasses", "boatClasses"];
    _known = (_known select { _x isEqualType "" }) apply { toLower _x };
    private _excl = (SX_nav_cfg get "autoExclude") apply { toLower _x };
    private _minShip = SX_nav_cfg get "autoShipMinSize";
    private _minCargo = SX_nav_cfg get "autoBoatMinCargo";
    private _max = SX_nav_cfg get "autoMax";

    private _found = [];  // [размер, класс, вид, сторонаЧисло]
    {
        private _cfg = _x;
        private _cls = configName _cfg;
        private _crew = getText (_cfg >> "crew");
        if (
            !((toLower _cls) in _known) && {!((toLower _cls) in _excl)}
            && {_cls isKindOf "Ship"}
            && {getNumber (_cfg >> "isUav") != 1}
            && {_crew != "" && {isClass (configFile >> "CfgVehicles" >> _crew)}}
            && {(getNumber (_cfg >> "side")) in [0, 1, 2]}
            && {[_cfg] call SX_fnc_navCfgArmed}
        ) then {
            private _size = getNumber (_cfg >> "mapSize");
            private _side = getNumber (_cfg >> "side");
            if (_size >= _minShip) then {
                _found pushBack [_size, _cls, "ship", _side];
            } else {
                if (_size > 0 && {getNumber (_cfg >> "transportSoldier") >= _minCargo}) then {
                    _found pushBack [_size, _cls, "boat", _side];
                };
            };
        };
    } forEach ("getNumber (_x >> 'scope') == 2 && {(toLower getText (_x >> 'simulation')) == 'shipx'}" configClasses (configFile >> "CfgVehicles"));

    // крупные первыми: при режиме mix и при нехватке места в autoMax остаются самые серьёзные
    _found sort false;
    private _out = createHashMapFromArray [["ship", createHashMapFromArray [["WEST", []], ["EAST", []]]], ["boat", createHashMapFromArray [["WEST", []], ["EAST", []]]]];
    {
        _x params ["", "_cls", "_kind", "_sNum"];
        private _byS = _out get _kind;
        private _s = switch (_sNum) do {
            case 1: { "WEST" };
            case 0: { "EAST" };
            default { ["EAST", "WEST"] select (count (_byS get "WEST") < count (_byS get "EAST")) };
        };
        if (count (_byS get _s) < _max) then { (_byS get _s) pushBack _cls };
    } forEach _found;
    SX_nav_cfg set ["shipAuto", _out get "ship"];
    SX_nav_cfg set ["boatAuto", _out get "boat"];
    [format ["автопоиск (%1): корабли WEST %2, EAST %3; катера WEST %4, EAST %5",
        SX_nav_cfg get "autoMode",
        (_out get "ship") get "WEST", (_out get "ship") get "EAST",
        (_out get "boat") get "WEST", (_out get "boat") get "EAST"]] call SX_fnc_navLog;
};

// [сторона, вид] → загруженные классы для постройки: ручной список, автопоиск — по autoMode
SX_fnc_navClassPool = {
    params [["_side", "WEST"], ["_kind", "ship"]];
    private _isShip = _kind == "ship";
    private _ok = { _x isEqualType "" && {_x != ""} && {isClass (configFile >> "CfgVehicles" >> _x)} };
    private _man = ((SX_nav_cfg get (["boatClasses", "shipClasses"] select _isShip)) getOrDefault [_side, []]) select _ok;
    private _auto = ((SX_nav_cfg getOrDefault [["boatAuto", "shipAuto"] select _isShip, createHashMap]) getOrDefault [_side, []]) select _ok;
    switch (SX_nav_cfg getOrDefault ["autoMode", "fallback"]) do {
        case "mix": { _man + (_auto - _man) };
        case "off": { _man };
        default { if (_man isEqualTo []) then { _auto } else { _man } };
    }
};

SX_fnc_navLog = {
    params [["_txt", "", [""]]];
    ["NAVAL", _txt] call SX_fnc_log;
};

// ---------------- команды, исполняемые у владельца (сервер / HC / клиент) ----------------

SX_fnc_navCmdMove = {
    params [["_veh", objNull], ["_pos", [0, 0, 0]]];
    if (isNull _veh || {!local _veh}) exitWith {};
    private _drv = driver _veh;
    if (isNull _drv) exitWith {};
    private _grp = group _drv;
    for "_i" from (count waypoints _grp - 1) to 0 step -1 do { deleteWaypoint [_grp, _i] };
    _grp setBehaviour "AWARE";
    _grp setCombatMode "RED";
    _grp setSpeedMode "FULL";
    _veh forceSpeed -1;
    _veh engineOn true;
    _grp move _pos;
    _drv doMove _pos;
};

SX_fnc_navCmdStop = {
    params [["_veh", objNull]];
    if (isNull _veh || {!local _veh}) exitWith {};
    private _drv = driver _veh;
    if (!isNull _drv) then { doStop _drv };
    _veh forceSpeed 0;
};

SX_fnc_navCmdGunFire = {
    params [["_veh", objNull], ["_targetPos", [0, 0, 0]]];
    if (isNull _veh || {!local _veh}) exitWith {};
    [_veh, _targetPos] spawn {
        params ["_veh", "_targetPos"];
        if (!alive _veh) exitWith {};
        private _drv = driver _veh;
        if (!isNull _drv) then { doStop _drv };
        _veh forceSpeed 0;
        private _dir = _veh getDir _targetPos;
        _veh setDir (_dir + 75);
        private _aim = [_targetPos select 0, _targetPos select 1, (_targetPos param [2, 0]) + 2];
        private _gunners = (crew _veh) select { alive _x && {_x != _drv} };
        if (_gunners isEqualTo [] && {!isNull (gunner _veh)}) then { _gunners = [gunner _veh] };
        private _tEnd = time + 30;
        while { alive _veh && {time < _tEnd} } do {
            {
                if (alive _x && {local _x}) then {
                    _x doWatch _aim;
                    _x doSuppressiveFire _aim;
                };
            } forEach _gunners;
            sleep 5;
        };
        if (alive _veh && {local _veh}) then { _veh forceSpeed -1 };
    };
};

SX_fnc_navCmdBoard = {
    params [["_units", []], ["_boat", objNull]];
    if (isNull _boat) exitWith {};
    private _loc = _units select { alive _x && {local _x} && {vehicle _x != _boat} };
    if (_loc isEqualTo []) exitWith {};
    {
        _x assignAsCargo _boat;
        [_x] allowGetIn true;
        _x setUnitPos "AUTO";
    } forEach _loc;
    _loc orderGetIn true;
    private _ld = leader (_loc select 0);
    if (!isNull _ld && {isPlayer _ld} && {local _ld}) then {
        _loc orderGetIn true;
    } else {
        private _bp = getPosATL _boat;
        { if (_x distance2D _boat > 40) then { _x doMove _bp } } forEach _loc;
    };
};

SX_fnc_navCmdForceIn = {
    params [["_unit", objNull], ["_boat", objNull]];
    if (isNull _unit || {isNull _boat} || {!local _unit} || {!alive _unit} || {vehicle _unit == _boat}) exitWith {};
    _unit assignAsCargo _boat;
    _unit moveInCargo _boat;
    if (vehicle _unit != _boat) then { _unit moveInAny _boat };
};

SX_fnc_navCmdUnload = {
    params [["_units", []], ["_boat", objNull], ["_shorePos", [0, 0, 0]]];
    if (isNull _boat) exitWith {};
    private _loc = _units select { alive _x && {local _x} && {vehicle _x == _boat} };
    if (_loc isEqualTo []) exitWith {};
    [_loc, _boat, _shorePos] spawn {
        params ["_loc", "_boat", "_shorePos"];
        private _grp = group (_loc select 0);
        if (!isNull _grp && {local _grp}) then { _grp leaveVehicle _boat };
        {
            if (alive _x && {local _x}) then {
                unassignVehicle _x;
                [_x] orderGetIn false;
                _x action ["GetOut", _boat];
            };
            sleep 0.35;
        } forEach _loc;
        sleep 4;
        {
            if (alive _x && {local _x} && {vehicle _x == _boat}) then { moveOut _x };
        } forEach _loc;
        sleep 1;
        private _out = _loc select { alive _x && {vehicle _x == _x} };
        if (_out isEqualTo []) exitWith {};
        { [_x] allowGetIn true } forEach _out;
        if (!isNull _grp && {!isPlayer (leader _grp)}) then {
            _grp setBehaviour "AWARE";
            { _x doMove (_shorePos getPos [10 + random 18, random 360]) } forEach _out;
        };
    };
};

// ---------------- вспомогательные функции геометрии, имён и учёта ----------------

SX_fnc_navKindLabel = {
    params [["_rec", createHashMap]];
    if ((_rec getOrDefault ["kind", "boat"]) == "boat") exitWith { "катер" };
    private _obj = _rec getOrDefault ["obj", objNull];
    private _cls = if (isNull _obj) then { _rec getOrDefault ["cls", ""] } else { typeOf _obj };
    if (_cls in ["HAFM_ABurke", "HAFM_052D", "HAFM_052C"]) exitWith { "эсминец" };
    if (_cls == "HAFM_BUYAN") exitWith { "корвет" };
    "фрегат"
};

SX_fnc_navRose = {
    params [["_from", [0, 0, 0]], ["_to", [0, 0, 0]]];
    private _dir = _from getDir _to;
    ["С", "СВ", "В", "ЮВ", "Ю", "ЮЗ", "З", "СЗ"] select ((round (_dir / 45)) mod 8)
};

SX_fnc_navStateText = {
    params [["_st", "patrol"]];
    switch (_st) do {
        case "patrol":   { "патруль" };
        case "standoff": { "выход на рубеж" };
        case "fire":     { "ведёт огонь по берегу" };
        case "cruise":   { "пуск крылатой ракеты" };
        case "landing":  { "высадка десанта" };
        case "rearm":    { "пополнение у базы" };
        default          { "в море" };
    }
};

// [sideStr] → [имяВМБ, якорьСуши, точкаМоря]
SX_fnc_navBaseInfo = {
    params [["_side", "WEST"]];
    private _idx = SX_navalBases findIf { (_x select 0) == _side };
    if (_idx < 0) exitWith { ["ВМБ", _side call SX_fnc_basePos, [15467, 11892, 0]] };
    (SX_navalBases select _idx) params ["", "_bName", "_landPos", "_seaName"];
    private _sIdx = SX_seas findIf { (_x select 0) == _seaName };
    private _seaAnchor = if (_sIdx >= 0) then { (SX_seas select _sIdx) select 1 } else { _landPos };
    [_bName, [_landPos select 0, _landPos select 1, 0], [_seaAnchor select 0, _seaAnchor select 1, 0]]
};

// база стороны не захвачена противником?
SX_fnc_navBaseSafe = {
    params [["_side", "WEST"]];
    ([_side] call SX_fnc_navBaseInfo) params ["", "_landPos", ""];
    private _enemy = _side call NF_fnc_enemyOf;
    if (!isNil "NF_fnc_ownerAt") then {
        private _own = _landPos call NF_fnc_ownerAt;
        if (_own != "" && {_own == _enemy}) exitWith { false };
    };
    if (!isNil "NF_fnc_frontDist") then {
        private _fd = [_landPos, _side] call NF_fnc_frontDist;
        if (_fd isEqualType 0 && {_fd < 800}) exitWith { false };
    };
    true
};

// прямая по воде достаточной глубины с шагом 300 м?
SX_fnc_navSegmentClear = {
    params [["_p1", [0, 0, 0]], ["_p2", [0, 0, 0]], ["_minDepth", 8]];
    private _dist = _p1 distance2D _p2;
    if (_dist < 300) exitWith { true };
    private _steps = floor (_dist / 300);
    private _dir = _p1 getDir _p2;
    private _ok = true;
    for "_i" from 1 to _steps do {
        if (_ok) then {
            private _pt = _p1 getPos [_i * 300, _dir];
            if (!surfaceIsWater _pt || {(getTerrainHeightASL _pt) > (0 - _minDepth)}) then { _ok = false };
        };
    };
    _ok
};

// построить водный маршрут от _from до _to (обход через южную акваторию / Большой Австралийский залив при суше на пути)
SX_fnc_navBuildRoute = {
    params [["_from", [0, 0, 0]], ["_to", [0, 0, 0]], ["_minDepth", 8]];
    private _dest = [_to select 0, _to select 1, 0];
    if ([_from, _dest, _minDepth] call SX_fnc_navSegmentClear) exitWith { [_dest] };

    // пробуем точку южнее обоих концов
    private _midX = ((_from select 0) + (_dest select 0)) * 0.5;
    private _southY = (((_from select 1) min (_dest select 1)) - 5500) max 1500;
    private _via = [[_midX, _southY, 0], 4500, _minDepth] call SX_fnc_seaPos;
    if (_via isNotEqualTo [] && {[_from, _via, _minDepth] call SX_fnc_navSegmentClear} && {[_via, _dest, _minDepth] call SX_fnc_navSegmentClear}) exitWith {
        [_via, _dest]
    };

    // обход через Большой Австралийский залив [15467, 11892]
    private _bight = [SX_nav_cfg get "bightAnchor", 3000, _minDepth] call SX_fnc_seaPos;
    if (_bight isEqualTo []) then { _bight = +(SX_nav_cfg get "bightAnchor") };
    if ([_from, _bight, _minDepth] call SX_fnc_navSegmentClear && {[_bight, _dest, _minDepth] call SX_fnc_navSegmentClear}) exitWith {
        [_bight, _dest]
    };

    // двухшаговый южный обход через промежуточные точки к заливу
    private _w1 = [[(_from select 0), ((_from select 1) - 6000) max 1500, 0], 4500, _minDepth] call SX_fnc_seaPos;
    private _w2 = [[(_dest select 0), ((_dest select 1) - 6000) max 1500, 0], 4500, _minDepth] call SX_fnc_seaPos;
    private _route = [];
    if (_w1 isNotEqualTo []) then { _route pushBack _w1 };
    _route pushBack _bight;
    if (_w2 isNotEqualTo []) then { _route pushBack _w2 };
    _route pushBack _dest;
    _route
};

// сдвинуть точку, если в 3500 м уже стоит/идёт другой свой боевой корабль
SX_fnc_navSpreadPos = {
    params [["_pos", [0, 0, 0]], ["_side", "WEST"], ["_selfObj", objNull], ["_minDepth", 12]];
    private _spacing = SX_nav_cfg get "shipSpacing";
    private _others = SX_navalShips select {
        (_x get "side") == _side
        && {(_x get "kind") == "ship"}
        && {alive (_x get "obj")}
        && {(_x get "obj") != _selfObj}
    };
    if (_others isEqualTo []) exitWith { _pos };
    private _tooClose = (_others findIf {
        private _o = _x get "obj";
        private _op = _x getOrDefault ["goalPos", getPosATL _o];
        (_o distance2D _pos) < _spacing || {(_op distance2D _pos) < _spacing}
    }) >= 0;
    if (!_tooClose) exitWith { _pos };
    private _found = _pos;
    for "_k" from 0 to 11 do {
        private _cand = [_pos getPos [_spacing + 600, _k * 30], 1400, _minDepth] call SX_fnc_seaPos;
        if (_cand isNotEqualTo []) then {
            private _clash = (_others findIf {
                private _o = _x get "obj";
                (_o distance2D _cand) < _spacing
            }) >= 0;
            if (!_clash) exitWith { _found = _cand };
        };
    };
    _found
};

// выбрать точку патрулирования из SX_seas своей стороны или ничьих
SX_fnc_navPickPatrolPos = {
    params [["_rec", createHashMap]];
    private _side = _rec get "side";
    private _obj = _rec get "obj";
    private _isShip = (_rec get "kind") == "ship";
    private _depth = if (_isShip) then { 12 } else { 4 };
    private _cur = getPosATL _obj;
    private _pool = SX_seas select {
        private _ow = _x select 2;
        (_ow == _side || {_ow == ""}) && {((_x select 1) distance2D _cur) > 2500}
    };
    if (_pool isEqualTo []) then {
        _pool = SX_seas select { (_x select 2) == _side || {(_x select 2) == ""} };
    };
    if (_pool isEqualTo []) exitWith { [_cur, 2000, _depth] call SX_fnc_seaPos };
    // предпочитаем акватории в пределах 26 км, чтобы не гонять корабль через весь материк без нужды
    private _nearPool = _pool select { ((_x select 1) distance2D _cur) < 26000 };
    private _pick = selectRandom (if (_nearPool isNotEqualTo []) then { _nearPool } else { _pool });
    private _anchor = [(_pick select 1) select 0, (_pick select 1) select 1, 0];
    private _seaPt = [_anchor, 2200, _depth] call SX_fnc_seaPos;
    if (_seaPt isEqualTo []) then { _seaPt = _anchor };
    if (_isShip) then { _seaPt = [_seaPt, _side, _obj, _depth] call SX_fnc_navSpreadPos };
    _seaPt
};

// задать кораблю/катеру переход в целевую точку с расчётом маршрута
SX_fnc_navSetMove = {
    params [["_rec", createHashMap], ["_dest", [0, 0, 0]], ["_state", "patrol"]];
    private _obj = _rec get "obj";
    if (!alive _obj) exitWith {};
    private _depth = if ((_rec get "kind") == "ship") then { 8 } else { 3 };
    private _route = [getPosATL _obj, _dest, _depth] call SX_fnc_navBuildRoute;
    _rec set ["route", _route];
    _rec set ["goalPos", _dest];
    _rec set ["state", _state];
    _rec set ["lastCheckPos", getPosATL _obj];
    _rec set ["lastCheckTime", serverTime];
    _obj setVariable ["SX_navState", _state, true];
    private _wp = _route select 0;
    [_obj, "SX_fnc_navCmdMove", [_obj, _wp]] call SX_fnc_ownerDo;
};

// найти точку на воде глубиной >= _minDepth ближе всего к точке на суше (для подхода десантного катера и рубежа стрельбы)
SX_fnc_navNearestWater = {
    params [["_landPos", [0, 0, 0]], ["_maxR", 4500], ["_minDepth", 2]];
    private _c = [_landPos select 0, _landPos select 1, 0];
    private _best = [];
    private _bestD = 1e9;
    for "_r" from 60 to _maxR step 140 do {
        for "_a" from 0 to 330 step 30 do {
            private _p = _c getPos [_r, _a];
            if (surfaceIsWater _p && {(getTerrainHeightASL _p) <= (0 - _minDepth)}) then {
                private _d = _p distance2D _c;
                if (_d < _bestD) then { _bestD = _d; _best = [_p select 0, _p select 1, 0] };
            };
        };
        if (_best isNotEqualTo []) exitWith {};
    };
    _best
};

// точка на воде в ~6 км от береговой цели для артиллерийского рубежа
SX_fnc_navFindStandoff = {
    params [["_targetPos", [0, 0, 0]], ["_fromPos", [0, 0, 0]], ["_side", "WEST"], ["_selfObj", objNull]];
    private _standoff = SX_nav_cfg get "standoff";
    private _baseDir = _targetPos getDir _fromPos;
    private _best = [];
    {
        private _proj = _targetPos getPos [_standoff, _baseDir + _x];
        private _cand = [_proj, 1800, 10] call SX_fnc_seaPos;
        if (_cand isNotEqualTo [] && {(_cand distance2D _targetPos) <= ((SX_nav_cfg get "gunRange") - 300)}) exitWith {
            _best = _cand;
        };
    } forEach [0, 25, -25, 55, -55, 90, -90, 130, -130, 180];
    if (_best isEqualTo []) then {
        _best = [_targetPos, (SX_nav_cfg get "gunRange") - 400, 10] call SX_fnc_seaPos;
    };
    if (_best isNotEqualTo []) then {
        _best = [_best, _side, _selfObj, 10] call SX_fnc_navSpreadPos;
    };
    _best
};

// выбрать свободное имя для новой единицы стороны
SX_fnc_navPickName = {
    params [["_side", "WEST"], ["_kind", "ship"]];
    private _key = if (_kind == "ship") then { "names" } else { "boatNames" };
    private _list = (SX_nav_cfg get _key) getOrDefault [_side, ["Единица"]];
    private _used = (SX_navalShips select { (_x get "side") == _side }) apply { _x get "name" };
    private _free = _list select { !(_x in _used) };
    if (_free isNotEqualTo []) exitWith { _free select 0 };
    format ["%1-%2", _list select 0, (count _used) + 1]
};

// считывание/синхронизация остатка крылатых ракет на корабле HAFM
SX_fnc_navSyncCruise = {
    params [["_rec", createHashMap]];
    private _obj = _rec get "obj";
    if (isNull _obj) exitWith { 0 };
    private _cls = typeOf _obj;
    if !(_cls in (SX_nav_cfg get "cruiseClasses")) exitWith {
        _rec set ["cruise", 0];
        0
    };
    private _silo = _obj getVariable ["Silo Status", nil];
    if (!isNil "_silo" && {_silo isEqualType []} && {count _silo >= 1} && {(_silo select 0) isEqualType 0}) then {
        _rec set ["cruise", (_silo select 0) max 0];
    };
    _rec getOrDefault ["cruise", 0]
};

// ---------------- создание единиц флота (сервер) ----------------

// [якорь, радиус, глубина, зазор] → точка на глубокой воде, рядом с которой нет других судов (живых и затонувших), или [].
// SX_fnc_seaPos детерминирована: два катера подряд получали одну точку, вставали друг в друга и взрывались.
SX_fnc_navFreePos = {
    params [["_c", [0, 0, 0], [[]]], ["_r", 1500, [0]], ["_depth", 4, [0]], ["_gap", 120, [0]]];
    private _c2 = [_c select 0, _c select 1, 0];
    private _turn = random 360;
    private _found = [];
    for "_i" from 0 to 71 do {
        private _p = _c2 getPos [_r * sqrt ((_i + 1) / 72), _turn + _i * 137.5];
        if (surfaceIsWater _p && {(getTerrainHeightASL _p) < (0 - _depth)} && {(nearestObjects [_p, ["Ship"], _gap, true]) isEqualTo []}) exitWith { _found = [_p select 0, _p select 1, 0] };
    };
    _found
};

SX_fnc_navSpawnUnit = {
    params [["_side", "WEST"], ["_kind", "ship"], ["_forcedName", ""]];
    if (!isServer) exitWith { createHashMap };
    private _avail = [_side, _kind] call SX_fnc_navClassPool;
    if (_avail isEqualTo []) exitWith { createHashMap };
    // разнородный флот: класс, которого у стороны сейчас меньше всего (погибший корабль заменяется тем же классом)
    private _cls = _avail select 0;
    private _best = 1e9;
    {
        private _c = _x;
        private _n = count (SX_navalShips select { (_x get "side") == _side && {(_x get "cls") == _c} });
        if (_n < _best) then { _best = _n; _cls = _c };
    } forEach _avail;

    ([_side] call SX_fnc_navBaseInfo) params ["_baseName", "", "_seaAnchor"];
    private _minDepth = if (_kind == "ship") then { 15 } else { 4 };
    private _gap = if (_kind == "ship") then { 400 } else { 120 };
    private _pos = [_seaAnchor, 1500, _minDepth, _gap] call SX_fnc_navFreePos;
    if (_pos isEqualTo []) then { _pos = [_seaAnchor, 3500, _minDepth, _gap] call SX_fnc_navFreePos };
    if (_pos isEqualTo []) exitWith {
        [format ["не найдена глубокая вода у %1 для %2 (%3)", _baseName, _cls, _side]] call SX_fnc_navLog;
        createHashMap
    };
    if (_kind == "ship") then {
        _pos = [_pos, _side, objNull, _minDepth] call SX_fnc_navSpreadPos;
    };

    private _veh = createVehicle [_cls, _pos, [], 0, "NONE"];
    if (isNull _veh) exitWith { createHashMap };
    _veh setPosASL [_pos select 0, _pos select 1, 0];

    private _sideObj = _side call NF_fnc_sideObj;
    private _grp = createGroup [_sideObj, true];
    createVehicleCrew _veh;
    (crew _veh) joinSilent _grp;
    _grp addVehicle _veh;
    [_grp] call SX_fnc_noHC;
    _grp setCombatMode "RED";
    _grp setBehaviour "AWARE";
    _grp allowFleeing 0;

    private _uName = if (_forcedName != "") then { _forcedName } else { [_side, _kind] call SX_fnc_navPickName };
    _veh setVariable ["SX_navName", _uName, true];
    _veh setVariable ["SX_navSide", _side, true];
    _veh setVariable ["SX_navState", "patrol", true];

    private _hasCruise = _cls in (SX_nav_cfg get "cruiseClasses");
    private _initCruise = if (_kind == "ship" && {_hasCruise}) then { SX_nav_cfg get "cruiseMax" } else { 0 };
    private _initShells = if (_kind == "ship") then { SX_nav_cfg get "shellsMax" } else { 8 };

    private _rec = createHashMapFromArray [
        ["obj",           _veh],
        ["grp",           _grp],
        ["cls",           _cls],
        ["side",          _side],
        ["name",          _uName],
        ["kind",          _kind],
        ["state",         "patrol"],
        ["task",          createHashMap],
        ["cruise",        _initCruise],
        ["shells",        _initShells],
        ["route",         []],
        ["goalPos",       _pos],
        ["lastDeepPos",   _pos],
        ["lastCheckPos",  _pos],
        ["lastCheckTime", serverTime],
        ["stuckCount",    0],
        ["lastRearm",     serverTime],
        ["deadHandled",   false]
    ];
    SX_navalShips pushBack _rec;

    // через несколько секунд HAFM_fnc_ShipInit выставит Silo Status — подхватим реальное число в цикле
    private _firstPt = [_rec] call SX_fnc_navPickPatrolPos;
    if (_firstPt isNotEqualTo []) then { [_rec, _firstPt, "patrol"] call SX_fnc_navSetMove };

    [format ["в строю %1 «%2» (%3, %4) у %5", [_rec] call SX_fnc_navKindLabel, _uName, _cls, _side, _baseName]] call SX_fnc_navLog;
    _rec
};

// ---------------- стрельба по берегу: крылатая ракета и артустановка ----------------

SX_fnc_navFireCruise = {
    params [["_rec", createHashMap], ["_targetPos", [0, 0, 0]], ["_by", ""]];
    [_rec, _targetPos, _by] spawn {
        params ["_rec", "_targetPos", "_by"];
        private _ship = _rec get "obj";
        private _side = _rec get "side";
        private _name = _rec get "name";
        if (!alive _ship) exitWith {};

        _rec set ["state", "cruise"];
        _ship setVariable ["SX_navState", "cruise", true];
        SX_navalLastCruise set [_side, serverTime];

        // остановить корабль у владельца и открыть пусковую шахту
        [_ship, "SX_fnc_navCmdStop", [_ship]] call SX_fnc_ownerDo;
        _ship setVariable ["Cruise Waypoints", [[[_targetPos select 0, _targetPos select 1, 0], true]], true];
        _ship animateDoor ["hatch1L", 1];

        private _t0 = serverTime;
        waitUntil {
            sleep 1;
            !alive _ship
            || {serverTime - _t0 > 32}
            || {((_ship doorPhase "hatch1L") >= 0.95 || {serverTime - _t0 > 12}) && {(abs (speed _ship)) <= 5}}
        };
        if (!alive _ship) exitWith {};

        // пуск через CBA (если загружен HAFM + CBA)
        if (!isNil "CBA_fnc_serverEvent") then {
            ["HAFM_CruiseFire", [_ship]] call CBA_fnc_serverEvent;
        };

        // списываем боезапас
        private _left = ((_rec getOrDefault ["cruise", 1]) - 1) max 0;
        _rec set ["cruise", _left];
        private _silo = _ship getVariable ["Silo Status", nil];
        if (!isNil "_silo" && {_silo isEqualType []} && {count _silo >= 3}) then {
            _ship setVariable ["Silo Status", [_left, _silo select 1, _silo select 2], true];
        };

        private _place = [_targetPos] call SX_fnc_placeText;
        private _kLabel = [_rec] call SX_fnc_navKindLabel;
        private _msg = format ["%1 «%2» выполнил пуск крылатой ракеты по цели %3 (остаток %4)", _kLabel, _name, _place, _left];
        ["naval", getPosATL _ship, _msg, [["side", _side], ["objs", [_ship]], ["scale", 2]]] call SX_fnc_event;
        [_side, _msg] call NF_fnc_eventSide;

        sleep 6;
        if (alive _ship) then {
            _ship animateDoor ["hatch1L", 0];
            _rec set ["task", createHashMap];
            private _pt = [_rec] call SX_fnc_navPickPatrolPos;
            if (_pt isNotEqualTo []) then { [_rec, _pt, "patrol"] call SX_fnc_navSetMove };
        };
    };
};

SX_fnc_navFireGuns = {
    params [["_rec", createHashMap], ["_targetPos", [0, 0, 0]]];
    [_rec, _targetPos] spawn {
        params ["_rec", "_targetPos"];
        private _ship = _rec get "obj";
        if (!alive _ship) exitWith {};
        private _side = _rec get "side";
        private _name = _rec get "name";
        private _shells = (_rec getOrDefault ["shells", 1]) - 1;
        _rec set ["shells", _shells max 0];
        _rec set ["state", "fire"];
        _ship setVariable ["SX_navState", "fire", true];

        [_ship, "SX_fnc_navCmdGunFire", [_ship, _targetPos]] call SX_fnc_ownerDo;

        private _place = [_targetPos] call SX_fnc_placeText;
        private _kLabel = [_rec] call SX_fnc_navKindLabel;
        private _msg = format ["%1 «%2» открыл артиллерийский огонь по берегу (%3)", _kLabel, _name, _place];
        ["naval", getPosATL _ship, _msg, [["side", _side], ["objs", [_ship]], ["scale", 2]]] call SX_fnc_event;
        [_side, _msg] call NF_fnc_eventSide;

        sleep 32;
        if (alive _ship && {(_rec get "state") == "fire"}) then {
            _rec set ["task", createHashMap];
            private _pt = [_rec] call SX_fnc_navPickPatrolPos;
            if (_pt isNotEqualTo []) then { [_rec, _pt, "patrol"] call SX_fnc_navSetMove };
        };
    };
};

// ---------------- ПУБЛИЧНЫЕ ФУНКЦИИ ----------------

// [sideStr, targetPos, mode ("cruise"|"gun"|"auto"), by] call SX_fnc_navalRequest -> ["ok"|"error", текст]
SX_fnc_navalRequest = {
    params [["_sideStr", "WEST", [""]], ["_targetPos", [0, 0, 0], [[]]], ["_mode", "auto", [""]], ["_by", "", [""]]];
    if (!isServer) exitWith { ["error", "запрос огневой поддержки флота обрабатывается на сервере"] };
    private _side = toUpper _sideStr;
    if !(_side in ["WEST", "EAST"]) exitWith { ["error", "у этой стороны нет военно-морских сил"] };
    if (count _targetPos < 2) exitWith { ["error", "не указаны координаты цели"] };
    private _tPos = [_targetPos select 0, _targetPos select 1, 0];
    private _modeLow = toLower _mode;

    private _ships = SX_navalShips select {
        (_x get "side") == _side && {(_x get "kind") == "ship"} && {alive (_x get "obj")} && {canMove (_x get "obj")}
    };
    if (_ships isEqualTo []) exitWith {
        private _boatsAlive = count (SX_navalShips select { (_x get "side") == _side && {(_x get "kind") == "boat"} && {alive (_x get "obj")} });
        if (_boatsAlive > 0) exitWith {
            ["error", format ["боевых кораблей в строю нет (в море только катера: %1 ед.), удар по берегу невозможен", _boatsAlive]]
        };
        ["error", "боевых кораблей стороны сейчас нет в строю"]
    };

    // сортируем по дальности до цели; предпочитаем не занятые стрельбой/пуском
    private _sorted = [_ships, [], { (_x get "obj") distance2D _tPos }, "ASCEND"] call BIS_fnc_sortBy;
    private _free = _sorted select { (_x get "state") in ["patrol", "rearm"] };
    private _candidates = if (_free isNotEqualTo []) then { _free } else { _sorted };

    // 1. Попытка пуска крылатой ракеты (для "cruise" или "auto")
    if (_modeLow in ["cruise", "auto"]) then {
        private _cdLeft = ceil ((SX_nav_cfg get "cruiseCD") - (serverTime - (SX_navalLastCruise getOrDefault [_side, -999])));
        private _cRange = SX_nav_cfg get "cruiseRange";
        private _cIdx = _candidates findIf {
            ([_x] call SX_fnc_navSyncCruise) > 0 && {((_x get "obj") distance2D _tPos) <= _cRange}
        };
        if (_cIdx >= 0 && {_cdLeft <= 0} && {!isNil "CBA_fnc_serverEvent"}) exitWith {
            private _rec = _candidates select _cIdx;
            private _ship = _rec get "obj";
            private _distKm = (round ((_ship distance2D _tPos) / 100)) / 10;
            private _leftAfter = ((_rec get "cruise") - 1) max 0;
            [_rec, _tPos, _by] call SX_fnc_navFireCruise;
            ["ok", format ["%1 «%2» (%3 км от цели) готовит пуск крылатой ракеты, выстрел в течение 30 с, в шахтах останется %4.", [_rec] call SX_fnc_navKindLabel, _rec get "name", _distKm, _leftAfter]]
        };
        if (_modeLow == "cruise") exitWith {
            if (_cdLeft > 0) exitWith {
                ["error", format ["перезарядка пускового контура флота, повторный пуск возможен через %1 с", _cdLeft]]
            };
            private _anyCruise = _ships findIf { ([_x] call SX_fnc_navSyncCruise) > 0 };
            if (_anyCruise < 0) exitWith {
                ["error", "на кораблях в море нет доступных крылатых ракет"]
            };
            private _nearestD = (round ((((_sorted select 0) get "obj") distance2D _tPos) / 100)) / 10;
            ["error", format ["цель вне дальности пуска крылатых ракет (до ближайшего корабля %1 км при пределе 30 км)", _nearestD]]
        };
    };

    // 2. Артиллерийский огонь по берегу ("gun" или запасной ход "auto")
    private _gunShips = _candidates select { (_x getOrDefault ["shells", 0]) > 0 };
    if (_gunShips isEqualTo []) exitWith {
        ["error", "у кораблей израсходован артиллерийский боезапас, требуется пополнение у базы"]
    };
    private _rec = _gunShips select 0;
    private _ship = _rec get "obj";
    private _dist = _ship distance2D _tPos;
    private _distKm = (round (_dist / 100)) / 10;
    private _kLabel = [_rec] call SX_fnc_navKindLabel;
    private _uName = _rec get "name";

    if (_dist <= (SX_nav_cfg get "gunRange")) exitWith {
        [_rec, _tPos] call SX_fnc_navFireGuns;
        ["ok", format ["%1 «%2» в %3 км от цели, разворачивается и открывает огонь (залп 30 с).", _kLabel, _uName, _distKm]]
    };

    private _standoffPos = [_tPos, getPosATL _ship, _side, _ship] call SX_fnc_navFindStandoff;
    if (_standoffPos isEqualTo []) exitWith {
        ["error", format ["цель в глубине суши (%1 км от корабля «%2»), водного рубежа в 8 км от цели нет", _distKm, _uName]]
    };

    private _runDist = _ship distance2D _standoffPos;
    private _etaMin = (ceil ((_runDist / 1000) / (SX_nav_cfg get "shipSpeedKmh") * 60)) max 1;
    _rec set ["task", createHashMapFromArray [
        ["type", "standoff"], ["target", _tPos], ["standoff", _standoffPos], ["by", _by]
    ]];
    [_rec, _standoffPos, "standoff"] call SX_fnc_navSetMove;

    private _place = [_tPos] call SX_fnc_placeText;
    private _evTxt = format ["%1 «%2» взял курс на огневой рубеж у %3", _kLabel, _uName, _place];
    ["naval", getPosATL _ship, _evTxt, [["side", _side], ["objs", [_ship]], ["scale", 1]]] call SX_fnc_event;
    [_side, _evTxt] call NF_fnc_eventSide;

    ["ok", format ["%1 «%2» в %3 км, выйдет на рубеж через ≈%4 мин и откроет огонь по %5.", _kLabel, _uName, _distKm, _etaMin, _place]]
};

// автомат морского десанта (работает в spawn на сервере)
SX_fnc_navRunLanding = {
    params [["_rec", createHashMap], ["_grp", grpNull], ["_destPos", [0, 0, 0]], ["_pickWater", [0, 0, 0]], ["_dropWater", [0, 0, 0]]];
    private _boat = _rec get "obj";
    private _side = _rec get "side";
    private _bName = _rec get "name";
    _rec set ["state", "landing"];
    _boat setVariable ["SX_navState", "landing", true];

    // 1. Подход катера к берегу у группы
    [_rec, _pickWater, "landing"] call SX_fnc_navSetMove;
    private _t0 = serverTime;
    private _lastD = _boat distance2D _pickWater;
    private _tMove = serverTime;
    while { alive _boat && {canMove _boat} && {(_boat distance2D _pickWater) > 85} && {serverTime - _t0 < 900} } do {
        sleep 4;
        private _d = _boat distance2D _pickWater;
        if (_d < _lastD - 30) then { _lastD = _d; _tMove = serverTime };
        if (serverTime - _tMove > 45) then {
            _tMove = serverTime;
            private _wp = (_rec getOrDefault ["route", [_pickWater]]) param [0, _pickWater];
            [_boat, "SX_fnc_navCmdMove", [_boat, _wp]] call SX_fnc_ownerDo;
        };
    };
    if (!alive _boat || {!canMove _boat}) exitWith { _rec set ["task", createHashMap] };
    [_boat, "SX_fnc_navCmdStop", [_boat]] call SX_fnc_ownerDo;

    // 2. Посадка десанта
    private _units = (units _grp) select { alive _x };
    if (_units isEqualTo []) exitWith {
        _rec set ["task", createHashMap];
        private _pt = [_rec] call SX_fnc_navPickPatrolPos;
        if (_pt isNotEqualTo []) then { [_rec, _pt, "patrol"] call SX_fnc_navSetMove };
    };
    private _seats = count (fullCrew [_boat, "cargo", true]);
    if (_seats > 0 && {count _units > _seats}) then { _units = _units select [0, _seats] };

    [_units select 0, "SX_fnc_navCmdBoard", [_units, _boat]] call SX_fnc_ownerDo;
    private _players = _units select { isPlayer _x };
    if (_players isNotEqualTo []) then {
        [format ["Катер «%1» у берега. Занимайте места.", _bName]] remoteExecCall ["hint", _players];
    };

    private _tBoard = serverTime;
    private _tRe = serverTime;
    while { alive _boat && {serverTime - _tBoard < 130} } do {
        sleep 3;
        _units = _units select { alive _x };
        private _outside = _units select { vehicle _x != _boat };
        if (_outside isEqualTo []) exitWith {};
        if (serverTime - _tRe > 25) then {
            _tRe = serverTime;
            [_outside select 0, "SX_fnc_navCmdBoard", [_outside, _boat]] call SX_fnc_ownerDo;
        };
        if (serverTime - _tBoard >= 120) exitWith {
            {
                if (!isPlayer _x && {alive _x} && {vehicle _x != _boat} && {(_x distance2D _boat) < 250}) then {
                    [_x, "SX_fnc_navCmdForceIn", [_x, _boat]] call SX_fnc_ownerDo;
                };
            } forEach _outside;
        };
    };
    sleep 2;
    private _aboard = _units select { alive _x && {vehicle _x == _boat} };
    if (_aboard isEqualTo []) exitWith {
        [format ["десант не сел на катер «%1», возврат на патруль", _bName]] call SX_fnc_navLog;
        _rec set ["task", createHashMap];
        private _pt = [_rec] call SX_fnc_navPickPatrolPos;
        if (_pt isNotEqualTo []) then { [_rec, _pt, "patrol"] call SX_fnc_navSetMove };
    };

    // 3. Переход морем к точке высадки
    [_rec, _dropWater, "landing"] call SX_fnc_navSetMove;
    private _tSail = serverTime;
    _lastD = _boat distance2D _dropWater;
    _tMove = serverTime;
    while { alive _boat && {canMove _boat} && {(_boat distance2D _dropWater) > 85} && {serverTime - _tSail < 1500} } do {
        sleep 4;
        private _d = _boat distance2D _dropWater;
        if (_d < _lastD - 35) then { _lastD = _d; _tMove = serverTime };
        if (serverTime - _tMove > 45) then {
            _tMove = serverTime;
            private _wp = (_rec getOrDefault ["route", [_dropWater]]) param [0, _dropWater];
            [_boat, "SX_fnc_navCmdMove", [_boat, _wp]] call SX_fnc_ownerDo;
        };
    };
    if (!alive _boat) exitWith { _rec set ["task", createHashMap] };
    [_boat, "SX_fnc_navCmdStop", [_boat]] call SX_fnc_ownerDo;

    // 4. Высадка на берег
    private _shoreLand = [_destPos, 350, 4, 0.35] call SX_fnc_landPos;
    if (_shoreLand isEqualTo []) then { _shoreLand = _destPos };
    _aboard = _aboard select { alive _x && {vehicle _x == _boat} };
    if (_aboard isNotEqualTo []) then {
        [_aboard select 0, "SX_fnc_navCmdUnload", [_aboard, _boat, _shoreLand]] call SX_fnc_ownerDo;
    };
    private _plIn = _aboard select { isPlayer _x };
    if (_plIn isNotEqualTo []) then { ["Берег! Покиньте катер."] remoteExecCall ["hint", _plIn] };

    private _tUn = serverTime;
    waitUntil {
        sleep 2;
        !alive _boat
        || {serverTime - _tUn > 35}
        || {((crew _boat) select { _x in _aboard && {alive _x} && {!isPlayer _x} }) isEqualTo []}
    };

    private _place = [_shoreLand] call SX_fnc_placeText;
    private _msg = format ["катер «%1» высадил десант (%2 чел.) на берег (%3)", _bName, count _aboard, _place];
    ["naval", getPosATL _boat, _msg, [["side", _side], ["objs", [_boat] + _aboard], ["scale", 2]]] call SX_fnc_event;
    [_side, _msg] call NF_fnc_eventSide;

    // 5. Возврат катера на патруль
    if (alive _boat) then {
        _rec set ["task", createHashMap];
        private _pt = [_rec] call SX_fnc_navPickPatrolPos;
        if (_pt isNotEqualTo []) then { [_rec, _pt, "patrol"] call SX_fnc_navSetMove };
    };
};

// [sideStr, grp, destPos] call SX_fnc_navalLanding -> ["ok"|"error", текст]
SX_fnc_navalLanding = {
    params [["_sideStr", "WEST", [""]], ["_grp", grpNull, [grpNull]], ["_destPos", [0, 0, 0], [[]]]];
    if (!isServer) exitWith { ["error", "запрос морского десанта обрабатывается на сервере"] };
    private _side = toUpper _sideStr;
    if !(_side in ["WEST", "EAST"]) exitWith { ["error", "у этой стороны нет десантных катеров"] };
    if (isNull _grp || {((units _grp) select { alive _x }) isEqualTo []}) exitWith {
        ["error", "в группе десанта нет живых бойцов"]
    };
    if (count _destPos < 2) exitWith { ["error", "не задана точка высадки"] };

    private _boats = SX_navalShips select {
        (_x get "side") == _side
        && {(_x get "kind") == "boat"}
        && {alive (_x get "obj")}
        && {canMove (_x get "obj")}
        && {(_x get "state") == "patrol"}
    };
    if (_boats isEqualTo []) exitWith { ["error", "свободных десантных катеров сейчас нет"] };

    private _grpPos = getPosATL (leader _grp);
    private _pickWater = [_grpPos, 2500, 2] call SX_fnc_navNearestWater;
    if (_pickWater isEqualTo []) exitWith {
        ["error", "группа слишком далеко от берега (нет воды глубиной от 2 м в радиусе 2,5 км)"]
    };

    private _dPos = [_destPos select 0, _destPos select 1, 0];
    private _dropWater = [_dPos, 3000, 2] call SX_fnc_navNearestWater;
    if (_dropWater isEqualTo []) exitWith {
        ["error", "точка назначения не у побережья — катер не сможет подойти к берегу"]
    };

    private _sorted = [_boats, [], { (_x get "obj") distance2D _pickWater }, "ASCEND"] call BIS_fnc_sortBy;
    private _rec = _sorted select 0;
    private _boat = _rec get "obj";
    private _distKm = (round ((_boat distance2D _pickWater) / 100)) / 10;
    private _etaMin = (ceil (((_boat distance2D _pickWater) / 1000) / 50 * 60)) max 1;

    _rec set ["task", createHashMapFromArray [["type", "landing"], ["grp", _grp], ["dest", _dPos]]];
    [_rec, _grp, _dPos, _pickWater, _dropWater] spawn SX_fnc_navRunLanding;

    ["ok", format ["катер «%1» вышел за группой (%2 км, подойдёт к берегу через ≈%3 мин), затем переход к %4.", _rec get "name", _distKm, _etaMin, [_dPos] call SX_fnc_placeText]]
};

// [sideStr, вид ("fire"|"landing"|"patrol"), данные] call SX_fnc_navalOrder — единая точка для генералов
SX_fnc_navalOrder = {
    params [["_sideStr", "WEST", [""]], ["_kind", "patrol", [""]], ["_data", []]];
    if (!isServer) exitWith { ["error", "приказ флоту отдаётся на сервере"] };
    private _side = toUpper _sideStr;
    switch (toLower _kind) do {
        case "fire": {
            private _pos = if (_data isEqualType [] && {count _data >= 2} && {(_data select 0) isEqualType 0}) then {
                _data
            } else {
                _data param [0, [0, 0, 0]]
            };
            private _mode = if (_data isEqualType [] && {count _data >= 2} && {(_data select 1) isEqualType ""}) then {
                _data select 1
            } else {
                "auto"
            };
            [_side, _pos, _mode, "штаб"] call SX_fnc_navalRequest
        };
        case "landing": {
            _data params [["_grp", grpNull], ["_dest", [0, 0, 0]]];
            [_side, _grp, _dest] call SX_fnc_navalLanding
        };
        case "patrol": {
            private _targetPt = if (_data isEqualType [] && {count _data >= 2} && {(_data select 0) isEqualType 0}) then { _data } else { [] };
            private _units = SX_navalShips select {
                (_x get "side") == _side && {alive (_x get "obj")} && {(_x get "state") in ["patrol", "standoff"]}
            };
            if (_units isEqualTo []) exitWith { ["error", "нет свободных единиц флота для смены района патруля"] };
            {
                private _pt = if (_targetPt isNotEqualTo []) then {
                    [_targetPt, 2000, if ((_x get "kind") == "ship") then { 12 } else { 4 }] call SX_fnc_seaPos
                } else {
                    [_x] call SX_fnc_navPickPatrolPos
                };
                if (_pt isNotEqualTo []) then {
                    _x set ["task", createHashMap];
                    [_x, _pt, "patrol"] call SX_fnc_navSetMove;
                };
            } forEach _units;
            ["ok", format ["флоту стороны (%1 ед.) назначен новый район патрулирования", count _units]]
        };
        default { ["error", format ["неизвестный вид морского приказа: %1", _kind]] };
    }
};

// [sideStr, fromPos] call SX_fnc_navalStatus -> сводка по каждому кораблю и катеру стороны
SX_fnc_navalStatus = {
    params [["_sideStr", "WEST", [""]], ["_fromPos", [], [[], objNull]]];
    private _side = toUpper _sideStr;
    if (_fromPos isEqualType objNull) then { _fromPos = getPosATL _fromPos };
    if (_fromPos isEqualTo []) then { _fromPos = _side call SX_fnc_basePos };

    private _units = SX_navalShips select { (_x get "side") == _side && {alive (_x get "obj")} };
    if (_units isEqualTo []) exitWith {
        private _pending = count (SX_navalRespawns select { (_x select 0) == _side });
        if (_pending > 0) then {
            format ["кораблей в строю нет, ожидается подход пополнения (%1 ед.)", _pending]
        } else {
            "кораблей и катеров в строю нет"
        }
    };

    private _lines = _units apply {
        private _obj = _x get "obj";
        private _pos = getPosATL _obj;
        private _km = (round ((_fromPos distance2D _pos) / 100)) / 10;
        private _rose = [_fromPos, _pos] call SX_fnc_navRose;
        private _stTxt = [_x get "state"] call SX_fnc_navStateText;
        private _kLabel = [_x] call SX_fnc_navKindLabel;
        if ((_x get "kind") == "ship") then {
            private _cr = [_x] call SX_fnc_navSyncCruise;
            format ["%1 «%2»: %3 км %4 от вас, %5, крылатых %6", _kLabel, _x get "name", _km, _rose, _stTxt, _cr]
        } else {
            format ["%1 «%2»: %3 км %4 от вас, %5", _kLabel, _x get "name", _km, _rose, _stTxt]
        }
    };
    _lines joinString "; "
};

// ---------------- автоматическая поддержка прибрежного боя (раз в 60 с) ----------------

SX_fnc_navAutoSupport = {
    {
        private _side = _x;
        private _freeShips = SX_navalShips select {
            (_x get "side") == _side
            && {(_x get "kind") == "ship"}
            && {alive (_x get "obj")}
            && {canMove (_x get "obj")}
            && {(_x get "state") == "patrol"}
            && {(_x getOrDefault ["shells", 0]) > 0}
        };
        if (_freeShips isNotEqualTo []) then {
            private _sideObj = _side call NF_fnc_sideObj;
            private _enemySide = (_side call NF_fnc_enemyOf) call NF_fnc_sideObj;
            private _contactPos = [];
            {
                if (_contactPos isEqualTo [] && {side _x == _sideObj}) then {
                    private _ld = leader _x;
                    if (alive _ld && {([_ld] call NF_fnc_utilBehaviour) == "COMBAT"}) then {
                        private _lp = getPosATL _ld;
                        // проверка близости к побережью (вода в пределах 6 км)
                        private _nearSea = false;
                        for "_a" from 0 to 315 step 45 do {
                            if (surfaceIsWater (_lp getPos [3000, _a]) || {surfaceIsWater (_lp getPos [5800, _a])}) exitWith { _nearSea = true };
                        };
                        if (_nearSea) then {
                            private _tgt = _ld findNearestEnemy _ld;
                            if (!isNull _tgt && {alive _tgt} && {side (group _tgt) == _enemySide} && {(_ld distance2D _tgt) < 2000}) then {
                                _contactPos = getPosATL _tgt;
                            };
                        };
                    };
                };
            } forEach allGroups;

            if (_contactPos isNotEqualTo []) then {
                private _byDist = [_freeShips, [], { (_x get "obj") distance2D _contactPos }, "ASCEND"] call BIS_fnc_sortBy;
                private _rec = _byDist select 0;
                private _ship = _rec get "obj";
                if ((_ship distance2D _contactPos) <= (SX_nav_cfg get "gunRange")) then {
                    [_rec, _contactPos] call SX_fnc_navFireGuns;
                } else {
                    private _stPos = [_contactPos, getPosATL _ship, _side, _ship] call SX_fnc_navFindStandoff;
                    if (_stPos isNotEqualTo [] && {(_ship distance2D _stPos) < 22000}) then {
                        _rec set ["task", createHashMapFromArray [
                            ["type", "standoff"], ["target", _contactPos], ["standoff", _stPos], ["by", "автоподдержка"]
                        ]];
                        [_rec, _stPos, "standoff"] call SX_fnc_navSetMove;
                        private _msg = format ["%1 «%2» следует на огневой рубеж для поддержки боя у %3", [_rec] call SX_fnc_navKindLabel, _rec get "name", [_contactPos] call SX_fnc_placeText];
                        ["naval", getPosATL _ship, _msg, [["side", _side], ["objs", [_ship]], ["scale", 1]]] call SX_fnc_event;
                        [_side, _msg] call NF_fnc_eventSide;
                    };
                };
            };
        };
    } forEach ["WEST", "EAST"];
};

// ---------------- основной серверный цикл (раз в 12 с) ----------------

SX_fnc_navRearmUnit = {
    params [["_rec", createHashMap]];
    private _obj = _rec get "obj";
    if (!alive _obj) exitWith {};
    [_obj, "setFuel", 1] call NF_fnc_netCall;
    [_obj, "setVehicleAmmo", 1] call NF_fnc_netCall;
    if ((_rec get "kind") == "ship") then {
        _rec set ["shells", SX_nav_cfg get "shellsMax"];
        private _cls = typeOf _obj;
        if (_cls in (SX_nav_cfg get "cruiseClasses")) then {
            private _cMax = SX_nav_cfg get "cruiseMax";
            _rec set ["cruise", _cMax];
            private _silo = _obj getVariable ["Silo Status", nil];
            if (!isNil "_silo" && {_silo isEqualType []} && {count _silo >= 3}) then {
                _obj setVariable ["Silo Status", [_cMax, _silo select 1, _cMax], true];
            };
        };
        _obj setVariable ["AI Torpedo", 6, true];
        _obj setVariable ["AI Harpoon", 8, true];
        _obj setVariable ["AI Decoy", 6, true];
    } else {
        _rec set ["shells", 8];
    };
    _rec set ["lastRearm", serverTime];
    [format ["%1 «%2» пополнил боезапас и топливо у своей ВМБ", [_rec] call SX_fnc_navKindLabel, _rec get "name"]] call SX_fnc_navLog;
};

SX_fnc_navTickUnit = {
    params [["_rec", createHashMap]];
    private _obj = _rec get "obj";
    private _side = _rec get "side";
    private _kind = _rec get "kind";
    private _uName = _rec get "name";

    // 1. Проверка гибели / потери хода экипажа
    if (isNull _obj || {!alive _obj} || {((crew _obj) select { alive _x }) isEqualTo []}) exitWith {
        if !(_rec getOrDefault ["deadHandled", false]) then {
            _rec set ["deadHandled", true];
            private _lPos = if (isNull _obj) then { _rec getOrDefault ["lastDeepPos", [0, 0, 0]] } else { getPosATL _obj };
            private _kLabel = [_rec] call SX_fnc_navKindLabel;
            private _msg = format ["потерян %1 «%2» (%3)", _kLabel, _uName, [_lPos] call SX_fnc_placeText];
            private _evObjs = if (isNull _obj) then { [] } else { [_obj] };
            ["naval", _lPos, _msg, [["side", _side], ["objs", _evObjs], ["scale", if (_kind == "ship") then { 3 } else { 1 }]]] call SX_fnc_event;
            [_side, _msg] call NF_fnc_eventSide;
            SX_navalRespawns pushBack [_side, _kind, serverTime + (SX_nav_cfg get "respawnDelay"), _uName];
        };
    };

    private _pos = getPosATL _obj;
    private _minDeep = if (_kind == "ship") then { 12 } else { 4 };
    if (surfaceIsWater _pos && {(getTerrainHeightASL _pos) <= (0 - _minDeep)}) then {
        _rec set ["lastDeepPos", [_pos select 0, _pos select 1, 0]];
    };
    if (_kind == "ship") then { [_rec] call SX_fnc_navSyncCruise };

    // 2. Пополнение у своей ВМБ (ближе 1500 м, раз в 5 минут)
    ([_side] call SX_fnc_navBaseInfo) params ["", "_bLand", "_bSea"];
    if (((_pos distance2D _bLand) <= (SX_nav_cfg get "rearmDist") || {(_pos distance2D _bSea) <= (SX_nav_cfg get "rearmDist")})
        && {(serverTime - (_rec getOrDefault ["lastRearm", 0])) >= (SX_nav_cfg get "rearmInterval")}) then {
        [_rec] call SX_fnc_navRearmUnit;
    };

    private _state = _rec get "state";
    // десант, стрельба и пуск управляются своими spawn-автоматами
    if (_state in ["landing", "fire", "cruise"]) exitWith {};

    // 3. Ведение по точкам маршрута
    private _route = _rec getOrDefault ["route", []];
    if (_route isEqualTo []) then {
        private _nextPt = [_rec] call SX_fnc_navPickPatrolPos;
        if (_nextPt isNotEqualTo []) then { [_rec, _nextPt, "patrol"] call SX_fnc_navSetMove };
        _route = _rec getOrDefault ["route", []];
    };
    if (_route isEqualTo []) exitWith {};

    private _wp = _route select 0;
    private _reachDist = if (_kind == "ship") then { 280 } else { 140 };
    if ((_pos distance2D _wp) <= _reachDist) exitWith {
        _route deleteAt 0;
        _rec set ["route", _route];
        _rec set ["stuckCount", 0];
        _rec set ["lastCheckPos", _pos];
        _rec set ["lastCheckTime", serverTime];

        if (_route isNotEqualTo []) then {
            [_obj, "SX_fnc_navCmdMove", [_obj, _route select 0]] call SX_fnc_ownerDo;
        } else {
            // прибыли в конечную точку
            if (_state == "standoff") then {
                private _task = _rec getOrDefault ["task", createHashMap];
                private _tPos = _task getOrDefault ["target", []];
                if (_tPos isNotEqualTo [] && {(_pos distance2D _tPos) <= ((SX_nav_cfg get "gunRange") + 500)}) then {
                    private _place = [_tPos] call SX_fnc_placeText;
                    private _arrMsg = format ["%1 «%2» вышел на огневой рубеж у %3", [_rec] call SX_fnc_navKindLabel, _uName, _place];
                    ["naval", _pos, _arrMsg, [["side", _side], ["objs", [_obj]], ["scale", 1]]] call SX_fnc_event;
                    [_side, _arrMsg] call NF_fnc_eventSide;
                    [_rec, _tPos] call SX_fnc_navFireGuns;
                } else {
                    _rec set ["task", createHashMap];
                    private _pt = [_rec] call SX_fnc_navPickPatrolPos;
                    if (_pt isNotEqualTo []) then { [_rec, _pt, "patrol"] call SX_fnc_navSetMove };
                };
            } else {
                private _pt = [_rec] call SX_fnc_navPickPatrolPos;
                if (_pt isNotEqualTo []) then { [_rec, _pt, "patrol"] call SX_fnc_navSetMove };
            };
        };
    };

    // 4. Разведение своих боевых кораблей, если сблизились ближе 3500 м на ходу
    if (_kind == "ship" && {_state == "patrol"}) then {
        private _spacing = SX_nav_cfg get "shipSpacing";
        private _clashIdx = SX_navalShips findIf {
            (_x get "side") == _side
            && {(_x get "kind") == "ship"}
            && {alive (_x get "obj")}
            && {(_x get "obj") != _obj}
            && {((_x get "obj") distance2D _obj) < (_spacing * 0.75)}
        };
        if (_clashIdx >= 0) then {
            private _other = (SX_navalShips select _clashIdx) get "obj";
            // отходит тот, у кого netId «старше», чтобы не расходились синхронно в одну сторону.
            // netId — строка ("2:345"), а '>' в SQF строки не сравнивает: порядок даёт sort массива строк.
            private _pair = [netId _obj, netId _other];
            _pair sort true;
            if ((_pair select 1) == (netId _obj) && {(netId _obj) != (netId _other)}) then {
                private _awayDir = _other getDir _obj;
                private _divert = [_pos getPos [_spacing, _awayDir], 1500, 12] call SX_fnc_seaPos;
                if (_divert isNotEqualTo []) then { [_rec, _divert, "patrol"] call SX_fnc_navSetMove };
            };
        };
    };

    // 5. Сторож застревания: не сдвинулся на 50 м за 90 с при приказе идти
    private _dt = serverTime - (_rec getOrDefault ["lastCheckTime", serverTime]);
    if (_dt >= (SX_nav_cfg get "stuckTime")) then {
        private _moved = _pos distance2D (_rec getOrDefault ["lastCheckPos", _pos]);
        _rec set ["lastCheckPos", _pos];
        _rec set ["lastCheckTime", serverTime];

        if (_moved < (SX_nav_cfg get "stuckDist")) then {
            private _sc = (_rec getOrDefault ["stuckCount", 0]) + 1;
            _rec set ["stuckCount", _sc];
            if (_sc >= 3) then {
                private _deep = _rec getOrDefault ["lastDeepPos", _pos];
                [format ["%1 «%2» трижды застрял на мели, перестановка на глубокую точку %3", [_rec] call SX_fnc_navKindLabel, _uName, _deep]] call SX_fnc_navLog;
                _obj setPosASL [_deep select 0, _deep select 1, 0];
                _obj setVelocity [0, 0, 0];
                _rec set ["stuckCount", 0];
            };
            private _altPt = if (_state == "standoff") then {
                private _tPos = (_rec getOrDefault ["task", createHashMap]) getOrDefault ["target", []];
                if (_tPos isNotEqualTo []) then { [_tPos, _pos, _side, _obj] call SX_fnc_navFindStandoff } else { [] }
            } else {
                [_rec] call SX_fnc_navPickPatrolPos
            };
            if (_altPt isNotEqualTo []) then {
                [_rec, _altPt, _state] call SX_fnc_navSetMove;
            };
        } else {
            _rec set ["stuckCount", 0];
        };
    };
};

// ---------------- запуск флота на сервере ----------------

if (isServer && {isNil "SX_navalLoop"}) then {
    SX_navalLoop = [] spawn {
        waitUntil { time > 5 };
        // даём SX_coreLoop выставить актуальное число HC для SX_fnc_budget
        sleep 2;
        // sx\dlcships.sqf к этому моменту уже дописал катера DLC в ручные списки — автопоиск их не дублирует
        call SX_fnc_navAutoScan;

        private _shipBudget = "ships" call SX_fnc_budget;
        private _boatBudget = "boats" call SX_fnc_budget;

        {
            private _side = _x;
            if (([_side, "ship"] call SX_fnc_navClassPool) isEqualTo []) then {
                private _noModMsg = format ["модов с боевыми кораблями не найдено — флот %1 состоит только из катеров", _side];
                [_noModMsg] call SX_fnc_navLog;
                [_side, _noModMsg] call NF_fnc_eventSide;
            } else {
                for "_i" from 1 to _shipBudget do {
                    [_side, "ship"] call SX_fnc_navSpawnUnit;
                    sleep 0.5;
                };
            };
            for "_j" from 1 to _boatBudget do {
                [_side, "boat"] call SX_fnc_navSpawnUnit;
                sleep 0.3;
            };
        } forEach ["WEST", "EAST"];

        [format ["флот развёрнут: всего единиц %1 (потолок: кораблей %2, катеров %3 на сторону)", count SX_navalShips, _shipBudget, _boatBudget]] call SX_fnc_navLog;

        private _lastAuto = serverTime;
        private _lastPub = -999;
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            // стартовая пауза (sx\hold.sqf): корабли заморожены — не считать их севшими на мель и не стрелять по берегу
            if (call SX_fnc_held) then {
                waitUntil { sleep 3; !(call SX_fnc_held) };
                { _x set ["lastCheckTime", serverTime]; _x set ["lastCheckPos", getPosATL (_x get "obj")] } forEach SX_navalShips;
                _lastAuto = serverTime;
            };
            // свой флот на карте игроков: имя, вид и место кораблей стороны игроков (раз в 24 с, массив из нескольких строк)
            if (serverTime - _lastPub >= 24) then {
                _lastPub = serverTime;
                private _pub = (SX_navalShips select { (_x get "side") == "WEST" && {alive (_x get "obj")} }) apply {
                    private _p = getPosATL (_x get "obj");
                    [_x get "name", [_x] call SX_fnc_navKindLabel, [round (_p select 0), round (_p select 1)], _x getOrDefault ["state", ""]]
                };
                if (_pub isNotEqualTo (missionNamespace getVariable ["SX_navalPub", []])) then {
                    SX_navalPub = _pub;
                    publicVariable "SX_navalPub";
                };
            };
            // обход всех единиц в реестре
            // «+массив» копирует и вложенные хэш-карты: отметки (deadHandled, маршрут, сторож мели) терялись,
            // потеря объявлялась каждые 12 с и каждый раз вставала в очередь пополнения. Копируем только сам список.
            { [_x] call SX_fnc_navTickUnit } forEach (SX_navalShips select { true });

            // чистка погибших записей из активного реестра
            SX_navalShips = SX_navalShips select { !(_x getOrDefault ["deadHandled", false]) };

            // обработка очереди пополнения потерянных кораблей/катеров (через 20 минут, если ВМБ не захвачена)
            private _due = SX_navalRespawns select { serverTime >= (_x select 2) };
            {
                _x params ["_rSide", "_rKind", "_rTime", "_rName"];
                if ([_rSide] call SX_fnc_navBaseSafe) then {
                    private _curCount = count (SX_navalShips select { (_x get "side") == _rSide && {(_x get "kind") == _rKind} });
                    private _cap = (if (_rKind == "ship") then { "ships" } else { "boats" }) call SX_fnc_budget;
                    if (_curCount < _cap) then {
                        private _newRec = [_rSide, _rKind, _rName] call SX_fnc_navSpawnUnit;
                        if (count _newRec > 0) then {
                            private _rMsg = format ["к ВМБ подошло пополнение флота: %1 «%2»", [_newRec] call SX_fnc_navKindLabel, _newRec get "name"];
                            [_rSide, _rMsg] call NF_fnc_eventSide;
                        };
                    };
                    SX_navalRespawns deleteAt (SX_navalRespawns find _x);
                } else {
                    // база под противником — откладываем проверку ещё на 3 минуты
                    _x set [2, serverTime + 180];
                };
            } forEach _due;

            // при появлении новых HC добираем единицы до поднятого потолка (если не ждут в очереди потерь)
            {
                private _s = _x;
                if ([_s] call SX_fnc_navBaseSafe) then {
                    private _sCap = "ships" call SX_fnc_budget;
                    private _sHave = (count (SX_navalShips select { (_x get "side") == _s && {(_x get "kind") == "ship"} }))
                                   + (count (SX_navalRespawns select { (_x select 0) == _s && {(_x select 1) == "ship"} }));
                    private _hasShipCls = ([_s, "ship"] call SX_fnc_navClassPool) isNotEqualTo [];
                    if (_hasShipCls && {_sHave < _sCap}) then { [_s, "ship"] call SX_fnc_navSpawnUnit };

                    private _bCap = "boats" call SX_fnc_budget;
                    private _bHave = (count (SX_navalShips select { (_x get "side") == _s && {(_x get "kind") == "boat"} }))
                                   + (count (SX_navalRespawns select { (_x select 0) == _s && {(_x select 1) == "boat"} }));
                    if (_bHave < _bCap) then { [_s, "boat"] call SX_fnc_navSpawnUnit };
                };
            } forEach ["WEST", "EAST"];

            // автоматическая поддержка прибрежного боя раз в 60 с
            if (serverTime - _lastAuto >= 60) then {
                _lastAuto = serverTime;
                call SX_fnc_navAutoSupport;
            };

            sleep 12;
        };
    };
};

// ---------------- свой флот на карте игрока (клиент) ----------------
// Сервер публикует SX_navalPub раз в 24 с: [[имя, вид, [x,y], состояние], …] кораблей стороны игроков. Маркеры локальные.
if (hasInterface && {isNil "SX_navalMarkLoop"}) then {
    SX_navalMarkLoop = [] spawn {
        private _made = [];
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            private _pub = missionNamespace getVariable ["SX_navalPub", []];
            private _now = [];
            {
                _x params [["_name", ""], ["_kind", ""], ["_p", []], ["_st", ""]];
                if (_p isEqualType [] && {count _p >= 2}) then {
                    private _m = format ["sx_nav_%1", _forEachIndex];
                    if !(_m in _made) then {
                        createMarkerLocal [_m, _p];
                        _m setMarkerTypeLocal "n_naval";
                        _m setMarkerColorLocal "ColorBLUFOR";
                        _m setMarkerSizeLocal [0.8, 0.8];
                        _made pushBack _m;
                    };
                    _m setMarkerPosLocal _p;
                    private _what = switch (_st) do {
                        case "cruise": { " · пуск ракеты" };
                        case "fire": { " · огонь по берегу" };
                        case "standoff": { " · выход на огневую" };
                        default { "" };
                    };
                    _m setMarkerTextLocal format ["%1 «%2»%3", _kind, _name, _what];
                    _now pushBack _m;
                };
            } forEach _pub;
            { deleteMarkerLocal _x } forEach (_made - _now);
            _made = _now;
            sleep 10;
        };
    };
};
