// «Южный крест» · слой SX — побочные задания старого «Южного креста» (таблица переноса, строка 13):
// обезвредить СВУ на дороге, освободить заложников, найти и уничтожить тайник с оружием, снять снайпера, охота на командира.
// Грузится на КАЖДОЙ машине ПОСЛЕ nf\missions.sqf и nf\ops.sqf.
//
// Как встроено: виды добавляются в общий список Напфа через те же точки расширения, что использует сам nf\ops.sqf:
//   NF_jobTypes (доска), NF_opDefs (набор, вид, район, охрана), NF_opField (объекты и этапы «полевого» задания).
// Поэтому задания стоят на общей доске («Командное меню» → «Задания»), принимаются, награждаются, сохраняются,
// попадают в шину событий и убираются движком Напфа. Правка nf\missions.sqf не нужна.
//
// Что добавляет этот модуль (сервер, раз в 3 с смотрит открытые задания своих видов):
//   sxied    СВУ — заряд переносится на обочину ближайшей дороги, наблюдатели противника отходят на 170–260 м.
//            Наблюдатель, который видит группу у заряда, может его подорвать; машина группы на скорости рядом — тоже.
//   sxhost   заложники (3 жителя) — переводятся в ближайший дом; спасение и гибель меняют репутацию посёлка (sx\villages.sqf).
//   sxcache  тайник — ящик прячется в доме, метка неточная (район поиска); у ящика действие «Заминировать тайник».
//   sxsniper снайпер — пара занимает самую высокую точку в 450–1100 м от своего посёлка, метка неточная.
//   sxcmd    командир — офицер (звание майор) с охраной обходит позиции в тылу противника; заметив группу, уходит.
//            Убит или сдался — успех (сдавшегося можно довести до штаба: sx\villages.sqf, плен). Ушёл — провал.
// Противник — сторона SX_sideE, составы — NF_amb_cls (после стартового выбора в них подставлен rosterE).
//
// Для других модулей (сервер):
//   [позиция, игрок, виды] call SX_fnc_sjRumor → «что слышали местные» о ближайшем таком задании ("" — ничего); раскрывает метку тайника.

if (!isNil "SX_sideJobsLoaded") exitWith {};
SX_sideJobsLoaded = true;

if (isNil "NF_jobTypes" || {isNil "NF_opDefs"} || {isNil "NF_opField"}) exitWith {
    ["SIDEJOBS", "нет NF_jobTypes / NF_opDefs / NF_opField: файл нужно грузить после nf\missions.sqf и nf\ops.sqf"] call SX_fnc_log;
};

SX_sj_cfg = createHashMapFromArray [
    ["tick",          3],            // с: шаг надзора за заданиями
    ["iedRoad",       600],          // м: в каком радиусе искать дорогу для СВУ
    ["iedWatch",      [170, 260]],   // м: наблюдатели от заряда
    ["iedSee",        35],           // м: группа ближе к заряду — наблюдатель может его подорвать
    ["iedBoomChance", 0.1],          // вероятность подрыва за шаг, пока наблюдатель видит группу у заряда
    ["cacheHouse",    150],          // м: дом для тайника — не дальше от точки задания
    ["cacheFuzz",     110],          // м: неточность метки тайника
    ["cacheFuse",     20],           // с: замедление заряда «Заминировать тайник»
    ["sniperRing",    [450, 1100]],  // м: где искать высоту для снайпера вокруг посёлка
    ["sniperFuzz",    160],          // м: неточность метки снайпера
    ["cmdLeg",        650],          // м: плечо обхода командира
    ["cmdNotice",     600],          // м: командир замечает группу не дальше
    ["cmdFlee",       3000],         // м: куда уходит командир (в сторону базы противника)
    ["cmdFuzz",       220],          // м: неточность метки командира
    ["cmdMark",       60],           // с: метка командира обновляется не чаще
    ["rumorR",        3000]          // м: о задании дальше этого местные не знают
];
SX_sjKeys = ["sxied", "sxhost", "sxcache", "sxsniper", "sxcmd"];

