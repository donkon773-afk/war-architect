// War Architect · связь подразделений. Ядро радиосети «Фронта» и Напфа (nf\net.sqf: NF_fnc_netLevel, NF_fnc_netEffectsTick,
// NF_fnc_netDelayLocal) без частот, раций игрока, эфира, персонажей и карты покрытия.
//
// Узлы связи (сервер собирает раз в минуту и рассылает AW_radioNodes):
//   • узел базы каждой стороны (AW_cfg "bases" или метка respawn_*);
//   • вышки-передатчики самой карты (значок «передатчик»), пока целы: AW_cfg "radioTowers" = "auto" — вышка работает на сторону
//     ближайшей базы, "all" — на всех, "none" — не учитывать; не больше "radioTowerMax", не ближе 2,5 км друг к другу;
//   • ретрансляторы сценария: [объект, сторона, "имя"] call AW_fnc_radioAdd (сервер) и объекты классов AW_cfg "radioClasses".
// Уровень связи точки: [позиция или объект, сторона] call AW_fnc_radioLevel → [0..1, "причина словами"] (любая машина).
// Считается от лучшего из четырёх ближайших узлов: расстояние, один луч рельефа, погода, чужая глушилка (модуль ew или War Kit).
// Кэш по клеткам 640 м на 20 с — покадровой нагрузки нет.
//
// Последствия (сервер, раз в "radioStep" с, только группы ИИ без игроков, не авиация):
//   • уровень ниже "radioLow" — новый приказ (сменилась путевая точка) группа начинает выполнять через "radioDelay" с;
//     командиру High Command приходит строка в чат. Бойцов не останавливаем doStop (после него командир не слушает
//     следующие приказы) — на время задержки у них выключается поиск пути, в бою задержки нет;
//   • уровень ниже "radioMin" — приказ ИИ-командующего через мост (модуль bridge) с вероятностью "radioLoss" не доходит вовсе.
// Переменные группы: AW_radioCut (bool, видна всем) — группа без устойчивой связи; AW_radioSkip = true — группу не проверять.

if (isNil "AW_radioNodes") then { AW_radioNodes = [] };               // [id, вид, "WEST"|"EAST"|"GUER"|"" (всем), [x, y, z земли ASL], имя, объект]
if (isNil "AW_radioCache") then { AW_radioCache = createHashMap };

// → [множитель 0..1, причина]
AW_fnc_radioWeather = {
    private _key = (missionNamespace getVariable ["AW_wx", []]) param [0, ""];
    if (_key == "storm" || {lightnings > 0.35 && {overcast > 0.65}}) exitWith { [0.70, "грозовые разряды"] };
    if (_key == "dust") exitWith { [0.80, "пыльная буря"] };
    if (rain > 0.5) exitWith { [0.85, "сильный ливень"] };
    [1, ""]
};

// [позиция, сторона] → рядом работает чужая глушилка?
AW_fnc_radioJam = {
    params ["_pos", "_side"];
    private _hit = false;
    if (!isNil "AW_fnc_ewList") then {
        // связь глушится вдвое дальше, чем управление дроном
        _hit = ([] call AW_fnc_ewList) findIf {
            _x params ["_j", "_js", "_r"];
            alive _j && {!(_js isEqualTo sideUnknown)} && {(_js getFriend _side) < 0.6} && {(_j distance2D _pos) <= _r * 2}
        } >= 0;
    };
    if (!_hit && {(missionNamespace getVariable ["BFW_ewStations", []]) isNotEqualTo []} && {!isNil "BFW_fnc_ewJam"}) then {
        _hit = ([AGLToASL [_pos select 0, _pos select 1, 2], "VHF", _side, false] call BFW_fnc_ewJam) > 10;
    };
    _hit
};

