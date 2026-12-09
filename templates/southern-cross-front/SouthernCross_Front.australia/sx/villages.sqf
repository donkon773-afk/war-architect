// «Южный крест» · слой SX — репутация посёлков, плен и посёлки, занятые противником на старте (таблица переноса, строки 14 и 26).
// Грузится на КАЖДОЙ машине: учёт и гарнизоны — на сервере, строки меню и действие «Оказать помощь жителю» — у клиента.
//
// Репутация посёлка (0..100, 50 — нейтрально) — НЕ отдельное число: это настроение города Напфа, пересчитанное в шкалу ЮК:
//   репутация = 50 + 50 × NF_fnc_civMood(посёлок); изменение репутации на N пишется в NF_civ_moodAdj как N/50.
// Поэтому всё, что Напф уже делает с настроением (убийство жителя группой игрока, приказы под угрозой), сразу меняет репутацию,
// а всё, что меняет репутацию здесь, сразу видят жители, разговоры (nf\talk.sqf), послушание (nf\obey.sqf) и доносы (nf\civilians.sqf).
// Сохраняется вместе с настроением Напфа (ключ "mood" в nf\save.sqf); здесь сохраняются только занятые посёлки (ключ "villages").
//
// Что меняет репутацию (в очках шкалы 0..100, настройки — SX_vil_cfg):
//   + задание выполнено рядом (до 3 км): +6, заложники спасены: +12; посёлок освобождён от гарнизона: +25; помощь жителю аптечкой: +3
//   − задание сорвано рядом: −2; погиб заложник: −4; погиб житель не от рук игроков: −1 (от рук игроков — уже штраф Напфа);
//     дом разрушен группой игрока: −2 (не больше −10 за 5 мин на посёлок); убит пленный: −10 (и −3 репутации группы)
//
// Плен: боец противника рядом с группой может сдаться (группа выбита наполовину, остался один, ранен, кончились патроны).
// Сдавшийся (и тот, кто поднял руки по приказу в разговоре или сдался через ACE) получает действие «Взять в плен»:
// идёт за группой; у офицера штаба (или на базе) — очки, репутация группы и разведка допросом (метки групп противника).
//
// Занятые посёлки: доля посёлков, занятых противником на старте, — стартовое окно (SX_setup "occ") или параметр лобби SX_occupied,
// по умолчанию 5 % (как «Стандарт» в окне DCW). Берутся посёлки своей стороны вдали от базы и от линии фронта.
// В занятом посёлке — малый гарнизон SX_sideE (появляется, только когда игроки ближе 1,6 км, в пределах бюджета "garrison").
// Гарнизон выбит и свой боец в посёлке — посёлок освобождён.
//
// Для других модулей:
//   [посёлок] call SX_fnc_vRep → 0..100 (на сервере — точное, на клиенте — из SX_vRepPub); число call SX_fnc_vRepWord → «дружелюбны»
//   сервер: [посёлок, ±очки, причина, тихо] call SX_fnc_vRepAdd; [позиция, ±очки, причина, радиус] call SX_fnc_vRepAt → имя или ""
//   сервер: [позиция, радиус] call SX_fnc_vilOccNear → фраза о ближайшем занятом посёлке или ""
//   SX_vRepPub (public): [[посёлок, репутация, "occ"|"free"|"", [x,y]], …]

if (!isNil "SX_vilLoaded") exitWith {};
SX_vilLoaded = true;

SX_vil_cfg = createHashMapFromArray [
    ["tick",        5],        // с: шаг цикла
    ["occDefault",  5],        // % посёлков, занятых противником на старте (параметр SX_occupied, окно — SX_setup "occ")
    ["occBaseFree", 3000],     // м: у базы игроков занятых посёлков нет
    ["occFront",    3500],     // м: и у самой линии фронта (гарнизон не должен сдвигать фронт)
    ["occRoles",    ["sl", "mg", "rifle", "at", "rifle"]],
    ["occR",        1600],     // м: игрок ближе — гарнизон появляется
    ["occOff",      2300],     // м: все игроки дальше 60 с — гарнизон убирается (остаток помнится)
    ["occFree",     300],      // м: гарнизон выбит и свой боец ближе — посёлок освобождён
    ["occMood",     [-0.55, -0.3]],  // настроение занятого посёлка на старте (от и до)
    ["repJob",      6],
    ["repJobFail",  -2],
    ["repHost",     12],
    ["repHostDead", -4],
    ["repFree",     25],
    ["repHelp",     3],
    ["repHelpGap",  120],      // с: помощь жителям одного посёлка засчитывается не чаще
    ["repCivDead",  -1],
    ["repHouse",    -2],
    ["repHouseMax", 10],       // за 5 минут на посёлок
    ["repPwKilled", -10],
    ["jobR",        3000],     // м: задание «рядом с посёлком»
    ["houseR",      700],      // м: дом «в посёлке»
    // плен
    ["pwR",         70],       // м: сдаются только рядом с группой игрока
    ["pwGap",       20],       // с: один боец решает, сдаваться ли, не чаще
    ["pwMax",       0.45],     // предел вероятности сдачи за одну проверку
    ["pwHQ",        60],       // м: у офицера штаба — доставлен
    ["pwBase",      150],      // м: …или у главной базы
    ["pwPts",       40],       // очков за рядового
    ["pwPtsOff",    120],      // очков за офицера
    ["pwIntelR",    4000],     // м: допрос — группы противника в этом радиусе от места пленения
    ["pwIntelN",    3],        // меток за рядового
    ["pwIntelOff",  6],        // меток за офицера
    ["pwForget",    900]       // с: не взятый в плен и без игроков рядом — уходит (удаляется)
];
if (!("garrison" in SX_budgetTable)) then { SX_budgetTable set ["garrison", [1, 1, 2, 3]] };   // гарнизонов одновременно

