// «Южный крест» · слой SX — колонны снабжения к ПВО/ЗРК и огневым позициям (таблица слияния, строка 8).
// Снабжение Напфа (nf\supply.sqf — самолёт снабжения, nf\ammo.sqf — склады и грузовики по приказу генерала) остаётся как есть;
// это добавка «Южного креста»: колонна сама выходит к позиции ПВО или артиллерии генерала, у которой кончается боекомплект.
// Грузится на каждой машине; работает только на сервере.
//
// Как устроено
//   1. Раз в 90 с для каждой стороны (SX_sideW — роль "WEST", SX_sideE — роль "EAST") ищется группа генерала (A3W_groups,
//      A3W_gen этой стороны) категории ПВО/РЛС (A3W_cat air_defense, radar → пул a_ad) или артиллерии (artillery, missile →
//      пул a_arty), у которой доля боекомплекта ниже 70 % (NF_fnc_ammoFrac) и которая далеко от своего склада и базы.
//   2. Груз списывается из пула БК стороны сразу (сколько нужно цели с запасом, не больше 400 очков). Колонна выходит
//      с ближайшего живого склада стороны (NF_fnc_nearestDepot) или с главной базы (NF_fnc_basePos).
//   3. Пока до игроков далеко, колонна расчётная: точка ползёт по прямой к цели со скоростью дороги, юнитов нет. Когда игрок
//      ближе ~3 км к колонне или к ближайшим 1,5 км её пути — колонна становится настоящей: грузовик снабжения и машины охраны
//      с экипажами на ближайшей дороге, едут по дорогам к цели. Их можно перехватить. Если игроки снова далеко — колонна
//      опять расчётная (юниты убираются, место сохраняется).
//   4. Дошла — разгрузка 30 с, груз пополняет боекомплект машин цели (NF_fnc_ammoApply с бюджетом груза), остаток
//      возвращается в пул. Уничтожена — груз потерян, сторона без пополнения; событие в шину (SX_fnc_event, объекты — обломки)
//      и сводки генералов обеих сторон.
//   Расчётную колонну может перехватить противник рядом с её точкой (вероятность); событие в шину при этом НЕ пишется — по закону
//   шины событие только про объекты, реально созданные в игре. Об этом узнают только генералы из сводки.
//
// Колонны своей стороны (роль "WEST") видны на карте всегда; колонна противника — когда сторона игроков её обнаружила.
// Параметр лобби SX_convoys = 0 — выключено. Потолок настоящих колонн — по числу HC (SX_cv_cfg realMax).

if (!isServer) exitWith {};

if (isNil "SX_cv_cfg") then {
    SX_cv_cfg = createHashMapFromArray [
        ["every",       90],     // с: как часто сторона ищет, кому нужен БК
        ["tick",        10],     // с: шаг колонн
        // категории целей и их пулы БК; порядок — приоритет
        ["cats",        [["air_defense", "a_ad"], ["radar", "a_ad"], ["artillery", "a_arty"], ["missile", "a_arty"]]],
        ["fracMax",     0.7],    // доля БК цели, ниже которой выходит колонна
        ["minDist",     900],    // м: цель ближе к складу или базе — пополняется приказом rearm генерала, колонна не нужна
        ["perSide",     2],      // активных колонн на сторону
        ["loadMax",     400],    // очков БК в колонне
        ["loadMin",     10],     // меньше — не выезжать
        ["loadExtra",   1.15],   // запас к потребности цели
        ["speed",       9],      // м/с по дороге (около 32 км/ч)
        ["roadK",       1.35],   // дорога длиннее прямой во столько раз
        ["spawnDist",   3000],   // м: игрок ближе к колонне или к её пути — колонна настоящая
        ["ahead",       1500],   // м: сколько пути вперёд учитывать
        ["spawnClear",  450],    // м: не появляться ближе этого к игроку (ждём следующего шага)
        ["despawnDist", 4200],   // м: все игроки дальше — настоящая колонна снова расчётная
        ["despawnWait", 60],     // с: столько ждать вдали от игроков
        ["arrive",      180],    // м: прибыла к цели
        ["unload",      30],     // с: разгрузка
        ["serveR",      500],    // м: машины цели в таком радиусе от грузовика получают БК
        ["retarget",    200],    // м: цель сместилась — новая точка
        ["timeout",     3600],   // с: предел рейса; потом груз возвращается в пул
        ["stuck",       240],    // с без продвижения (настоящая): повтор приказа; игроков рядом нет — снова расчётная
        ["ambushR",     350],    // м: противник у расчётной колонны
        ["ambushP",     0.1],    // вероятность перехвата за проверку (раз в 20 с)
        ["cool",        600],    // с: пауза для цели после рейса
        ["realMax",     [1, 2, 3, 3]],   // настоящих колонн одновременно по числу HC (0, 1, 2, 3+)
        ["escorts",     [1, 1, 2, 2]],   // машин охраны в колонне по числу HC
        ["seeK",        1.5]     // knowsAbout стороны игроков, при котором колонна противника отмечается на карте
    ];
};
// классы: первый существующий. Перед ними — классы выбранной фракции (SX_fnc_cvFacScan), грузовики Напфа (NF_ammo_cfg trucks).
if (isNil "SX_cv_classes") then {
    SX_cv_classes = createHashMapFromArray [
        ["escort", createHashMapFromArray [
            ["WEST", ["rhsusf_m1043_w_m2", "CUP_B_HMMWV_M2_USA", "B_MRAP_01_hmg_F"]],
            ["EAST", ["rhs_tigr_sts_msv", "CUP_O_UAZ_MG_RU", "O_MRAP_02_hmg_F"]]
        ]],
        ["truck", createHashMapFromArray [
            ["WEST", ["B_Truck_01_ammo_F"]],
            ["EAST", ["rhs_kamaz5350_ammo_msv", "O_Truck_03_ammo_F"]]
        ]]
    ];
};
if (isNil "SX_convoys") then { SX_convoys = [] };
if (isNil "SX_cvSeq") then { SX_cvSeq = 0 };