// ------------------------------------------------------------------ виды заданий (на всех машинах: доска и меню читают их у клиента)
// полевые: [ключ, название, приказ, район, пул, оплата, роли охраны, объекты [класс, удаление, азимут], этапы [действие, объект, секунды, подсказка], подкрепление через N с]
{
    _x params ["_key", "_title", "_story", "_zone", "_pool", "_pay", "_roles", "_assets", "_steps", ["_relief", 0]];
    if (NF_jobTypes findIf { (_x select 0) == _key } < 0) then {
        NF_opDefs set [_key, ["job", "field", _zone, ["EAST", _roles], false]];
        NF_opField set [_key, [_assets, _steps, _relief]];
        NF_jobTypes pushBack [_key, _title, _story, "x_field", _pool, _pay];
    };
} forEach [
    ["sxied", "Обезвредить СВУ", "Патруль заметил на обочине у нашего посёлка подозрительный свёрток. Найдите самодельное взрывное устройство и обезвредьте его. Рядом может сидеть наблюдатель с пультом; не подводите к заряду машину.",
        "wtown", "eng", 190, ["marksman", "rifle"], [["Land_GarbageBags_F", 0, 0]],
        [["read", 0, 25, "Обезвредьте СВУ: оставайтесь у заряда (до 6 м) 25 секунд. Сначала уберите наблюдателя, иначе он может подорвать заряд."]]],
    ["sxcache", "Тайник с оружием", "Местные говорят, что противник прячет оружие в одном из домов посёлка. Найдите тайник в отмеченном районе и уничтожьте его подрывом или действием «Заминировать тайник».",
        "etown", "a_ground", 230, ["sl", "rifle", "rifle", "mg"], [["Box_East_Wps_F", 35, 70]],
        [["wreck", 0, 0, "Найдите тайник в отмеченном районе и уничтожьте его. У ящика есть действие «Заминировать тайник»."]], 90],
    ["sxsniper", "Снайпер над посёлком", "Снайперская пара противника бьёт по нашему посёлку с высоты. Метка показывает примерный район. Найдите позицию и уничтожьте снайперов.",
        "wtown", "man", 210, ["marksman", "rifle"], [],
        [["clear", -1, 0, "Найдите снайперскую пару на высоте у посёлка и уничтожьте её. Метка неточная."]]],
    ["sxcmd", "Охота на командира", "Разведка засекла старшего офицера противника: он с охраной обходит позиции в тылу. Ликвидируйте его или возьмите в плен. Заметив вас, офицер попытается уйти, не упустите.",
        "edeep", "arty", 330, ["rifle", "mg", "rifle", "medic"], [],
        [["take", -1, 0, "Ликвидируйте или возьмите в плен командира противника. Метка следует за ним с опозданием."]]]
];
// заложники — вид Напфа «освобождение» (kind "rescue"): охрана, действие «Освободить», вывод к штабу
if (NF_jobTypes findIf { (_x select 0) == "sxhost" } < 0) then {
    NF_opDefs set ["sxhost", ["job", "rescue", "etown", ["EAST", ["sl", "rifle", "mg", "rifle", "marksman"], 3, "civ"], false]];
    NF_jobTypes pushBack ["sxhost", "Заложники в посёлке", "Солдаты противника держат в доме троих местных жителей. Освободите заложников и выведите их к офицеру штаба. Гибель заложников посёлок не простит.", "x_rescue", "man", 300];
};

// ------------------------------------------------------------------ там, где юнит локален (сервер или HC)
// [юнит, операция, аргумент]: "rank" — звание
SX_fnc_sjLocal = {
    params [["_u", objNull, [objNull]], ["_op", "", [""]], ["_a", ""]];
    if (isNull _u || {!local _u}) exitWith {};
    if (isRemoteExecuted && {!(remoteExecutedOwner in [0, 2])}) exitWith {};
    switch (_op) do {
        case "rank": { if (_a isEqualType "") then { _u setRank _a } };
    };
};

// ------------------------------------------------------------------ клиент: действие на ящике тайника (ставится сервером с ключом JIP)
SX_fnc_sjCacheBind = {
    params [["_box", objNull, [objNull]]];
    if (!hasInterface || {isNull _box}) exitWith {};
    if (isRemoteExecuted && {!(remoteExecutedOwner in [0, 2])}) exitWith {};
    if (!isNil { _box getVariable "SX_cacheAct" }) exitWith {};
    private _id = _box addAction ["<t color='#ffd24a'>Заминировать тайник</t>", {
        params ["_box", "_caller"];
        [_caller, _box] remoteExecCall ["SX_fnc_sjCacheArm", 2];
    }, nil, 6, true, true, "", "alive _target && {!(_target getVariable ['SX_cacheArmed', false])} && {(_this distance _target) < 4}", 5];
    _box setVariable ["SX_cacheAct", _id];
};

