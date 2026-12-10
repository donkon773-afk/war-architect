// War Architect · время и живая погода (только сервер). Обобщение weather.sqf «Южного креста · Фронт».
// Погода — цепочка состояний (ясно → облака → пасмурно → дождь → гроза → туман …); состояние держится несколько реальных
// минут ("weatherLevel": 1 — 15–30 мин, 2 — 6–16, 3 — 3–8; 0 — погода стоит), переход плавный, без резких скачков.
// СЛЕДУЮЩЕЕ состояние выбирается заранее и публикуется, поэтому прогноз всегда правдив.
//   AW_wx     = [ключ, текст, облачность, дождь, туман, ветер м/с]      — что сейчас
//   AW_wxNext = [ключ, текст, serverTime начала перехода]               — что будет
// Их читают модули radio (гроза и пыль ослабляют связь) и bridge (строка погоды в сводке ИИ). При загруженном War Kit то же
// состояние дублируется в SX_wx — его модель радиолинии дрона учитывает дождь, грозу и пыль.
// Время: "weatherHour" >= 0 — час начала (дата миссии сохраняется), "weatherTime" > 0 — ускорение времени;
// на стартовой паузе (модуль hold) ускорение не трогаем. "weatherDust" — пыльная мгла и буря для пустынных карт.
// Остановить на ходу: AW_weatherStop = true.

if (!isServer) exitWith {};
if (!isNil "AW_weatherLoop") exitWith {};

// ключ → [текст, облачность, дождь, молнии, туман [плотность, спад, база], ветер м/с [мин, макс], порывы]
AW_wxStates = createHashMapFromArray [
    ["clear",    ["ясно",                  0.05, 0,    0,    [0, 0, 0],         [1, 4],   0.1]],
    ["fair",     ["малооблачно",           0.28, 0,    0,    [0, 0, 0],         [2, 5],   0.2]],
    ["cloudy",   ["облачно",               0.52, 0,    0,    [0.01, 0.01, 0],   [3, 7],   0.3]],
    ["overcast", ["пасмурно",              0.78, 0.02, 0,    [0.03, 0.012, 0],  [3, 8],   0.4]],
    ["drizzle",  ["морось",                0.72, 0.22, 0,    [0.05, 0.015, 0],  [2, 6],   0.3]],
    ["rain",     ["дождь",                 0.88, 0.62, 0.05, [0.06, 0.012, 0],  [4, 9],   0.5]],
    ["storm",    ["гроза и сильный ветер", 1.00, 0.95, 0.85, [0.08, 0.010, 0],  [8, 15],  0.8]],
    ["fog",      ["туман",                 0.45, 0,    0,    [0.38, 0.045, 30], [0, 2],   0.05]],
    ["haze",     ["пыльная мгла",          0.30, 0,    0,    [0.16, 0.006, 0],  [6, 12],  0.7]],
    ["dust",     ["пыльная буря",          0.55, 0,    0,    [0.34, 0.004, 0],  [11, 18], 0.9]]
];
// из состояния → [[куда, вес], …]: гроза приходит через пасмурно и дождь, буря — через мглу
AW_wxChain = createHashMapFromArray [
    ["clear",    [["fair", 5], ["clear", 2], ["haze", 2], ["fog", 1]]],
    ["fair",     [["clear", 4], ["cloudy", 5], ["haze", 2]]],
    ["cloudy",   [["fair", 4], ["overcast", 5], ["drizzle", 2], ["haze", 1]]],
    ["overcast", [["cloudy", 4], ["drizzle", 3], ["rain", 4], ["fog", 1]]],
    ["drizzle",  [["overcast", 3], ["rain", 3], ["cloudy", 3], ["fog", 1]]],
    ["rain",     [["storm", 3], ["drizzle", 3], ["overcast", 4]]],
    ["storm",    [["rain", 5], ["overcast", 3]]],
    ["fog",      [["fair", 3], ["cloudy", 3], ["clear", 2]]],
    ["haze",     [["dust", 3], ["fair", 4], ["clear", 3]]],
    ["dust",     [["haze", 5], ["fair", 2]]]
];

// ключ → [облачность, дождь, молнии, туман-массив, ветер м/с, порывы]
AW_fnc_wxValues = {
    params ["_key"];
    private _s = AW_wxStates getOrDefault [_key, AW_wxStates get "clear"];
    private _w = _s select 5;
    [_s select 1, _s select 2, _s select 3, +(_s select 4), (_w select 0) + random ((_w select 1) - (_w select 0)), _s select 6]
};