SX_fnc_cvOn = { (["SX_convoys", 1] call SX_fnc_param) > 0 };

// ---------------------------------------------------------------- вспомогательное
// классы выбранных фракций: охрана — вооружённые машины состава ("light"), грузовик — машина фракции с transportAmmo
SX_fnc_cvFacScan = {
    {
        _x params ["_role", "_rKey", "_fKey"];
        private _esc = (_rKey call SX_fnc_setupRoster) getOrDefault ["light", []];
        private _fac = (missionNamespace getVariable ["SX_setup", createHashMap]) getOrDefault [_fKey, ""];
        private _trk = [];
        if (_fac != "" && {isClass (configFile >> "CfgFactionClasses" >> _fac)}) then {
            private _cond = format ["getNumber (_x >> 'scope') == 2 && {getText (_x >> 'faction') == '%1'} && {getNumber (_x >> 'transportAmmo') > 0} && {configName _x isKindOf 'Car'}", _fac];
            _trk = (_cond configClasses (configFile >> "CfgVehicles")) apply { configName _x };
        };
        if (_esc isNotEqualTo []) then { (SX_cv_classes get "escort") set [_role, _esc + ((SX_cv_classes get "escort") getOrDefault [_role, []])] };
        if (_trk isNotEqualTo []) then { (SX_cv_classes get "truck") set [_role, _trk + ((SX_cv_classes get "truck") getOrDefault [_role, []])] };
        ["CONVOY", format ["%1: охрана %2, грузовики %3 из фракции", _role, count _esc, count _trk]] call SX_fnc_log;
    } forEach [["WEST", "rosterP", "facP"], ["EAST", "rosterE", "facE"]];
};

// [роль, "escort"|"truck"] → класс или ""
SX_fnc_cvClass = {
    params ["_role", "_kind"];
    private _l = +((SX_cv_classes get _kind) getOrDefault [_role, []]);
    if (_kind == "truck" && {!isNil "NF_ammo_cfg"}) then { _l append ((NF_ammo_cfg get "trucks") getOrDefault [_role, []]) };
    [_l] call NF_fnc_firstClass
};

// расстояние от точки до отрезка в плоскости: [точка, начало, конец] → м
SX_fnc_cvSegDist = {
    params ["_p", "_a", "_b"];
    private _abx = (_b select 0) - (_a select 0);
    private _aby = (_b select 1) - (_a select 1);
    private _l2 = _abx * _abx + _aby * _aby;
    private _t = 0;
    if (_l2 > 0) then {
        _t = ((((_p select 0) - (_a select 0)) * _abx + ((_p select 1) - (_a select 1)) * _aby) / _l2) max 0 min 1;
    };
    [(_a select 0) + _abx * _t, (_a select 1) + _aby * _t] distance2D _p
};

SX_fnc_cvHc = { ((missionNamespace getVariable ["SX_hc", 0]) max 0) min 3 };

// игроки (живые, без HC)
SX_fnc_cvPlayers = { (call NF_fnc_utilPlayers) select { alive _x } };

