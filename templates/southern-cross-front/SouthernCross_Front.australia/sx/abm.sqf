// «Южный крест» · слой SX — видимый перехват крылатых ракет (ПРО). Из ЮК (acw\war\fn_defenceTick.sqf, fn_defenceGuide.sqf) взята
// только идея: ракета идёт к району со своей ПВО — с района иногда стартует ракета-перехватчик и ракета взрывается в воздухе.
// Грузится на КАЖДОЙ машине; работает только на сервере.
//
// Крылатые ракеты уже есть в ядре генералов. Два случая:
//   1) ракетный слой ядра загружен (A3WM_live): ядро само перехватывает ракеты своими батареями и показывает ЗУР и взрыв.
//      Здесь: (а) каждый перехват ядра пишется событием "intercept" в шину; (б) если батареи ядра ракету не видят и не стреляют
//      (у стороны есть ПВО, которой нет в таблицах ядра: станковые, корабельные, комплексы модов), её иногда перехватывает этот модуль;
//   2) ракетного слоя нет (ракеты пускает только обработчик ядра A3W_fnc_cruiseFired): этот модуль сам вешает свой Fired на
//      носители генералов, следит за ракетой и иногда перехватывает её у района со своей ПВО.
// Перехватчик — настоящий снаряд ЗУР (ammo_Missile_mim145), его ведёт скрипт короткой серией шагов 0,1 с (не дольше 14 с, только
// пока летит перехватчик). Исход решает вероятность по уровню комплекса и наличию РЛС; на подлёте — подрыв в воздухе.
// Событие в шину — только после того, как перехватчик и подрыв реально созданы в игре.
// Выключатель: параметр лобби SX_abm (0 — выкл).

SX_feat set ["abm", (["SX_abm", 1] call SX_fnc_param) > 0];

if (isNil "SX_abm_cfg") then {
    SX_abm_cfg = createHashMapFromArray [
        ["tick",       2],                          // с: шаг наблюдения, пока в воздухе есть ракеты (без ракет — 5 с)
        ["adR",        5000],                       // м: своя ПВО/ПРО не дальше этого от точки цели прикрывает район
        ["radarR",     9000],                       // м: РЛС в этом радиусе от точки цели повышает шанс
        ["engageMax",  8000],                       // м: до цели осталось меньше — решаем, стрелять ли
        ["engageMin",  1500],                       // м: ближе — уже поздно
        ["show",       0.6],                        // доля ракет, по которым ПВО района вообще стреляет («иногда»)
        ["pk",         [0.15, 0.45, 0.6]],          // вероятность поражения по уровню комплекса 1..3
        ["radarBonus", 0.15],
        ["zurSpeed",   950],                        // м/с
        ["zurTime",    14],                         // с: предел полёта перехватчика
        ["zurClass",   ["ammo_Missile_mim145", "M_Titan_AA_long"]],
        ["blast",      "HelicopterExploBig"]        // подрыв ракеты в воздухе
    ];
};