// [значения, секунд перехода, направление ветра]
AW_fnc_wxApply = {
    params ["_v", ["_dur", 0], ["_dir", 230]];
    _v params ["_o", "_r", "_l", "_f", "_w", "_gust"];
    _dur setOvercast _o;
    // дождь в движке идёт только при облачности выше ~0,5: задаём его всегда, движок сам придержит до нужных облаков
    _dur setRain _r;
    _dur setLightnings _l;
    _dur setFog _f;
    setWind [_w * sin _dir, _w * cos _dir, true];
    _dur setGusts _gust;
    _dur setWaves ((_w / 16) min 1);
};

// из состояния → следующее по весам цепочки (пыль — только при "weatherDust")
AW_fnc_wxNextKey = {
    params ["_key"];
    private _flat = [];
    {
        if ((AW_cfg get "weatherDust") || {!((_x select 0) in ["haze", "dust"])}) then { _flat pushBack (_x select 0); _flat pushBack (_x select 1) };
    } forEach (AW_wxChain getOrDefault [_key, [["fair", 1]]]);
    if (_flat isEqualTo []) exitWith { "fair" };
    selectRandomWeighted _flat
};

// [ключ, значения] → разослать текущее состояние
AW_fnc_wxPublish = {
    params ["_key", "_v"];
    AW_wx = [_key, (AW_wxStates get _key) select 0, _v select 0, _v select 1, (_v select 3) select 0, round (_v select 4)];
    publicVariable "AW_wx";
    if (isClass (configFile >> "CfgPatches" >> "bfw_warkit")) then { SX_wx = AW_wx; publicVariable "SX_wx" };
};

AW_weatherLoop = [] spawn {
    waitUntil { sleep 1; time > 2 };
    private _lvl = (((AW_cfg get "weatherLevel") max 0) min 3);
    private _mult = AW_cfg get "weatherTime";
    private _hour = AW_cfg get "weatherHour";
    if (_hour >= 0) then { setDate [date select 0, date select 1, date select 2, floor _hour, round ((_hour % 1) * 60)] };

    private _state = AW_cfg get "weatherStart";
    if !(_state in AW_wxStates) then { _state = selectRandomWeighted ["clear", 4, "fair", 4, "cloudy", 2, "overcast", 1] };
    private _dir = 180 + random 120;
    private _cur = [_state] call AW_fnc_wxValues;
    [_cur, 0, _dir] call AW_fnc_wxApply;
    forceWeatherChange;
    [_state, _cur] call AW_fnc_wxPublish;
    ["WEATHER", format ["старт %1, «%2», ускорение времени %3", date, (AW_wxStates get _state) select 0, [str _mult, "не меняется"] select (_mult <= 0)]] call AW_fnc_log;

    // сколько реальных секунд держится состояние: [мин, макс]
    private _hold = [[900, 1800], [900, 1800], [360, 960], [200, 480]] select _lvl;
    private _switchAt = diag_tickTime + (_hold select 0) + random ((_hold select 1) - (_hold select 0));
    private _nextKey = [_state] call AW_fnc_wxNextKey;
    if (_lvl > 0) then {
        AW_wxNext = [_nextKey, (AW_wxStates get _nextKey) select 0, serverTime + (_switchAt - diag_tickTime)];
        publicVariable "AW_wxNext";
    };

    while { !(missionNamespace getVariable ["AW_weatherStop", false]) } do {
        // ускорение времени: пауза его занижает, после неё возвращаем своё
        if (_mult > 0 && {!(missionNamespace getVariable ["AW_hold", false])} && {timeMultiplier != _mult}) then { setTimeMultiplier _mult };
        if (_lvl > 0 && {diag_tickTime >= _switchAt}) then {
            private _old = _state;
            _state = _nextKey;
            _cur = [_state] call AW_fnc_wxValues;
            _dir = (_dir + (random 80) - 40 + 360) % 360;
            [_state, _cur] call AW_fnc_wxPublish;
            _switchAt = diag_tickTime + (_hold select 0) + random ((_hold select 1) - (_hold select 0));
            _nextKey = [_state] call AW_fnc_wxNextKey;
            AW_wxNext = [_nextKey, (AW_wxStates get _nextKey) select 0, serverTime + (_switchAt - diag_tickTime)];
            publicVariable "AW_wxNext";
            ["WEATHER", format ["%1 ч: «%2» → «%3»; дальше «%4» через %5 мин", dayTime toFixed 2, (AW_wxStates get _old) select 0,
                (AW_wxStates get _state) select 0, AW_wxNext select 1, round ((_switchAt - diag_tickTime) / 60)]] call AW_fnc_log;
        };
        // движок меняет облачность медленно: цель задаётся повторно каждый тик с тем же сроком перехода
        [_cur, 150, _dir] call AW_fnc_wxApply;
        sleep 15;
    };
};
