// WarKit — гражданские службы. Только сервер, грузится после live.sqf и wk_comms.sqf. Включается параметром лобби WK_services.
//  • Скорая: машина реанимации приезжает к раненым и умирающим мирным жителям рядом с игроками и к авариям
//    (происшествие «crash» из live.sqf), лечит их, докладывает на канале спасателей и уезжает.
//  • Полиция: служит владельцу города, поэтому в чужом городе враждебна. Выезжает на небольшие перестрелки у городов
//    и на звонки жителей о вооружённых чужаках в городе, на мародёров (происшествие «bandits»). Докладывает на C_pol.
//  • Народная милиция повстанцев: когда у стороны из cfg "rebelSides" не меньше 15 % территории и 3 городов, у неё
//    появляется свой канал, патрули в её городах; патрули идут на чужих бойцов у своих городов, докладывают по рации
//    и иногда помогают своим отрядам в соседнем бою.
// Машины и люди появляются только у игроков (не дальше cfg "range") и вдали от их глаз, после работы удаляются.
if (!isServer) exitWith {};
if (!isNil "WK_servicesLoaded") exitWith {};
WK_servicesLoaded = true;

WK_svc_cfg = createHashMapFromArray [
    ["tick",       20],      // с: шаг цикла
    ["range",      2500],    // м: службы работают только в этом радиусе от игроков
    ["spawnMin",   650],     // м: машина появляется не ближе к цели…
    ["spawnMax",   1200],    // …и не дальше
    ["hideFrom",   450],     // м: и не ближе к любому игроку
    ["life",       900],     // с: самое долгое дежурство одного выезда
    ["ambMax",     2],       // машин скорой одновременно
    ["ambCd",      60],      // с: между вызовами скорой
    ["hurt",       0.45],    // повреждение мирного, при котором зовут скорую
    ["polMax",     3],       // нарядов полиции одновременно
    ["polCd",      300],     // с: один город вызывает полицию не чаще
    ["fightWin",   120],     // с: окно подсчёта убитых у города
    ["fightMax",   4],       // убитых за окно: больше — это уже бой армий, полиция не едет
    ["fightTown",  900],     // м: перестрелка «у города»
    ["callTown",   450],     // м: чужак «в городе»
    ["callCiv",    150],     // м: …рядом с мирными
    ["callP",      0.5],     // шанс, что жители позвонят
    ["rebelSides", [["GUER"], ["WEST"]] select ((missionNamespace getVariable ["AW_mode", "front"]) == "antistasi")],   // в Антистасисе повстанцы — лагерь игроков (роль WEST)
    ["rebelShare", 0.15],
    ["rebelTowns", 3],
    ["rebelMax",   3],       // патрулей милиции одновременно
    ["rebelCd",    240],     // с: между новыми патрулями
    ["rebelFoe",   500],     // м: чужие бойцы у города милиции
    ["rebelHelpP", 0.3],     // шанс помочь своим в бою рядом
    ["ambCls",     ["C_Van_02_medevac_F", "C_IDAP_Van_02_medevac_F", "C_Van_02_transport_F", "C_Van_01_box_F", "C_Offroad_01_F"]],
    ["medCls",     ["C_Man_Paramedic_01_F", "C_IDAP_Man_Paramedic_01_F", "C_man_1"]],
    ["polCarCls",  ["B_GEN_Offroad_01_gen_F", "B_GEN_Offroad_01_comms_F", "C_Offroad_01_F"]],
    ["polManCls",  ["B_GEN_Soldier_F", "B_GEN_Commander_F", "B_Soldier_F"]],
    ["rebManCls",  ["I_G_Soldier_F", "I_G_Soldier_AR_F", "I_C_Soldier_Para_1_F", "I_Soldier_F"]]
];

WK_svcOn = (if (isNil "SX_fnc_param") then { 1 } else { ["WK_services", 1] call SX_fnc_param }) == 1;
if (!WK_svcOn) exitWith { diag_log text "WK|SVC|службы выключены параметром WK_services" };

WK_svc = [];                         // выезды: hashmap kind/side/grp/veh/target/t0/phase/town/key
WK_svcT = createHashMap;             // таймеры: ключ → время
WK_svcFights = createHashMap;        // город → [время убийства, …]
WK_svcRebel = createHashMap;         // сторона → включена ли милиция