if (!isServer) exitWith {};

// ================================================================== сервер
SX_sjJips = [];      // [ключ JIP, объект]: объект исчез — ключ снимается

// [позиция, класс боеприпаса] → взрыв в точке
SX_fnc_sjBoom = {
    params ["_p", ["_cls", "IEDUrbanBig_Remote_Ammo"]];
    private _b = createVehicle [_cls, [_p select 0, _p select 1, (_p param [2, 0]) + 0.2], [], 0, "CAN_COLLIDE"];
    triggerAmmo _b;
};

// [позиция] → сколько людей видело (гражданские и игроки рядом)
SX_fnc_sjWitness = {
    params ["_p"];
    if (!isNil "NF_fnc_opWitnessCount") exitWith { [_p] call NF_fnc_opWitnessCount };
    0
};

// игрок нажал «Заминировать тайник»
SX_fnc_sjCacheArm = {
    params [["_pl", objNull, [objNull]], ["_box", objNull, [objNull]]];
    if (isNull _box || {!alive _box} || {!([_pl] call NF_fnc_rpOwn)}) exitWith {};
    if (_pl distance _box > 6 || {_box getVariable ["SX_cacheArmed", false]}) exitWith {};
    _box setVariable ["SX_cacheArmed", true, true];
    private _fuse = SX_sj_cfg get "cacheFuse";
    ["Тайник", format ["Заряд установлен. Подрыв через %1 секунд, отходите.", _fuse]] remoteExecCall ["NF_fnc_clientNotify", group _pl];
    ["SIDEJOBS", format ["тайник заминирован (%1)", name _pl]] call SX_fnc_log;
    [_box, _fuse] spawn {
        params ["_box", "_fuse"];
        sleep _fuse;
        if (isNull _box) exitWith {};
        [getPosATL _box, "DemoCharge_Remote_Ammo_Scripted"] call SX_fnc_sjBoom;
        if (alive _box) then { _box setDamage 1 };
        sleep 1;
        // ящик неразрушаемый — убираем: для движка задания «уничтожен»
        if (!isNull _box && {alive _box}) then { deleteVehicle _box };
    };
};

// ------------------------------------------------------------------ подготовка видов после развёртывания (один раз)
SX_fnc_sjPrep_sxied = {
    params ["_d"];
    private _ied = (_d get "objs") param [0, objNull];
    if (isNull _ied) exitWith {};
    private _c = _d get "pos";
    private _roads = (_c nearRoads (SX_sj_cfg get "iedRoad")) select {
        (getRoadInfo _x) params [["_type", ""], "", "", "", "", "", "", "", ["_bridge", false]];
        !_bridge && {!(_type in ["TRAIL", "HIDE"])} && {!surfaceIsWater (getPosATL _x)}
    };
    if (_roads isNotEqualTo []) then {
        private _r = ([_roads, [], { _x distance2D _c }, "ASCEND"] call BIS_fnc_sortBy) select 0;
        (getRoadInfo _r) params ["", ["_w", 6], "", "", "", "", ["_beg", [0, 0, 0]], ["_end", [0, 0, 0]]];
        private _dir = if ((_beg distance2D _end) > 1) then { _beg getDir _end } else { random 360 };
        private _q = (getPosATL _r) getPos [(((_w max 4) min 12) / 2) - 0.8, _dir + 90];
        private _p = [_q select 0, _q select 1, 0];
        _ied setPosATL _p;
        _ied setVectorUp (surfaceNormal _p);
        _d set ["pos", _p];
        _d set ["mark", _p];
        [_d get "id", _p] call BIS_fnc_taskSetDestination;
    };
    // наблюдатели — поодаль, лицом к заряду
    private _pIed = getPosATL _ied;
    (SX_sj_cfg get "iedWatch") params ["_wMin", "_wMax"];
    private _spot = [];
    for "_i" from 1 to 8 do {
        if (_spot isEqualTo []) then {
            private _q = [_pIed getPos [_wMin + random (_wMax - _wMin), random 360], 40, 3, 0.4] call SX_fnc_landPos;
            if (_q isNotEqualTo [] && {(_q distance2D _pIed) > _wMin * 0.7}) then { _spot = _q };
        };
    };
    if (_spot isEqualTo []) exitWith {};
    {
        {
            private _q = _spot getPos [3 + random 5, random 360];
            [_x, "setPosATL", [_q select 0, _q select 1, 0]] call NF_fnc_netCall;
            [_x, "doStop", []] call NF_fnc_netCall;
            [_x, "setUnitPos", "MIDDLE"] call NF_fnc_netCall;
            [_x, "doWatch", _pIed] call NF_fnc_netCall;
        } forEach units _x;
    } forEach ((_d get "grps") select { side _x == SX_sideE });
};