// ------------------------------------------------------------------ общее
SX_fnc_vRepWord = {
    private _i = [20, 40, 60, 80] findIf { _this < _x };
    ["враждебны", "недоверчивы", "нейтральны", "дружелюбны", "союзники"] select ([_i, 4] select (_i < 0))
};

SX_fnc_vRep = {
    params [["_name", "", [""]]];
    if (isServer && {!isNil "NF_fnc_civMood"}) exitWith { round (50 + 50 * ([_name] call NF_fnc_civMood)) };
    private _pub = missionNamespace getVariable ["SX_vRepPub", []];
    private _i = _pub findIf { (_x select 0) == _name };
    if (_i < 0) then { 50 } else { (_pub select _i) select 1 }
};

// там, где пленный локален: руки вверх / опустить руки (ACE — через его плен, иначе анимация)
SX_fnc_pwLocal = {
    params [["_u", objNull, [objNull]], ["_op", "", [""]]];
    if (isNull _u || {!local _u}) exitWith {};
    if (isRemoteExecuted && {!(remoteExecutedOwner in [0, 2])}) exitWith {};
    private _ace = !isNil "ace_captives_fnc_setSurrendered";
    switch (_op) do {
        case "hands": {
            doStop _u;
            if (_ace) then { [_u, true] call ace_captives_fnc_setSurrendered } else {
                _u disableAI "ANIM";
                [_u, "AmovPercMstpSsurWnonDnon"] remoteExec ["switchMove", 0];
            };
        };
        case "free": {
            if (_ace) then {
                if (_u getVariable ["ace_captives_isSurrendering", false]) then { [_u, false] call ace_captives_fnc_setSurrendered };
            } else {
                _u enableAI "ANIM";
                [_u, ""] remoteExec ["switchMove", 0];
            };
        };
    };
};

// клиент: действие «Взять в плен» на сдавшемся (ставит сервер с ключом JIP)
SX_fnc_pwBind = {
    params [["_u", objNull, [objNull]]];
    if (!hasInterface || {isNull _u}) exitWith {};
    if (isRemoteExecuted && {!(remoteExecutedOwner in [0, 2])}) exitWith {};
    if (!isNil { _u getVariable "SX_pwAct" }) exitWith {};
    private _id = _u addAction ["<t color='#ffd24a'>Взять в плен</t>", {
        params ["_u", "_caller"];
        [_caller, _u] remoteExecCall ["SX_fnc_pwTake", 2];
    }, nil, 6, true, true, "", "alive _target && {!(_target getVariable ['SX_pwTaken', false])} && {(_this distance _target) < 4} && {(side group _this) == SX_sideW}", 5];
    _u setVariable ["SX_pwAct", _id];
};
SX_fnc_pwUnbind = {
    params [["_u", objNull, [objNull]]];
    if (!hasInterface || {isNull _u}) exitWith {};
    private _id = _u getVariable ["SX_pwAct", -1];
    if (_id >= 0) then { _u removeAction _id };
    _u setVariable ["SX_pwAct", nil];
};

