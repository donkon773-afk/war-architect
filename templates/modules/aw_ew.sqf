// War Architect · РЭБ против дронов (сервер). Обобщение «Фронта» (sx\newmods.sqf, SX_fnc_modIsJammed) и War Kit.
// Ошибка, которую закрывает модуль: FPV и ударные дроны прилетали к цели, хотя рядом стояла станция РЭБ, — проверка была
// только у части путей запуска. Теперь два правила для всех дронов:
//   1) запуск: перед созданием дрона сценарий спрашивает [сторонаДрона, позицияЦели] call AW_fnc_ewCanLaunch;
//   2) полёт: раз в ewStep с каждый летящий беспилотник без игрока в экипаже, вошедший в радиус чужой глушилки, теряет
//      управление и падает (setDamage 1 у FPV/барражирующих, отключение двигателя у разведчиков).
// Глушилка — живой объект класса из AW_cfg "ewClasses" или любой объект с переменной AW_jammer = true;
// сторона глушилки — side её группы, а для пустой — переменная AW_jammerSide. Свои дроны своя глушилка не трогает.
//
// Два режима (выбираются сами):
//   • есть мод War Kit (bfw_warkit) и AW_cfg "ewWarKit" — после стартовой паузы включаются его станции РЭБ: диапазоны, рельеф,
//     радиоразведка, метки на карте, срыв управления дроном игрока. Сервер сам пишет старт и базы в BFW_cfg (AW_fnc_warKit).
//     Дроны War Kit (группа с BFW_own) этот модуль не трогает — их глушит сам War Kit по своей модели;
//   • мода нет — урезанный режим: у базы каждой стороны ставится AW_cfg "ewAuto" глушилок, сценарий может ставить ещё:
//     [сторона, позиция] call AW_fnc_ewPlace → объект. Без меток на карте, без диапазонов и без пеленга.

// [объект] → сторона глушилки или sideUnknown
AW_fnc_ewSideOf = {
    params ["_j"];
    private _s = _j getVariable ["AW_jammerSide", sideUnknown];
    if (_s isEqualTo sideUnknown && {!isNull (group effectiveCommander _j)}) then { _s = side group effectiveCommander _j };
    _s
};

// все живые глушилки: [[объект, сторона, радиус], ...] (кэш на 10 с; AW_ewListAt = -1 — пересчитать сейчас)
AW_fnc_ewList = {
    if (time < (missionNamespace getVariable ["AW_ewListAt", -1])) exitWith { AW_ewListCache };
    AW_ewListAt = time + ((AW_cfg get "ewStep") max 10);       // обход всех объектов миссии — не чаще раза в 10 с
    private _classes = AW_cfg get "ewClasses";
    private _all = (vehicles + allMissionObjects "All") select {
        alive _x && {(_x getVariable ["AW_jammer", false]) || {(typeOf _x) in _classes}} && {_x getVariable ["DB_jammer_isActive", true]}
    };
    _all = _all arrayIntersect _all;
    AW_ewListCache = _all apply { [_x, [_x] call AW_fnc_ewSideOf, _x getVariable ["AW_jammerRadius", AW_cfg get "ewRadius"]] };
    AW_ewListCache
};

// [сторона дрона, позиция (над землёй), расстояние до оператора м] → позиция под чужой глушилкой?
AW_fnc_ewJammed = {
    params ["_side", "_pos", ["_dist", 1000, [0]]];
    private _hit = ([] call AW_fnc_ewList) findIf {
        _x params ["_j", "_js", "_r"];
        alive _j && {!(_js isEqualTo sideUnknown)} && {(_js getFriend _side) < 0.6} && {(_j distance2D _pos) <= _r}
    } >= 0;
    // станции War Kit: помеха на частоте управления сильнее запаса радиолинии
    if (!_hit && {(missionNamespace getVariable ["BFW_ewStations", []]) isNotEqualTo []} && {!isNil "BFW_fnc_ewJam"} && {!isNil "BFW_fnc_ewMargin"}) then {
        private _asl = AGLToASL [_pos select 0, _pos select 1, _pos param [2, 0]];
        _hit = ([_asl, "2400", _side, true] call BFW_fnc_ewJam) > ([_dist] call BFW_fnc_ewMargin);
    };
    _hit
};