// класс → [вид "sam"|"radar"|"", уровень 0..3] (кэш; списки — из ЮК fn_defenceProfile и NF_econ_cfg "adWords")
SX_fnc_abmProfile = {
    private _cls = _this;
    if (isNil "SX_abmProf") then { SX_abmProf = createHashMap };
    private _hit = SX_abmProf getOrDefault [_cls, []];
    if (_hit isNotEqualTo []) exitWith { _hit };
    private _cfg = configFile >> "CfgVehicles" >> _cls;
    private _name = toLower (_cls + " " + getText (_cfg >> "displayName"));
    private _compact = (_name splitString " -_") joinString "";
    private _has = { params ["_s", "_w"]; (_w findIf { (_s find _x) >= 0 }) >= 0 };
    private _res = call {
        if ([_compact, ["anmpq", "antpy", "antps", "64n6", "76n6", "91n6", "92n6", "96l6", "30n6", "36d6", "pookp12"]] call _has
            || {(_name find "radar") >= 0} || {(_name find "рлс") >= 0}) exitWith { ["radar", 0] };
        if ([_compact, ["mim104", "patriot", "s300", "s400", "pooksa10", "pooksa20", "pooksa21", "5p85", "9k37", "9k317", "meads", "nasams", "buk",
            "samsystem03", "samsystem04", "hq9", "hq16"]] call _has) exitWith { ["sam", 3] };
        if ([_compact, ["pantsir", "pooktor", "9k330", "9k331", "9k332", "96k6", "sa19", "pooksa8", "pooksa9", "pooksa13", "strela", "tunguska",
            "samsystem01", "samsystem02", "roland", "rapier", "hq17"]] call _has) exitWith { ["sam", 2] };
        if ([_compact, ["shilka", "zsu"]] call _has || {(_name find "_aa_") >= 0} || {_cls isKindOf "StaticAAWeapon"}
            || {getText (_cfg >> "editorSubcategory") == "EdSubcat_AAs"}) exitWith { ["sam", 1] };
        ["", 0]
    };
    SX_abmProf set [_cls, _res];
    _res
};

// [точка цели, сторона ракеты] → [пусковая, уровень, есть РЛС, сторона ПВО] или []
SX_fnc_abmDefender = {
    params ["_to", "_ms"];
    private _cfg = SX_abm_cfg;
    private _cands = [];
    private _radarSides = [];
    {
        private _v = _x;
        private _crew = (crew _v) select { alive _x };
        if (alive _v && {_crew isNotEqualTo []}) then {
            private _s = side group (_crew select 0);
            if (_s in [SX_sideW, SX_sideE, SX_sideG] && {(_s getFriend _ms) < 0.6}) then {
                ((typeOf _v) call SX_fnc_abmProfile) params ["_kind", "_tier"];
                private _cat = _v getVariable ["A3W_cat", ""];
                if (_cat == "radar") then { _kind = "radar" };
                if (_cat == "air_defense" && {_kind == ""}) then { _kind = "sam"; _tier = 2 };
                if (_kind == "radar") then { _radarSides pushBackUnique _s };
                if (_kind == "sam" && {(_v distance2D _to) < (_cfg get "adR")}) then { _cands pushBack [_v distance2D _to, _v, _tier, _s] };
            };
        };
    } forEach (_to nearEntities [["LandVehicle", "StaticWeapon", "Ship"], _cfg get "radarR"]);
    if (_cands isEqualTo []) exitWith { [] };
    _cands sort true;
    (_cands select 0) params ["", "_b", "_tier", "_s"];
    [_b, _tier max 1, _s in _radarSides, _s]
};

// [ракета, сторона ракеты, точка цели ATL, запись ядра или пустой hashmap] → решить и, может быть, перехватить
SX_fnc_abmTry = {
    params ["_o", "_ms", "_to", "_m"];
    private _cfg = SX_abm_cfg;
    if (random 1 > (_cfg get "show")) exitWith {};
    private _def = [_to, _ms] call SX_fnc_abmDefender;
    if (_def isEqualTo []) exitWith {};
    _def params ["_b", "_tier", "_radar", "_ds"];
    private _pk = ((_cfg get "pk") select ((_tier - 1) min 2)) + ([0, _cfg get "radarBonus"] select _radar);
    if (count _m > 0) then { _pk = _pk * (1 - 0.5 * (_m getOrDefault ["man", 0])) };      // манёвр ракеты на подлёте
    private _hit = (random 1) < _pk;
    ["ABM", format ["пуск перехватчика: %1 по ракете к %2, уровень %3, РЛС %4, вероятность %5", typeOf _b, [_to] call SX_fnc_placeText, _tier, _radar, (round (_pk * 100)) / 100]] call SX_fnc_log;
    [_b, _o, _hit, _m, _ds, _to] spawn SX_fnc_abmLaunch;
};

