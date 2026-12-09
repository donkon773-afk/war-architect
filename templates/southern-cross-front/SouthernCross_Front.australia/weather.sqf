// «Южный крест · Фронт» — время и динамическая погода. Только на сервере, запускается из init.sqf.
//
// Время: ускорение ×7 по умолчанию (параметр лобби SX_timeMult), старт перед рассветом (SX_startHour).
// Погода: цепочка состояний (ясно → облака → пасмурно → дождь → гроза → туман → пыльная мгла …). Состояние держится 6–16 реальных минут
// (параметр SX_weather: 1 — редко, 2 — часто, 3 — очень часто), переход плавный. СЛЕДУЮЩЕЕ состояние выбирается заранее и публикуется:
// прогноз в эфире (sx\broadcast.sqf) поэтому всегда правдив — «через час дождь» действительно станет дождём.
//
// Совместимость с движком Напфа: WX_cfg, WX_stop, WX_resumeDate, WX_fnc_sample, WX_fnc_apply сохранены (их зовёт nf\save.sqf).
// Публичное состояние: SX_wx = [ключ, текст, облачность, дождь, туман, ветер м/с], SX_wxNext = [ключ, текст, serverTime начала перехода].
if (!isServer) exitWith {};

private _par = { params ["_n", "_d"]; if (isNil "SX_fnc_param") then { _d } else { [_n, _d] call SX_fnc_param } };
private _lvl = ["SX_weather", 2] call _par;

WX_cfg = createHashMapFromArray [
    ["date",       [2035, 4, 12]],
    ["startHour",  ["SX_startHour", 5] call _par],
    ["multiplier", ["SX_timeMult", 7] call _par],      // ×7: 1 игровой час = 8,6 реальных минут
    ["tick",       15],                                // с: как часто подправлять погоду
    ["transition", 150],                               // с реального времени: плавный переход между состояниями
    // сколько реальных секунд держится состояние: [мин, макс] по уровню 1/2/3
    ["hold",       [[900, 1800], [360, 960], [200, 480]] select (((_lvl max 1) min 3) - 1)],
    ["dynamic",    _lvl > 0]
];
// стартовый выбор (sx\setup.sqf): час и погода из окна важнее параметров лобби
if (!isNil "SX_setup") then {
    private _h = SX_setup getOrDefault ["hour", -1];
    if (_h >= 0) then { WX_cfg set ["startHour", _h] };
    private _w0 = SX_setup getOrDefault ["wx", ""];
    if (_w0 != "" && {isNil "WX_state"} && {isNil "WX_resumeDate"}) then { WX_state = _w0 };
};

