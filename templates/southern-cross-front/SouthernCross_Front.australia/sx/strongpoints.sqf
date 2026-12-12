// «Южный крест» · слой SX — опорные пункты: 31 район старого «Южного креста» как мелкие цели отряда внутри секторов фронта.
// Грузится на КАЖДОЙ машине: автомат живёт на сервере, строки меню и метки разведки — у клиентов.
//
// Как устроено:
//   — пункт стоит на месте района ЮК (якорь → сухая ровная точка рядом); чей он — решает клетка фронта под ним (NF_fnc_ownerAt);
//   — у пункта в клетке противника есть малый гарнизон стороны SX_sideE. Он появляется, когда игрок ближе 1,5 км, и убирается,
//     когда все игроки дальше 2 км. Потери запоминаются: вернётся столько бойцов, сколько выжило;
//   — захват (как «захват центра за 60 с» в ЮК): бойцы отряда игроков в 120 м от центра, живых врагов в 200 м нет — 60 с;
//   — награда: очки в пул лагеря игроков, репутация отряда и разведка — метки противника в 2,5 км на 10 минут;
//   — взятый пункт держится за игроками 40 мин; потом, если клетка всё ещё за противником, он снова занимает пункт.
// Фронт пункт не двигает: фронт двигают генералы (nf\front.sqf).
//
// Публичное:
//   SX_spView (все машины) — [[id, название, [x,y], состояние "EAST"|"WEST"|"HELD"|"", захват с], …]
//   [игрок, id] remoteExecCall ["SX_fnc_spTaskReq", 2] — взять пункт заданием отряда
//   SX_spHooks (сервер) — { params ["_id", "_title", "_pos"]; } — зовётся после захвата
// Выключатель: параметр лобби SX_strongpoints (0 — выкл).

SX_feat set ["strongpoints", (["SX_strongpoints", 1] call SX_fnc_param) > 0 && {!(missionNamespace getVariable ["AW_warOnly", false])}];   // «только война» — без них
// гарнизонов одновременно (0 HC, 1 HC, 2 HC, 3+ HC)
SX_budgetTable set ["spGarrison", [2, 3, 4, 5]];

if (isNil "SX_sp_cfg") then {
    SX_sp_cfg = createHashMapFromArray [
        ["tick",         5],      // с: шаг автомата
        ["spawnDist",    1500],   // м: игрок ближе — гарнизон появляется
        ["despawnDist",  2000],   // м: все игроки дальше — гарнизон убирается
        ["hiddenWait",   45],     // с: сколько ждать, что место появления никто не видит; потом — всё равно
        ["capR",         120],    // м: бойцы отряда в этом радиусе от центра захватывают
        ["enemyR",       200],    // м: живой враг в этом радиусе мешает захвату
        ["capTime",      60],     // с: время захвата
        ["holdTime",     2400],   // с: сколько пункт держится за игроками
        ["intelR",       2500],   // м: радиус разведки после захвата
        ["intelTime",    600],    // с: столько живут метки разведки
        ["garMin",       4],      // бойцов в гарнизоне малого пункта
        ["garMax",       7],
        ["staticChance", 0.5],    // доля гарнизонов с пулемётом на станке
        ["respawnGap",   120],    // с: после ухода гарнизона снова не раньше
        ["pubEvery",     10],     // с: рассылка SX_spView не чаще
        ["tasksMax",     3]       // заданий по опорным пунктам одновременно
    ];
};
if (isNil "SX_spHooks") then { SX_spHooks = [] };