SX_fnc_sjPrep_sxhost = {
    params ["_d"];
    private _hs = (_d get "units") select { alive _x };
    if (_hs isEqualTo []) exitWith {};
    private _c = _d get "pos";
    private _town = (_c call NF_fnc_nearestTown) select 0;
    private _spots = [];
    {
        private _bp = _x buildingPos -1;
        if (_spots isEqualTo [] && {count _bp >= count _hs}) then { _spots = _bp };
    } forEach (nearestObjects [_c, ["House"], 140]);
    {
        _x setVariable ["NF_opCaptiveTitle", "Заложник", true];
        _x setVariable ["SX_hostTown", _town, true];
        if (_spots isNotEqualTo []) then { [_x, "setPosATL", _spots select (_forEachIndex mod (count _spots))] call NF_fnc_netCall };
    } forEach _hs;
    _d set ["sxTown", _town];
    if (_spots isEqualTo []) exitWith {};
    private _p = _spots select 0;
    _d set ["pos", _p];
    _d set ["mark", _p];
    [_d get "id", _p] call BIS_fnc_taskSetDestination;
    { [[_x, _p], "taskDefend"] call NF_fnc_utilTaskCall } forEach ((_d get "grps") select { side _x == SX_sideE });
};

SX_fnc_sjPrep_sxcache = {
    params ["_d"];
    private _box = (_d get "objs") param [0, objNull];
    if (isNull _box) exitWith {};
    private _houses = (nearestObjects [_d get "pos", ["House"], SX_sj_cfg get "cacheHouse"]) select { alive _x && {(_x buildingPos -1) isNotEqualTo []} };
    if (_houses isNotEqualTo []) then {
        private _bp = selectRandom ((selectRandom _houses) buildingPos -1);
        _box setPosATL _bp;
    };
    _d set ["sxFuzz", (getPosATL _box) getPos [random (SX_sj_cfg get "cacheFuzz"), random 360]];
    private _jip = format ["SX_cache_%1", netId _box];
    [_box] remoteExecCall ["SX_fnc_sjCacheBind", 0, _jip];
    SX_sjJips pushBack [_jip, _box];
};

SX_fnc_sjPrep_sxsniper = {
    params ["_d"];
    private _town = _d get "pos";
    (SX_sj_cfg get "sniperRing") params ["_rMin", "_rMax"];
    private _best = [];
    private _bestH = -1e9;
    for "_i" from 0 to 35 do {
        private _q = _town getPos [_rMin + random (_rMax - _rMin), _i * 10 + random 10];
        if (!surfaceIsWater _q && {((surfaceNormal _q) select 2) > 0.8}) then {
            private _h = getTerrainHeightASL _q;
            if (_h > _bestH) then { _bestH = _h; _best = [_q select 0, _q select 1, 0] };
        };
    };
    if (_best isEqualTo []) exitWith {};
    private _dir = _best getDir _town;
    {
        {
            private _q = _best getPos [2 + random 4, _dir + 90 * (selectRandom [-1, 1])];
            [_x, "setPosATL", [_q select 0, _q select 1, 0]] call NF_fnc_netCall;
            [_x, "setDir", _dir] call NF_fnc_netCall;
            [_x, "doStop", []] call NF_fnc_netCall;
            [_x, "setUnitPos", "DOWN"] call NF_fnc_netCall;
            [_x, "setSkill", ["aimingAccuracy", 0.55]] call NF_fnc_netCall;
            [_x, "setSkill", ["spotDistance", 0.9]] call NF_fnc_netCall;
            [_x, "doWatch", _town] call NF_fnc_netCall;
        } forEach units _x;
    } forEach ((_d get "grps") select { side _x == SX_sideE });
    // этап «clear» проверяет игроков у _d "pos": переносим его на высоту
    _d set ["pos", _best];
    _d set ["mark", _best];
    _d set ["sxFuzz", _best getPos [random (SX_sj_cfg get "sniperFuzz"), random 360]];
    _d set ["sxFuzzed", false];
};