// Состояния: ключ → [текст для эфира, облачность, дождь, молнии, туман [плотность, спад, база], ветер м/с [мин, макс], порывы]
WX_states = createHashMapFromArray [
    ["clear",    ["ясно",                      0.05, 0,    0,    [0, 0, 0],          [1, 4],   0.1]],
    ["fair",     ["малооблачно",               0.28, 0,    0,    [0, 0, 0],          [2, 5],   0.2]],
    ["cloudy",   ["облачно",                   0.52, 0,    0,    [0.01, 0.01, 0],    [3, 7],   0.3]],
    ["overcast", ["пасмурно",                  0.78, 0.02, 0,    [0.03, 0.012, 0],   [3, 8],   0.4]],
    ["drizzle",  ["морось",                    0.72, 0.22, 0,    [0.05, 0.015, 0],   [2, 6],   0.3]],
    ["rain",     ["дождь",                     0.88, 0.62, 0.05, [0.06, 0.012, 0],   [4, 9],   0.5]],
    ["storm",    ["гроза и сильный ветер",     1.00, 0.95, 0.85, [0.08, 0.010, 0],   [8, 15],  0.8]],
    ["fog",      ["туман",                     0.45, 0,    0,    [0.38, 0.045, 30],  [0, 2],   0.05]],
    ["haze",     ["пыльная мгла",              0.30, 0,    0,    [0.16, 0.006, 0],   [6, 12],  0.7]],
    ["dust",     ["пыльная буря",              0.55, 0,    0,    [0.34, 0.004, 0],   [11, 18], 0.9]]
];
// Переходы: из состояния → [[куда, вес], …]. Резких скачков нет: гроза приходит через пасмурно/дождь, буря — через мглу.
WX_chain = createHashMapFromArray [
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

// ключ состояния → [облачность, дождь, молнии, туман-массив, ветер м/с, порывы]
WX_fnc_values = {
    params ["_key"];
    private _s = WX_states getOrDefault [_key, WX_states get "clear"];
    private _w = _s select 5;
    [_s select 1, _s select 2, _s select 3, +(_s select 4), (_w select 0) + random ((_w select 1) - (_w select 0)), _s select 6]
};

// Совместимость: игровой час → [облачность, дождь, молнии, туман, ветер] текущего состояния (час не используется: погода не привязана к суткам)
WX_fnc_sample = {
    private _v = [missionNamespace getVariable ["WX_state", "clear"]] call WX_fnc_values;
    [_v select 0, _v select 1, _v select 2, (_v select 3) select 0, _v select 4]
};

// [[облачность, дождь, молнии, туман (число или массив), ветер], секундПерехода, направлениеВетра, порывы]
WX_fnc_apply = {
    params ["_v", ["_dur", 0], ["_dir", missionNamespace getVariable ["WX_windDir", 230]], ["_gust", 0.2]];
    _v params ["_o", "_r", "_l", "_f", "_w"];
    _dur setOvercast _o;
    // дождь в движке идёт только при облачности выше ~0,5: задаём его всегда, движок сам придержит до нужных облаков
    _dur setRain _r;
    _dur setLightnings _l;
    if (_f isEqualType []) then { _dur setFog _f } else { _dur setFog (if (_f > 0) then { [_f, 0.01, 0] } else { [0, 0, 0] }) };
    setWind [_w * sin _dir, _w * cos _dir, true];
    _dur setGusts _gust;
    _dur setWaves ((_w / 16) min 1);
};

// из состояния → следующее по весам цепочки
WX_fnc_next = {
    params ["_key"];
    private _opts = WX_chain getOrDefault [_key, [["fair", 1]]];
    private _flat = [];
    { _flat pushBack (_x select 0); _flat pushBack (_x select 1) } forEach _opts;
    selectRandomWeighted _flat
};

WX_fnc_publish = {
    params ["_key", "_v"];
    SX_wx = [_key, (WX_states get _key) select 0, _v select 0, _v select 1, (_v select 3) select 0, round (_v select 4)];
    publicVariable "SX_wx";
};

// ---- запуск: дата, ускорение, мгновенная начальная погода ----
waitUntil { time > 1 };
sleep 1;
private _d = WX_cfg get "date";
setDate (missionNamespace getVariable ["WX_resumeDate", [_d select 0, _d select 1, _d select 2, WX_cfg get "startHour", 0]]);
// на стартовой паузе (sx\hold.sqf) часы почти стоят; ускорение вернёт снятие паузы
if !(missionNamespace getVariable ["SX_hold", false]) then { setTimeMultiplier (WX_cfg get "multiplier") };
if (isNil "WX_state") then { WX_state = selectRandomWeighted ["clear", 4, "fair", 4, "cloudy", 2, "haze", 1] };
WX_windDir = 180 + random 120;
private _v0 = [WX_state] call WX_fnc_values;
[[_v0 select 0, _v0 select 1, _v0 select 2, _v0 select 3, _v0 select 4], 0, WX_windDir, _v0 select 5] call WX_fnc_apply;
forceWeatherChange;
[WX_state, _v0] call WX_fnc_publish;
diag_log text format ["SX|WEATHER|старт %1 ×%2, состояние «%3»", date, WX_cfg get "multiplier", (WX_states get WX_state) select 0];

[] spawn {
    sleep 5;
    private _t0 = time;
    private _cur = [WX_state] call WX_fnc_values;
    private _hold = WX_cfg get "hold";
    private _switchAt = diag_tickTime + (_hold select 0) + random ((_hold select 1) - (_hold select 0));
    private _nextKey = [WX_state] call WX_fnc_next;
    SX_wxNext = [_nextKey, (WX_states get _nextKey) select 0, serverTime + (_switchAt - diag_tickTime)];
    publicVariable "SX_wxNext";
    while { !(missionNamespace getVariable ["WX_stop", false]) } do {
        if ((time - _t0) < 40 && {isNil "WX_resumeDate"}) then {       // первые секунды: убедиться, что дата и ускорение не сбились
            if (timeMultiplier != (WX_cfg get "multiplier") && {!(missionNamespace getVariable ["SX_hold", false])}) then { setTimeMultiplier (WX_cfg get "multiplier") };
            private _dd = WX_cfg get "date";
            if ((date select 1) != (_dd select 1) || { (date select 2) != (_dd select 2) }) then { setDate [_dd select 0, _dd select 1, _dd select 2, WX_cfg get "startHour", 0] };
        };
        if ((WX_cfg get "dynamic") && {diag_tickTime >= _switchAt}) then {
            private _old = WX_state;
            WX_state = _nextKey;
            _cur = [WX_state] call WX_fnc_values;
            WX_windDir = (WX_windDir + (random 80) - 40 + 360) % 360;
            [WX_state, _cur] call WX_fnc_publish;
            _switchAt = diag_tickTime + (_hold select 0) + random ((_hold select 1) - (_hold select 0));
            _nextKey = [WX_state] call WX_fnc_next;
            SX_wxNext = [_nextKey, (WX_states get _nextKey) select 0, serverTime + (_switchAt - diag_tickTime)];
            publicVariable "SX_wxNext";
            diag_log text format ["SX|WEATHER|%1 ч: «%2» → «%3»; дальше «%4» через %5 мин", dayTime toFixed 2, (WX_states get _old) select 0,
                (WX_states get WX_state) select 0, SX_wxNext select 1, round ((_switchAt - diag_tickTime) / 60)];
            // смена погоды — событие мира: о ней могут сказать в эфире, на неё реагируют службы и дроны
            if (!isNil "SX_fnc_event" && {WX_state in ["storm", "dust", "fog", "rain"]}) then {
                ["weather", [worldSize / 2, worldSize / 2, 0], format ["Погода: %1, ветер до %2 м/с.", (WX_states get WX_state) select 0, round (_cur select 4)],
                    [["scale", 3], ["witnesses", 999], ["data", [WX_state]]]] call SX_fnc_event;
            };
        };
        // движок меняет облачность медленно и с учётом ускорения времени: цель задаётся повторно каждый тик с тем же сроком перехода
        [[_cur select 0, _cur select 1, _cur select 2, _cur select 3, _cur select 4], WX_cfg get "transition", WX_windDir, _cur select 5] call WX_fnc_apply;
        sleep (WX_cfg get "tick");
    };
};