// [позиция или объект, сторона] → [уровень 0..1, причина]
AW_fnc_radioLevel = {
    params [["_pos", [0, 0, 0], [[], objNull]], ["_side", sideUnknown, [sideUnknown]]];
    if (_pos isEqualType objNull) then {
        if (_side isEqualTo sideUnknown) then { _side = side group _pos };
        _pos = if (isNull _pos) then { [] } else { getPosATL (vehicle _pos) };
    };
    if (count _pos < 2) exitWith { [0, "неизвестные координаты"] };
    private _key = str _side;
    private _agl = (_pos param [2, 0]) max 0;
    private _ck = format ["%1_%2_%3_%4_%5", _key, floor ((_pos select 0) / 640), floor ((_pos select 1) / 640), [0, ceil (_agl / 100)] select (_agl > 25),
        missionNamespace getVariable ["AW_radioSig", 0]];
    private _hit = AW_radioCache getOrDefault [_ck, []];
    if (_hit isNotEqualTo [] && {time - (_hit select 0) < 20}) exitWith { +(_hit select 1) };
    private _save = { if (count AW_radioCache > 2048) then { AW_radioCache = createHashMap }; AW_radioCache set [_ck, [time, _this]]; +_this };

    private _px = _pos select 0;
    private _py = _pos select 1;
    private _cands = [];
    {
        if ((_x select 2) in ["", _key]) then {
            private _d = (_x select 3) distance2D [_px, _py];
            if (_d < 42000) then { _cands pushBack [_d, _x] };
        };
    } forEach AW_radioNodes;
    if (_cands isEqualTo []) exitWith { [0, "нет доступных узлов связи"] call _save };
    _cands sort true;
    if (count _cands > 4) then { _cands resize 4 };

    private _terrZ = (getTerrainHeightASL [_px, _py]) max 0;
    private _pt = [_px, _py, _terrZ + 2 + _agl];
    // подъём точки над равниной расширяет радиогоризонт
    private _rRef = (AW_cfg get "radioNodeRadius") * ((1 + (_terrZ + _agl) / 450) min 2.2);
    (call AW_fnc_radioWeather) params ["_wxMul", "_wxWhy"];
    private _jam = [[_px, _py, 0], _side] call AW_fnc_radioJam;
    private _best = -1;
    private _bestD = 1e9;
    private _bestBlocked = false;
    private _bestName = "";
    {
        _x params ["_d", "_n"];
        _n params ["", "_kind", "", "_np", "_name"];
        // вид узла → [множитель дальности, высота антенны м]
        (switch (_kind) do { case "tower": { [1.3, 55] }; case "base": { [1.25, 35] }; default { [0.95, 15] } }) params ["_boost", "_ant"];
        private _rEff = _rRef * _boost;
        // вблизи узла ~1, на границе радиуса ~0,55, дальше плавный спад до нуля к ~3 радиусам
        private _lvl = 1 - 0.45 * ((ln (1 + ((_d max 80) / 1000) * 2.4)) / (ln (1 + ((_rEff max 1000) / 1000) * 2.4)));
        if (_d > _rEff) then { _lvl = _lvl - 0.38 * (log (_d / _rEff)) };
        _lvl = (_lvl max 0) min 1;
        private _blocked = false;
        if (_lvl > 0.04 && {_d > 180}) then {
            _blocked = terrainIntersectASL [[_np select 0, _np select 1, (_np select 2) + _ant], _pt];
            if (_blocked) then { _lvl = _lvl * 0.35 };
        };
        _lvl = _lvl * _wxMul * ([1, 0.3] select _jam);
        if (_lvl > _best) then { _best = _lvl; _bestD = _d; _bestBlocked = _blocked; _bestName = _name };
    } forEach _cands;

    _best = (round (_best * 100)) / 100;
    private _why = [];
    if (_jam) then { _why pushBack "подавление РЭБ противника" };
    if (_bestBlocked) then { _why pushBack "закрыто рельефом" };
    if (_bestD > _rRef * 1.15) then { _why pushBack format ["%1 км от узла «%2»", (round (_bestD / 100)) / 10, _bestName] };
    if (_wxWhy != "") then { _why pushBack _wxWhy };
    if (_why isEqualTo []) then { _why = [format ["связь через «%1», %2 км", _bestName, (round (_bestD / 100)) / 10]] };
    [_best, _why joinString ", "] call _save
};

// [группа] → подпись текущей путевой точки ("" — маршрута нет)
AW_fnc_radioWpSig = {
    params ["_g"];
    private _cw = currentWaypoint _g;
    if (_cw < 0 || {_cw >= count (waypoints _g)}) exitWith { "" };
    private _p = waypointPosition [_g, _cw];
    if ((_p select 0) + (_p select 1) < 10) exitWith { "" };
    format ["%1_%2_%3", _cw, round ((_p select 0) / 80), round ((_p select 1) / 80)]
};

// у владельца группы: [группа, секунд] — группа «не слышит» приказ это время
AW_fnc_radioDelayLocal = {
    params [["_g", grpNull, [grpNull]], ["_delay", 25, [0]]];
    if (isNull _g || {!local _g} || {_g getVariable ["AW_radioDelaying", false]}) exitWith {};
    // под огнём бойцы не замирают посреди поля
    if ((behaviour (leader _g)) == "COMBAT") exitWith {};
    _g setVariable ["AW_radioDelaying", true];
    [_g, _delay] spawn {
        params ["_g", "_delay"];
        // выключаем поиск пути только тем, у кого он был включён, — гарнизоны, поставленные сценарием, остаются как были
        private _held = (units _g) select { alive _x && {local _x} && {!isPlayer _x} && {_x checkAIFeature "PATH"} };
        { _x disableAI "PATH" } forEach _held;
        private _until = time + (_delay min 90);
        waitUntil { sleep 3; isNull _g || {time >= _until} || {(behaviour (leader _g)) == "COMBAT"} };
        { if (!isNull _x) then { _x enableAI "PATH" } } forEach _held;
        if (!isNull _g) then { _g setVariable ["AW_radioDelaying", false] };
    };
};