SX_fnc_sjPrep_sxcmd = {
    params ["_d"];
    private _g = ((_d get "grps") select { side _x == SX_sideE }) param [0, grpNull];
    if (isNull _g) exitWith {};
    [_g] call SX_fnc_noHC;
    private _c = _d get "pos";
    private _army = [_c] call NF_fnc_opArmy;
    private _cls = (NF_amb_cls getOrDefault [_army, createHashMap]) getOrDefault ["sl", ""];
    if (_cls == "") then { _cls = [["O_officer_F", "O_Soldier_SL_F"]] call NF_fnc_firstClass };
    private _off = objNull;
    if (_cls != "") then { _off = [_g, [_cls, getPosATL (leader _g), [], 3, "NONE"]] call NF_fnc_utilCreateMan };
    if (isNull _off) then { _off = leader _g };      // офицера создать не вышло — целью становится старший охраны
    if (isNull _off) exitWith {};
    [_off, "SX_fnc_sjLocal", [_off, "rank", "MAJOR"]] call SX_fnc_ownerDo;
    if (local _g) then { _g selectLeader _off };
    _off setVariable ["SX_cmdTarget", true, true];
    _off setVariable ["NF_detail", (units _g) - [_off]];       // охрана: пока она рядом, офицер приказам игрока не подчиняется (nf\obey.sqf)
    (_d get "units") pushBackUnique _off;
    _d set ["sxOff", _off];
    // маршрут обхода вместо обороны на месте
    _g setVariable ["lambs_danger_disableGroupAI", true, true];
    { [_x, "enableAI", "PATH"] call NF_fnc_netCall; [_x, "setUnitPos", "AUTO"] call NF_fnc_netCall; [_x, "doFollow", _off] call NF_fnc_netCall } forEach units _g;
    for "_i" from ((count waypoints _g) - 1) to 1 step -1 do { deleteWaypoint [_g, _i] };
    private _pts = [_c];
    for "_i" from 1 to 2 do {
        private _q = [_c getPos [SX_sj_cfg get "cmdLeg", random 360], 150, 6, 0.35] call SX_fnc_landPos;
        if (_q isNotEqualTo []) then { _pts pushBack _q };
    };
    {
        private _w = _g addWaypoint [_x, 20];
        _w setWaypointType "MOVE";
        _w setWaypointBehaviour "SAFE";
        _w setWaypointSpeed "LIMITED";
        _w setWaypointTimeout [60, 120, 180];
    } forEach _pts;
    private _wc = _g addWaypoint [_c, 20];
    _wc setWaypointType "CYCLE";
    _d set ["sxFuzz", _c getPos [random (SX_sj_cfg get "cmdFuzz"), random 360]];
    _d set ["sxMarkT", time];
};

// ------------------------------------------------------------------ ход видов (каждый шаг надзора)
SX_fnc_sjTick_sxied = {
    params ["_d"];
    if (_d getOrDefault ["sxBoom", false]) exitWith {};
    private _ied = (_d get "objs") param [0, objNull];
    if (isNull _ied || {!alive _ied}) exitWith {};
    private _p = getPosATL _ied;
    private _car = ((_p nearEntities [["Car", "Tank", "Motorcycle"], 7]) findIf { abs (speed _x) > 4 && {[effectiveCommander _x] call NF_fnc_isPlayerGroup} }) >= 0;
    private _close = (call NF_fnc_opTeamUnits) select { (_x distance2D _p) < (SX_sj_cfg get "iedSee") };
    private _watch = false;
    if (_close isNotEqualTo []) then {
        {
            {
                if (alive _x && {!captive _x} && {(lifeState _x) != "INCAPACITATED"} && {(_x distance2D _p) < 600} && {(_x knowsAbout (_close select 0)) > 1.5}) then { _watch = true };
            } forEach units _x;
        } forEach ((_d get "grps") select { side _x == SX_sideE });
    };
    if (!_car && {!_watch || {random 1 >= (SX_sj_cfg get "iedBoomChance")}}) exitWith {};
    // подрыв: заряд исчезает — движок Напфа завершит задание провалом
    _d set ["sxBoom", true];
    deleteVehicle _ied;
    [_p, "IEDUrbanBig_Remote_Ammo"] call SX_fnc_sjBoom;
    ["Штаб", "Заряд сработал. Задание сорвано."] call NF_fnc_notify;
    ["strike", _p, format ["На дороге (%1) сработало самодельное взрывное устройство", [_p] call SX_fnc_placeText], [
        ["side", "EAST"], ["witnesses", [_p] call SX_fnc_sjWitness], ["scale", 1]
    ]] call SX_fnc_event;
    if (!isNil "SX_fnc_vRepAt") then { [_p, -3, "на дороге у посёлка сработало СВУ"] call SX_fnc_vRepAt };
};