// [id, название, якорь [x,y], тип] — районы ЮК (acw\world.sqf) без тюрьмы, лагеря и Тасмании: те же 31, что были секторами ЮК
SX_spDefs = [
    ["PERTH", "Перт", [5445, 18695], "town"], ["PERTH_AIR", "Аэродром Перта", [6896, 18165], "airport"],
    ["CAPE_PERON", "Морская база Кейп-Перон", [3739, 14857], "military"], ["LEONORA", "Леонора", [9540, 21428], "town"],
    ["WEST_STRIP", "Западный полевой аэродром", [8639, 26519], "airstrip"], ["NULLARBOR", "Налларбор", [19300, 16410], "logistics"],
    ["DARWIN", "Дарвин", [15823, 33252], "town"], ["DARWIN_AIR", "Аэродром Дарвина", [16749, 33878], "airport"],
    ["ALICE", "Алис-Спрингс", [22068, 25733], "town"], ["ALICE_AIR", "Аэродром Алис-Спрингс", [22366, 24797], "airport"],
    ["PINE_GAP", "Пайн-Гэп", [19581, 24086], "military"], ["COOBER", "Кубер-Педи", [22300, 19289], "town"],
    ["PORT_LINCOLN", "Порт-Линкольн", [20797, 12788], "town"], ["ADELAIDE", "Аделаида", [24998, 12799], "town"],
    ["ADELAIDE_AIR", "Аэродром Аделаиды", [24714, 13780], "airport"], ["ADELAIDE_FACTORY", "Промышленный комплекс Аделаиды", [24793, 16042], "industry"],
    ["TAILEM", "Тейлем-Бенд", [26184, 11077], "town"], ["MILDURA", "Милдьюра", [27619, 12139], "town"],
    ["MELBOURNE", "Мельбурн", [31125, 11125], "town"], ["TULLAMARINE", "Аэродром Тулламарин", [30672, 11961], "airport"],
    ["BROKEN_HILL", "Брокен-Хилл", [27548, 16972], "town"], ["BATHURST", "Батерст", [33557, 13080], "town"],
    ["ARMY_BASE", "Восточная армейская база", [33762, 15651], "military"], ["SYDNEY", "Сидней", [36573, 12935], "town"],
    ["SYDNEY_AIR", "Аэродром Сиднея", [35411, 12218], "airport"], ["POWER_STATION", "Восточная электростанция", [34866, 11737], "power"],
    ["TOOWOOMBA", "Тувумба", [30955, 19997], "town"], ["BRISBANE", "Брисбен", [38125, 20125], "town"],
    ["MOUNT_ISA", "Маунт-Айза", [26741, 28045], "town"], ["CAIRNS", "Кэрнс", [32101, 29843], "town"],
    ["SUPPORT_BASE", "Северо-восточная база снабжения", [31692, 25036], "logistics"]
];

// тип пункта → [пул лагеря игроков, очки за захват]
SX_spReward = createHashMapFromArray [
    ["town", ["man", 120]], ["airport", ["air", 200]], ["airstrip", ["air", 150]], ["military", ["heavy", 180]],
    ["logistics", ["a_ground", 150]], ["industry", ["eng", 150]], ["power", ["eng", 120]]
];

// ------------------------------------------------------------------ клиент: метки разведки, строки меню
// [[[x,y], вид, бойцов], …], срок жизни с → локальные метки противника на карте этого игрока
SX_fnc_spIntelShow = {
    params [["_list", [], [[]]], ["_ttl", 600, [0]]];
    if (!hasInterface) exitWith {};
    if (isRemoteExecuted && {!(remoteExecutedOwner in [0, 2])}) exitWith {};      // только от сервера
    SX_spIntelSeq = (missionNamespace getVariable ["SX_spIntelSeq", 0]) + 1;
    private _names = [];
    {
        _x params [["_p", [0, 0], [[]]], ["_kind", "inf", [""]], ["_n", 0, [0]]];
        private _mk = format ["SX_spI_%1_%2", SX_spIntelSeq, _forEachIndex];
        createMarkerLocal [_mk, _p];
        _mk setMarkerTypeLocal (switch (_kind) do { case "air": { "o_air" }; case "armor": { "o_armor" }; case "veh": { "o_motor_inf" }; default { "o_inf" } });
        _mk setMarkerColorLocal (format ["Color%1", SX_sideE]);
        _mk setMarkerTextLocal (format ["разведка: %1", _n]);
        _mk setMarkerAlphaLocal 0.85;
        _names pushBack _mk;
    } forEach _list;
    [_names, _ttl] spawn {
        params ["_names", "_ttl"];
        sleep _ttl;
        { deleteMarkerLocal _x } forEach _names;
    };
    systemChat format ["Разведка с опорного пункта: на карте отмечено целей — %1 (на %2 мин).", count _list, round (_ttl / 60)];
};