// [пусковая, ракета, попадёт?, запись ядра, сторона ПВО, точка цели] — полёт перехватчика и исход (scheduled)
SX_fnc_abmLaunch = {
    params ["_b", "_o", "_hit", "_m", "_ds", "_to"];
    private _cfg = SX_abm_cfg;
    private _cls = (_cfg get "zurClass") select { isClass (configFile >> "CfgAmmo" >> _x) };
    if (_cls isEqualTo []) exitWith {};
    private _p = (getPosASL _b) vectorAdd [0, 0, 8];
    private _z = createVehicle [_cls select 0, ASLToATL _p, [], 0, "CAN_COLLIDE"];
    if (isNull _z) exitWith {};
    _z setPosASL _p;
    _z setVectorDirAndUp [[0, 0, 1], [0, -1, 0]];
    private _spd = _cfg get "zurSpeed";
    private _t0 = time;
    private _last = time;
    private _reached = false;
    // короткая серия шагов наведения, только пока летит перехватчик
    while { !isNull _o && {time - _t0 < (_cfg get "zurTime")} && {!_reached} } do {
        sleep 0.1;
        // ядро на долгом перелёте заменяет объект ракеты свежим — берём текущий
        if (count _m > 0) then { _o = _m getOrDefault ["o", objNull] };
        if (isNull _o) then { continue };
        private _dt = ((time - _last) max 0.02) min 0.3;
        _last = time;
        private _tp = getPosASL _o;
        private _v = ((_spd * ((time - _t0) / 1.5)) max 150) min _spd;     // разгон за 1,5 с
        private _step = _v * _dt;
        if ((_p distance _tp) <= (_step + 40)) then { _reached = true } else {
            private _dir = _p vectorFromTo _tp;
            if (time - _t0 < 0.6) then { _dir = vectorNormalized (_dir vectorAdd [0, 0, 2]) };    // старт вверх из пусковой
            _p = _p vectorAdd (_dir vectorMultiply _step);
            if (!isNull _z) then { _z setPosASL _p; _z setVectorDir _dir; _z setVelocity (_dir vectorMultiply _v) };
        };
    };
    private _at = if (isNull _o) then { _p } else { getPosASL _o };
    if (!isNull _z) then { deleteVehicle _z };
    if (!_reached) exitWith {
        ["ABM", format ["перехватчик %1 не догнал ракету (ракета %2)", typeOf _b, ["упала или сбита раньше", "ещё летит"] select (!isNull _o)]] call SX_fnc_log;
    };
    private _name = getText (configOf _b >> "displayName");
    private _role = _ds call NF_fnc_sideStr;
    private _place = [ASLToATL _at] call SX_fnc_placeText;
    private _objs = [_b];
    if (_hit) then {
        deleteVehicle _o;
        // запись ракетного слоя ядра: ракета снята, чтобы ядро не записало её в «потерянные» или «попавшие»
        if (count _m > 0) then {
            _m set ["done", true];
            deleteMarker (_m getOrDefault ["mk", ""]);
        };
        private _e = createVehicle [_cfg get "blast", ASLToATL _at, [], 0, "CAN_COLLIDE"];
        if (!isNull _e) then { _e setPosASL _at; triggerAmmo _e; _objs pushBack _e };
    } else {
        // промах: перехватчик самоликвидируется рядом с ракетой, ракета летит дальше
        private _miss = _at vectorAdd [40 - random 80, 40 - random 80, 25];
        private _e = createVehicle ["HelicopterExploSmall", ASLToATL _miss, [], 0, "CAN_COLLIDE"];
        if (!isNull _e) then { _e setPosASL _miss; triggerAmmo _e; _objs pushBack _e };
    };
    // метка на 20 с
    SX_abmSeq = (missionNamespace getVariable ["SX_abmSeq", 0]) + 1;
    private _mk = format ["SX_abm_%1", SX_abmSeq];
    createMarker [_mk, ASLToATL _at];
    _mk setMarkerType "mil_warning";
    _mk setMarkerColor (["ColorOrange", "ColorYellow"] select _hit);
    _mk setMarkerText (["перехват не удался", "ракета сбита"] select _hit);
    [_mk] spawn { sleep 20; deleteMarker (_this select 0) };
    private _w = (call NF_fnc_utilPlayers) select { (_x distance2D (ASLToATL _at)) < 5000 };
    private _text = if (_hit) then { format ["ПВО (%1) сбила крылатую ракету на подлёте к цели", _name] } else { format ["ПВО (%1) не смогла сбить крылатую ракету", _name] };
    ["intercept", ASLToATL _at, _text, [
        ["side", _role], ["witnesses", count _w], ["objs", _objs], ["scale", 2], ["data", [typeOf _b, _hit, [round (_to select 0), round (_to select 1)]]]
    ]] call SX_fnc_event;
    if (_role in ["WEST", "EAST"]) then { [_role, format ["%1 — %2", _text, _place]] call NF_fnc_eventSide };
    ["ABM", format ["%1: %2 у %3", ["промах", "перехват"] select _hit, typeOf _b, _place]] call SX_fnc_log;
};