SX_fnc_sjTick_sxcache = {
    params ["_d"];
    private _box = (_d get "objs") param [0, objNull];
    if (isNull _box || {!alive _box} || {_box getVariable ["SX_cacheArmed", false]}) exitWith {};
    // ящик сильно повреждён (подрыв группы) — боеприпасы тайника детонируют, тайник уничтожен
    if (damage _box > 0.6) then {
        _box setVariable ["SX_cacheArmed", true, true];
        private _p = getPosATL _box;
        deleteVehicle _box;
        [_p, "DemoCharge_Remote_Ammo_Scripted"] call SX_fnc_sjBoom;
    };
};

SX_fnc_sjTick_sxcmd = {
    params ["_d"];
    if (_d getOrDefault ["used", false]) exitWith {};
    private _off = _d getOrDefault ["sxOff", objNull];
    if (!("sxOff" in _d)) exitWith {};
    if (isNull _off || {!alive _off}) exitWith { _d set ["used", true] };     // этап «take» засчитан — задание выполнено
    if (captive _off || {_off getVariable ["SX_pwSurr", false]} || {_off getVariable ["ace_captives_isHandcuffed", false]} || {_off getVariable ["ace_captives_isSurrendering", false]}) exitWith {
        _d set ["used", true];
        ["Штаб", "Командир противника сдался. Доведите его до штаба: за допрос будет отдельная награда."] call NF_fnc_notify;
    };
    private _g = group _off;
    private _team = call NF_fnc_opTeamUnits;
    private _op = getPosATL _off;
    // неточная метка идёт за командиром
    if (time - (_d getOrDefault ["sxMarkT", 0]) > (SX_sj_cfg get "cmdMark")) then {
        _d set ["sxMarkT", time];
        private _m = _op getPos [random (SX_sj_cfg get "cmdFuzz"), random 360];
        _d set ["sxFuzz", _m];
        if (_d getOrDefault ["sxFuzzed", false]) then { [_d get "id", _m] call BIS_fnc_taskSetDestination };
    };
    if !("sxFlee" in _d) exitWith {
        private _seen = (_team findIf { (_x distance2D _op) < (SX_sj_cfg get "cmdNotice") && {(_g knowsAbout _x) > 1.5} }) >= 0;
        if (!_seen) exitWith {};
        private _to = _op getPos [SX_sj_cfg get "cmdFlee", _op getDir ("EAST" call SX_fnc_basePos)];
        private _q = [_to, 400, 6, 0.4] call SX_fnc_landPos;
        if (_q isNotEqualTo []) then { _to = _q };
        _d set ["sxFlee", _to];
        _g enableDynamicSimulation false;
        for "_i" from ((count waypoints _g) - 1) to 1 step -1 do { deleteWaypoint [_g, _i] };
        private _w = _g addWaypoint [_to, 30];
        _w setWaypointType "MOVE";
        _w setWaypointBehaviour "AWARE";
        _w setWaypointSpeed "FULL";
        _g setCurrentWaypoint _w;
        ["Штаб", "Командир противника заметил группу и уходит в тыл. Перехватите его."] call NF_fnc_notify;
        ["SIDEJOBS", format ["командир уходит к %1", [_to] call SX_fnc_placeText]] call SX_fnc_log;
    };
    // ушёл: дошёл до точки отхода и рядом никого — провал (движок Напфа завершает задание по сроку t0)
    if ((_op distance2D (_d get "sxFlee")) < 200 && {(_team findIf { (_x distance2D _op) < 900 }) < 0}) then {
        _d set ["t0", time - 7300];
        ["Штаб", "Командир противника ушёл. Задание сорвано."] call NF_fnc_notify;
    };
};