if (!isServer) exitWith {};
if (!isNil "AW_radioLoop") exitWith {};

AW_radioRelays = [];                    // [объект, "WEST"|…|"", имя]

// [объект, сторона (sideUnknown — всем), имя] → добавить ретранслятор
AW_fnc_radioAdd = {
    params [["_obj", objNull, [objNull]], ["_side", sideUnknown, [sideUnknown]], ["_name", "ретранслятор", [""]]];
    if (isNull _obj) exitWith { false };
    AW_radioRelays pushBack [_obj, ["", str _side] select (_side in [west, east, resistance]), _name];
    _obj setVariable ["AW_radioNode", true, true];
    _obj setVariable ["AW_keep", true, true];
    AW_radioDirty = true;
    true
};

// собрать узлы; рассылка только при изменении состава
AW_fnc_radioRebuild = {
    private _sides = AW_cfg get "sides";
    private _list = [];
    private _bases = [];
    {
        private _b = [_x] call AW_fnc_basePos;
        if (_b isNotEqualTo []) then {
            _bases pushBack [_b, str _x];
            _list pushBack [format ["B_%1", _x], "base", str _x, [_b select 0, _b select 1, (getTerrainHeightASL _b) max 0], "узел связи базы", objNull];
        };
    } forEach _sides;

    private _mode = AW_cfg get "radioTowers";
    if (_mode != "none") then {
        if (isNil "AW_radioTowers") then {
            // один обход карты за миссию; прореживаем: не ближе 2,5 км друг к другу
            private _all = nearestTerrainObjects [[worldSize / 2, worldSize / 2], ["TRANSMITTER"], worldSize, false];
            AW_radioTowers = [];
            {
                private _t = _x;
                if (count AW_radioTowers < (AW_cfg get "radioTowerMax") && {AW_radioTowers findIf { (_x distance2D _t) < 2500 } < 0}) then { AW_radioTowers pushBack _t };
            } forEach _all;
            ["RADIO", format ["вышек на карте %1, в сети %2", count _all, count AW_radioTowers]] call AW_fnc_log;
        };
        {
            if (!isNull _x && {damage _x < 0.9}) then {
                private _p = getPosASL _x;
                private _side = "";
                if (_mode == "auto" && {count _bases >= 2}) then {
                    private _near = _bases apply { [(_x select 0) distance2D _p, _x select 1] };
                    _near sort true;
                    _side = (_near select 0) select 1;
                };
                _list pushBack [format ["T_%1", _forEachIndex], "tower", _side, [_p select 0, _p select 1, (getTerrainHeightASL _p) max 0], format ["вышка %1", mapGridPosition _p], _x];
            };
        } forEach AW_radioTowers;
    };

    // объекты классов "radioClasses" (сторона — переменная AW_radioSide, иначе работают на всех)
    {
        private _cls = _x;
        {
            private _o = _x;
            if (alive _o && {(AW_radioRelays findIf { (_x select 0) isEqualTo _o }) < 0}) then {
                [_o, _o getVariable ["AW_radioSide", sideUnknown], "ретранслятор"] call AW_fnc_radioAdd;
            };
        } forEach (allMissionObjects _cls);
    } forEach ((AW_cfg get "radioClasses") select { isClass (configFile >> "CfgVehicles" >> _x) });
    AW_radioRelays = AW_radioRelays select { alive (_x select 0) };
    {
        _x params ["_o", "_s", "_name"];
        _list pushBack [format ["R_%1", _forEachIndex], "relay", _s, getPosASL _o, _name, _o];
    } forEach AW_radioRelays;

    private _sig = str (_list apply { [_x select 0, _x select 2, (_x select 3) apply { round (_x / 50) }] });
    if (_sig != (missionNamespace getVariable ["AW_radioSigStr", ""])) then {
        AW_radioSigStr = _sig;
        AW_radioNodes = _list;
        publicVariable "AW_radioNodes";
        AW_radioSig = (missionNamespace getVariable ["AW_radioSig", 0]) + 1;
        publicVariable "AW_radioSig";
        AW_radioCache = createHashMap;
        ["RADIO", format ["узлов связи %1 (базы %2, ретрансляторы %3)", count _list, count _bases, count AW_radioRelays]] call AW_fnc_log;
    };
    AW_radioDirty = false;
};