// Сервер: [сторона, позиция] → поставленная глушилка или objNull (не ближе 700 м к своей же, класс — первый загруженный
// из AW_cfg "ewPlaceClasses"; у объектов Sania включается их собственный скрипт, остальные глушит этот модуль)
AW_fnc_ewPlace = {
    params [["_side", west, [west]], ["_pos", [0, 0, 0], [[]]]];
    if (!isServer || {count _pos < 2}) exitWith { objNull };
    AW_ewListAt = -1;
    if (([] call AW_fnc_ewList) findIf { (_x select 1) isEqualTo _side && {((_x select 0) distance2D _pos) < 700} } >= 0) exitWith { objNull };
    private _classes = (AW_cfg get "ewPlaceClasses") select { isClass (configFile >> "CfgVehicles" >> _x) };
    if (_classes isEqualTo []) exitWith { objNull };
    private _spot = [_pos select 0, _pos select 1, 0] findEmptyPosition [0, 60, "B_Quadbike_01_F"];
    if (_spot isEqualTo [] || {surfaceIsWater _spot}) exitWith { objNull };
    private _obj = createVehicle [_classes select 0, _spot, [], 0, "NONE"];
    if (isNull _obj) exitWith { objNull };
    _obj setDir (random 360);
    _obj setVariable ["AW_jammer", true, true];
    _obj setVariable ["AW_jammerSide", _side, true];
    _obj setVariable ["AW_keep", true, true];                  // модуль уборки не удалит
    _obj setVariable ["DB_jammer_isActive", true, true];
    _obj setVariable ["BFW_ewSide", _side, true];
    AW_ewListAt = -1;
    ["EW", format ["%1: глушилка %2 у %3", _side, typeOf _obj, mapGridPosition _obj]] call AW_fnc_log;
    _obj
};

// [сторона дрона, позиция цели] → можно ли запускать дрон (false — цель под чужим РЭБ)
AW_fnc_ewCanLaunch = {
    params ["_side", "_pos"];
    !([_side, _pos] call AW_fnc_ewJammed)
};

if (!isServer || {!isNil "AW_ewLoop"}) exitWith {};

// War Kit либо свои глушилки у баз
AW_ewStart = [] spawn {
    private _kit = (AW_cfg get "ewWarKit") && {isClass (configFile >> "CfgPatches" >> "bfw_warkit")};
    if (_kit) then { _kit = ["ew", AW_cfg get "ewDelay"] call AW_fnc_warKit };
    AW_ewWarKit = _kit;
    publicVariable "AW_ewWarKit";
    if (_kit) exitWith {};
    waitUntil { sleep 2; time > 10 && {!(missionNamespace getVariable ["AW_hold", false])} };
    private _n = 0;
    {
        private _side = _x;
        private _base = [_side] call AW_fnc_basePos;
        if (_base isNotEqualTo []) then {
            for "_i" from 1 to (AW_cfg get "ewAuto") do {
                if !(isNull ([_side, _base getPos [120 + 750 * (_i - 1), random 360]] call AW_fnc_ewPlace)) then { _n = _n + 1 };
            };
        };
    } forEach (AW_cfg get "sides");
    ["EW", format ["War Kit не используется, урезанный режим: глушилок у баз %1", _n]] call AW_fnc_log;
};

AW_ewLoop = [] spawn {
    while { true } do {
        sleep (AW_cfg get "ewStep");
        if !(missionNamespace getVariable ["AW_hold", false]) then {
            if (([] call AW_fnc_ewList) isNotEqualTo []) then {
                {
                    private _u = _x;
                    if (alive _u && {unitIsUAV _u} && {_u isKindOf "Air"} && {((getPosATL _u) select 2) > 3}
                        && {(crew _u) findIf { isPlayer _x } < 0} && {isNull ((UAVControl _u) select 0)}
                        && {!(_u getVariable ["AW_ewDown", false])} && {!((group driver _u) getVariable ["BFW_own", false])}) then {
                        private _s = side group driver _u;
                        if ([_s, getPosATL _u] call AW_fnc_ewJammed) then {
                            _u setVariable ["AW_ewDown", true, true];
                            if ((getMass _u) < 50 || {(typeOf _u) find "Crocus" >= 0} || {(typeOf _u) find "FPV" >= 0}) then {
                                _u setDamage 1;
                            } else {
                                _u setFuel 0;
                            };
                            ["EW", format ["%1 (%2) подавлен РЭБ у %3", typeOf _u, _s, mapGridPosition _u]] call AW_fnc_log;
                        };
                    };
                } forEach (allUnitsUAV select { !isNull _x });
            };
        };
    };
};
