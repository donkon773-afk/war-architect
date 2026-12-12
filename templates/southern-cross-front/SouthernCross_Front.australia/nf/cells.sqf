// Подпольные ячейки третьей силы: засады и налёты в городах глубокого тыла.
// Все точки выбираются на суше, а созданные группы остаются под управлением сервера.
if (!isNil "NF_cellsLoaded") exitWith {};
NF_cellsLoaded = true;

if (isServer) then {
    { SX_sideG setFriend [_x, 0]; _x setFriend [SX_sideG, 0] } forEach [SX_sideW, SX_sideE];
    SX_sideG setFriend [civilian, 1];
    civilian setFriend [SX_sideG, 1];
};
if (!isServer) exitWith {};

NF_cell_cfg = createHashMapFromArray [
    ["first", [240, 420]],
    ["gap", [300, 720]],
    ["maxLive", 2],
    ["nearReal", 2600],
    ["plMin", 420],
    ["tgtDist", [340, 560]],
    ["fight", [140, 300]],
    ["retreat", [900, 1500]],
    ["giveUp", 420],
    ["joinDistance", 300],
    ["deepDistance", 4500],
    ["mineMax", 5],
    ["mineLife", 1500],
    ["front", 3800],     // м: ближе к линии фронта — полоса «фронт» (на Напфе было 1900, карта вдвое больше)
    ["deep", 7000]       // м: дальше от линии — глубокий тыл стороны (на Напфе 3500)
];

NF_cell_cls = createHashMapFromArray [
    ["sl", ["CUP_I_GUE_Commander", "I_C_Soldier_Para_2_F"]],
    ["rifle", ["CUP_I_GUE_Soldier_AKM", "I_C_Soldier_Para_1_F"]],
    ["mg", ["CUP_I_GUE_Soldier_MG", "I_C_Soldier_Para_4_F"]],
    ["at", ["CUP_I_GUE_Soldier_AT", "I_C_Soldier_Para_5_F"]],
    ["medic", ["CUP_I_GUE_Medic", "I_C_Soldier_Para_3_F"]],
    ["marksman", ["CUP_I_GUE_Sniper", "I_C_Soldier_Para_1_F"]],
    ["sapper", ["CUP_I_GUE_Saboteur", "I_C_Soldier_Para_8_F"]]
];
{ NF_cell_cls set [_x, [_y] call NF_fnc_firstClass] } forEach +NF_cell_cls;

NF_cellTypes = createHashMapFromArray [
    ["ambush", ["засада у города", ["sl", "mg", "rifle", "at", "rifle"], 30]],
    ["raid", ["налёт на окраине", ["sl", "sapper", "rifle", "mg", "rifle", "medic"], 18]],
    ["sabotage", ["диверсия у города", ["sl", "sapper", "sapper", "rifle"], 18]],
    ["patrol", ["вооружённый дозор", ["sl", "rifle", "rifle", "mg"], 12]],
    ["sniper", ["снайперы у дороги", ["marksman", "rifle"], 14]]
];

NF_cellSeq = 0;
NF_cells = [];
NF_cellDone = createHashMap;
NF_cellNews = [];
NF_cellMines = [];
NF_cellNext = 1e12;
NF_cellStrength = 100;

NF_fnc_cellPlayers = { (call NF_fnc_utilPlayers) select { alive _x } };

// Нужны операциям (nf\ops.sqf): возвращены из прежней версии ячеек, сюжета в них нет.
// точка → "front" | "WEST" | "EAST" | "mid" (полоса между ними) | "" (ничья)
NF_fnc_cellZone = {
    private _own = _this call NF_fnc_ownerAt;
    if (_own == "") exitWith { "" };
    if (_this call NF_fnc_isDead) exitWith { "front" };
    private _d = [_this, _own] call NF_fnc_frontDist;
    if (_d < (NF_cell_cfg get "front")) exitWith { "front" };
    if (_d > (NF_cell_cfg get "deep")) exitWith { _own };
    "mid"
};
// [центр, минимум, максимум] → скрытая от игроков точка появления или []
NF_fnc_cellSpot = {
    params ["_c", "_min", "_max"];
    private _res = [];
    private _pl = call NF_fnc_cellPlayers;
    for "_i" from 1 to 40 do {
        private _p = _c getPos [_min + random (_max - _min), random 360];
        _p = [_p select 0, _p select 1, 0];
        if (surfaceIsWater _p || {((surfaceNormal _p) select 2) < 0.78}) then { continue };
        if (_pl findIf { _x distance2D _p < (NF_cell_cfg get "plMin") } >= 0) then { continue };
        private _eye = AGLToASL [_p select 0, _p select 1, 1.6];
        if (_pl findIf { _x distance2D _p < 1100 && {!(terrainIntersectASL [eyePos _x, _eye])} && {!(lineIntersects [eyePos _x, _eye, vehicle _x])} } >= 0) then { continue };
        if ((_p nearEntities [["CAManBase", "LandVehicle"], 220]) findIf { side (group _x) in [SX_sideW, SX_sideE] && {alive _x} } >= 0) then { continue };
        _res = _p;
        break;
    };
    _res
};