if (hasInterface) then {
    // вкладка «Южный крест»: три ближайших пункта противника и сводка
    SX_menuRows pushBack {
        if !("strongpoints" call SX_fnc_on) exitWith { [] };
        private _v = missionNamespace getVariable ["SX_spView", []];
        if (_v isEqualTo []) exitWith { [] };
        private _me = getPosATL player;
        private _foe = (_v select { (_x select 3) == "EAST" }) apply { [(_x select 2) distance2D _me, _x] };
        _foe sort true;
        private _rows = [];
        {
            _x params ["_d", "_sp"];
            _sp params ["_id", "_title", "", "", "_m"];
            private _cap = if (_m > 0) then { format [" · захват %1/%2 с", _m, SX_sp_cfg get "capTime"] } else { "" };
            _rows pushBack [format ["Опорный пункт: %1 — %2 км%3", _title, (round (_d / 100)) / 10, _cap], "sx_sp_task", _id,
                format ["Пункт противника «%1». Малый гарнизон; захват — %2 с у центра, когда рядом нет живых врагов.<br/>Награда: очки в пул, репутация отряда и разведка района на %3 мин.<br/><br/>«Выполнить» — взять пункт заданием отряда.",
                    _title, SX_sp_cfg get "capTime", round ((SX_sp_cfg get "intelTime") / 60)]];
        } forEach (_foe select [0, 3]);
        private _ours = { (_x select 3) in ["WEST", "HELD"] } count _v;
        _rows pushBack [format ["Опорные пункты: наших %1 из %2", _ours, count _v], "none", "",
            "Пункты отмечены на карте. Цвет — чей пункт сейчас. Взятый пункт держится за вами 40 минут."];
        _rows
    };
    SX_menuDo set ["sx_sp_task", {
        params ["_kind", "_data", "_pick"];
        [player, _data] remoteExecCall ["SX_fnc_spTaskReq", 2];
        hint "Заявка отправлена в штаб.";
    }];
};

// ------------------------------------------------------------------ сервер
// [игрок, id] → задание отряду на пункт (вызов с клиента)
SX_fnc_spTaskReq = {
    params [["_pl", objNull, [objNull]], ["_id", "", [""]]];
    if (!isServer || {isNull _pl} || {!isPlayer _pl}) exitWith {};
    if (isRemoteExecuted && {remoteExecutedOwner != owner _pl}) exitWith {};
    if (isNil "SX_sp") exitWith {};
    private _r = SX_sp getOrDefault [_id, createHashMap];
    if (count _r == 0) exitWith {};
    if ((_r get "held") || {(_r get "own") != "EAST"}) exitWith { "Штаб: этот пункт уже не у противника." remoteExecCall ["systemChat", _pl] };
    if ((_r get "task") != "") exitWith { "Штаб: это задание уже выдано." remoteExecCall ["systemChat", _pl] };
    private _busy = 0;
    { if ((_y get "task") != "") then { _busy = _busy + 1 } } forEach SX_sp;
    if (_busy >= (SX_sp_cfg get "tasksMax")) exitWith { "Штаб: сначала закончите начатые опорные пункты." remoteExecCall ["systemChat", _pl] };
    private _tid = format ["SX_sp_%1_%2", _id, round time];
    private _owner = SX_sideW;
    if (!isNil "NF_playerGroup" && {!isNull NF_playerGroup}) then { _owner = NF_playerGroup };
    [_owner, _tid, [
        format ["Возьмите опорный пункт «%1» (%2): перебейте гарнизон и продержитесь у центра %3 с. Награда — очки в пул, репутация и разведка района.",
            _r get "title", [_r get "pos"] call SX_fnc_placeText, SX_sp_cfg get "capTime"],
        format ["Опорный пункт: %1", _r get "title"], ""
    ], _r get "pos", "ASSIGNED", 1, true, "attack", true] call BIS_fnc_taskCreate;
    _r set ["task", _tid];
    ["SP", format ["задание %1 на пункт «%2» (%3)", _tid, _r get "title", name _pl]] call SX_fnc_log;
};