// перехваты ракетного слоя ядра → шина (сервер)
SX_fnc_abmCoreWatch = {
    if (isNil "A3WM_zur") exitWith {};
    { if !(_x in SX_abmZur) then { SX_abmZur pushBack _x } } forEach A3WM_zur;
    // перехватов ядро насчитало с прошлого шага (A3WM_stat "intercept_<род>"); первый шаг — только запомнить
    private _tot = 0;
    { if ((_x find "intercept_") == 0) then { _tot = _tot + _y } } forEach (missionNamespace getVariable ["A3WM_stat", createHashMap]);
    if (SX_abmStat < 0) then { SX_abmStat = _tot };
    private _budget = _tot - SX_abmStat;
    SX_abmStat = _tot;
    private _keep = [];
    {
        private _r = _x;
        if ((_r select 7) >= 0) then { _keep pushBack _r } else {
            // запись закрыта ядром: [ЗУР, ракета, попадёт, скорость, метка, система, генерал батареи, t0, последняя точка ЗУР]
            _r params ["", "_m", "_hit", "", "", "_sys", "_bgen", "", "_zp"];
            if (_budget > 0 && {_hit} && {_m getOrDefault ["done", false]} && {((_m getOrDefault ["p", _zp]) distance _zp) < 150}) then {
                _budget = _budget - 1;
                private _at = ASLToATL _zp;
                private _ds = (A3W_gens getOrDefault [_bgen, createHashMap]) getOrDefault ["side", sideUnknown];
                private _role = _ds call NF_fnc_sideStr;
                private _w = (call NF_fnc_utilPlayers) select { (_x distance2D _at) < 5000 };
                ["intercept", _at, format ["ПВО (%1) сбила ракету «%2» на подлёте к цели", _sys, _m getOrDefault ["name", "крылатая ракета"]], [
                    ["side", _role], ["witnesses", count _w], ["objs", []], ["scale", 2], ["data", [_sys, true, _m getOrDefault ["kind", ""]]]
                ]] call SX_fnc_event;
            };
        };
    } forEach SX_abmZur;
    SX_abmZur = _keep;
};

// Fired носителей генералов, когда ракетного слоя ядра нет (сервер)
SX_fnc_abmFired = {
    params ["_v", "", "", "", "_ammo", "", "_p"];
    if (!isServer || {isNull _p} || {!isNil "A3WM_live"}) exitWith {};       // слой ядра появился позже — он сам ведёт учёт ракет
    if (isNil "A3W_fnc_cruiseAmmoOk" || {!([_ammo] call A3W_fnc_cruiseAmmoOk)}) exitWith {};
    private _t = _v getVariable ["A3W_cruiseTarget", []];
    if (_t isEqualTo []) exitWith {};
    // [ракета, точка цели, сторона, время пуска, решено]
    SX_abmOwn pushBack [_p, [_t select 0, _t select 1, 0], side group _v, time, false];
};