// [колонна] → позиция сейчас (настоящая — по грузовику или первой живой машине)
SX_fnc_cvPos = {
    params ["_c"];
    if ((_c get "state") in ["real", "unload", "back"]) then {
        private _v = (_c get "vehs") select { !isNull _x };
        private _t = _c get "truck";
        if (!isNull _t) exitWith { getPosATL _t };
        if (_v isNotEqualTo []) exitWith { getPosATL (_v select 0) };
        _c get "vpos"
    } else {
        _c get "vpos"
    }
};

// [группа цели] → позиция её первой машины или командира; [] — цели нет
SX_fnc_cvTgtPos = {
    params ["_g"];
    if (isNull _g || {({ alive _x } count units _g) == 0}) exitWith { [] };
    private _vs = _g call NF_fnc_ammoVehs;
    if (_vs isNotEqualTo []) exitWith { getPosATL (_vs select 0) };
    getPosATL (leader _g)
};

// маркер колонны: свои — всегда, противник — когда обнаружен
SX_fnc_cvMark = {
    params ["_c", ["_show", true]];
    private _mk = format ["sx_cv_%1", _c get "id"];
    if (!_show) exitWith { if (_mk in allMapMarkers) then { deleteMarker _mk } };
    private _p = [_c] call SX_fnc_cvPos;
    private _own = (_c get "side") == "WEST";
    if !(_mk in allMapMarkers) then {
        createMarker [_mk, _p];
        _mk setMarkerType (["o_support", "b_support"] select _own);
        _mk setMarkerColor (["ColorRed", "ColorBlue"] select _own);
        _mk setMarkerText (if (_own) then { format ["Колонна БК → G%1", _c get "gid"] } else { "Колонна противника" });
    } else {
        if ((getMarkerPos _mk) distance2D _p > 50) then { _mk setMarkerPos _p };
    };
};

// путевая точка колонны (у владельца группы)
SX_fnc_cvWpLocal = {
    params ["_g", "_p"];
    if (isNull _g || {!local _g}) exitWith {};
    for "_i" from ((count waypoints _g) - 1) to 0 step -1 do { deleteWaypoint [_g, _i] };
    if (_p isEqualTo []) exitWith {};
    private _w = _g addWaypoint [[_p select 0, _p select 1, 0], 0];
    _w setWaypointType "MOVE";
    _w setWaypointBehaviour "SAFE";
    _w setWaypointCombatMode "YELLOW";
    _w setWaypointSpeed "NORMAL";
    _w setWaypointFormation "COLUMN";
    _w setWaypointCompletionRadius 40;
    _g setCurrentWaypoint _w;
};
SX_fnc_cvWp = {
    params ["_g", "_p"];
    if (isNull _g) exitWith {};
    [_g, "SX_fnc_cvWpLocal", [_g, _p]] call SX_fnc_ownerDo;
};