// [запись] → создать гарнизон (сервер)
SX_fnc_spGarrison = {
    params ["_r"];
    private _cfg = SX_sp_cfg;
    private _pos = _r get "pos";
    private _nat = [_pos, "EAST"] call NF_fnc_ambArmy;
    private _cls = NF_amb_cls getOrDefault [_nat, createHashMap];
    if (count _cls == 0) then { _cls = NF_amb_cls getOrDefault ["RU", createHashMap] };
    if (count _cls == 0) exitWith { ["SP", format ["нет классов пехоты для «%1»", _r get "title"]] call SX_fnc_log };
    private _big = (_r get "type") in ["airport", "military"];
    private _n = ((_cfg get "garMin") + (floor random 2) + ([0, 2] select _big)) min (_cfg get "garMax");
    if ((_r get "left") > 0) then { _n = _n min (_r get "left") };
    private _roles = ["sl", "mg", "at", "rifle", "marksman", "rifle", "gl", "medic"];
    private _grp = createGroup [SX_sideE, true];
    if (isNull _grp) exitWith {};
    for "_i" from 0 to (_n - 1) do {
        private _c = _cls getOrDefault [_roles select (_i min ((count _roles) - 1)), ""];
        if (_c == "") then { _c = _cls getOrDefault ["rifle", ""] };
        if (_c != "") then { _grp createUnit [_c, _pos getPos [5 + random 25, random 360], [], 0, "NONE"] };
    };
    if ((units _grp) isEqualTo []) exitWith { deleteGroup _grp };
    if (!isNil "BFW_fnc_fixSide") then { _grp = [_grp, SX_sideE] call BFW_fnc_fixSide };
    // пулемёт на станке у части пунктов; его займёт гарнизон (BIS_fnc_taskDefend)
    private _st = objNull;
    if (random 1 < (_cfg get "staticChance")) then {
        private _sc = _cls getOrDefault ["hmg", ""];
        if (_sc != "") then {
            private _sp = _pos findEmptyPosition [4, 40, _sc];
            if (_sp isEqualTo []) then { _sp = _pos };
            _st = createVehicle [_sc, _sp, [], 0, "NONE"];
            _st setDir (random 360);
        };
    };
    _grp setVariable ["SX_sp", _r get "id", true];
    { _x setVariable ["SX_sp", _r get "id"] } forEach (units _grp);
    _grp setBehaviour "AWARE";
    _grp setCombatMode "RED";
    [_grp, _pos] call BIS_fnc_taskDefend;
    _grp enableDynamicSimulation true;
    _r set ["grp", _grp];
    _r set ["static", _st];
    _r set ["left", count (units _grp)];
    ["SP", format ["гарнизон «%1»: %2 бойцов (%3)%4", _r get "title", count (units _grp), _nat, ["", ", пулемёт"] select (!isNull _st)]] call SX_fnc_log;
};

// [запись] → убрать гарнизон, запомнив, сколько выжило (сервер)
SX_fnc_spDespawn = {
    params ["_r"];
    private _grp = _r get "grp";
    private _alive = if (isNull _grp) then { [] } else { (units _grp) select { alive _x } };
    _r set ["left", count _alive];
    private _st = _r get "static";
    if (!isNull _st) then { deleteVehicleCrew _st; deleteVehicle _st };
    { if (vehicle _x == _x) then { deleteVehicle _x } } forEach _alive;
    _r set ["grp", grpNull];
    _r set ["static", objNull];
    _r set ["next", time + (SX_sp_cfg get "respawnGap")];
};