// ================================================================== сервер
if (isServer) then {
    SX_vilState = createHashMap;        // посёлок → hashmap: state "occ"|"free", n (гарнизон), pos, grp, seen, at, freedT
    SX_vilJobs = createHashMap;         // id задания → [ключ, позиция] (что было открыто на прошлом шаге)
    SX_vilHouseLog = createHashMap;     // посёлок → [начало окна, сколько уже снято за дома]
    SX_vilHelpT = createHashMap;        // посёлок → когда последний раз засчитана помощь
    SX_vilDirty = true;
    SX_pwList = [];                     // [пленный, ключ JIP]
    SX_vRepPub = [];

    SX_fnc_vRepAdd = {
        params [["_name", "", [""]], ["_pts", 0, [0]], ["_why", "", [""]], ["_quiet", false, [false]]];
        if (_name == "" || {_pts == 0} || {isNil "NF_civ_moodAdj"}) exitWith {};
        if ((NF_towns findIf { (_x select 0) == _name }) < 0) exitWith {};
        private _old = [_name] call SX_fnc_vRep;
        private _dm = _pts / 50;
        NF_civ_moodAdj set [_name, (((NF_civ_moodAdj getOrDefault [_name, 0]) + _dm) max -2) min 2];
        // живые жители посёлка меняют отношение сразу (так же Напф делает при убийстве жителя)
        {
            if (alive _x && {(_x getVariable ["NF_town", ""]) == _name}) then {
                _x setVariable ["NF_mood", (round (((((_x getVariable ["NF_mood", 0]) + _dm) max -1) min 1) * 100)) / 100, true];
            };
        } forEach (missionNamespace getVariable ["NF_civ_peds", []]);
        private _new = [_name] call SX_fnc_vRep;
        ["VIL", format ["%1: репутация %2 → %3 (%4%5; %6)", _name, _old, _new, ["", "+"] select (_pts > 0), _pts, _why]] call SX_fnc_log;
        if (!_quiet && {abs _pts >= 5} && {_new != _old}) then {
            private _to = (call NF_fnc_utilPlayers) select { (side group _x) == SX_sideW };
            if (_to isNotEqualTo []) then {
                [format ["Посёлок %1", _name], format ["Отношение жителей %1: %2 из 100 (%3). %4.", ["хуже", "лучше"] select (_pts > 0), _new, _new call SX_fnc_vRepWord, _why]]
                    remoteExecCall ["NF_fnc_clientNotify", _to];
            };
        };
        SX_vilDirty = true;
    };

    SX_fnc_vRepAt = {
        params [["_p", [0, 0, 0], [[], objNull]], ["_pts", 0, [0]], ["_why", "", [""]], ["_r", -1, [0]]];
        if (_p isEqualType objNull) then { _p = getPosATL _p };
        if (_r < 0) then { _r = SX_vil_cfg get "jobR" };
        (_p call NF_fnc_nearestTown) params ["_name", "_d"];
        if (_name == "" || {_d > _r}) exitWith { "" };
        [_name, _pts, _why] call SX_fnc_vRepAdd;
        _name
    };

    // ---------------- занятые посёлки ----------------
    SX_fnc_vilTownPos = {
        params ["_name"];
        private _i = NF_towns findIf { (_x select 0) == _name };
        if (_i < 0) exitWith { [] };
        private _p = (NF_towns select _i) select 1;
        [_p select 0, _p select 1, 0]
    };

    SX_fnc_vilMark = {
        params ["_name"];
        private _st = SX_vilState getOrDefault [_name, createHashMap];
        private _i = NF_towns findIf { (_x select 0) == _name };
        if (_i < 0 || {count _st == 0}) exitWith {};
        private _p = _st get "pos";
        private _a = format ["SX_vil_%1", _i];
        private _b = format ["SX_vilI_%1", _i];
        if ((getMarkerColor _a) == "") then {
            createMarker [_a, _p];
            _a setMarkerShape "ELLIPSE";
            _a setMarkerSize [380, 380];
            createMarker [_b, _p];
            _b setMarkerType "mil_warning";
        };
        private _occ = (_st get "state") == "occ";
        _a setMarkerColor (["ColorWEST", "ColorEAST"] select _occ);
        _a setMarkerBrush (["Border", "FDiagonal"] select _occ);
        _a setMarkerAlpha 0.6;
        _b setMarkerColor (["ColorWEST", "ColorEAST"] select _occ);
        _b setMarkerText (if (_occ) then { format ["Занят противником: %1", _name] } else { format ["Освобождён: %1", _name] });
    };
    SX_fnc_vilUnmark = {
        params ["_name"];
        private _i = NF_towns findIf { (_x select 0) == _name };
        if (_i < 0) exitWith {};
        deleteMarker format ["SX_vil_%1", _i];
        deleteMarker format ["SX_vilI_%1", _i];
    };

    // выбрать занятые посёлки (один раз за игру; запись кампании заменяет выбор)
    SX_fnc_vilPickOcc = {
        private _pct = (missionNamespace getVariable ["SX_setup", createHashMap]) getOrDefault ["occ", -1];
        if !(_pct isEqualType 0) then { _pct = -1 };
        if (_pct < 0) then { _pct = ["SX_occupied", SX_vil_cfg get "occDefault"] call SX_fnc_param };
        _pct = (_pct max 0) min 50;
        SX_vilPct = _pct;
        publicVariable "SX_vilPct";
        if (_pct <= 0) exitWith { ["VIL", "занятых посёлков на старте нет (доля 0 %)"] call SX_fnc_log };
        private _base = "WEST" call SX_fnc_basePos;
        private _cand = NF_towns select {
            private _p = [(_x select 1) select 0, (_x select 1) select 1, 0];
            !surfaceIsWater _p && {(_p call NF_fnc_ownerAt) == "WEST"} && {(_p distance2D _base) > (SX_vil_cfg get "occBaseFree")}
                && {([_p, "WEST"] call NF_fnc_frontDist) > (SX_vil_cfg get "occFront")}
        };
        private _n = (ceil ((_pct / 100) * (count NF_towns))) min (floor ((count _cand) / 2));
        private _pick = (_cand call BIS_fnc_arrayShuffle) select [0, _n max 0];
        (SX_vil_cfg get "occMood") params ["_mLo", "_mHi"];
        {
            private _name = _x select 0;
            SX_vilState set [_name, createHashMapFromArray [
                ["state", "occ"], ["n", count (SX_vil_cfg get "occRoles")], ["pos", [_name] call SX_fnc_vilTownPos], ["grp", grpNull]
            ]];
            // под оккупацией жители запуганы и не доверяют: настроение города Напфа опускается
            private _target = _mLo + random (_mHi - _mLo);
            private _cur = [_name] call NF_fnc_civMood;
            [_name, round ((_target - _cur) * 50), "посёлок занят противником", true] call SX_fnc_vRepAdd;
            [_name] call SX_fnc_vilMark;
        } forEach _pick;
        ["VIL", format ["занятые противником посёлки (%1 %%, из %2 подходящих): %3", _pct, count _cand, (_pick apply { _x select 0 }) joinString ", "]] call SX_fnc_log;
        SX_vilDirty = true;
    };

    SX_fnc_vilSpawn = {
        params ["_name", "_st"];
        private _tp = _st get "pos";
        private _p = [_tp, 220, 6, 0.35] call SX_fnc_landPos;
        if (_p isEqualTo []) then { _p = _tp };
        private _roles = (SX_vil_cfg get "occRoles") select [0, (_st get "n") max 1];
        private _army = if (!isNil "NF_fnc_opArmy") then { [_p] call NF_fnc_opArmy } else { "RU" };
        private _g = [_p, "EAST", _army, _roles, "sxvil"] call NF_fnc_ambMakeGroup;
        if (isNull _g) exitWith { grpNull };
        if ((units _g) isEqualTo []) exitWith { deleteGroup _g; grpNull };
        _g setVariable ["NF_amb", nil, true];                 // фоновый модуль Напфа эту группу не ведёт
        _g setVariable ["SX_vilGarrison", _name, true];
        _g setVariable ["lambs_danger_disableGroupAI", true, true];
        [[_g, _p], "taskDefend"] call NF_fnc_utilTaskCall;
        _st set ["grp", _g];
        _st set ["at", _p];
        _st set ["seen", time];
        ["VIL", format ["%1: гарнизон противника на месте (%2 чел.)", _name, count units _g]] call SX_fnc_log;
        _g
    };

    SX_fnc_vilDespawn = {
        params ["_name", "_st"];
        private _g = _st getOrDefault ["grp", grpNull];
        if (isNull _g) exitWith {};
        _st set ["n", { alive _x && {!captive _x} } count (units _g)];
        { if (!isPlayer _x) then { deleteVehicle _x } } forEach (units _g);
        deleteGroup _g;
        _st set ["grp", grpNull];
        ["VIL", format ["%1: гарнизон убран до возвращения игроков (осталось %2)", _name, _st get "n"]] call SX_fnc_log;
    };

    SX_fnc_vilFree = {
        params ["_name", "_st"];
        _st set ["state", "free"];
        _st set ["n", 0];
        _st set ["freedT", time];
        private _p = _st get "pos";
        [_name, SX_vil_cfg get "repFree", "посёлок освобождён от противника"] call SX_fnc_vRepAdd;
        [2, format ["освобождён посёлок %1", _name]] call NF_fnc_repAdd;
        ["WEST", "man", 80, "освобождён посёлок " + _name] call NF_fnc_poolAdd;
        if (!isNil "SX_fnc_scoreAdd") then {
            { [_x, 30, "освобождение посёлка " + _name] call SX_fnc_scoreAdd } forEach ((call NF_fnc_utilPlayers) select { alive _x && {(side group _x) == SX_sideW} && {(_x distance2D _p) < 1000} });
        };
        ["Штаб", format ["Посёлок %1 освобождён от гарнизона противника. Жители это запомнят.", _name]] call NF_fnc_notify;
        ["raid", _p, format ["Подразделение коалиции выбило гарнизон противника из посёлка %1", _name], [
            ["side", "WEST"], ["witnesses", if (!isNil "NF_fnc_opWitnessCount") then { [_p] call NF_fnc_opWitnessCount } else { 0 }], ["scale", 2]
        ]] call SX_fnc_event;
        if (!isNil "NF_fnc_liveAdd") then { ["war", format ["Посёлок %1 освобождён от гарнизона противника.", _name], _p] call NF_fnc_liveAdd };
        ["WEST", format ["Освобождён посёлок %1: гарнизон противника выбит.", _name]] call NF_fnc_eventSide;
        [_name] call SX_fnc_vilMark;
        SX_vilDirty = true;
    };

    SX_fnc_vilOccNear = {
        params [["_p", [0, 0, 0], [[]]], ["_r", 6000, [0]]];
        private _best = "";
        private _bd = 1e9;
        {
            private _st = SX_vilState get _x;
            if ((_st get "state") == "occ" && {(_st get "n") > 0}) then {
                private _d = (_st get "pos") distance2D _p;
                if (_d < _r && {_d < _bd}) then { _bd = _d; _best = _x };
            };
        } forEach (keys SX_vilState);
        if (_best == "") exitWith { "" };
        private _st = SX_vilState get _best;
        format ["В посёлке %1 стоят солдаты противника, человек %2. Это %3.", _best, _st get "n", [_p, _st get "pos"] call NF_fnc_talkWhere]
    };

    SX_fnc_vilSave = { (keys SX_vilState) apply { private _s = SX_vilState get _x; [_x, _s get "state", _s get "n"] } };
    SX_fnc_vilLoad = {
        params [["_rows", [], [[]]]];
        { [_x, SX_vilState get _x] call SX_fnc_vilDespawn; [_x] call SX_fnc_vilUnmark } forEach (keys SX_vilState);
        SX_vilState = createHashMap;
        {
            if (_x isEqualType [] && {count _x >= 3}) then {
                _x params [["_name", "", [""]], ["_state", "", [""]], ["_n", 0, [0]]];
                private _p = [_name] call SX_fnc_vilTownPos;
                if (_p isNotEqualTo [] && {_state in ["occ", "free"]}) then {
                    SX_vilState set [_name, createHashMapFromArray [["state", _state], ["n", ((round _n) max 0) min 8], ["pos", _p], ["grp", grpNull], ["freedT", -1e6]]];
                    if (_state == "occ") then { [_name] call SX_fnc_vilMark };
                };
            };
        } forEach _rows;
        SX_vilPicked = true;
        SX_vilDirty = true;
        ["VIL", format ["восстановлено посёлков: %1", count SX_vilState]] call SX_fnc_log;
    };
    SX_saveHooks pushBack ["villages", "SX_fnc_vilSave", "SX_fnc_vilLoad"];

    SX_fnc_vilGarrisonTick = {
        private _pls = (call NF_fnc_utilPlayers) select { alive _x && {(side group _x) == SX_sideW} };
        private _active = { !isNull (_x getOrDefault ["grp", grpNull]) } count (values SX_vilState);
        {
            private _name = _x;
            private _st = SX_vilState get _name;
            private _tp = _st get "pos";
            if ((_st get "state") == "occ") then {
                private _g = _st getOrDefault ["grp", grpNull];
                if (isNull _g) then {
                    private _near = (_pls findIf { (_x distance2D _tp) < (SX_vil_cfg get "occR") }) >= 0;
                    if (_near && {(_st get "n") > 0} && {_active < ("garrison" call SX_fnc_budget)}
                        && {(count allUnits) < (missionNamespace getVariable ["NF_perfAi", 170]) + 30} && {(_tp call NF_fnc_ownerAt) == "WEST"}) then {
                        if (!isNull ([_name, _st] call SX_fnc_vilSpawn)) then { _active = _active + 1 };
                    };
                    // гарнизон выбит раньше (остаток 0) — освобождение засчитывается, когда свой боец войдёт в посёлок
                    if ((_st get "n") <= 0 && {(_pls findIf { (_x distance2D _tp) < (SX_vil_cfg get "occFree") }) >= 0}) then { [_name, _st] call SX_fnc_vilFree };
                } else {
                    private _left = (units _g) select { alive _x && {!captive _x} && {(lifeState _x) != "INCAPACITATED"} && {!(_x getVariable ["ACE_isUnconscious", false])} };
                    if (_left isEqualTo []) then {
                        if ((_pls findIf { (_x distance2D (_st get "at")) < (SX_vil_cfg get "occFree") }) >= 0) then { [_name, _st] call SX_fnc_vilFree };
                    } else {
                        if ((_pls findIf { (_x distance2D _tp) < (SX_vil_cfg get "occOff") }) >= 0) then { _st set ["seen", time] } else {
                            if (time - (_st getOrDefault ["seen", time]) > 60) then { [_name, _st] call SX_fnc_vilDespawn };
                        };
                    };
                };
            } else {
                // освобождённый: метка видна 10 минут
                if (time - (_st getOrDefault ["freedT", -1e6]) > 600) then { [_name] call SX_fnc_vilUnmark };
            };
        } forEach (keys SX_vilState);
    };

    // задания рядом с посёлками: были открыты, а теперь закрыты — смотрим итог
    SX_fnc_vilJobTick = {
        private _now = createHashMap;
        {
            private _o = (NF_jobOpen getOrDefault [_x, createHashMap]) getOrDefault ["offer", []];
            if (_o isEqualType [] && {count _o >= 5}) then { _now set [_o select 0, [_o select 1, _o select 4]] };
        } forEach (keys (missionNamespace getVariable ["NF_jobOpen", createHashMap]));
        {
            if !(_x in _now) then {
                _y params ["_key", "_pos"];
                switch ([_x] call BIS_fnc_taskState) do {
                    case "SUCCEEDED": { [_pos, SX_vil_cfg get (["repJob", "repHost"] select (_key == "sxhost")), ["выполнено задание рядом", "заложники спасены"] select (_key == "sxhost")] call SX_fnc_vRepAt };
                    case "FAILED": { [_pos, SX_vil_cfg get "repJobFail", "сорвано задание рядом"] call SX_fnc_vRepAt };
                };
            };
        } forEach SX_vilJobs;
        SX_vilJobs = _now;
    };

    SX_fnc_vilPublish = {
        private _pub = NF_towns apply {
            private _name = _x select 0;
            [_name, [_name] call SX_fnc_vRep, (SX_vilState getOrDefault [_name, createHashMap]) getOrDefault ["state", ""], +(_x select 1)]
        };
        if (_pub isNotEqualTo SX_vRepPub) then { SX_vRepPub = _pub; publicVariable "SX_vRepPub" };
        SX_vilDirty = false;
    };

    // дом разрушен группой игрока
    SX_fnc_vilHouse = {
        params ["_p"];
        (_p call NF_fnc_nearestTown) params ["_name", "_d"];
        if (_name == "" || {_d > (SX_vil_cfg get "houseR")}) exitWith {};
        private _w = SX_vilHouseLog getOrDefault [_name, [0, 0]];
        if (time - (_w select 0) > 300) then { _w = [time, 0] };
        if ((_w select 1) >= (SX_vil_cfg get "repHouseMax")) exitWith {};
        _w set [1, (_w select 1) + abs (SX_vil_cfg get "repHouse")];
        SX_vilHouseLog set [_name, _w];
        [_name, SX_vil_cfg get "repHouse", "разрушен дом"] call SX_fnc_vRepAdd;
    };

    // ---------------- помощь жителю ----------------
    SX_fnc_vilHelp = {
        params [["_pl", objNull, [objNull]], ["_u", objNull, [objNull]]];
        if (isNull _u || {!alive _u} || {!([_pl] call NF_fnc_rpOwn)}) exitWith {};
        if ((_pl distance _u) > 5 || {_u getVariable ["SX_helped", false]} || {!(_u getVariable ["NF_civ", false])}) exitWith {};
        _u setVariable ["SX_helped", true, true];
        [_u, "NF_fnc_talkHealLocal", [_pl, _u]] call SX_fnc_ownerDo;
        _u setVariable ["NF_mood", (round ((((_u getVariable ["NF_mood", 0]) + 0.15) min 1) * 100)) / 100, true];
        private _town = _u getVariable ["NF_town", ((getPosATL _u) call NF_fnc_nearestTown) select 0];
        if (time - (SX_vilHelpT getOrDefault [_town, -1e6]) >= (SX_vil_cfg get "repHelpGap")) then {
            SX_vilHelpT set [_town, time];
            [_town, SX_vil_cfg get "repHelp", "помощь жителю"] call SX_fnc_vRepAdd;
        };
        if (!isNil "NF_fnc_talkIdentity") then { [_u] call NF_fnc_talkIdentity };
        [_u, selectRandom ["Спасибо. Не забуду.", "Спасибо вам. Здесь давно никто не помогал.", "Благодарю. Берегите себя."], true, false] remoteExec ["NF_fnc_talkShow", _pl];
    };

    // ---------------- плен ----------------
    // [боец, игрок] → вероятность сдаться сейчас (0 — без серьёзной причины не сдаётся)
    SX_fnc_pwChance = {
        params ["_u", "_pl"];
        if ((_u knowsAbout _pl) < 1) exitWith { 0 };
        private _g = group _u;
        private _all = count (units _g);
        private _n0 = _g getVariable ["SX_pwN0", 0];
        if (_all > _n0) then { _n0 = _all; _g setVariable ["SX_pwN0", _n0] };
        private _fit = { alive _x && {!captive _x} && {(lifeState _x) != "INCAPACITATED"} } count (units _g);
        private _c = 0;
        if (_n0 > 0 && {(_fit / _n0) <= 0.5}) then { _c = _c + 0.15 };
        if (_fit <= 1) then { _c = _c + 0.2 };
        if (damage _u > 0.4) then { _c = _c + 0.1 };
        if !(someAmmo _u) then { _c = _c + 0.3 };
        if (({ alive _x && {(side group _x) == SX_sideW} } count (_u nearEntities ["CAManBase", 40])) >= 2) then { _c = _c + 0.1 };
        if ((rankId _u) >= 3) then { _c = _c - 0.1 };
        if (_u getVariable ["SX_cmdTarget", false] && {((_u getVariable ["NF_detail", []]) findIf { alive _x && {(_x distance _u) < 80} }) >= 0}) then { _c = 0 };
        if (_c < 0.25) exitWith { 0 };
        _c min (SX_vil_cfg get "pwMax")
    };

    // [боец, сдаётся сейчас (false — уже сдался другим путём: ACE, приказ «руки вверх»)]
    SX_fnc_pwSurrender = {
        params ["_u", ["_new", true]];
        if (_u getVariable ["SX_pwSurr", false]) exitWith {};
        _u setVariable ["SX_pwSurr", true, true];
        _u setVariable ["SX_pwPos", getPosATL _u];
        _u setVariable ["SX_pwT", time];
        _u setVariable ["SX_pwOff", (rankId _u) >= 3 || {_u getVariable ["SX_cmdTarget", false]}];
        if (_new) then {
            private _w = primaryWeapon _u;
            if (_w != "") then {
                private _h = createVehicle ["GroundWeaponHolder", getPosATL _u, [], 0.5, "CAN_COLLIDE"];
                _h addWeaponCargoGlobal [_w, 1];
            };
            [_u, "removeAllWeapons", []] call NF_fnc_netCall;
            [_u, "setCaptive", true] call NF_fnc_netCall;
            [_u, "disableAI", "PATH"] call NF_fnc_netCall;
            [_u, "SX_fnc_pwLocal", [_u, "hands"]] call SX_fnc_ownerDo;
            private _to = (call NF_fnc_utilPlayers) select { (_x distance2D _u) < 300 };
            if (_to isNotEqualTo []) then { ["Плен", "Боец противника бросил оружие и сдаётся. Подойдите: «Взять в плен»."] remoteExecCall ["NF_fnc_clientNotify", _to] };
        };
        private _jip = format ["SX_pw_%1", netId _u];
        [_u] remoteExecCall ["SX_fnc_pwBind", 0, _jip];
        SX_pwList pushBack [_u, _jip];
        ["PW", format ["сдался боец противника %1 (%2)", typeOf _u, [_u] call SX_fnc_placeText]] call SX_fnc_log;
    };

    SX_fnc_pwScan = {
        private _pls = (call NF_fnc_utilPlayers) select { alive _x && {(side group _x) == SX_sideW} };
        private _seen = [];
        {
            private _pl = _x;
            {
                private _u = _x;
                if (!(_u in _seen) && {alive _u} && {!isPlayer _u} && {(side group _u) == SX_sideE} && {!(_u getVariable ["SX_pwSurr", false])}) then {
                    _seen pushBack _u;
                    if (captive _u || {_u getVariable ["ace_captives_isSurrendering", false]} || {_u getVariable ["ace_captives_isHandcuffed", false]} || {(_u getVariable ["NF_ob", ""]) == "hands"}) then {
                        [_u, false] call SX_fnc_pwSurrender;
                    } else {
                        if (time >= (_u getVariable ["SX_pwTry", 0]) && {isNull objectParent _u} && {(lifeState _u) != "INCAPACITATED"}) then {
                            _u setVariable ["SX_pwTry", time + (SX_vil_cfg get "pwGap")];
                            if (random 1 < ([_u, _pl] call SX_fnc_pwChance)) then { [_u, true] call SX_fnc_pwSurrender };
                        };
                    };
                };
            } forEach (_pl nearEntities ["CAManBase", SX_vil_cfg get "pwR"]);
        } forEach _pls;
    };

    SX_fnc_pwTake = {
        params [["_pl", objNull, [objNull]], ["_u", objNull, [objNull]]];
        if (isNull _u || {!alive _u} || {!([_pl] call NF_fnc_rpOwn)} || {(side group _pl) != SX_sideW}) exitWith {};
        if ((_pl distance _u) > 6 || {!(_u getVariable ["SX_pwSurr", false])} || {_u getVariable ["SX_pwTaken", false]}) exitWith {};
        _u setVariable ["SX_pwTaken", true, true];
        _u setVariable ["SX_pwBy", _pl];
        _u setVariable ["NF_npcRole", "prisoner", true];
        [_u, "SX_fnc_pwLocal", [_u, "free"]] call SX_fnc_ownerDo;
        [_u, "setCaptive", true] call NF_fnc_netCall;
        [_u, "enableAI", "PATH"] call NF_fnc_netCall;
        [_u, "setUnitPos", "UP"] call NF_fnc_netCall;
        [_u, "allowFleeing", 0] call NF_fnc_netCall;
        [[_u], "joinSilent", group _pl] call NF_fnc_netCall;
        [_u, "doFollow", leader (group _pl)] call NF_fnc_netCall;
        [_u] remoteExecCall ["SX_fnc_pwUnbind", 0];
        ["Плен", "Пленный идёт с группой. Доведите его до офицера штаба на базе: допрос даст разведку."] remoteExecCall ["NF_fnc_clientNotify", _pl];
        ["arrest", getPosATL _u, format ["Боец противника сдался в плен группе коалиции (%1)", [_u] call SX_fnc_placeText], [
            ["side", "WEST"], ["witnesses", if (!isNil "NF_fnc_opWitnessCount") then { [getPosATL _u] call NF_fnc_opWitnessCount } else { 0 }], ["scale", 1]
        ]] call SX_fnc_event;
        ["PW", format ["%1 взял в плен %2", name _pl, typeOf _u]] call SX_fnc_log;
    };

    SX_fnc_pwDeliver = {
        params ["_u"];
        private _pl = _u getVariable ["SX_pwBy", objNull];
        private _off = _u getVariable ["SX_pwOff", false];
        private _from = _u getVariable ["SX_pwPos", getPosATL _u];
        _u setVariable ["SX_pwSurr", false, true];
        private _pts = SX_vil_cfg get (["pwPts", "pwPtsOff"] select _off);
        if (!isNil "SX_fnc_scoreAdd" && {!isNull _pl}) then {
            [_pl, _pts, "пленный доставлен в штаб"] call SX_fnc_scoreAdd;
        } else {
            ["WEST", "man", _pts, "пленный доставлен в штаб"] call NF_fnc_poolAdd;
        };
        [[1, 2] select _off, "пленный доставлен в штаб"] call NF_fnc_repAdd;
        // допрос: живые группы противника у места пленения (ближние первыми)
        private _r = SX_vil_cfg get "pwIntelR";
        private _found = [];
        {
            private _l = leader _x;
            if ((side _x) == SX_sideE && {alive _l} && {!captive _l} && {(_l distance2D _from) < _r}
                && {isNull objectParent _l || {!((objectParent _l) isKindOf "Air")}}) then {
                _found pushBack [_l distance2D _from, getPosATL _l, { alive _x } count (units _x)];
            };
        } forEach allGroups;
        _found sort true;
        _found = _found select [0, SX_vil_cfg get (["pwIntelN", "pwIntelOff"] select _off)];
        private _marks = _found apply { [format ["группа противника, %1 чел.", _x select 2], (_x select 1) getPos [random 120, random 360]] };
        private _to = (call NF_fnc_utilPlayers) select { (side group _x) == SX_sideW };
        if (_marks isNotEqualTo [] && {_to isNotEqualTo []}) then { [_marks, "допрос пленного"] remoteExec ["NF_fnc_talkMarks", _to] };
        ["WEST", format ["ДОПРОС пленного%1: групп противника в %2 км от %3 — %4.", ["", " (офицер)"] select _off, round (_r / 1000), [_from] call SX_fnc_placeText, count _found]] call NF_fnc_eventSide;
        ["Штаб", format ["Пленный%1 доставлен. Допрос: на карте отмечено групп противника — %2.", ["", " офицер"] select _off, count _marks]] call NF_fnc_notify;
        ["arrest", getPosATL _u, "Пленный боец противника доставлен в штаб коалиции", [["side", "WEST"], ["witnesses", 0], ["scale", 1]]] call SX_fnc_event;
        ["PW", format ["пленный доставлен (%1), меток %2", ["рядовой", "офицер"] select _off, count _marks]] call SX_fnc_log;
        // в лагерь военнопленных: с карты убирается
        deleteVehicle _u;
    };

    SX_fnc_pwKilled = {
        params ["_u"];
        private _p = getPosATL _u;
        [-3, "убит пленный"] call NF_fnc_repAdd;
        [_p, SX_vil_cfg get "repPwKilled", "убит пленный", 3000] call SX_fnc_vRepAt;
        private _wit = if (!isNil "NF_fnc_opWitnessCount") then { [_p, 400] call NF_fnc_opWitnessCount } else { 0 };
        ["shooting", _p, format ["Сдавшийся в плен боец противника убит (%1)", [_p] call SX_fnc_placeText], [
            ["side", "WEST"], ["witnesses", _wit], ["scale", [1, 2] select (_wit > 3)]
        ]] call SX_fnc_event;
        ["PW", format ["убит пленный (%1), свидетелей %2", [_p] call SX_fnc_placeText, _wit]] call SX_fnc_log;
    };

    SX_fnc_pwTick = {
        call SX_fnc_pwScan;
        private _hq = missionNamespace getVariable ["NF_jobHQ", objNull];
        private _base = "WEST" call SX_fnc_basePos;
        private _pls = call NF_fnc_utilPlayers;
        SX_pwList = SX_pwList select {
            _x params ["_u", "_jip"];
            private _keep = true;
            if (isNull _u || {!alive _u}) then { _keep = false } else {
                if (_u getVariable ["SX_pwTaken", false]) then {
                    if ((!isNull _hq && {(_u distance2D _hq) < (SX_vil_cfg get "pwHQ")}) || {(_u distance2D _base) < (SX_vil_cfg get "pwBase")}) then {
                        [_u] call SX_fnc_pwDeliver;
                        _keep = false;
                    };
                } else {
                    // не взяли и ушли: пленный уходит сам
                    if (time - (_u getVariable ["SX_pwT", time]) > (SX_vil_cfg get "pwForget") && {(_pls findIf { (_x distance2D _u) < 1500 }) < 0}) then {
                        deleteVehicle _u;
                        _keep = false;
                    };
                };
            };
            if (!_keep) then { remoteExec ["", _jip] };
            _keep
        };
    };

    // ---------------- гибель людей и разрушения ----------------
    addMissionEventHandler ["EntityKilled", {
        params ["_k", "_killer", "_inst"];
        private _who = if (isNull _inst) then { _killer } else { _inst };
        if (!isNull _who && {!(_who isKindOf "CAManBase")}) then { _who = effectiveCommander _who };
        private _byPlayer = !isNull _who && {_who != _k} && {[_who] call NF_fnc_isPlayerGroup};
        if (_k isKindOf "CAManBase") exitWith {
            if (_k getVariable ["SX_pwSurr", false]) exitWith { if (_byPlayer) then { [_k] call SX_fnc_pwKilled } };
            private _ht = _k getVariable ["SX_hostTown", ""];
            if (_ht != "") exitWith { [_ht, SX_vil_cfg get "repHostDead", "погиб заложник"] call SX_fnc_vRepAdd };
            // житель погиб не от рук игроков (их убийства уже штрафует Напф): люди теряют веру, что их защитят
            if (!_byPlayer && {(getNumber ((configOf _k) >> "side")) == 3}) then {
                private _t = _k getVariable ["NF_town", ""];
                if (_t == "") then { _t = ((getPosATL _k) call NF_fnc_nearestTown) select 0 };
                [_t, SX_vil_cfg get "repCivDead", "погиб житель"] call SX_fnc_vRepAdd;
            };
        };
        if (_byPlayer && {_k isKindOf "House"}) then { [getPosATL _k] call SX_fnc_vilHouse };
    }];

    // ---------------- цикл ----------------
    [] spawn {
        waitUntil { sleep 2; time > 20 && {!isNil "NF_fnc_frontDist"} && {!isNil "NF_civ_moodAdj"} && {!isNil "NF_fnc_civMood"} };
        if (isNil "SX_vilPicked") then { SX_vilPicked = true; call SX_fnc_vilPickOcc };
        private _pubT = 0;
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            call SX_fnc_pwTick;
            call SX_fnc_vilJobTick;
            call SX_fnc_vilGarrisonTick;
            if (SX_vilDirty || {time > _pubT}) then { call SX_fnc_vilPublish; _pubT = time + 30 };
            sleep (SX_vil_cfg get "tick");
        };
    };
};