// ---------------------------------------------------------------- настоящая колонна
// [колонна] → true, если машины созданы
SX_fnc_cvSpawn = {
    params ["_c"];
    private _role = _c get "side";
    private _p0 = _c get "vpos";
    private _to = _c get "to";
    private _dir = _p0 getDir _to;
    private _escCls = [_role, "escort"] call SX_fnc_cvClass;
    private _trkCls = [_role, "truck"] call SX_fnc_cvClass;
    if (_trkCls == "") exitWith { false };
    // ближайшая дорога (не полоса аэродрома)
    private _start = _p0;
    private _roads = (_p0 nearRoads 400) apply { [_x distance2D _p0, _x] };
    _roads sort true;
    {
        private _rp = getPosATL (_x select 1);
        private _rw = false;
        if (!isNil "NF_fnc_onRunway") then { _rw = [_rp, 50] call NF_fnc_onRunway };
        if (!_rw && {!surfaceIsWater _rp}) exitWith { _start = _rp };
    } forEach _roads;
    if (surfaceIsWater _start) exitWith { false };
    // охрана впереди, грузовик, остальная охрана сзади; колонна вытянута назад от направления движения
    private _nEsc = (SX_cv_cfg get "escorts") select (call SX_fnc_cvHc);
    private _line = [];
    if (_escCls != "") then { _line pushBack _escCls };
    _line pushBack _trkCls;
    if (_escCls != "") then { for "_i" from 2 to _nEsc do { _line pushBack _escCls } };
    private _grp = createGroup [_role call NF_fnc_sideObj, true];
    private _vehs = [];
    private _truck = objNull;
    {
        private _cls = _x;
        private _p = _start getPos [_forEachIndex * 28, _dir + 180];
        private _e = _p findEmptyPosition [0, 40, _cls];
        if (_e isNotEqualTo []) then { _p = _e };
        private _v = createVehicle [_cls, [_p select 0, _p select 1, 0], [], 0, "NONE"];
        if (!isNull _v) then {
            _v setDir _dir;
            createVehicleCrew _v;
            private _crew = crew _v;
            if (_crew isNotEqualTo []) then {
                private _old = group (_crew select 0);
                _crew joinSilent _grp;
                if (!isNull _old && {_old != _grp} && {(units _old) isEqualTo []}) then { deleteGroup _old };
            };
            _v setVariable ["SX_convoy", _c get "id", true];
            _v limitSpeed 50;
            _vehs pushBack _v;
            if (_cls == _trkCls && {isNull _truck}) then { _truck = _v };
        };
    } forEach _line;
    if (isNull _truck || {(units _grp) isEqualTo []}) exitWith {
        { private _v = _x; { _v deleteVehicleCrew _x } forEach (crew _v); deleteVehicle _v } forEach _vehs;
        deleteGroup _grp;
        false
    };
    // груз считает миссия: движок бесплатно не пополняет, не заправляет и не чинит
    _truck setAmmoCargo 0;
    _truck setFuelCargo 0;
    _truck setRepairCargo 0;
    _grp deleteGroupWhenEmpty true;
    [_grp] call SX_fnc_noHC;                                  // сервер ведёт колонну сам
    _grp setVariable ["SX_role", "convoy", true];
    _grp setVariable ["lambs_danger_disableGroupAI", true, true];
    { _x setVariable ["lambs_danger_disableAI", true, true]; _x allowFleeing 0 } forEach (units _grp);
    private _lead = effectiveCommander (_vehs select 0);
    if (!isNull _lead) then { _grp selectLeader _lead };
    _grp setFormation "COLUMN";
    _grp setBehaviour "SAFE";
    _grp setCombatMode "YELLOW";
    _c set ["grp", _grp];
    _c set ["vehs", _vehs];
    _c set ["truck", _truck];
    _c set ["state", "real"];
    _c set ["tProg", time];
    _c set ["dProg", _truck distance2D _to];
    _c set ["tFar", -1];
    [_grp, _to] call SX_fnc_cvWp;
    ["CONVOY", format ["#%1 %2 стала настоящей у %3: %4 + охрана %5", _c get "id", _role, [_start] call SX_fnc_placeText, _trkCls, (count _vehs) - 1]] call SX_fnc_log;
    true
};

// настоящую колонну — снова в расчёт (юниты убираются)
SX_fnc_cvDespawn = {
    params ["_c", ["_toState", "virt"]];
    _c set ["vpos", [_c] call SX_fnc_cvPos];
    private _grp = _c getOrDefault ["grp", grpNull];
    { private _v = _x; if (!isNull _v) then { { _v deleteVehicleCrew _x } forEach (crew _v); deleteVehicle _v } } forEach (_c getOrDefault ["vehs", []]);
    if (!isNull _grp) then { { deleteVehicle _x } forEach (units _grp) };
    _c set ["vehs", []];
    _c set ["truck", objNull];
    _c set ["grp", grpNull];
    _c set ["state", _toState];
    _c set ["tMove", time];
};

// ---------------------------------------------------------------- исходы
// груз → цели. [колонна, настоящая?]
SX_fnc_cvDeliver = {
    params ["_c", "_real"];
    private _role = _c get "side";
    private _g = _c get "tgt";
    private _pool = _c get "pool";
    private _load = floor ((_c get "load") max 0);
    private _vehs = if (isNull _g) then { [] } else { _g call NF_fnc_ammoVehs };
    if (_real && {!isNull (_c get "truck")}) then {
        private _t = _c get "truck";
        _vehs = _vehs select { _x distance2D _t <= (SX_cv_cfg get "serveR") };
    };
    private _used = 0;
    private _nFull = 0;
    private _nPart = 0;
    private _left = _load;
    if (_vehs isNotEqualTo [] && {_load > 0}) then {
        private _res = [_g, _vehs, _role, _load, _pool, false] call NF_fnc_ammoApply;
        _used = _res select 0;
        _nFull = _res select 2;
        _nPart = _res select 3;
        _left = floor ((_res select 5) max 0);
        if (_used > 0) then { _g setVariable ["NF_rearmT", time + 120] };
    };
    if (_left > 0) then { [_role, _pool, _left, "остаток груза колонны"] call NF_fnc_ammoPay };
    _c set ["load", 0];
    if (!isNull _g) then { _g setVariable ["SX_cvT", time + (SX_cv_cfg get "cool")] };
    private _name = _pool call NF_fnc_ammoName;
    [_role, format ["Колонна снабжения прибыла к G%1: пополнено на %2 очков «%3» (машин полностью %4, частично %5), остаток %6 возвращён в пул",
        _c get "gid", _used, _name, _nFull, _nPart, _left]] call NF_fnc_eventSide;
    ["CONVOY", format ["#%1 %2 доставила к G%3 (%4): потрачено %5, возврат %6", _c get "id", _role, _c get "gid", ["расчёт", "настоящая"] select _real, _used, _left]] call SX_fnc_log;
    if (_real) then {
        private _t = _c get "truck";
        private _pos = getPosATL _t;
        private _wit = count ((call SX_fnc_cvPlayers) select { _x distance2D _pos < 1500 });
        if (_wit > 0) then {
            ["convoy", _pos, "Колонна снабжения доставила боеприпасы на позицию", [["side", _role], ["witnesses", _wit], ["objs", (_c get "vehs") select { !isNull _x }], ["scale", 1]]] call SX_fnc_event;
        };
    };
};