NF_fnc_cellNear = {
    params ["_p", "_r"];
    (call NF_fnc_cellPlayers) findIf { _x distance2D _p < _r } >= 0
};

// Города вне секторов ядра, удалённые от исходной линии фронта.
NF_fnc_cellTowns = {
    private _out = [];
    private _core = NF_towns select { _x select 3 };
    {
        private _town = _x;
        // зоны третьей силы из сценария конструктора: её города всегда годятся для ячеек
        if ((_town select 2) == "GUER") then { _out pushBack _town };
        if (!(_town select 3) && {(_town select 2) != "GUER"}) then {
            private _side = _town select 2;
            if (_side in ["WEST", "EAST"]) then {
                private _p = _town select 1;
                private _nearCore = _core findIf {
                    (_x select 2) == _side && {((_x select 1) distance2D _p) < (NF_cell_cfg get "deepDistance")}
                };
                if (_nearCore < 0) then { _out pushBack _town };
            };
        };
    } forEach NF_towns;
    _out
};

// Выбрать глубокий город и сухую точку рядом с ним: [тип, зона] → [цель, сторона, город] или [].
NF_fnc_cellTarget = {
    params ["_type", "_zone"];
    private _towns = call NF_fnc_cellTowns;
    if (_zone in ["WEST", "EAST"]) then {
        _towns = _towns select { (_x select 2) == _zone };
    };
    if (_towns isEqualTo []) exitWith { [] };

    private _town = selectRandom _towns;
    private _anchor = _town select 1;
    private _pos = [_anchor, 260, 8, 0.3] call SX_fnc_landPos;
    if (_pos isEqualTo []) exitWith { [] };

    if (_type in ["ambush", "sniper"]) then {
        private _roads = _pos nearRoads 700;
        if (_roads isNotEqualTo []) then {
            private _roadPos = getPosATL (selectRandom _roads);
            private _roadLand = [_roadPos, 80, 5, 0.3] call SX_fnc_landPos;
            if (_roadLand isNotEqualTo []) then { _pos = _roadLand };
        };
    };
    [_pos, _town select 2, _town select 0]
};

// [роли, точка] → группа ячейки.
NF_fnc_cellGroup = {
    params ["_roles", "_pos"];
    private _g = createGroup [SX_sideG, true];
    if (isNull _g) exitWith { grpNull };
    [_g] call SX_fnc_noHC;
    {
        private _class = NF_cell_cls getOrDefault [_x, ""];
        if (_class != "") then {
            private _u = [_g, [_class, _pos, [], 6, "FORM"]] call NF_fnc_utilCreateMan;
            if (!isNull _u) then {
                [_u, "setSkill", 0.42 + random 0.2] call NF_fnc_netCall;
            };
        };
        if (canSuspend) then { sleep 0.15 };
    } forEach _roles;
    _g setVariable ["NF_cell", true, true];
    _g setGroupIdGlobal [format ["Ячейка %1", 100 + floor random 800]];
    _g
};

NF_fnc_cellWp = {
    params ["_g", "_pos", "_type", "_speed", "_beh", "_mode"];
    if (isNull _g || {!local _g}) exitWith {};
    for "_i" from (count waypoints _g - 1) to 1 step -1 do { deleteWaypoint [_g, _i] };
    private _wp = _g addWaypoint [_pos, 15];
    _wp setWaypointType _type;
    _wp setWaypointSpeed _speed;
    _wp setWaypointBehaviour _beh;
    _wp setWaypointCombatMode _mode;
    [_g, "setCurrentWaypoint", _wp] call NF_fnc_netCall;
};