// [центр] → разведка: метки противника вокруг у игроков лагеря. Возвращает число меток.
SX_fnc_spIntel = {
    params ["_pos"];
    private _cfg = SX_sp_cfg;
    private _list = [];
    {
        private _l = leader _x;
        if (side _x isEqualTo SX_sideE && {alive _l} && {(_l distance2D _pos) < (_cfg get "intelR")}) then {
            private _v = vehicle _l;
            private _kind = call {
                if (_v isKindOf "Air") exitWith { "air" };
                if (_v isKindOf "Tank") exitWith { "armor" };
                if (_v != _l) exitWith { "veh" };
                "inf"
            };
            private _p = getPosATL _v;
            _list pushBack [[round (_p select 0), round (_p select 1)], _kind, { alive _x } count (units _x)];
        };
    } forEach allGroups;
    if (_list isNotEqualTo []) then {
        private _to = (call NF_fnc_utilPlayers) select { side group _x isEqualTo SX_sideW };
        if (_to isNotEqualTo []) then { [_list, _cfg get "intelTime"] remoteExecCall ["SX_fnc_spIntelShow", _to] };
    };
    count _list
};

// [запись] → пункт взят отрядом игроков
SX_fnc_spCaptured = {
    params ["_r"];
    private _cfg = SX_sp_cfg;
    private _pos = _r get "pos";
    private _title = _r get "title";
    _r set ["held", true];
    _r set ["heldUntil", time + (_cfg get "holdTime")];
    _r set ["meter", 0];
    (SX_spReward getOrDefault [_r get "type", ["man", 100]]) params ["_pool", "_pts"];
    ["WEST", _pool, _pts, format ["опорный пункт %1", _title]] call NF_fnc_poolAdd;
    [1, format ["Взят опорный пункт «%1»", _title]] call NF_fnc_repAdd;
    private _seen = [_pos] call SX_fnc_spIntel;
    private _task = _r get "task";
    if (_task != "") then { [_task, "SUCCEEDED", true] call BIS_fnc_taskSetState; _r set ["task", ""] };
    private _who = (call NF_fnc_utilPlayers) select { (_x distance2D _pos) < 1500 };
    ["strongpoint", _pos, format ["Отряд взял у противника опорный пункт «%1»", _title], [
        ["side", "WEST"], ["witnesses", count _who], ["objs", _who], ["scale", 1], ["data", [_r get "id", _pool, _pts, _seen]]
    ]] call SX_fnc_event;
    ["EAST", format ["Потерян опорный пункт «%1» (%2)", _title, [_pos] call SX_fnc_placeText]] call NF_fnc_eventSide;
    ["Опорный пункт", format ["«%1» взят. Пул «%2»: +%3. Разведка отметила целей: %4.", _title, _pool call NF_fnc_econName, _pts, _seen]] call NF_fnc_notify;
    { if (_x isEqualType {}) then { isNil { [_r get "id", _title, _pos] call _x } } } forEach SX_spHooks;
};