// груз потерян. [колонна, причина, настоящая?]
SX_fnc_cvLost = {
    params ["_c", "_why", "_real"];
    private _role = _c get "side";
    private _lost = floor ((_c get "load") max 0);
    _c set ["load", 0];
    private _name = (_c get "pool") call NF_fnc_ammoName;
    private _pos = [_c] call SX_fnc_cvPos;
    private _place = [_pos] call SX_fnc_placeText;
    [_role, format ["Колонна снабжения к G%1 %2 (%3): потеряно %4 очков «%5», цель осталась без пополнения", _c get "gid", _why, _place, _lost, _name]] call NF_fnc_eventSide;
    [_role call NF_fnc_enemyOf, format ["Колонна снабжения противника %1 (%2)", _why, _place]] call NF_fnc_eventSide;
    ["CONVOY", format ["#%1 %2 %3 (%4): потеряно %5 %6", _c get "id", _role, _why, ["расчёт", "настоящая"] select _real, _lost, _c get "pool"]] call SX_fnc_log;
    if (_real) then {
        // событие в шину — только с настоящими объектами (обломки, брошенные машины)
        private _objs = (_c get "vehs") select { !isNull _x };
        private _wit = count ((call SX_fnc_cvPlayers) select { _x distance2D _pos < 2000 });
        ["convoy", _pos, format ["Колонна снабжения %1", _why], [["side", _role], ["witnesses", _wit], ["objs", _objs], ["scale", [1, 2] select (_wit > 3)]]] call SX_fnc_event;
    };
    private _g = _c get "tgt";
    if (!isNull _g) then { _g setVariable ["SX_cvT", time + 180] };
};