// ------------------------------------------------------------------ слухи для разговоров (sx\talkmenu.sqf): только о том, что реально стоит в игре
SX_fnc_sjRumor = {
    params [["_p", [0, 0, 0], [[]]], ["_pl", objNull, [objNull]], ["_kinds", ["sxcache", "sxsniper", "sxied", "sxcmd"], [[]]]];
    private _out = "";
    private _r = SX_sj_cfg get "rumorR";
    {
        private _d = (NF_jobOpen getOrDefault [_x, createHashMap]) getOrDefault ["op", createHashMap];
        private _key = _d getOrDefault ["key", ""];
        if (_out == "" && {_key in _kinds} && {_d getOrDefault ["sxPrep", false]}) then {
            switch (_key) do {
                case "sxcache": {
                    private _box = (_d get "objs") param [0, objNull];
                    if (!isNull _box && {alive _box} && {(_box distance2D _p) < _r}) then {
                        private _bp = getPosATL _box;
                        _out = format ["Говорят, они прячут оружие в доме %1.", [_p, _bp] call NF_fnc_talkWhere];
                        _d set ["sxFuzzed", true];
                        [_d get "id", _bp] call BIS_fnc_taskSetDestination;
                        if (!isNull _pl) then { [[["тайник", _bp]], "со слов местного"] remoteExec ["NF_fnc_talkMarks", _pl] };
                    };
                };
                case "sxsniper": {
                    private _hp = _d get "pos";
                    if ((_hp distance2D _p) < _r && {((units ((_d get "grps") param [0, grpNull])) findIf { alive _x }) >= 0}) then {
                        _out = format ["С холма %1 стреляют, там кто-то засел.", [_p, _hp] call NF_fnc_talkWhere];
                    };
                };
                case "sxied": {
                    private _ied = (_d get "objs") param [0, objNull];
                    if (!isNull _ied && {alive _ied} && {(_ied distance2D _p) < _r}) then {
                        _out = format ["На дороге %1 недавно что-то закапывали. Я туда не езжу.", [_p, getPosATL _ied] call NF_fnc_talkWhere];
                    };
                };
                case "sxcmd": {
                    private _off = _d getOrDefault ["sxOff", objNull];
                    if (!isNull _off && {alive _off} && {(_off distance2D _p) < _r}) then {
                        _out = format ["Видел офицера с охраной %1.", [_p, getPosATL _off] call NF_fnc_talkWhere];
                    };
                };
            };
        };
    } forEach (keys NF_jobOpen);
    _out
};

// ------------------------------------------------------------------ надзор
[] spawn {
    waitUntil { sleep 2; time > 5 && {!isNil "NF_jobOpen"} };
    ["SIDEJOBS", format ["побочные задания ЮК добавлены на доску: %1", SX_sjKeys joinString ", "]] call SX_fnc_log;
    while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
        {
            private _m = NF_jobOpen getOrDefault [_x, createHashMap];
            private _d = _m getOrDefault ["op", createHashMap];
            if (_d isEqualType createHashMap && {count _d > 0}) then {
                private _key = _d getOrDefault ["key", ""];
                if (_key in SX_sjKeys && {!(_d getOrDefault ["pending", false])}) then {
                    if !(_d getOrDefault ["sxPrep", false]) then {
                        _d set ["sxPrep", true];
                        [_d, _m] call (missionNamespace getVariable [format ["SX_fnc_sjPrep_%1", _key], {}]);
                        ["SIDEJOBS", format ["%1 развёрнуто: %2", _key, [_d get "pos"] call SX_fnc_placeText]] call SX_fnc_log;
                    };
                    [_d, _m] call (missionNamespace getVariable [format ["SX_fnc_sjTick_%1", _key], {}]);
                    // неточная метка: ставим после того, как движок показал этап (он ставит точную)
                    if ("sxFuzz" in _d && {!(_d getOrDefault ["sxFuzzed", false])} && {(_d getOrDefault ["shown", -1]) >= 0}) then {
                        _d set ["sxFuzzed", true];
                        [_d get "id", _d get "sxFuzz"] call BIS_fnc_taskSetDestination;
                    };
                };
            };
        } forEach (keys NF_jobOpen);
        SX_sjJips = SX_sjJips select {
            _x params ["_jip", "_o"];
            if (isNull _o || {!alive _o}) then { remoteExec ["", _jip]; false } else { true }
        };
        sleep (SX_sj_cfg get "tick");
    };
};