// шаг автомата (сервер, scheduled)
SX_fnc_spTick = {
    private _cfg = SX_sp_cfg;
    // игроки на земле или низко: пролетающий на высоте гарнизоны не будит
    private _players = (call NF_fnc_utilPlayers) select { alive _x && {!((vehicle _x) isKindOf "Air") || {((getPosATL (vehicle _x)) select 2) < 50}} };
    private _garN = 0;
    { if (!isNull (_y get "grp")) then { _garN = _garN + 1 } } forEach SX_sp;
    private _cap = "spGarrison" call SX_fnc_budget;
    private _blocked = missionNamespace getVariable ["NF_perfBuyBlock", false];
    private _step = _cfg get "tick";
    {
        private _r = _y;
        private _pos = _r get "pos";
        private _own = _pos call NF_fnc_ownerAt;
        private _old = _r get "own";
        if (_own != _old) then {
            _r set ["own", _own];
            _r set ["meter", 0];
            if (_own == "EAST") then { _r set ["left", -1]; _r set ["held", false] };      // противник занял район заново — полный гарнизон
            if (_own != "EAST" && {(_r get "task") != ""}) then { [_r get "task", "CANCELED", true] call BIS_fnc_taskSetState; _r set ["task", ""] };
            SX_spDirty = true;
        };
        private _d = 1e9;
        { _d = _d min (_x distance2D _pos) } forEach _players;
        // удержание игроками кончилось — противник возвращается (только когда рядом никого)
        if ((_r get "held") && {time > (_r get "heldUntil")} && {_d > (_cfg get "despawnDist")}) then {
            _r set ["held", false];
            _r set ["left", -1];
            SX_spDirty = true;
            ["SP", format ["пункт «%1» снова занят противником", _r get "title"]] call SX_fnc_log;
        };
        private _enemy = !(_r get "held") && {_own == "EAST"};
        private _grp = _r get "grp";
        // гарнизон
        if (_enemy && {isNull _grp} && {_d < (_cfg get "spawnDist")} && {(_r get "left") != 0} && {time >= (_r get "next")} && {_garN < _cap} && {!_blocked}) then {
            private _w = _r get "wait";
            if (_w < 0) then { _w = time; _r set ["wait", time] };
            if (isNil "NF_fnc_ambHidden" || {[_pos, _players] call NF_fnc_ambHidden} || {time - _w > (_cfg get "hiddenWait")}) then {
                _r set ["wait", -1];
                [_r] call SX_fnc_spGarrison;
                if (!isNull (_r get "grp")) then { _garN = _garN + 1 };
            };
        };
        if (!isNull _grp && {_d > (_cfg get "despawnDist")}) then { [_r] call SX_fnc_spDespawn };
        if (!isNull _grp && {((units _grp) findIf { alive _x }) < 0}) then { _r set ["left", 0] };
        // захват: считаем только когда игрок рядом
        if (_enemy && {_d < 600}) then {
            private _fr = 0;
            private _en = 0;
            {
                private _v = _x;
                private _crew = if (_v isKindOf "CAManBase") then { [_v] } else { crew _v };
                {
                    if (alive _x && {lifeState _x != "INCAPACITATED"}) then {
                        private _s = side group _x;
                        if (_s isEqualTo SX_sideE) then { _en = _en + 1 };
                        if (_s isEqualTo SX_sideW && {(_x distance2D _pos) < (_cfg get "capR")} && {isPlayer _x || {[_x] call NF_fnc_isPlayerGroup}}) then { _fr = _fr + 1 };
                    };
                } forEach _crew;
            } forEach (_pos nearEntities [["CAManBase", "LandVehicle", "StaticWeapon"], _cfg get "enemyR"]);
            private _m0 = _r get "meter";
            private _m = _m0;
            if (_fr > 0 && {_en == 0}) then { _m = _m + _step } else { if (_fr == 0) then { _m = _m - _step } };
            _m = (_m max 0) min (_cfg get "capTime");
            if (_m != _m0) then {
                _r set ["meter", _m];
                SX_spDirty = true;
                if (_m0 == 0) then {
                    private _near = _players select { (_x distance2D _pos) < 400 };
                    if (_near isNotEqualTo []) then {
                        (format ["Захват опорного пункта «%1»: держитесь у центра %2 с.", _r get "title", _cfg get "capTime"]) remoteExecCall ["systemChat", _near];
                    };
                };
            };
            if (_m >= (_cfg get "capTime")) then { [_r] call SX_fnc_spCaptured; SX_spDirty = true };
        } else {
            if ((_r get "meter") > 0) then { _r set ["meter", 0]; SX_spDirty = true };
        };
    } forEach SX_sp;
    if (SX_spDirty && {time >= SX_spPubT}) then {
        SX_spDirty = false;
        SX_spPubT = time + (_cfg get "pubEvery");
        call SX_fnc_spPublish;
    };
};