// ---------------------------------------------------------------- план: кому нужна колонна
SX_fnc_cvPlan = {
    params ["_role"];
    private _cfg = SX_cv_cfg;
    private _gens = _role call NF_fnc_gensOf;
    if (_gens isEqualTo []) exitWith {};
    private _active = SX_convoys select { (_x get "side") == _role && {(_x get "state") in ["virt", "real", "unload"]} };
    if (count _active >= (_cfg get "perSide")) exitWith {};
    private _busy = _active apply { _x get "tgt" };
    private _cats = _cfg get "cats";
    private _cand = [];
    {
        private _g = _y;
        if (isNull _g) then { continue };
        if !((_g getVariable ["A3W_gen", ""]) in _gens) then { continue };
        private _ci = _cats findIf { (_x select 0) == (_g getVariable ["A3W_cat", ""]) };
        if (_ci < 0) then { continue };
        if (_g in _busy) then { continue };
        if ((_g getVariable ["NF_rearmT", 0]) > time || {(_g getVariable ["SX_cvT", 0]) > time}) then { continue };
        if !(alive leader _g) then { continue };
        private _vehs = _g call NF_fnc_ammoVehs;
        if (_vehs isEqualTo []) then { continue };
        private _frac = 1;
        { _frac = _frac min (_x call NF_fnc_ammoFrac) } forEach _vehs;
        if (_frac > (_cfg get "fracMax")) then { continue };
        private _pool = (_cats select _ci) select 1;
        private _need = [_g, _vehs, _pool] call NF_fnc_ammoNeed;
        if (_need < 1) then { continue };
        private _tp = getPosATL (_vehs select 0);
        private _from = _role call NF_fnc_basePos;
        private _fromTxt = "с главной базы";
        ([_tp, _role] call NF_fnc_nearestDepot) params ["_dep", "_dd"];
        if (!(_dep isEqualType objNull) && {_dd < (_from distance2D _tp)}) then {
            _from = +(_dep get "pos");
            _fromTxt = format ["со склада №%1", _dep get "id"];
        };
        if ((_from distance2D _tp) < (_cfg get "minDist")) then { continue };
        _cand pushBack [_ci, _frac, count _cand, [_g, _pool, _need, _from, _fromTxt, _tp]];
    } forEach (missionNamespace getVariable ["A3W_groups", createHashMap]);
    if (_cand isEqualTo []) exitWith {};
    _cand sort true;                                   // сначала ПВО, затем у кого меньше БК (третье — номер, чтобы не сравнивать группы)
    (_cand select 0) params ["_ci", "_frac", "", "_rest"];
    _rest params ["_g", "_pool", "_need", "_from", "_fromTxt", "_tp"];
    private _have = floor ([_role, _pool] call NF_fnc_ammoPool);
    private _load = (ceil (_need * (_cfg get "loadExtra"))) min (_cfg get "loadMax") min _have;
    if (_load < (_cfg get "loadMin")) exitWith {
        if ((_g getVariable ["SX_cvPoorT", 0]) < time) then {
            _g setVariable ["SX_cvPoorT", time + 900];
            [_role, format ["G%1 (%2) просит боекомплект, но пул «%3» пуст (%4) — колонна не выйдет, закажите снабжение", _g getVariable ["A3W_id", 0],
                _g getVariable ["A3W_cat", ""], _pool call NF_fnc_ammoName, _have]] call NF_fnc_eventSide;
        };
    };
    [_role, _pool, -_load, "груз колонны снабжения"] call NF_fnc_ammoPay;
    SX_cvSeq = SX_cvSeq + 1;
    private _c = createHashMapFromArray [
        ["id", SX_cvSeq], ["side", _role], ["tgt", _g], ["gid", _g getVariable ["A3W_id", 0]], ["cat", _g getVariable ["A3W_cat", ""]],
        ["pool", _pool], ["load", _load], ["from", [_from select 0, _from select 1, 0]], ["to", [_tp select 0, _tp select 1, 0]],
        ["vpos", [_from select 0, _from select 1, 0]], ["state", "virt"], ["t0", time], ["tMove", time],
        ["grp", grpNull], ["vehs", []], ["truck", objNull], ["tProg", time], ["dProg", 1e9], ["tFar", -1], ["tUnload", -1],
        ["tCrewLost", -1], ["tick", 0]
    ];
    SX_convoys pushBack _c;
    private _km = ((_from distance2D _tp) * (_cfg get "roadK")) / 1000;
    private _min = ceil ((_km * 1000 / (_cfg get "speed")) / 60);
    [_role, format ["Колонна снабжения вышла %1 к G%2 (%3, БК %4): везёт %5 очков «%6», путь около %7 км, около %8 мин",
        _fromTxt, _c get "gid", _c get "cat", (str (round (_frac * 100))) + "%", _load, _pool call NF_fnc_ammoName, (round (_km * 10)) / 10, _min]] call NF_fnc_eventSide;
    ["CONVOY", format ["#%1 %2 → G%3 (%4) %5: груз %6 %7, %8 км", _c get "id", _role, _c get "gid", _c get "cat", _fromTxt, _load, _pool, (round (_km * 10)) / 10]] call SX_fnc_log;
};