// Отметить результат один раз; запись в шину создаётся после появления группы в игре.
NF_fnc_cellSettle = {
    params ["_rec", "_outcome"];
    private _id = _rec get "id";
    if (_id in NF_cellDone) exitWith { false };
    NF_cellDone set [_id, _outcome];

    private _type = _rec get "type";
    private _title = (NF_cellTypes get _type) select 0;
    private _where = [_rec get "target"] call SX_fnc_placeText;
    private _text = format ["%1 %2: %3.", _title, _where, ["нападавшие отступили", "отряд был остановлен"] select (_outcome == "foiled")];
    private _g = _rec getOrDefault ["grp", grpNull];
    private _objs = if (isNull _g) then { [] } else { +(units _g) };
    private _pos = _rec get "target";

    NF_cellNews pushBack [dayTime, _text, _rec get "side"];
    if (count NF_cellNews > 8) then { NF_cellNews deleteAt 0 };

    if (_outcome == "hit" && {_type in ["raid", "sabotage", "ambush"]} && {!isNil "SX_fnc_event"}) then {
        private _witnesses = { alive _x && {_x distance2D _pos < 1800} } count (call NF_fnc_cellPlayers);
        ["raid", _pos, _text, [
            ["side", "GUER"],
            ["witnesses", _witnesses],
            ["objs", _objs],
            ["actors", []],
            ["scale", 1]
        ]] call SX_fnc_event;
    };

    ["CELL", format ["%1 %2 · %3 · %4", _id, _type, _outcome, _where]] call SX_fnc_log;
    true
};

// [вид, зона] → создать событие; возвращает id или пустую строку.
NF_fnc_cellStart = {
    params ["_type", "_zone", ["_force", false]];
    if !(_type in NF_cellTypes) exitWith { "" };

    private _targetData = [_type, _zone] call NF_fnc_cellTarget;
    if (_targetData isEqualTo []) exitWith { "" };
    _targetData params ["_target", "_side", "_town"];

    private _near = [_target, NF_cell_cfg get "nearReal"] call NF_fnc_cellNear;
    if (_near && {!_force}) exitWith { "" };

    private _aliveCells = NF_cells select {
        private _g = _x getOrDefault ["grp", grpNull];
        !isNull _g && {{ alive _x } count units _g > 0}
    };
    private _budget = "events" call SX_fnc_budget;
    private _actorBudget = "actors" call SX_fnc_budget;
    private _menNow = 0;
    { private _g = _x getOrDefault ["grp", grpNull]; if (!isNull _g) then { _menNow = _menNow + ({ alive _x } count units _g) } } forEach NF_cells;
    private _roles = (NF_cellTypes get _type) select 1;
    if !(missionNamespace getVariable ["AW_thirdForce", true]) exitWith { "" };   // сценарий на 2 стороны: третьей силы нет
    if (count _aliveCells >= ((_budget min (NF_cell_cfg get "maxLive")) max 1)) exitWith { "" };
    if (_menNow + count _roles > _actorBudget) exitWith { "" };

    private _spot = [];
    (_target distance2D [0, 0, 0]); // удержать расчёт точки в scheduled-контексте
    (NF_cell_cfg get "tgtDist") params ["_min", "_max"];
    private _players = call NF_fnc_cellPlayers;
    for "_i" from 1 to 35 do {
        private _candidate = _target getPos [_min + random (_max - _min), random 360];
        _candidate = [_candidate, 80, 6, 0.3] call SX_fnc_landPos;
        if (_candidate isNotEqualTo [] &&
            {!surfaceIsWater _candidate} &&
            {_players findIf { _x distance2D _candidate < (NF_cell_cfg get "plMin") } < 0}) exitWith {
            _spot = _candidate;
        };
    };
    if (_spot isEqualTo []) exitWith { "" };

    private _g = [_roles, _spot] call NF_fnc_cellGroup;
    if (isNull _g || {{ alive _x } count units _g == 0}) exitWith {
        if (!isNull _g) then { deleteGroup _g };
        ""
    };

    NF_cellSeq = NF_cellSeq + 1;
    private _id = format ["cell_%1", NF_cellSeq];
    private _rec = createHashMapFromArray [
        ["id", _id], ["type", _type], ["zone", _zone], ["side", _side], ["town", _town],
        ["target", _target], ["phase", "in"], ["t0", time],
        ["men0", { alive _x } count units _g], ["grp", _g], ["eventDone", false]
    ];
    [_g, _target, ["SAD", "MOVE"] select (_type in ["sabotage", "raid"]), "NORMAL", "AWARE", "RED"] call NF_fnc_cellWp;
    NF_cells pushBack _rec;
    ["CELL", format ["%1 %2 вышла к %3", _id, _type, _town]] call SX_fnc_log;
    _id
};