// раз в 10 с: обработчик Fired новым носителям генералов (только без ракетного слоя ядра)
SX_fnc_abmHook = {
    if (!isNil "A3WM_live") exitWith {};
    {
        {
            if (!isNull _x && {alive _x} && {!(_x getVariable ["SX_abmEH", false])}
                && {(_x getVariable ["A3W_cruiseCap", false]) || {_x getVariable ["A3W_cruiseEH", false]}}) then {
                _x setVariable ["SX_abmEH", true];
                _x addEventHandler ["Fired", { _this call SX_fnc_abmFired }];
            };
        } forEach ((A3W_gens getOrDefault [_x, createHashMap]) getOrDefault ["vehs", []]);
    } forEach (missionNamespace getVariable ["A3W_genIds", []]);
};

// шаг наблюдения (сервер) → сколько ракет и ЗУР сейчас в учёте (0 — можно спать дольше)
SX_fnc_abmTick = {
    private _cfg = SX_abm_cfg;
    private _n = 0;
    // 1. ракеты ракетного слоя ядра
    if (!isNil "A3WM_live") then {
        {
            private _m = _x;
            private _o = _m getOrDefault ["o", objNull];
            if (!isNull _o && {!(_m getOrDefault ["done", false])} && {!(_m getOrDefault ["sxAbm", false])}) then {
                _n = _n + 1;
                private _to = _m getOrDefault ["to", getPosASL _o];
                private _d = (getPosASL _o) distance2D _to;
                if (_d < (_cfg get "engageMax")) then {
                    _m set ["sxAbm", true];                 // по ракете решаем один раз
                    // ядро её уже обстреливает или видит своими батареями — перехват покажет само ядро
                    if ((_m getOrDefault ["eng", 0]) == 0 && {(_m getOrDefault ["seen", []]) isEqualTo []} && {_d > (_cfg get "engageMin")}) then {
                        private _ms = (A3W_gens getOrDefault [_m getOrDefault ["gen", ""], createHashMap]) getOrDefault ["side", sideUnknown];
                        [_o, _ms, ASLToATL _to, _m] call SX_fnc_abmTry;
                    };
                };
            };
        } forEach A3WM_live;
        call SX_fnc_abmCoreWatch;
        _n = _n + count SX_abmZur;
    };
    // 2. ракеты, пущенные без ракетного слоя
    SX_abmOwn = SX_abmOwn select { !isNull (_x select 0) && {!(_x select 4)} && {time - (_x select 3) < 900} };
    {
        _x params ["_o", "_to", "_ms"];
        _n = _n + 1;
        private _d = (getPosATL _o) distance2D _to;
        if (_d < (_cfg get "engageMax")) then {
            _x set [4, true];
            if (_d > (_cfg get "engageMin")) then { [_o, _ms, _to, createHashMap] call SX_fnc_abmTry };
        };
    } forEach SX_abmOwn;
    _n
};

if (isServer && {isNil "SX_abmLoop"}) then {
    SX_abmOwn = [];
    SX_abmZur = [];
    SX_abmStat = -1;
    SX_abmLoop = [] spawn {
        waitUntil { sleep 5; time > 30 };
        private _nextHook = 0;
        while { true } do {
            private _n = 0;
            if ("abm" call SX_fnc_on && {call NF_fnc_warOn}) then {
                if (time >= _nextHook) then { _nextHook = time + 10; call SX_fnc_abmHook };
                _n = call SX_fnc_abmTick;
            };
            sleep ([5, SX_abm_cfg get "tick"] select (_n > 0));
        };
    };
};