WK_fnc_svcPlayers = { allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} } };
WK_fnc_svcNearPlayer = {
    params ["_p", "_r"];
    (call WK_fnc_svcPlayers) findIf { _x distance2D _p < _r } >= 0
};
WK_fnc_svcSay = {
    params ["_ch", "_from", "_text", ["_side", ""], ["_exact", ""]];
    if (isNil "NF_fnc_radioEmit") exitWith {};
    [_side, _ch, _from, _text, "", _exact] call NF_fnc_radioEmit;
};
WK_fnc_svcPlace = { if (!isNil "SX_fnc_placeText") then { [_this] call SX_fnc_placeText } else { _this call NF_fnc_placeName } };

// точка появления: дорога в кольце вокруг цели, не на глазах у игроков
WK_fnc_svcSpawnPos = {
    params ["_to"];
    private _cfg = WK_svc_cfg;
    private _best = [];
    for "_i" from 0 to 11 do {
        private _p = _to getPos [(_cfg get "spawnMin") + random ((_cfg get "spawnMax") - (_cfg get "spawnMin")), _i * 30 + random 20];
        if (!surfaceIsWater _p && {!([_p, _cfg get "hideFrom"] call WK_fnc_svcNearPlayer)}) then {
            private _r = _p nearRoads 150;
            if (_r isNotEqualTo []) exitWith { _best = getPosATL (_r select 0) };
            if (_best isEqualTo []) then { _best = _p };
        };
        if (_best isNotEqualTo [] && {(_best nearRoads 5) isNotEqualTo []}) exitWith {};
    };
    _best
};

// [сторона-объект, класс машины, классы людей, сколько людей, точка] → [группа, машина]
WK_fnc_svcCrew = {
    params ["_sideObj", "_car", "_men", "_n", "_p"];
    private _g = createGroup [_sideObj, true];
    if (isNull _g) exitWith { [grpNull, objNull] };
    if (!isNil "SX_fnc_noHC") then { [_g] call SX_fnc_noHC };
    private _v = objNull;
    if (_car != "") then {
        _v = createVehicle [_car, _p, [], 0, "NONE"];
        _v setDir (random 360);
        _v lock 2;
    };
    for "_i" from 1 to _n do {
        private _u = _g createUnit [_men, _p, [], 4, "NONE"];
        if (!isNull _u) then {
            _u setSkill 0.4;
            if (!isNull _v) then { if (_i == 1) then { _u moveInDriver _v } else { _u moveInCargo _v } };
        };
    };
    [_g, _v]
};

WK_fnc_svcAdd = {
    params ["_kind", "_side", "_g", "_v", "_to", ["_town", ""], ["_key", ""]];
    private _h = createHashMapFromArray [["kind", _kind], ["side", _side], ["grp", _g], ["veh", _v], ["target", _to], ["t0", time], ["phase", "go"], ["town", _town], ["key", _key]];
    WK_svc pushBack _h;
    _h
};

WK_fnc_svcGone = {
    params ["_h"];
    private _g = _h get "grp"; private _v = _h get "veh";
    if (!isNull _g) then { { if !(isPlayer _x) then { deleteVehicle _x } } forEach units _g; deleteGroup _g };
    if (!isNull _v && {(crew _v) findIf { isPlayer _x } < 0}) then { deleteVehicle _v };
    _h set ["phase", "gone"];
};

