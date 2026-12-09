// War Architect · РЭБ против дронов (сервер). Обобщение «Фронта» (sx\newmods.sqf, SX_fnc_modIsJammed) и War Kit.
// Ошибка, которую закрывает модуль: FPV и ударные дроны прилетали к цели, хотя рядом стояла станция РЭБ, — проверка была
// только у части путей запуска. Теперь два правила для всех дронов:
//   1) запуск: перед созданием дрона сценарий спрашивает [сторонаДрона, позицияЦели] call AW_fnc_ewCanLaunch;
//   2) полёт: раз в ewStep с каждый летящий беспилотник без игрока в экипаже, вошедший в радиус чужой глушилки, теряет
//      управление и падает (setDamage 1 у FPV/барражирующих, отключение двигателя у разведчиков).
// Глушилка — живой объект класса из AW_cfg "ewClasses" или любой объект с переменной AW_jammer = true;
// сторона глушилки — side её группы, а для пустой — переменная AW_jammerSide. Свои дроны своя глушилка не трогает.

// [объект] → сторона глушилки или sideUnknown
AW_fnc_ewSideOf = {
    params ["_j"];
    private _s = _j getVariable ["AW_jammerSide", sideUnknown];
    if (_s isEqualTo sideUnknown && {!isNull (group effectiveCommander _j)}) then { _s = side group effectiveCommander _j };
    _s
};

// все живые глушилки: [[объект, сторона, радиус], ...] (кэш на ewStep с)
AW_fnc_ewList = {
    if (time < (missionNamespace getVariable ["AW_ewListAt", -1])) exitWith { AW_ewListCache };
    AW_ewListAt = time + (AW_cfg get "ewStep");
    private _classes = AW_cfg get "ewClasses";
    private _all = (vehicles + allMissionObjects "All") select {
        alive _x && {(_x getVariable ["AW_jammer", false]) || {(typeOf _x) in _classes}} && {_x getVariable ["DB_jammer_isActive", true]}
    };
    _all = _all arrayIntersect _all;
    AW_ewListCache = _all apply { [_x, [_x] call AW_fnc_ewSideOf, _x getVariable ["AW_jammerRadius", AW_cfg get "ewRadius"]] };
    AW_ewListCache
};

// [сторона дрона, позиция] → позиция под чужой глушилкой?
AW_fnc_ewJammed = {
    params ["_side", "_pos"];
    ([] call AW_fnc_ewList) findIf {
        _x params ["_j", "_js", "_r"];
        !(_js isEqualTo sideUnknown) && {(_js getFriend _side) < 0.6} && {(_j distance2D _pos) <= _r}
    } >= 0
};

// [сторона дрона, позиция цели] → можно ли запускать дрон (false — цель под чужим РЭБ)
AW_fnc_ewCanLaunch = {
    params ["_side", "_pos"];
    !([_side, _pos] call AW_fnc_ewJammed)
};

if (!isServer || {!isNil "AW_ewLoop"}) exitWith {};
AW_ewLoop = [] spawn {
    while { true } do {
        sleep (AW_cfg get "ewStep");
        if !(missionNamespace getVariable ["AW_hold", false]) then {
            if (([] call AW_fnc_ewList) isNotEqualTo []) then {
                {
                    private _u = _x;
                    if (alive _u && {unitIsUAV _u} && {_u isKindOf "Air"} && {((getPosATL _u) select 2) > 3}
                        && {(crew _u) findIf { isPlayer _x } < 0} && {isNull ((UAVControl _u) select 0)}
                        && {!(_u getVariable ["AW_ewDown", false])}) then {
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