// ---------------------------------------------------------------- шаг одной колонны
SX_fnc_cvStep = {
    params ["_c"];
    private _cfg = SX_cv_cfg;
    private _state = _c get "state";
    private _role = _c get "side";
    private _g = _c get "tgt";
    private _players = call SX_fnc_cvPlayers;
    _c set ["tick", (_c get "tick") + 1];

    // ---- возвращается без груза: убрать, когда игроков рядом нет или доехала
    if (_state == "back") exitWith {
        private _vs = (_c get "vehs") select { !isNull _x && {alive _x} && {({ alive _x } count crew _x) > 0} };
        private _p = [_c] call SX_fnc_cvPos;
        private _far = (_players findIf { _x distance2D _p < (_cfg get "despawnDist") }) < 0;
        if (_vs isEqualTo [] || {_far} || {_p distance2D (_c get "from") < 150} || {time - (_c get "t0") > 2 * (_cfg get "timeout")}) then {
            // живые машины с экипажем убираются; обломки и брошенное оставляем уборке
            { private _v = _x; { _v deleteVehicleCrew _x } forEach (crew _v); deleteVehicle _v } forEach (_vs select { _far || {_x distance2D (_c get "from") < 150} });
            private _grp = _c get "grp";
            if (!isNull _grp && {_far}) then { { deleteVehicle _x } forEach ((units _grp) select { isNull objectParent _x }) };
            [_c, false] call SX_fnc_cvMark;
            _c set ["state", "done"];
        };
    };

    // ---- общий предел рейса
    if (time - (_c get "t0") > (_cfg get "timeout")) exitWith {
        private _back = floor ((_c get "load") max 0);
        if (_back > 0) then { [_role, _c get "pool", _back, "колонна не доехала"] call NF_fnc_ammoPay };
        _c set ["load", 0];
        [_role, format ["Колонна снабжения к G%1 не доехала за %2 мин — груз %3 возвращён в пул", _c get "gid", round ((_cfg get "timeout") / 60), _back]] call NF_fnc_eventSide;
        if (_state == "virt") then { [_c, false] call SX_fnc_cvMark; _c set ["state", "done"] } else {
            _c set ["state", "back"];
            [_c get "grp", _c get "from"] call SX_fnc_cvWp;
        };
    };

    // ---- цель
    private _tp = [_g] call SX_fnc_cvTgtPos;
    if (_tp isEqualTo []) exitWith {
        private _back = floor ((_c get "load") max 0);
        if (_back > 0) then { [_role, _c get "pool", _back, "цель колонны потеряна"] call NF_fnc_ammoPay };
        _c set ["load", 0];
        [_role, format ["Группа G%1 потеряна — колонна снабжения возвращается, груз %2 вернулся в пул", _c get "gid", _back]] call NF_fnc_eventSide;
        if (_state == "virt") then { [_c, false] call SX_fnc_cvMark; _c set ["state", "done"] } else {
            _c set ["state", "back"];
            [_c get "grp", _c get "from"] call SX_fnc_cvWp;
        };
    };
    private _retarget = (_tp distance2D (_c get "to")) > (_cfg get "retarget");
    if (_retarget) then { _c set ["to", [_tp select 0, _tp select 1, 0]] };
    private _to = _c get "to";

    // ---- расчётная колонна
    if (_state == "virt") exitWith {
        private _dt = (time - (_c get "tMove")) max 0;
        _c set ["tMove", time];
        private _vp = _c get "vpos";
        private _d = _vp distance2D _to;
        private _step = ((_cfg get "speed") * _dt) / (_cfg get "roadK");
        if (_step >= _d - (_cfg get "arrive")) exitWith {
            _c set ["vpos", +_to];
            [_c, false] call SX_fnc_cvDeliver;
            [_c, false] call SX_fnc_cvMark;
            _c set ["state", "done"];
        };
        _vp = _vp getPos [_step, _vp getDir _to];
        _vp = [_vp select 0, _vp select 1, 0];
        _c set ["vpos", _vp];
        // перехват расчётной колонны противником (раз в два шага)
        if ((_c get "tick") mod 2 == 0 && {[_vp, _role call NF_fnc_enemyOf, _cfg get "ambushR"] call NF_fnc_ammoGroupNear} && {random 1 < (_cfg get "ambushP")}) exitWith {
            [_c, "перехвачена противником", false] call SX_fnc_cvLost;
            [_c, false] call SX_fnc_cvMark;
            _c set ["state", "done"];
        };
        if (_role == "WEST") then { [_c] call SX_fnc_cvMark };
        // игроки рядом с колонной или с её путём — сделать настоящей
        private _ahead = _vp getPos [(_cfg get "ahead") min (_vp distance2D _to), _vp getDir _to];
        private _near = (_players findIf { ([getPosATL _x, _vp, _ahead] call SX_fnc_cvSegDist) < (_cfg get "spawnDist") }) >= 0;
        if (_near) then {
            private _real = { (_x get "state") in ["real", "unload", "back"] && {(_x get "vehs") isNotEqualTo []} } count SX_convoys;
            private _clear = (_players findIf { _x distance2D _vp < (_cfg get "spawnClear") }) < 0;
            if (_clear && {_real < ((_cfg get "realMax") select (call SX_fnc_cvHc))} && {!(missionNamespace getVariable ["NF_perfBuyBlock", false])}) then {
                [_c] call SX_fnc_cvSpawn;
            };
        };
    };

    // ---- настоящая колонна
    private _truck = _c get "truck";
    private _grp = _c get "grp";
    if (isNull _truck || {!alive _truck}) exitWith {
        [_c, "уничтожена", true] call SX_fnc_cvLost;
        [_c, false] call SX_fnc_cvMark;
        _c set ["state", "back"];
        if (!isNull _grp) then { [_grp, _c get "from"] call SX_fnc_cvWp };
    };
    // экипаж грузовика погиб или бросил машину (захват) дольше минуты — груз потерян
    private _crewOk = ((crew _truck) findIf { alive _x && {(side group _x) == (_role call NF_fnc_sideObj)} }) >= 0;
    if (!_crewOk) then {
        if ((_c get "tCrewLost") < 0) then { _c set ["tCrewLost", time] };
    } else {
        _c set ["tCrewLost", -1];
    };
    if (!_crewOk && {time - (_c get "tCrewLost") > 60}) exitWith {
        [_c, "остановлена: экипаж грузовика погиб или машина захвачена", true] call SX_fnc_cvLost;
        [_c, false] call SX_fnc_cvMark;
        _c set ["state", "back"];
        if (!isNull _grp) then { [_grp, _c get "from"] call SX_fnc_cvWp };
    };
    private _p = getPosATL _truck;
    // карта: свои — всегда, противник — если сторона игроков знает о колонне
    if (_role == "WEST" || {(SX_sideW knowsAbout _truck) >= (_cfg get "seeK")}) then { [_c] call SX_fnc_cvMark };
    // прибытие и разгрузка
    if (_state == "unload") exitWith {
        if (time - (_c get "tUnload") >= (_cfg get "unload")) then {
            [_c, true] call SX_fnc_cvDeliver;
            [_c, false] call SX_fnc_cvMark;
            _c set ["state", "back"];
            [_grp, _c get "from"] call SX_fnc_cvWp;
        };
    };
    if ((_p distance2D _to) < (_cfg get "arrive")) exitWith {
        _c set ["state", "unload"];
        _c set ["tUnload", time];
        [_grp, []] call SX_fnc_cvWp;
    };
    if (_retarget) then { [_grp, _to] call SX_fnc_cvWp };
    // продвижение
    private _d = _p distance2D _to;
    if (_d < (_c get "dProg") - 80) then { _c set ["dProg", _d]; _c set ["tProg", time] };
    private _far = (_players findIf { _x distance2D _p < (_cfg get "despawnDist") }) < 0;
    if (_far) then { if ((_c get "tFar") < 0) then { _c set ["tFar", time] } } else { _c set ["tFar", -1] };
    // игроков давно нет рядом — снова расчётная (только целая колонна на ходу)
    if (_far && {time - (_c get "tFar") > (_cfg get "despawnWait")} && {canMove _truck}) exitWith {
        ["CONVOY", format ["#%1 %2: игроки далеко — колонна снова расчётная", _c get "id", _role]] call SX_fnc_log;
        [_c, "virt"] call SX_fnc_cvDespawn;
    };
    if (time - (_c get "tProg") > (_cfg get "stuck")) then {
        _c set ["tProg", time];
        if (_far && {canMove _truck}) then {
            ["CONVOY", format ["#%1 %2: застряла вдали от игроков — снова расчётная", _c get "id", _role]] call SX_fnc_log;
            [_c, "virt"] call SX_fnc_cvDespawn;
        } else {
            [_grp, _to] call SX_fnc_cvWp;
        };
    };
};