// ================= скорая =================
WK_fnc_svcHurt = {
    params ["_u"];
    alive _u && {damage _u >= (WK_svc_cfg get "hurt") || {lifeState _u == "INCAPACITATED"}}
};
WK_fnc_svcAmbCall = {
    params ["_to", "_why", ["_inc", createHashMap]];
    private _cfg = WK_svc_cfg;
    if ({ (_x get "kind") == "amb" && {(_x get "phase") != "gone"} } count WK_svc >= (_cfg get "ambMax")) exitWith { false };
    if (time < (WK_svcT getOrDefault ["amb", 0])) exitWith { false };
    private _car = [_cfg get "ambCls"] call NF_fnc_firstClass;
    private _man = [_cfg get "medCls"] call NF_fnc_firstClass;
    if (_car == "" || {_man == ""}) exitWith { false };
    private _p = [_to] call WK_fnc_svcSpawnPos;
    if (_p isEqualTo []) exitWith { false };
    ([civilian, _car, _man, 2, _p] call WK_fnc_svcCrew) params ["_g", "_v"];
    if (isNull _g) exitWith { false };
    _g setBehaviour "CARELESS"; _g setSpeedMode "FULL";
    { _x allowFleeing 0; _x setCaptive true } forEach units _g;
    (driver _v) doMove _to;
    private _h = ["amb", "", _g, _v, _to] call WK_fnc_svcAdd;
    _h set ["inc", _inc];
    WK_svcT set ["amb", time + (_cfg get "ambCd")];
    ["res", "Скорая помощь", format ["Бригада выехала: %1, %2.", _why, _to call WK_fnc_svcPlace]] call WK_fnc_svcSay;
    true
};
WK_fnc_svcAmbStep = {
    params ["_h"];
    private _g = _h get "grp"; private _v = _h get "veh"; private _to = _h get "target";
    private _crew = (units _g) select { alive _x };
    if (_crew isEqualTo []) exitWith {
        ["res", "Диспетчер скорой", format ["Бригада не выходит на связь, %1.", _to call WK_fnc_svcPlace]] call WK_fnc_svcSay;
        _h set ["phase", "gone"];
    };
    switch (_h get "phase") do {
        case "go": {
            if ((leader _g) distance2D _to < 60 || {isNull _v} || {!canMove _v}) then {
                { unassignVehicle _x; [_x] orderGetIn false; _x action ["Eject", vehicle _x] } forEach _crew;
                _h set ["phase", "work"]; _h set ["tw", time];
            } else {
                if (speed _v < 2) then { (driver _v) doMove _to };
            };
        };
        case "work": {
            private _hurt = (_to nearEntities ["CAManBase", 60]) select { side group _x == civilian && {!isPlayer _x} && {[_x] call WK_fnc_svcHurt} && {!(_x in _crew)} };
            if (_hurt isEqualTo []) exitWith {
                if (time - (_h get "tw") > 8) then {
                    // все живые на ногах — домой; происшествие закрыто силами скорой
                    private _inc = _h getOrDefault ["inc", createHashMap];
                    if (count _inc > 0 && {(_inc getOrDefault ["state", ""]) == "open"}) then {
                        _inc set ["state", "done"];
                        _inc set ["until", (_inc get "until") min (time + 600)];
                        if (!isNil "NF_fnc_liveAdd") then { ["inc", format ["Скорая забрала пострадавших с места аварии, %1.", _to call WK_fnc_svcPlace], _to] call NF_fnc_liveAdd };
                    };
                    ["res", "Скорая помощь", format ["Помощь оказана, %1. Возвращаемся.", _to call WK_fnc_svcPlace]] call WK_fnc_svcSay;
                    { _x assignAsCargo _v; [_x] orderGetIn true } forEach _crew;
                    if (!isNull _v && {alive _v}) then { (_crew select 0) assignAsDriver _v };
                    _h set ["phase", "back"]; _h set ["tb", time];
                };
            };
            private _med = _crew select 0;
            private _p = _hurt select 0;
            if (_med distance _p > 3) then { _med doMove (getPosATL _p) } else {
                _med playMoveNow "AinvPknlMstpSnonWnonDnon_medic_1";
                _p setDamage 0;
                _p setUnconscious false;
                _p switchMove "";
                _p enableAI "PATH";
                _p setVariable ["WK_healed", time, true];
            };
            _h set ["tw", time];
        };
        case "back": {
            if (time - (_h get "tb") > 25 && {!([getPosATL (leader _g), 300] call WK_fnc_svcNearPlayer)}) then { [_h] call WK_fnc_svcGone };
            if (!isNull _v && {alive _v} && {!isNull driver _v} && {speed _v < 2}) then { (driver _v) doMove ((getPosATL _v) getPos [1500, (_to getDir _v)]) };
        };
    };
};
WK_fnc_svcAmbScan = {
    private _cfg = WK_svc_cfg;
    // аварии из live.sqf, сцена которых сейчас стоит у игроков
    if (!isNil "NF_incs") then {
        {
            private _i = _x;
            if ((_i get "type") == "crash" && {(_i get "state") == "open"} && {_i get "on"} && {!(_i getOrDefault ["wkAmb", false])}) then {
                if ([_i get "pos", "авария с пострадавшими", _i] call WK_fnc_svcAmbCall) then { _i set ["wkAmb", true] };
            };
        } forEach NF_incs;
    };
    // раненые и умирающие мирные рядом с игроками
    {
        private _pl = _x;
        private _hurt = (_pl nearEntities ["CAManBase", _cfg get "range"]) select {
            side group _x == civilian && {!isPlayer _x} && {[_x] call WK_fnc_svcHurt} && {!(_x getVariable ["WK_ambCalled", false])}
        };
        if (_hurt isNotEqualTo []) exitWith {
            private _u = _hurt select 0;
            if ([getPosATL _u, "ранен мирный житель"] call WK_fnc_svcAmbCall) then {
                { if (_x distance _u < 60) then { _x setVariable ["WK_ambCalled", true] } } forEach _hurt;
            };
        };
    } forEach (call WK_fnc_svcPlayers);
};