// ================================================================== клиент
if (hasInterface) then {
    // предмет для помощи жителю: аптечка или перевязка ACE
    SX_fnc_vilHelpItem = {
        private _it = items player;
        private _i = ["FirstAidKit", "ACE_fieldDressing", "ACE_elasticBandage", "ACE_packingBandage", "ACE_quikclot"] findIf { _x in _it };
        if (_i < 0) then { "" } else { ["FirstAidKit", "ACE_fieldDressing", "ACE_elasticBandage", "ACE_packingBandage", "ACE_quikclot"] select _i }
    };
    // условие действия считается каждый кадр: сначала дешёвые проверки
    SX_fnc_vilHelpCan = {
        private _t = cursorTarget;
        !isNull _t && {_t getVariable ["NF_civ", false]} && {alive _t} && {(player distance _t) < 3} && {!(_t getVariable ["SX_helped", false])}
            && {isNull objectParent player} && {(call SX_fnc_vilHelpItem) != ""}
    };
    SX_fnc_vilHelpEnsure = {
        if (isNull player || {!alive player}) exitWith {};
        private _old = missionNamespace getVariable ["SX_vilHelpUnit", objNull];
        private _id = missionNamespace getVariable ["SX_vilHelpId", -1];
        if (_old isEqualTo player && {_id in (actionIDs player)}) exitWith {};
        if (!isNull _old && {_id >= 0}) then { _old removeAction _id };
        SX_vilHelpId = player addAction ["<t color='#9fd0ff'>Оказать помощь жителю</t>", {
            private _t = cursorTarget;
            private _it = call SX_fnc_vilHelpItem;
            if (isNull _t || {_it == ""}) exitWith {};
            player removeItem _it;
            player playActionNow "MedicOther";
            [player, _t] remoteExecCall ["SX_fnc_vilHelp", 2];
        }, nil, 1.4, true, true, "", "call SX_fnc_vilHelpCan", 3];
        SX_vilHelpUnit = player;
    };
    [] spawn {
        waitUntil { sleep 1; !isNull player };
        while { true } do { call SX_fnc_vilHelpEnsure; sleep 5 };
    };

    // вкладка «Южный крест»
    SX_menuRows pushBack {
        private _pub = missionNamespace getVariable ["SX_vRepPub", []];
        if (_pub isEqualTo []) exitWith { [] };
        private _me = getPosATL player;
        private _near = _pub apply { [(_x select 3) distance2D _me, _x] };
        _near sort true;
        private _lines = (_near select [0, 6]) apply {
            (_x select 1) params ["_n", "_r", "_s"];
            format ["%1 — %2 (%3)%4, %5 км", _n, _r, _r call SX_fnc_vRepWord, ["", ", занят противником", ", освобождён"] select ((["", "occ", "free"] find _s) max 0), (round ((_x select 0) / 100)) / 10]
        };
        private _occ = _pub select { (_x select 2) == "occ" };
        private _rows = [[format ["Посёлки рядом: %1", ((_near select [0, 3]) apply { format ["%1 %2", (_x select 1) select 0, (_x select 1) select 1] }) joinString ", "], "none", "",
            format ["Репутация посёлков (0–100, 50 — нейтрально). Это то же отношение жителей, что видят разговоры и доносы.<br/>Растёт от выполненных рядом заданий, спасения заложников, освобождения посёлка и помощи жителям; падает от гибели жителей, разрушений, сорванных заданий и убийства пленных.<br/><br/>%1", _lines joinString "<br/>"]]];
        if (_occ isNotEqualTo []) then {
            _rows pushBack [format ["Заняты противником: %1", (_occ apply { _x select 0 }) joinString ", "], "none", "",
                format ["В занятом посёлке стоит гарнизон противника (появляется, когда вы ближе 1,6 км). Выбейте его и войдите в посёлок — посёлок будет освобождён, жители это запомнят.<br/>Доля занятых посёлков на старте: %1 %%.", missionNamespace getVariable ["SX_vilPct", 0]]];
        };
        _rows pushBack ["Пленные: как брать и куда вести", "none", "",
            "Боец противника может сдаться, если его группа разбита, он ранен или без патронов (или поднял руки по вашему приказу в разговоре). Подойдите и выберите «Взять в плен» — он пойдёт с группой.<br/>Доведите пленного до офицера штаба на базе: очки, репутация группы и метки групп противника по допросу (за офицера — больше).<br/>Убийство пленного — штраф репутации группы и посёлка."];
        _rows
    };
};