// состояние для клиентов и метки на карте (сервер)
SX_fnc_spPublish = {
    private _v = [];
    {
        private _st = if (_y get "held") then { "HELD" } else { _y get "own" };
        private _p = _y get "pos";
        _v pushBack [_x, _y get "title", [_p select 0, _p select 1], _st, _y get "meter"];
        private _mk = _y get "mk";
        private _col = switch (_st) do {
            case "EAST": { format ["Color%1", SX_sideE] };
            case "WEST"; case "HELD": { format ["Color%1", SX_sideW] };
            default { "ColorGrey" };
        };
        if (markerColor _mk != _col) then { _mk setMarkerColor _col };
        private _txt = format ["ОП %1%2", _y get "title", if ((_y get "meter") > 0) then { format [" · захват %1 с", _y get "meter"] } else { "" }];
        if (markerText _mk != _txt) then { _mk setMarkerText _txt };
    } forEach SX_sp;
    SX_spView = _v;
    publicVariable "SX_spView";
};

// сохранение: [[id, удерживается, осталось удержания с, бойцов гарнизона (-1 полный)], …]
SX_fnc_spSave = {
    private _out = [];
    { _out pushBack [_x, _y get "held", round (((_y get "heldUntil") - time) max 0), _y get "left"] } forEach SX_sp;
    _out
};
SX_fnc_spLoad = {
    params [["_v", [], [[]]]];
    {
        if (_x isEqualType [] && {count _x >= 4}) then {
            _x params [["_id", "", [""]], ["_held", false, [false]], ["_left", 0, [0]], ["_gar", -1, [0]]];
            private _r = SX_sp getOrDefault [_id, createHashMap];
            if (count _r > 0) then {
                if (!isNull (_r get "grp")) then { [_r] call SX_fnc_spDespawn };
                _r set ["held", _held];
                _r set ["heldUntil", time + _left];
                _r set ["left", _gar];
                _r set ["meter", 0];
                _r set ["next", 0];
            };
        };
    } forEach _v;
    SX_spDirty = true;
    ["SP", format ["восстановлено пунктов: %1", count _v]] call SX_fnc_log;
};

if (isServer && {"strongpoints" call SX_fnc_on} && {isNil "SX_spLoop"}) then {
    SX_sp = createHashMap;
    SX_spDirty = true;
    SX_spPubT = 0;
    {
        _x params ["_id", "_title", "_a", "_type"];
        private _mk = format ["SX_sp_%1", _id];
        createMarker [_mk, [_a select 0, _a select 1]];
        _mk setMarkerType "mil_objective";
        _mk setMarkerSize [0.6, 0.6];
        _mk setMarkerColor "ColorGrey";
        _mk setMarkerText (format ["ОП %1", _title]);
        SX_sp set [_id, createHashMapFromArray [
            ["id", _id], ["title", _title], ["anchor", [_a select 0, _a select 1, 0]], ["pos", [_a select 0, _a select 1, 0]], ["type", _type],
            ["own", ""], ["held", false], ["heldUntil", 0], ["meter", 0], ["grp", grpNull], ["static", objNull],
            ["left", -1], ["next", 0], ["wait", -1], ["task", ""], ["mk", _mk]
        ]];
    } forEach SX_spDefs;
    SX_saveHooks pushBack ["strongpoints", "SX_fnc_spSave", "SX_fnc_spLoad"];
    SX_spLoop = [] spawn {
        waitUntil { sleep 2; time > 10 && {!isNil "NF_gOwner"} && {count NF_gOwner > 0} };
        // якоря городов → сухая ровная точка рядом (не дальше 350 м)
        {
            private _l = [_y get "anchor", 350, 10, 0.25] call SX_fnc_landPos;
            if (_l isNotEqualTo []) then { _y set ["pos", _l]; (_y get "mk") setMarkerPos _l };
            sleep 0.05;
        } forEach SX_sp;
        ["SP", format ["опорных пунктов: %1", count SX_sp]] call SX_fnc_log;
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            sleep (SX_sp_cfg get "tick");
            if (!(missionNamespace getVariable ["NF_saveRestoring", false]) && {"strongpoints" call SX_fnc_on}) then { call SX_fnc_spTick };
        };
    };
};
