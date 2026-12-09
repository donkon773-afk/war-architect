// «Южный крест» · слой SX — полевые лагеря и быстрое перемещение (таблица переноса, строка 9).
// Грузится на КАЖДОЙ машине: лагеря и перемещение — на сервере, строки меню — у клиента.
//
// КШМ, склады и мачты Напфа остаются. Из ЮК (acw\fn_campAction.sqf) — лагерь игрока: палатки, ящик, флаг и костёр.
//   Ставится там, где стоит игрок (пешком, на суше, не на земле противника), за личные очки или пул «инженерные машины»,
//   не ближе 1 км к противнику и 600 м к другому лагерю. Не больше 2 лагерей у игрока и 8 на сторону.
//   Лагерь теряется, если у него противник, а своих рядом нет. Лагерь — точка выхода огня (sx\firemenu.sqf) и узел перемещения.
// Быстрое перемещение — как NF_fnc_redeploy (nf\shop.sqf): переносятся бойцы группы игрока, которые пешком и рядом с ним (300 м).
//   Отправляться можно от главной базы, развёрнутой КШМ или своего лагеря; прибыть — к любому из них.
//   В бою нельзя: противник ближе 800 м к игроку или к точке прибытия.
//
// Что даёт другим модулям: SX_campsPub (на всех машинах) — [[id, название, [x,y], ключХозяина], …];
//   сервер: [x,y] call SX_fnc_campFoeNear (с радиусом: [[x,y], r]) → есть ли противник рядом.
// Нужен sx\score.sqf (оплата). Сохранение: ключ "camps" в SX_saveHooks.

if (!isNil "SX_campLoaded") exitWith {};
SX_campLoaded = true;

SX_camp_cfg = createHashMapFromArray [
    ["foeMin",    1000],    // м: не ближе к противнику («не ближе N км к врагу»)
    ["gapMin",    600],     // м: между лагерями
    ["baseMin",   1400],    // м: у главной базы лагерь не нужен
    ["perPlayer", 2],
    ["max",       8],       // на сторону (как campLimit в ЮК)
    ["ownCost",   150],     // личных очков
    ["pool",      "eng"],   // … или пул «инженерные машины»
    ["poolCost",  60],
    ["packR",     100],     // м: свернуть лагерь можно, только стоя рядом
    ["lostR",     120],     // м: противник ближе, своих ближе нет — лагерь потерян
    ["travelFoe", 800],     // м: быстрое перемещение запрещено, если противник ближе (бой)
    ["travelGap", 60],      // с между перемещениями одного игрока
    ["nodeBase",  1400],    // м: отправление от главной базы
    ["nodeHq",    500],     // м: … от развёрнутой КШМ
    ["nodeCamp",  300],     // м: … от лагеря
    ["moveR",     300]      // м: кто из группы перемещается вместе с игроком
];

// предметы лагеря: [класс, расстояние от центра, угол от курса, поворот]
SX_campProps = [
    ["Land_TentDome_F",    5, 0,   180],
    ["Land_TentA_F",       6, 80,  90],
    ["Box_NATO_Support_F", 4, 200, 0],
    ["FlagPole_F",         7, 300, 0],
    ["Land_Campfire_F",    2, 130, 0]
];

if (isNil "SX_campsPub") then { SX_campsPub = [] };