// [группа] → проверять ли связь этой группы
AW_fnc_radioWatched = {
    params ["_g"];
    private _l = leader _g;
    !isNull _l && {alive _l} && {(side _g) in (AW_cfg get "sides")} && {(units _g) findIf { isPlayer _x } < 0}
        && {!(_g getVariable ["AW_radioSkip", false])} && {!(_g getVariable ["BFW_own", false])} && {!((vehicle _l) isKindOf "Air")}
};

// проход по группам: уровень связи, задержка нового приказа при слабой связи
AW_fnc_radioTick = {
    private _low = AW_cfg get "radioLow";
    private _delay = AW_cfg get "radioDelay";
    private _n = 0;
    private _cut = 0;
    {
        private _g = _x;
        if ([_g] call AW_fnc_radioWatched) then {
            private _l = leader _g;
            ([_l, side _g] call AW_fnc_radioLevel) params ["_lvl", "_why"];
            _g setVariable ["AW_radioLvl", _lvl];
            _g setVariable ["AW_radioWhy", _why];
            private _isCut = _lvl < _low;
            if (_isCut isNotEqualTo (_g getVariable ["AW_radioCut", false])) then { _g setVariable ["AW_radioCut", _isCut, true] };
            private _sig = [_g] call AW_fnc_radioWpSig;
            if (_isCut) then {
                _cut = _cut + 1;
                if (_sig != "" && {_sig != (_g getVariable ["AW_radioAck", ""])} && {((waypointPosition [_g, currentWaypoint _g]) distance2D _l) > 120}) then {
                    [_g, _delay] remoteExecCall ["AW_fnc_radioDelayLocal", _l];
                    private _boss = hcLeader _g;
                    if (!isNull _boss && {isPlayer _boss}) then {
                        (format ["%1: слабая связь (%2) — приказ дойдёт с задержкой.", groupId _g, _why]) remoteExecCall ["systemChat", _boss];
                    };
                };
            };
            _g setVariable ["AW_radioAck", _sig];
            _n = _n + 1;
            if (_n mod 25 == 0) then { sleep 0.01 };
        };
    } forEach allGroups;
    AW_radioStats = [_n, _cut];
};

// Сервер, для моста ИИ: [группа] → "ok" | "delay" | "lost". Вызывается ДО того, как приказ применён (можно из unscheduled).
AW_fnc_radioOrder = {
    params [["_g", grpNull, [grpNull]]];
    if (isNull _g || {!([_g] call AW_fnc_radioWatched)}) exitWith { "ok" };
    private _lvl = _g getVariable ["AW_radioLvl", -1];
    if (_lvl < 0) then { _lvl = ([leader _g, side _g] call AW_fnc_radioLevel) select 0 };
    if (_lvl < (AW_cfg get "radioMin") && {random 1 < (AW_cfg get "radioLoss")}) exitWith { "lost" };
    if (_lvl >= (AW_cfg get "radioLow")) exitWith { "ok" };
    // приказ применит мост сразу после нас: через секунду запомнить новую точку и придержать группу у её владельца
    [_g] spawn {
        params ["_g"];
        sleep 1;
        if (isNull _g) exitWith {};
        _g setVariable ["AW_radioAck", [_g] call AW_fnc_radioWpSig];
        [_g, AW_cfg get "radioDelay"] remoteExecCall ["AW_fnc_radioDelayLocal", leader _g];
    };
    "delay"
};

// [сторона] → строка для сводки ИИ-командующего
AW_fnc_radioText = {
    params [["_side", west, [west]]];
    private _all = allGroups select { side _x == _side && {!isNil { _x getVariable "AW_radioLvl" }} };
    private _cut = _all select { _x getVariable ["AW_radioCut", false] };
    if (_all isEqualTo []) exitWith { "" };
    private _names = (_cut select [0, 6]) apply { groupId _x };
    format ["групп на связи %1 из %2%3", (count _all) - (count _cut), count _all,
        ["", format ["; без устойчивой связи: %1 — их приказы запаздывают или теряются", _names joinString ", "]] select (_cut isNotEqualTo [])]
};

AW_radioLoop = [] spawn {
    waitUntil { sleep 2; time > 10 };
    private _i = 0;
    while { true } do {
        if (_i mod 3 == 0 || {missionNamespace getVariable ["AW_radioDirty", false]}) then { call AW_fnc_radioRebuild };
        _i = _i + 1;
        if !(missionNamespace getVariable ["AW_hold", false]) then { call AW_fnc_radioTick };
        sleep (AW_cfg get "radioStep");
    };
};