NF_fnc_cellRetreat = {
    params ["_rec"];
    private _g = _rec get "grp";
    if (isNull _g) exitWith {};
    private _lead = leader _g;
    if (isNull _lead) exitWith {};
    private _center = getPosATL _lead;
    (NF_cell_cfg get "retreat") params ["_min", "_max"];
    private _hide = [_center, _min + random (_max - _min), random 360] call SX_fnc_landPos;
    if (_hide isEqualTo []) then { _hide = _center getPos [_min, random 360] };
    _rec set ["phase", "out"];
    _rec set ["tOut", time];
    [_g, "enableAttack", false] call NF_fnc_netCall;
    { [_x, "doFollow", _lead] call NF_fnc_netCall } forEach units _g;
    [_g, _hide, "MOVE", "FULL", "AWARE", "GREEN"] call NF_fnc_cellWp;
};

NF_fnc_cellTick = {
    {
        private _rec = _x;
        private _g = _rec getOrDefault ["grp", grpNull];
        if (isNull _g) then {
            _rec set ["phase", "done"];
            continue;
        };
        private _live = (units _g) select { alive _x && {!captive _x} };
        private _lead = leader _g;
        if (_live isEqualTo [] || {isNull _lead}) then {
            if ((_rec get "phase") in ["in", "fight"]) then { [_rec, "foiled"] call NF_fnc_cellSettle };
            _rec set ["phase", "done"];
            continue;
        };

        switch (_rec get "phase") do {
            case "in": {
                if (_lead distance2D (_rec get "target") < 260 ||
                    {behaviour _lead == "COMBAT"} ||
                    {time - (_rec get "t0") > 300}) then {
                    private _fight = NF_cell_cfg get "fight";
                    _rec set ["phase", "fight"];
                    _rec set ["tEnd", time + (_fight select 0) + random ((_fight select 1) - (_fight select 0))];
                };
            };
            case "fight": {
                private _reached = _live findIf { _x distance2D (_rec get "target") < 45 } >= 0;
                if (_reached || {time > (_rec get "tEnd")}) then {
                    [_rec, ["foiled", "hit"] select _reached] call NF_fnc_cellSettle;
                    [_rec] call NF_fnc_cellRetreat;
                };
            };
            case "out": {
                private _hide = _rec getOrDefault ["hide", getPosATL _lead];
                private _far = !([getPosATL _lead, 520] call NF_fnc_cellNear);
                if (_far && {_lead distance2D _hide < 140 || {time - (_rec get "tOut") > (NF_cell_cfg get "giveUp")}}) then {
                    { deleteVehicle _x } forEach units _g;
                    deleteGroup _g;
                    _rec set ["phase", "done"];
                };
            };
        };
    } forEach NF_cells;

    NF_cells = NF_cells select { (_x get "phase") != "done" };
    NF_cellMines = NF_cellMines select {
        _x params ["_mine", "_expires"];
        if (isNull _mine || {!alive _mine}) then { false } else {
            if (time > _expires && {!([getPosATL _mine, 300] call NF_fnc_cellNear)}) then {
                deleteVehicle _mine;
                false
            } else {
                true
            }
        }
    };
};

// Пауза до следующего события, с.
NF_fnc_cellGap = {
    private _gap = NF_cell_cfg get "gap";
    (_gap select 0) + random ((_gap select 1) - (_gap select 0))
};

NF_fnc_cellPick = {
    private _zones = ["WEST", "EAST"];
    private _zone = selectRandom _zones;
    private _types = keys NF_cellTypes;
    private _type = selectRandom _types;
    [_type, _zone]
};

NF_fnc_cellText = {
    params [["_side", "", [""]]];
    private _news = NF_cellNews select { (_x select 2) == _side || {(_x select 2) == ""} };
    if (_news isEqualTo []) exitWith { "В глубоких городах замечены вооружённые ячейки." };
    private _last = _news select (count _news - 1);
    format ["Последнее сообщение: %1", (_last select 1) select [0, 150]]
};