// ================= сервер =================
if (isServer) then {
    if (isNil "SX_camps") then { SX_camps = [] };       // записи: hashmap id, name, pos, dir, key, objs, mk
    if (isNil "SX_campSeq") then { SX_campSeq = 0 };
    SX_travelNext = createHashMap;

    // [позиция, радиус] → противник (сторона, враждебная игрокам) рядом?
    SX_fnc_campFoeNear = {
        params [["_p", [0, 0, 0], [[]]], ["_r", 800, [0]]];
        private _q = [_p select 0, _p select 1, 0];
        ((_q nearEntities [["CAManBase", "LandVehicle", "Air", "Ship", "StaticWeapon"], _r]) findIf {
            alive _x && {(side _x) != civilian} && {(SX_sideW getFriend (side _x)) < 0.6}
        }) >= 0
    };

    // [позиция, радиус] → свои рядом?
    SX_fnc_campFriendNear = {
        params ["_p", "_r"];
        ((([_p select 0, _p select 1, 0]) nearEntities [["CAManBase", "LandVehicle"], _r]) findIf { alive _x && {side _x == SX_sideW} }) >= 0
    };

    SX_fnc_campPublish = {
        SX_campsPub = SX_camps apply { [_x get "id", _x get "name", +(_x get "pos"), _x get "key"] };
        publicVariable "SX_campsPub";
    };

    // [позиция, курс, ключХозяина, название|""] → запись лагеря (предметы и метка на карте)
    SX_fnc_campBuild = {
        params ["_pos", "_dir", "_key", ["_name", ""]];
        SX_campSeq = SX_campSeq + 1;
        if (_name == "") then { _name = format ["Лагерь %1 (%2)", SX_campSeq, _pos call NF_fnc_placeName] };
        private _objs = [];
        {
            _x params ["_cls", "_d", "_a", "_rot"];
            if (isClass (configFile >> "CfgVehicles" >> _cls)) then {
                private _p = _pos getPos [_d, _dir + _a];
                private _o = createVehicle [_cls, [_p select 0, _p select 1, 0], [], 0, "CAN_COLLIDE"];
                if (!isNull _o) then {
                    _o setDir (_dir + _rot);
                    _o setVectorUp (surfaceNormal _p);
                    _o allowDamage false;
                    if (_o isKindOf "ReammoBox_F") then { clearWeaponCargoGlobal _o; clearMagazineCargoGlobal _o; clearItemCargoGlobal _o; clearBackpackCargoGlobal _o };
                    _objs pushBack _o;
                };
            };
        } forEach SX_campProps;
        private _mk = format ["sx_camp_%1", SX_campSeq];
        deleteMarker _mk;
        createMarker [_mk, _pos];
        _mk setMarkerType "mil_flag";
        _mk setMarkerColor "ColorGreen";
        _mk setMarkerText _name;
        private _c = createHashMapFromArray [["id", SX_campSeq], ["name", _name], ["pos", [_pos select 0, _pos select 1]], ["dir", _dir], ["key", _key], ["objs", _objs], ["mk", _mk]];
        SX_camps pushBack _c;
        call SX_fnc_campPublish;
        _c
    };

    // [запись, причина] → убрать лагерь
    SX_fnc_campRemove = {
        params ["_c", ["_why", ""]];
        { if (!isNull _x) then { deleteVehicle _x } } forEach (_c get "objs");
        deleteMarker (_c get "mk");
        SX_camps = SX_camps - [_c];
        call SX_fnc_campPublish;
        ["CAMP", format ["%1 убран: %2", _c get "name", _why]] call SX_fnc_log;
    };

    // [игрок, способ] — поставить лагерь там, где стоит игрок (с клиента remoteExecCall)
    SX_fnc_campDeploy = {
        params [["_pl", objNull, [objNull]], ["_how", "own", [""]]];
        if (isNull _pl || {!alive _pl} || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}}) exitWith {};
        private _say = { params ["_ok", "_t"]; [_ok, _t] remoteExec ["NF_fnc_shopReply", _pl] };
        private _c = SX_camp_cfg;
        if (side group _pl != SX_sideW) exitWith { [false, "лагерь ставит только сторона игроков"] call _say };
        if ((missionNamespace getVariable ["NF_winner", ""]) != "") exitWith { [false, "война окончена"] call _say };
        if (vehicle _pl != _pl) exitWith { [false, "выйдите из техники"] call _say };
        private _pos = getPosATL _pl;
        if (surfaceIsWater _pos) exitWith { [false, "нужна суша"] call _say };
        if ((_pos call NF_fnc_ownerAt) == "EAST") exitWith { [false, "на земле противника лагерь не ставится"] call _say };
        if ((_pos distance2D ("WEST" call NF_fnc_basePos)) < (_c get "baseMin")) exitWith { [false, "у главной базы лагерь не нужен"] call _say };
        if ([_pos, _c get "foeMin"] call SX_fnc_campFoeNear) exitWith { [false, format ["противник ближе %1 км — отойдите", (_c get "foeMin") / 1000]] call _say };
        if ((SX_camps findIf { ((_x get "pos") distance2D _pos) < (_c get "gapMin") }) >= 0) exitWith { [false, format ["другой лагерь ближе %1 м", _c get "gapMin"]] call _say };
        private _k = _pl call NF_fnc_rpPlayerKey;
        if (({ (_x get "key") == _k } count SX_camps) >= (_c get "perPlayer")) exitWith { [false, format ["у вас уже %1 лагеря — сверните старый", _c get "perPlayer"]] call _say };
        if (count SX_camps >= (_c get "max")) exitWith { [false, format ["у стороны уже %1 лагерей", _c get "max"]] call _say };
        private _pay = [_pl, _how, _c get "pool", _c get "poolCost", _c get "ownCost", "полевой лагерь"] call SX_fnc_scorePay;
        if !(_pay select 0) exitWith { [false, "не хватает очков: " + (_pay select 1)] call _say };
        private _spot = [_pos, 25, 7, 0.3] call SX_fnc_landPos;
        if (_spot isEqualTo []) then { _spot = [_pos select 0, _pos select 1, 0] };
        private _rec = [_spot, getDir _pl, _k] call SX_fnc_campBuild;
        if ((_rec get "objs") isEqualTo []) exitWith {
            [_rec, "предметы не созданы"] call SX_fnc_campRemove;
            [_pay select 2] call SX_fnc_scoreRefund;
            [false, "лагерь не удалось поставить, очки возвращены"] call _say;
        };
        ["CAMP", format ["%1 поставил %2, %3", name _pl, _rec get "name", _pay select 1]] call SX_fnc_log;
        [true, format ["%1 поставлен, %2. Теперь сюда можно перемещаться и отсюда бьёт поддержка.", _rec get "name", _pay select 1]] call _say;
    };

    // [игрок, id] — свернуть свой лагерь (очки не возвращаются)
    SX_fnc_campPack = {
        params [["_pl", objNull, [objNull]], ["_id", -1, [0]]];
        if (isNull _pl || {!alive _pl} || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}}) exitWith {};
        private _i = SX_camps findIf { (_x get "id") == _id };
        if (_i < 0) exitWith { [false, "лагеря уже нет"] remoteExec ["NF_fnc_shopReply", _pl] };
        private _c = SX_camps select _i;
        if ((_c get "key") != (_pl call NF_fnc_rpPlayerKey) && {!(admin (owner _pl) > 0)}) exitWith { [false, "это не ваш лагерь"] remoteExec ["NF_fnc_shopReply", _pl] };
        if ((_pl distance2D (_c get "pos")) > (SX_camp_cfg get "packR")) exitWith { [false, format ["подойдите к лагерю ближе %1 м", SX_camp_cfg get "packR"]] remoteExec ["NF_fnc_shopReply", _pl] };
        [_c, "свёрнут игроком " + name _pl] call SX_fnc_campRemove;
        [true, format ["%1 свёрнут", _c get "name"]] remoteExec ["NF_fnc_shopReply", _pl];
    };

    // [игрок] → [название узла] или [], если игрок не у базы, развёрнутой КШМ или своего лагеря
    SX_fnc_travelFrom = {
        params ["_pl"];
        private _c = SX_camp_cfg;
        private _p = getPosATL _pl;
        if ((_p distance2D ("WEST" call NF_fnc_basePos)) < (_c get "nodeBase")) exitWith { ["главная база"] };
        private _h = (missionNamespace getVariable ["NF_hqs", []]) findIf { !isNull _x && {_x call NF_fnc_hqDeployed} && {(_x distance2D _p) < (_c get "nodeHq")} };
        if (_h >= 0) exitWith { ["КШМ"] };
        private _l = SX_camps findIf { ((_x get "pos") distance2D _p) < (_c get "nodeCamp") };
        if (_l >= 0) exitWith { [(SX_camps select _l) get "name"] };
        []
    };

    // [игрок, вид ("base"|"hq"|"camp"), ссылка (КШМ | id лагеря)] — быстрое перемещение группы (с клиента remoteExecCall)
    SX_fnc_travel = {
        params [["_pl", objNull, [objNull]], ["_dk", "", [""]], ["_ref", 0, [0, objNull]]];
        if (isNull _pl || {!alive _pl} || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}}) exitWith {};
        private _say = { params ["_ok", "_t"]; [_ok, _t] remoteExec ["NF_fnc_shopReply", _pl] };
        private _c = SX_camp_cfg;
        private _why = if (isNil "NF_fnc_shopDeny") then { "" } else { [_pl] call NF_fnc_shopDeny };
        if (_why != "") exitWith { [false, _why] call _say };
        if (side group _pl != SX_sideW) exitWith { [false, "нет доступа"] call _say };
        if (vehicle _pl != _pl) exitWith { [false, "перемещение — только пешком: выйдите из техники"] call _say };
        private _k = _pl call NF_fnc_rpPlayerKey;
        private _wait = (SX_travelNext getOrDefault [_k, 0]) - time;
        if (_wait > 0) exitWith { [false, format ["перемещение будет доступно через %1 с", ceil _wait]] call _say };
        private _from = [_pl] call SX_fnc_travelFrom;
        if (_from isEqualTo []) exitWith { [false, "отправляться можно от главной базы, развёрнутой КШМ или своего лагеря"] call _say };
        if ([getPosATL _pl, _c get "travelFoe"] call SX_fnc_campFoeNear) exitWith { [false, format ["идёт бой: противник ближе %1 м", _c get "travelFoe"]] call _say };
        private _dest = [];
        private _dname = "";
        switch (_dk) do {
            case "base": { _dest = "WEST" call NF_fnc_basePos; _dname = "главная база" };
            case "hq": {
                if (_ref isEqualType objNull && {!isNull _ref} && {_ref in (missionNamespace getVariable ["NF_hqs", []])} && {_ref call NF_fnc_hqDeployed}) then {
                    _dest = getPosATL _ref; _dname = "КШМ " + (_dest call NF_fnc_placeName);
                };
            };
            case "camp": {
                private _i = SX_camps findIf { (_x get "id") isEqualTo _ref };
                if (_i >= 0) then { private _cp = (SX_camps select _i) get "pos"; _dest = [_cp select 0, _cp select 1, 0]; _dname = (SX_camps select _i) get "name" };
            };
        };
        if (_dest isEqualTo []) exitWith { [false, "точки прибытия больше нет"] call _say };
        if ((_pl distance2D _dest) < 400) exitWith { [false, "вы уже здесь"] call _say };
        if ([_dest, _c get "travelFoe"] call SX_fnc_campFoeNear) exitWith { [false, format ["у точки прибытия бой: противник ближе %1 м", _c get "travelFoe"]] call _say };
        SX_travelNext set [_k, time + (_c get "travelGap")];
        // как NF_fnc_redeploy: бойцы группы пешком и рядом с игроком, позиция — у владельца бойца
        private _p0 = getPosATL _pl;
        private _go = (units group _pl) select { alive _x && {vehicle _x == _x} && {(_x distance2D _p0) < (_c get "moveR")} };
        {
            private _p = _dest findEmptyPosition [8, 50, "B_Soldier_F"];
            if (_p isEqualTo []) then { _p = _dest getPos [12, random 360] };
            [_x, [_p select 0, _p select 1, 0]] remoteExec ["setPosATL", _x];
        } forEach _go;
        ["CAMP", format ["%1: перемещение %2 → %3 (%4 чел.)", name _pl, _from select 0, _dname, count _go]] call SX_fnc_log;
        [true, format ["группа перемещена: %1 → %2 (%3 чел.)", _from select 0, _dname, count _go]] call _say;
    };

    // ---------- сохранение ----------
    SX_fnc_campSave = { SX_camps apply { [_x get "name", +(_x get "pos"), _x get "dir", _x get "key"] } };
    SX_fnc_campLoad = {
        params [["_rows", [], [[]]]];
        { [_x, "загрузка записи"] call SX_fnc_campRemove } forEach +SX_camps;
        {
            if (_x isEqualType [] && {count _x == 4}) then {
                _x params [["_n", "", [""]], ["_p", [], [[]]], ["_d", 0, [0]], ["_k", "", [""]]];
                if (count _p >= 2) then { [[_p select 0, _p select 1, 0], _d, _k, _n] call SX_fnc_campBuild };
            };
        } forEach _rows;
        ["CAMP", format ["восстановлено лагерей: %1", count SX_camps]] call SX_fnc_log;
    };
    SX_saveHooks pushBack ["camps", "SX_fnc_campSave", "SX_fnc_campLoad"];

    // ---------- цикл: потерянные лагеря ----------
    [] spawn {
        waitUntil { sleep 2; time > 5 };
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            private _r = SX_camp_cfg get "lostR";
            {
                private _p = _x get "pos";
                if ([_p, _r] call SX_fnc_campFoeNear && {!([_p, _r] call SX_fnc_campFriendNear)}) then {
                    [_x, "захвачен противником"] call SX_fnc_campRemove;
                    ["Лагерь", format ["%1 захвачен противником.", _x get "name"]] call NF_fnc_notify;
                };
            } forEach +SX_camps;
            sleep 15;
        };
    };
};