// ================= полиция =================
WK_fnc_svcPolCall = {
    params ["_to", "_town", "_why"];
    private _cfg = WK_svc_cfg;
    if (_town == "" || {time < (WK_svcT getOrDefault ["pol_" + _town, 0])}) exitWith { false };
    if ({ (_x get "kind") == "pol" && {(_x get "phase") != "gone"} } count WK_svc >= (_cfg get "polMax")) exitWith { false };
    private _own = if (!isNil "NF_frontTowns") then { NF_frontTowns getOrDefault [_town, ""] } else { "" };
    if (_own == "") then { _own = _to call NF_fnc_ownerAt };
    if !(_own in ["WEST", "EAST", "GUER"]) exitWith { false };
    private _car = [_cfg get "polCarCls"] call NF_fnc_firstClass;
    private _man = [_cfg get "polManCls"] call NF_fnc_firstClass;
    if (_man == "") exitWith { false };
    private _p = [_to] call WK_fnc_svcSpawnPos;
    if (_p isEqualTo []) exitWith { false };
    ([_own call NF_fnc_sideObj, _car, _man, 3, _p] call WK_fnc_svcCrew) params ["_g", "_v"];
    if (isNull _g) exitWith { false };
    _g setBehaviour "AWARE"; _g setSpeedMode "FULL"; _g setCombatMode "YELLOW";
    if (!isNull _v) then { (driver _v) doMove _to } else { (leader _g) doMove _to };
    { _x setVariable ["WK_police", true, true] } forEach units _g;
    ["pol", _own, _g, _v, _to, _town] call WK_fnc_svcAdd;
    WK_svcT set ["pol_" + _town, time + (_cfg get "polCd")];
    ["pol", format ["Дежурный (%1)", _town], format ["%1, %2. Наряд выехал.", _why, _to call WK_fnc_svcPlace]] call WK_fnc_svcSay;
    true
};
WK_fnc_svcPolStep = {
    params ["_h"];
    private _g = _h get "grp"; private _v = _h get "veh"; private _to = _h get "target";
    private _alive = (units _g) select { alive _x };
    if (_alive isEqualTo []) exitWith {
        ["pol", format ["Дежурный (%1)", _h get "town"], format ["Наряд не отвечает, %1. Возможно, есть потери.", _to call WK_fnc_svcPlace]] call WK_fnc_svcSay;
        if (!isNil "NF_fnc_liveAdd") then { ["civ", format ["Погиб полицейский наряд, %1.", _to call WK_fnc_svcPlace], _to] call NF_fnc_liveAdd };
        _h set ["phase", "gone"];
    };
    switch (_h get "phase") do {
        case "go": {
            if ((leader _g) distance2D _to < 150 || {isNull _v} || {!canMove _v}) then {
                { unassignVehicle _x; [_x] orderGetIn false } forEach _alive;
                while { count waypoints _g > 0 } do { deleteWaypoint [_g, 0] };
                private _w = _g addWaypoint [_to, 30];
                _w setWaypointType "SAD";
                _g setBehaviour "COMBAT";
                _h set ["phase", "work"]; _h set ["tw", time];
            } else {
                if (!isNull _v && {speed _v < 2} && {!isNull driver _v}) then { (driver _v) doMove _to };
            };
        };
        case "work": {
            private _side = _h get "side";
            private _foes = (_to nearEntities ["CAManBase", 250]) select { alive _x && {!captive _x} && {[_side, _x call NF_fnc_sideStr] call WK_fnc_svcHostile} };
            if (_foes isEqualTo [] && {time - (_h get "tw") > 120}) then {
                ["pol", format ["Наряд (%1)", _h get "town"], format ["На месте спокойно, %1. Возвращаемся.", _to call WK_fnc_svcPlace]] call WK_fnc_svcSay;
                _h set ["phase", "back"]; _h set ["tb", time];
                if (!isNull _v && {alive _v}) then { { _x assignAsCargo _v } forEach _alive; (_alive select 0) assignAsDriver _v; _alive orderGetIn true };
            };
            if (_foes isNotEqualTo []) then {
                if !(_h getOrDefault ["warned", false]) then {
                    _h set ["warned", true];
                    ["pol", format ["Наряд (%1)", _h get "town"], format ["Вижу вооружённых, %1, %2 человек. Работаем.", _to call WK_fnc_svcPlace, count _foes]] call WK_fnc_svcSay;
                };
                _h set ["tw", time];
            };
        };
        case "back": {
            if (time - (_h get "tb") > 30 && {!([getPosATL (leader _g), 300] call WK_fnc_svcNearPlayer)}) then { [_h] call WK_fnc_svcGone };
        };
    };
};
// две стороны враждуют? (полиция города не трогает своих и мирных)
WK_fnc_svcHostile = {
    params ["_a", "_b"];
    _a != _b && {_b in ["WEST", "EAST", "GUER"]} && {((_a call NF_fnc_sideObj) getFriend (_b call NF_fnc_sideObj)) < 0.6}
};
// звонки жителей: вооружённые чужаки в городе рядом с мирными
WK_fnc_svcPolScan = {
    private _cfg = WK_svc_cfg;
    {
        _x params ["_town", "_tp"];
        if ([_tp, _cfg get "range"] call WK_fnc_svcNearPlayer && {time >= (WK_svcT getOrDefault ["pol_" + _town, 0])}) then {
            private _own = if (!isNil "NF_frontTowns") then { NF_frontTowns getOrDefault [_town, ""] } else { "" };
            if (_own != "") then {
                private _arm = (_tp nearEntities ["CAManBase", _cfg get "callTown"]) select {
                    alive _x && {!captive _x} && {currentWeapon _x != ""} && {vehicle _x == _x} && {[_own, _x call NF_fnc_sideStr] call WK_fnc_svcHostile}
                };
                private _seen = _arm select { private _m = _x; ((_m nearEntities ["CAManBase", _cfg get "callCiv"]) findIf { side group _x == civilian && {alive _x} && {!isPlayer _x} }) >= 0 };
                if (_seen isNotEqualTo [] && {count _arm <= 8}) then {
                    if (random 1 < (_cfg get "callP")) then {
                        [getPosATL (_seen select 0), _town, format ["Звонок жителей: в городе %1 вооружённые люди", _town]] call WK_fnc_svcPolCall;
                    } else { WK_svcT set ["pol_" + _town, time + 60] };
                };
            };
        };
    } forEach NF_towns;
    // мародёры (происшествие «bandits»)
    if (!isNil "NF_incs") then {
        {
            private _i = _x;
            if ((_i get "type") == "bandits" && {(_i get "state") == "open"} && {_i get "on"} && {!(_i getOrDefault ["wkPol", false])}) then {
                if ([_i get "pos", _i get "town", "Мародёры грабят дома"] call WK_fnc_svcPolCall) then { _i set ["wkPol", true] };
            };
        } forEach NF_incs;
    };
    // небольшие перестрелки у городов
    {
        private _town = _x;
        private _l = (WK_svcFights get _town) select { time - (_x select 0) < (_cfg get "fightWin") };
        WK_svcFights set [_town, _l];
        if (_l isEqualTo []) then { WK_svcFights deleteAt _town } else {
            if (count _l <= (_cfg get "fightMax") && {time - ((_l select -1) select 0) > 20}) then {
                [(_l select -1) select 1, _town, "Сообщают о стрельбе"] call WK_fnc_svcPolCall;
            };
        };
    } forEach (keys WK_svcFights);
};
addMissionEventHandler ["EntityKilled", {
    params ["_u"];
    if !(_u isKindOf "CAManBase") exitWith {};
    private _p = getPosATL _u;
    (_p call NF_fnc_nearestTown) params ["_town", "_d"];
    if (_town == "" || {_d > (WK_svc_cfg get "fightTown")}) exitWith {};
    private _l = WK_svcFights getOrDefault [_town, []];
    _l pushBack [time, _p];
    WK_svcFights set [_town, _l];
}];