// ---------------------------------------------------------------- сохранение
// В записи — только груз в пути [[роль, пул, очки], …]. При загрузке он возвращается в пулы: колонны не переживают загрузку,
// а пулы в сохранении уже без этого груза.
SX_fnc_cvSave = {
    (SX_convoys select { (_x get "state") in ["virt", "real", "unload"] && {(_x get "load") > 0} }) apply { [_x get "side", _x get "pool", floor (_x get "load")] }
};
SX_fnc_cvLoad = {
    params [["_v", [], [[]]]];
    {
        if (_x isEqualType [] && {count _x == 3}) then {
            _x params [["_role", "", [""]], ["_pool", "", [""]], ["_n", 0, [0]]];
            if (_role != "" && {_pool != ""} && {_n > 0}) then { [_role, _pool, _n, "груз колонны из сохранения"] call NF_fnc_ammoPay };
        };
    } forEach _v;
};
SX_saveHooks pushBack ["convoys", "SX_fnc_cvSave", "SX_fnc_cvLoad"];

// ---------------------------------------------------------------- цикл
if (isNil "SX_cvLoop") then {
    SX_cvLoop = [] spawn {
        waitUntil { sleep 5; time > 30 };
        if !(call SX_fnc_cvOn) exitWith { ["CONVOY", "колонны выключены параметром SX_convoys"] call SX_fnc_log };
        if (isNil "NF_fnc_ammoApply" || {isNil "NF_fnc_ammoPay"}) exitWith { ["CONVOY", "нет nf\ammo.sqf — колонны не работают"] call SX_fnc_log };
        call SX_fnc_cvFacScan;
        private _tPlan = time + 30;
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            sleep (SX_cv_cfg get "tick");
            if (call NF_fnc_warOn) then {
                if (time > _tPlan) then {
                    _tPlan = time + (SX_cv_cfg get "every");
                    { isNil { [_x] call SX_fnc_cvPlan } } forEach ["WEST", "EAST"];
                };
            };
            {
                private _c = _x;
                // шаг атомарный: пулы и состояние колонны не должны меняться посреди шага
                isNil { [_c] call SX_fnc_cvStep };
            } forEach (+SX_convoys);
            SX_convoys = SX_convoys select { (_x get "state") != "done" };
        };
    };
};