// ================= клиент: строки меню =================
if (hasInterface) then {
    SX_menuRows pushBack {
        private _rows = [];
        private _c = SX_camp_cfg;
        private _own = (missionNamespace getVariable ["SX_payMode", "own"]) == "own";
        private _k = player call NF_fnc_rpPlayerKey;
        _rows pushBack [format ["Поставить лагерь здесь — %1", if (_own) then { format ["%1 личн.", _c get "ownCost"] } else { format ["%1 «%2»", _c get "poolCost", (_c get "pool") call NF_fnc_menuName] }],
            "sx_camp", "",
            format ["Палатки, ящик, флаг и костёр там, где вы стоите. Лагерь — точка быстрого перемещения и точка выхода огневой поддержки.<br/><br/>Условия: пешком, на суше, не на земле противника, противник дальше %1 км, другой лагерь дальше %2 м. У игрока до %3 лагерей.<br/>Цена: %4 личных очков или %5 из пула «%6».<br/>Если у лагеря окажется противник, а своих рядом нет, лагерь будет потерян.",
                (_c get "foeMin") / 1000, _c get "gapMin", _c get "perPlayer", _c get "ownCost", _c get "poolCost", (_c get "pool") call NF_fnc_menuName]];
        private _how = format ["Перемещается ваша группа (кто пешком и ближе %1 м к вам).<br/>Отправление — от главной базы, развёрнутой КШМ или своего лагеря.<br/>В бою нельзя: противник ближе %2 м к вам или к точке прибытия.", _c get "moveR", _c get "travelFoe"];
        _rows pushBack ["Быстрое перемещение: главная база", "sx_travel", ["base", 0], _how];
        {
            if (!isNull _x && {_x call NF_fnc_hqDeployed}) then {
                _rows pushBack [format ["Быстрое перемещение: КШМ %1", (getPosATL _x) call NF_fnc_placeName], "sx_travel", ["hq", _x], _how];
            };
        } forEach (missionNamespace getVariable ["NF_hqs", []]);
        {
            _x params ["_id", "_name", "_p", "_ok"];
            _rows pushBack [format ["Быстрое перемещение: %1", _name], "sx_travel", ["camp", _id], _how];
            if (_ok == _k) then {
                _rows pushBack [format ["Свернуть: %1", _name], "sx_campPack", _id, format ["Подойдите к лагерю ближе %1 м. Очки не возвращаются.", _c get "packR"]];
            };
        } forEach SX_campsPub;
        _rows
    };
    SX_menuDo set ["sx_camp", {
        [player, missionNamespace getVariable ["SX_payMode", "own"]] remoteExecCall ["SX_fnc_campDeploy", 2];
    }];
    SX_menuDo set ["sx_campPack", {
        params ["_kind", "_data", "_pick"];
        [player, _data] remoteExecCall ["SX_fnc_campPack", 2];
    }];
    SX_menuDo set ["sx_travel", {
        params ["_kind", "_data", "_pick"];
        [player, _data select 0, _data select 1] remoteExecCall ["SX_fnc_travel", 2];
        private _d = call NF_fnc_menuDisplay;
        if (!isNull _d) then { _d closeDisplay 1 };
    }];
};