// Сохранение состояния; порядок полей оставлен совместимым с прежней точкой вызова.
NF_fnc_cellSave = {
    [
        NF_cellSeq,
        (NF_cellNext - time) max 0,
        [ ["strength", NF_cellStrength] ],
        NF_cellDone toArray false,
        +NF_cellNews,
        (NF_cells select { (_x get "phase") in ["in", "fight"] }) apply {
            [
                _x get "id", _x get "type", _x get "zone", _x get "side", _x get "town",
                +(_x get "target"), getPosATL leader (_x get "grp"),
                _x get "men0", { alive _x } count units (_x get "grp"),
                _x get "phase", false, ((_x getOrDefault ["tEnd", time + 120]) - time) max 20
            ]
        }
    ]
};

NF_fnc_cellRestore = {
    params ["_seq", "_wait", "_strengthData", "_done", "_news", "_live"];
    NF_cellSeq = _seq;
    NF_cellNext = time + (_wait max 60);
    if (_strengthData isEqualType [] && {!(_strengthData isEqualTo [])}) then {
        NF_cellStrength = (_strengthData select 0) param [1, 100];
    };
    NF_cellDone = createHashMapFromArray _done;
    NF_cellNews = _news;
    {
        _x params ["_id", "_type", "_zone", "_side", "_town", "_target", "_pos", "_men0", "_alive", "_phase", "", "_left"];
        if (_id in NF_cellDone || {!(_type in NF_cellTypes)} || {_alive <= 0}) then { continue };
        private _roles = ((NF_cellTypes get _type) select 1) select [0, _alive];
        private _g = [_roles, _pos] call NF_fnc_cellGroup;
        if (isNull _g || {{ alive _x } count units _g == 0}) then { continue };
        [_g, _target, ["SAD", "MOVE"] select (_type in ["sabotage", "raid"]), "NORMAL", "AWARE", "RED"] call NF_fnc_cellWp;
        NF_cells pushBack createHashMapFromArray [
            ["id", _id], ["type", _type], ["zone", _zone], ["side", _side], ["town", _town],
            ["target", _target], ["phase", _phase], ["t0", time], ["men0", _men0],
            ["grp", _g], ["tEnd", time + _left], ["eventDone", false]
        ];
    } forEach _live;
};

[] spawn {
    waitUntil { sleep 2; time > 10 };
    if (NF_cellNext > 1e11) then {
        private _first = NF_cell_cfg get "first";
        NF_cellNext = time + (_first select 0) + random ((_first select 1) - (_first select 0));
    };

    while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
        sleep 5;
        call NF_fnc_cellTick;

        private _rep = missionNamespace getVariable ["NF_rep", 0];
        if (_rep >= 25) then {
            private _players = call NF_fnc_cellPlayers;
            {
                private _rec = _x;
                private _g = _rec getOrDefault ["grp", grpNull];
                if (!isNull _g && {_players findIf {
                    alive _x && {side group _x in [SX_sideW, SX_sideE]} &&
                    {_x distance2D (getPosATL leader _g) < (NF_cell_cfg get "joinDistance")}
                } >= 0}) then {
                    private _player = _players select (_players findIf {
                        alive _x && {side group _x in [SX_sideW, SX_sideE]} &&
                        {_x distance2D (getPosATL leader _g) < (NF_cell_cfg get "joinDistance")}
                    });
                    private _newGroup = createGroup [side group _player, true];
                    if (!isNull _newGroup) then {
                        [units _g, "joinSilent", _newGroup] call NF_fnc_netCall;
                        _rec set ["phase", "done"];
                        ["CELL", format ["%1 бойцов перешли на сторону %2", count units _g, side group _player]] call SX_fnc_log;
                    };
                };
            } forEach +NF_cells;
        };
        NF_cells = NF_cells select { (_x get "phase") != "done" };

        if (time >= NF_cellNext) then {
            private _made = "";
            for "_i" from 1 to 6 do {
                (call NF_fnc_cellPick) params ["_type", "_zone"];
                _made = [_type, _zone] call NF_fnc_cellStart;
                if (_made != "") exitWith {};
            };
            NF_cellNext = time + (if (_made == "") then { 45 } else { call NF_fnc_cellGap });
        };
    };
};

["CELL", format ["подпольные ячейки готовы: классов %1 из %2", { _x != "" } count values NF_cell_cls, count NF_cell_cls]] call NF_fnc_log;