// ================= народная милиция повстанцев =================
WK_fnc_svcRebelKey = { format ["D_rpol_%1", _this] };
WK_fnc_svcRebelSay = {
    params ["_side", "_from", "_text"];
    if (WK_svcRebel getOrDefault [_side, false] && {!isNil "WK_fnc_chanAdd"} && {(missionNamespace getVariable ["WK_comms", 1]) == 1}) then {
        [_side, "unit", _from, _text, "", _side call WK_fnc_svcRebelKey] call NF_fnc_radioEmit;
    } else {
        ["pol", _from, _text] call WK_fnc_svcSay;
    };
};
WK_fnc_svcRebelScan = {
    private _cfg = WK_svc_cfg;
    private _share = missionNamespace getVariable ["NF_frontShare", createHashMap];
    if !(_share isEqualType createHashMap) then { _share = createHashMap };
    {
        private _side = _x;
        private _towns = if (isNil "NF_frontTowns") then { [] } else { (keys NF_frontTowns) select { (NF_frontTowns get _x) == _side } };
        private _on = (_share getOrDefault [_side, 0]) >= (_cfg get "rebelShare") && {count _towns >= (_cfg get "rebelTowns")};
        private _was = WK_svcRebel getOrDefault [_side, false];
        if (_on != _was) then {
            WK_svcRebel set [_side, _on];
            private _nm = (missionNamespace getVariable ["AW_sideNames", createHashMap]) getOrDefault [_side, "повстанцы"];
            if (_on) then {
                if (!isNil "WK_fnc_chanAdd" && {(missionNamespace getVariable ["WK_comms", 1]) == 1}) then { [_side call WK_fnc_svcRebelKey, _side, format ["Народная милиция (%1)", _nm]] call WK_fnc_chanAdd };
                if (!isNil "NF_fnc_liveAdd") then { ["cell", format ["Сторона «%1» удерживает уже %2 городов и создала народную милицию.", _nm, count _towns]] call NF_fnc_liveAdd };
                [_side, "Штаб милиции", "Народная милиция на связи. Патрули выходят в города."] call WK_fnc_svcRebelSay;
            } else {
                if (!isNil "WK_fnc_chanDel") then { (_side call WK_fnc_svcRebelKey) call WK_fnc_chanDel };
                if (!isNil "NF_fnc_liveAdd") then { ["cell", format ["Народная милиция стороны «%1» распущена: городов слишком мало.", _nm]] call NF_fnc_liveAdd };
            };
        };
        if (_on) then {
            // новые патрули в городах у игроков
            private _mine = WK_svc select { (_x get "kind") == "reb" && {(_x get "side") == _side} && {(_x get "phase") != "gone"} };
            if (count _mine < (_cfg get "rebelMax") && {time >= (WK_svcT getOrDefault ["reb_" + _side, 0])}) then {
                private _busy = _mine apply { _x get "town" };
                private _near = [];
                {
                    private _t = _x;
                    private _i = NF_towns findIf { (_x select 0) == _t };
                    if (_i >= 0 && {!(_t in _busy)}) then {
                        private _tp = (NF_towns select _i) select 1;
                        if ([_tp, _cfg get "range"] call WK_fnc_svcNearPlayer && {!([_tp, 350] call WK_fnc_svcNearPlayer)}) then { _near pushBack [_t, _tp] };
                    };
                } forEach _towns;
                if (_near isNotEqualTo []) then {
                    (selectRandom _near) params ["_t", "_tp"];
                    private _man = [_cfg get "rebManCls"] call NF_fnc_firstClass;
                    if (_man != "") then {
                        ([_side call NF_fnc_sideObj, "", _man, 4, _tp getPos [80, random 360]] call WK_fnc_svcCrew) params ["_g"];
                        if (!isNull _g) then {
                            { _x setVariable ["WK_militia", true, true] } forEach units _g;
                            [[_g, _tp, 180], "taskPatrol"] call NF_fnc_utilTaskCall;
                            ["reb", _side, _g, objNull, _tp, _t] call WK_fnc_svcAdd;
                            [_side, format ["Милиция, %1", _t], format ["Патруль вышел в город %1.", _t]] call WK_fnc_svcRebelSay;
                        };
                    };
                };
                WK_svcT set ["reb_" + _side, time + (_cfg get "rebelCd")];
            };
        };
    } forEach (WK_svc_cfg get "rebelSides");
};
WK_fnc_svcRebStep = {
    params ["_h"];
    private _g = _h get "grp"; private _side = _h get "side"; private _tp = _h get "target";
    if (((units _g) findIf { alive _x }) < 0) exitWith {
        [_side, "Штаб милиции", format ["Патруль в городе %1 не отвечает.", _h get "town"]] call WK_fnc_svcRebelSay;
        _h set ["phase", "gone"];
    };
    if !(WK_svcRebel getOrDefault [_side, false]) exitWith { [_h] call WK_fnc_svcGone };
    if (!([_tp, WK_svc_cfg get "range"] call WK_fnc_svcNearPlayer) && {!([getPosATL leader _g, 400] call WK_fnc_svcNearPlayer)}) exitWith { [_h] call WK_fnc_svcGone };
    if ((_h get "phase") == "work" && {time - (_h getOrDefault ["tw", 0]) < 180}) exitWith {};
    // чужие бойцы у своего города
    private _foes = (_tp nearEntities ["CAManBase", WK_svc_cfg get "rebelFoe"]) select { alive _x && {!captive _x} && {currentWeapon _x != ""} && {[_side, _x call NF_fnc_sideStr] call WK_fnc_svcHostile} };
    if (_foes isNotEqualTo []) exitWith {
        private _f = _foes select 0;
        while { count waypoints _g > 0 } do { deleteWaypoint [_g, 0] };
        private _w = _g addWaypoint [getPosATL _f, 40];
        _w setWaypointType "SAD";
        _g setBehaviour "COMBAT";
        _h set ["phase", "work"]; _h set ["tw", time];
        [_side, format ["Милиция, %1", _h get "town"], format ["Чужие вооружённые у города, %1, %2 человек. Выдвигаемся.", (getPosATL _f) call WK_fnc_svcPlace, count _foes]] call WK_fnc_svcRebelSay;
    };
    // помощь своим в бою рядом
    if ((_h get "phase") != "help" && {random 1 < (WK_svc_cfg get "rebelHelpP") * ((WK_svc_cfg get "tick") / 120)}) then {
        private _fight = allGroups select { side _x == (_side call NF_fnc_sideObj) && {_x != _g} && {behaviour (leader _x) == "COMBAT"} && {(leader _x) distance2D _tp < 1500} && {alive leader _x} };
        if (_fight isNotEqualTo []) then {
            private _at = getPosATL leader (_fight select 0);
            while { count waypoints _g > 0 } do { deleteWaypoint [_g, 0] };
            private _w = _g addWaypoint [_at, 50];
            _w setWaypointType "SAD";
            _h set ["phase", "help"]; _h set ["tw", time];
            [_side, format ["Милиция, %1", _h get "town"], format ["Идём на помощь своим, %1.", _at call WK_fnc_svcPlace]] call WK_fnc_svcRebelSay;
        };
    };
    if ((_h get "phase") in ["work", "help"] && {time - (_h getOrDefault ["tw", 0]) >= 180}) then {
        while { count waypoints _g > 0 } do { deleteWaypoint [_g, 0] };
        [[_g, _tp, 180], "taskPatrol"] call NF_fnc_utilTaskCall;
        _h set ["phase", "go"];
    };
};

// ================= цикл =================
[] spawn {
    waitUntil { sleep 2; time > 30 && {!isNil "NF_fnc_ownerAt"} && {!isNil "NF_towns"} };
    while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
        sleep (WK_svc_cfg get "tick");
        if ((call WK_fnc_svcPlayers) isNotEqualTo []) then {
            call WK_fnc_svcAmbScan;
            call WK_fnc_svcPolScan;
            call WK_fnc_svcRebelScan;
        };
        {
            private _h = _x;
            if ((_h get "phase") != "gone") then {
                if (time - (_h get "t0") > (WK_svc_cfg get "life") && {!([_h get "target", 400] call WK_fnc_svcNearPlayer)}) then { [_h] call WK_fnc_svcGone } else {
                    switch (_h get "kind") do {
                        case "amb": { [_h] call WK_fnc_svcAmbStep };
                        case "pol": { [_h] call WK_fnc_svcPolStep };
                        case "reb": { [_h] call WK_fnc_svcRebStep };
                    };
                };
            };
        } forEach WK_svc;
        WK_svc = WK_svc select { (_x get "phase") != "gone" };
    };
};
diag_log text "WK|SVC|службы включены: скорая, полиция, народная милиция";
