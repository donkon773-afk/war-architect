// WarKit — режим «Антистасис» на движке WarKit. Грузится на всех машинах после wk_events.sqf.
// Работает только в сценарии конструктора с режимом «antistasi» (AW_mode из aw_scenario.sqf). Роль «WEST» движка — это
// лагерь игроков, в Антистасисе это повстанцы (обычно сторона Arma resistance); «EAST» — оккупанты, «GUER» — захватчики.
//  • Агрессия оккупантов и захватчиков (0–100): растёт от убитых повстанцами бойцов и потерянных городов, со временем спадает.
//    Чем выше агрессия, тем чаще ответные рейды (QRF) на города повстанцев рядом с игроками.
//  • Уровень войны 1–10: доля фронта повстанцев плюс время (скорость — параметр AS_warLevel). Больше уровень — крупнее рейды.
//  • Люди (HR): бойцы, которых можно завербовать. Дают города повстанцев с поддержкой жителей; вербовка — через меню.
//  • Поддержка жителей: настроение города (NF_civ_moodAdj) растёт, когда повстанцы держат город, и падает от рейдов.
//  • Скрытность (undercover): в гражданской одежде, без оружия в руках и не в военной машине игрок — «мирный» (captive).
//    Её снимает оружие в руках, бронежилет, военная машина или стрельба.
// Параметры лобби: AS_aggro, AS_warLevel, AS_hr, AS_undercover, AS_recruit, AS_qrf (значения задаёт конструктор).
if (!isNil "WK_asLoaded") exitWith {};
WK_asLoaded = true;
if ((missionNamespace getVariable ["AW_mode", "front"]) != "antistasi") exitWith {};

WK_fnc_asParam = { params ["_n", "_d"]; if (isNil "SX_fnc_param") then { _d } else { [_n, _d] call SX_fnc_param } };
private _as = missionNamespace getVariable ["AW_antistasi", createHashMap];

WK_as_cfg = createHashMapFromArray [
    ["tick",        30],        // с: шаг цикла сервера
    ["aggroStart",  ["AS_aggro", _as getOrDefault ["aggro", 25]] call WK_fnc_asParam],
    ["warSpeed",    (["AS_warLevel", _as getOrDefault ["warLevel", 100]] call WK_fnc_asParam) / 100],
    ["hrStart",     ["AS_hr", _as getOrDefault ["hr", 8]] call WK_fnc_asParam],
    ["undercover",  (["AS_undercover", [0, 1] select (_as getOrDefault ["undercover", true])] call WK_fnc_asParam) == 1],
    ["recruit",     (["AS_recruit", [0, 1] select (_as getOrDefault ["recruit", true])] call WK_fnc_asParam) == 1],
    ["qrf",         (["AS_qrf", [0, 1] select (_as getOrDefault ["qrf", true])] call WK_fnc_asParam) == 1],
    ["aggroKill",   1.5],       // +агрессии за убитого повстанцами бойца стороны
    ["aggroTown",   12],        // +агрессии за город, потерянный стороной
    ["aggroDecay",  1],         // −агрессии за минуту
    ["warMinutes",  45],        // минут на +1 уровень войны при скорости 100 %
    ["hrEvery",     600],       // с: прирост людей
    ["hrMax",       60],
    ["recruitCost", 150],       // очков пула «man» (живая сила) за бойца
    ["qrfMin",      50],        // агрессия, с которой начинаются рейды
    ["qrfCd",       420],       // с: пауза между рейдами одной стороны
    ["qrfRange",    1800],      // м: рейд на город повстанцев не дальше этого от игрока
    ["qrfMax",      2],         // одновременных рейдов
    ["supportGain", 0.02],      // +поддержки за шаг в городе повстанцев
    ["supportRaid", 0.15],      // −поддержки города при рейде
    ["civUniforms", ["U_C_", "U_I_C_", "U_C_Man", "U_Competitor", "U_Marshal", "U_OrestesBody", "U_NikosBody", "U_BG_Guerilla"]],
    ["rebCls",      ["I_G_Soldier_F", "I_G_Soldier_AR_F", "I_G_medic_F", "I_G_Soldier_LAT_F", "I_C_Soldier_Para_1_F", "I_Soldier_F"]]
];

// ---------------------------------------------------------------- общее
WK_fnc_asRebels = { "WEST" };                                    // роль повстанцев в движке
WK_fnc_asEnemies = { (missionNamespace getVariable ["AW_frontSides", ["WEST", "EAST"]]) - ["WEST"] };
WK_fnc_asSideName = { (missionNamespace getVariable ["AW_sideNames", createHashMap]) getOrDefault [_this, _this] };
WK_fnc_asLevelText = {
    format ["Уровень войны %1. Агрессия: %2. Люди: %3.",
        missionNamespace getVariable ["WK_asWar", 1],
        ((call WK_fnc_asEnemies) apply { format ["%1 %2", _x call WK_fnc_asSideName, round ((missionNamespace getVariable ["WK_asAggro", createHashMap]) getOrDefault [_x, 0])] }) joinString ", ",
        missionNamespace getVariable ["WK_asHR", 0]]
};

// ---------------------------------------------------------------- сервер
if (isServer) then {
    WK_asAggro = createHashMap;
    { WK_asAggro set [_x, WK_as_cfg get "aggroStart"] } forEach (call WK_fnc_asEnemies);
    WK_asWar = 1;
    WK_asHR = WK_as_cfg get "hrStart";
    WK_asQrf = [];                       // [группа, сторона, город, время]
    WK_asT = createHashMap;
    WK_asTowns = createHashMap;          // снимок владельцев городов: имя → роль
    { publicVariable _x } forEach ["WK_asAggro", "WK_asWar", "WK_asHR"];

    WK_fnc_asAggroAdd = {
        params ["_side", "_d", ["_why", ""]];
        if !(_side in (call WK_fnc_asEnemies)) exitWith {};
        private _v = ((WK_asAggro getOrDefault [_side, 0]) + _d) max 0 min 100;
        WK_asAggro set [_side, _v];
        publicVariable "WK_asAggro";
        if (_why != "") then { diag_log text format ["WK|AS|агрессия %1 %2 (%3)", _side, round _v, _why] };
    };

    // убитые повстанцами бойцы врага → агрессия этой стороны
    addMissionEventHandler ["EntityKilled", {
        params ["_dead", "_killer", "_inst"];
        if (!(_dead isKindOf "CAManBase")) exitWith {};
        private _k = if (isNull _inst) then { _killer } else { _inst };
        if (isNull _k || {!(side group _k isEqualTo SX_sideW)}) exitWith {};
        private _s = (side group _dead) call NF_fnc_sideStr;
        [_s, WK_as_cfg get "aggroKill"] call WK_fnc_asAggroAdd;
        // стрельба снимает скрытность у стрелявшего
        if (isPlayer _k && {captive _k}) then { _k setCaptive false; _k setVariable ["WK_asBlown", time + 120, true] };
    }];

    WK_fnc_asSay = {
        params ["_text"];
        if (isNil "NF_fnc_radioEmit") exitWith {};
        ["WEST", "unit", "Штаб повстанцев", _text, ""] call NF_fnc_radioEmit;
    };

    // вербовка: боец к отряду игрока за очки пула и одного из людей
    WK_fnc_asRecruit = {
        params ["_unit"];
        if (isNull _unit || {!(WK_as_cfg get "recruit")}) exitWith {};
        if (WK_asHR < 1) exitWith { ["Вербовка", "Нет людей: удерживайте города с поддержкой жителей."] remoteExecCall ["NF_fnc_clientNotify", _unit] };
        private _pool = "man";
        private _cost = WK_as_cfg get "recruitCost";
        if ((["WEST", _pool] call NF_fnc_poolGet) < _cost) exitWith { ["Вербовка", format ["Нужно %1 очк. (%2).", _cost, _pool call NF_fnc_econName]] remoteExecCall ["NF_fnc_clientNotify", _unit] };
        private _cls = [WK_as_cfg get "rebCls"] call NF_fnc_firstClass;
        if (_cls == "") exitWith {};
        if (count units group _unit >= 12) exitWith { ["Вербовка", "Отряд полон (12 человек)."] remoteExecCall ["NF_fnc_clientNotify", _unit] };
        ["WEST", _pool, -_cost, "вербовка"] call NF_fnc_poolAdd;
        WK_asHR = WK_asHR - 1; publicVariable "WK_asHR";
        private _u = (group _unit) createUnit [_cls, _unit getPos [5, random 360], [], 2, "NONE"];
        [_u] joinSilent group _unit;
        ["Вербовка", format ["К вам присоединился боец. Людей осталось: %1.", WK_asHR]] remoteExecCall ["NF_fnc_clientNotify", _unit];
    };

    // рейд оккупантов на город повстанцев у игрока
    WK_fnc_asQrf = {
        params ["_side"];
        if (!(WK_as_cfg get "qrf") || {count WK_asQrf >= (WK_as_cfg get "qrfMax")}) exitWith {};
        if (time < (WK_asT getOrDefault ["qrf" + _side, 0])) exitWith {};
        private _aggro = WK_asAggro getOrDefault [_side, 0];
        if (_aggro < (WK_as_cfg get "qrfMin")) exitWith {};
        private _players = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };
        private _cand = NF_towns select { (NF_frontTowns getOrDefault [_x select 0, ""]) == "WEST" && {
            private _p = _x select 1; _players findIf { _x distance2D _p < (WK_as_cfg get "qrfRange") } >= 0 } };
        if (_cand isEqualTo []) exitWith {};
        private _t = selectRandom _cand;
        _t params ["_name", "_pos"];
        private _from = _pos getPos [900 + random 400, random 360];
        if (surfaceIsWater _from) exitWith {};
        if (_players findIf { _x distance2D _from < 500 } >= 0) exitWith {};
        private _n = 4 + (floor (WK_asWar / 2)) + (floor (_aggro / 25));
        private _armySide = [SX_sideE, SX_sideG] select (_side == "GUER");
        private _army = (missionNamespace getVariable ["AW_armies", createHashMap]) getOrDefault [_side, []];
        private _men = _army select { _x isKindOf "CAManBase" };
        if (_men isEqualTo []) then { _men = [["O_Soldier_F", "O_Soldier_AR_F", "O_medic_F", "O_Soldier_LAT_F"], ["I_Soldier_F", "I_Soldier_AR_F", "I_medic_F", "I_Soldier_LAT_F"]] select (_side == "GUER") };
        private _g = createGroup [_armySide, true];
        for "_i" from 1 to (_n min 12) do { _g createUnit [selectRandom _men, _from, [], 15, "FORM"] };
        if (count units _g == 0) exitWith { deleteGroup _g };
        if (!isNil "SX_fnc_noHC") then { _g call SX_fnc_noHC };
        _g setBehaviour "AWARE"; _g setCombatMode "RED";
        private _wp = _g addWaypoint [_pos, 80];
        _wp setWaypointType "SAD";
        WK_asQrf pushBack [_g, _side, _name, time];
        WK_asT set ["qrf" + _side, time + (WK_as_cfg get "qrfCd") * (1.5 - (_aggro / 100))];
        NF_civ_moodAdj set [_name, (NF_civ_moodAdj getOrDefault [_name, 0]) - (WK_as_cfg get "supportRaid")];
        [format ["Внимание: %1 выслали отряд (%2 чел.) на %3.", _side call WK_fnc_asSideName, count units _g, _name]] call WK_fnc_asSay;
    };

    [] spawn {
        waitUntil { sleep 2; !isNil "NF_frontTowns" && {!isNil "NF_towns"} };
        { WK_asTowns set [_x select 0, NF_frontTowns getOrDefault [_x select 0, ""]] } forEach NF_towns;
        private _t0 = time;
        if (isNil "NF_civ_moodAdj") then { NF_civ_moodAdj = createHashMap };
        while { true } do {
            sleep (WK_as_cfg get "tick");
            // города: кто кого потерял
            {
                private _nm = _x select 0;
                private _was = WK_asTowns getOrDefault [_nm, ""];
                private _now = NF_frontTowns getOrDefault [_nm, ""];
                if (_was != _now) then {
                    WK_asTowns set [_nm, _now];
                    if (_now == "WEST") then {
                        [_was, WK_as_cfg get "aggroTown", "потерян город " + _nm] call WK_fnc_asAggroAdd;
                        [format ["Город %1 под нашим контролем.", _nm]] call WK_fnc_asSay;
                    };
                    if (_was == "WEST") then { [format ["Мы потеряли город %1.", _nm]] call WK_fnc_asSay };
                };
                if (_now == "WEST") then { NF_civ_moodAdj set [_nm, ((NF_civ_moodAdj getOrDefault [_nm, 0]) + (WK_as_cfg get "supportGain")) min 1] };
            } forEach NF_towns;
            // спад агрессии
            { [_x, -(WK_as_cfg get "aggroDecay") * (WK_as_cfg get "tick") / 60] call WK_fnc_asAggroAdd } forEach (call WK_fnc_asEnemies);
            // уровень войны: доля фронта повстанцев (до 6 уровней) + время (до 4)
            private _share = (missionNamespace getVariable ["NF_frontShare", createHashMap]) getOrDefault ["WEST", 0];
            if !(_share isEqualType 0) then { _share = 0 };
            private _lvl = 1 + floor ((_share * 12) min 5) + floor (((time - _t0) / 60 * (WK_as_cfg get "warSpeed") / (WK_as_cfg get "warMinutes")) min 4);
            if (_lvl != WK_asWar) then {
                WK_asWar = _lvl max 1 min 10; publicVariable "WK_asWar";
                [format ["Уровень войны теперь %1.", WK_asWar]] call WK_fnc_asSay;
            };
            // люди: каждые hrEvery с — по одному за город повстанцев с поддержкой
            if (time >= (WK_asT getOrDefault ["hr", 0])) then {
                WK_asT set ["hr", time + (WK_as_cfg get "hrEvery")];
                private _towns = NF_towns select { (NF_frontTowns getOrDefault [_x select 0, ""]) == "WEST" && {(NF_civ_moodAdj getOrDefault [_x select 0, 0]) > 0.3} };
                private _add = 1 max (count _towns);
                WK_asHR = (WK_asHR + _add) min (WK_as_cfg get "hrMax"); publicVariable "WK_asHR";
            };
            // рейды
            WK_asQrf = WK_asQrf select {
                _x params ["_g", "_s", "_town", "_t"];
                private _alive = !isNull _g && {({alive _x} count units _g) > 0};
                if (!_alive || {time - _t > 1500}) then {
                    if (!isNull _g && {allPlayers findIf { _x distance2D leader _g < 800 } < 0}) then { { deleteVehicle _x } forEach units _g; deleteGroup _g };
                    false
                } else { true }
            };
            { [_x] call WK_fnc_asQrf } forEach (call WK_fnc_asEnemies);
        };
    };
    diag_log text format ["WK|AS|режим Антистасис: агрессия %1, люди %2, скорость войны %3, скрытность %4, вербовка %5, рейды %6",
        WK_as_cfg get "aggroStart", WK_as_cfg get "hrStart", WK_as_cfg get "warSpeed", WK_as_cfg get "undercover", WK_as_cfg get "recruit", WK_as_cfg get "qrf"];
};

// ---------------------------------------------------------------- клиент
if (hasInterface) then {
    // скрытность: гражданская одежда, без жилета, оружие не в руках, не в военной машине
    WK_fnc_asCivLook = {
        private _u = uniform player;
        if (_u == "" || {vest player != ""}) exitWith { false };
        private _civ = (WK_as_cfg get "civUniforms") findIf { (_u find _x) == 0 } >= 0;
        if (!_civ) then { _civ = getNumber (configFile >> "CfgVehicles" >> getText (configFile >> "CfgWeapons" >> _u >> "ItemInfo" >> "uniformClass") >> "side") == 3 };
        if (!_civ) exitWith { false };
        if (currentWeapon player != "" && {currentWeapon player != binocular player}) exitWith { false };
        private _veh = objectParent player;
        if (!isNull _veh && {getNumber (configFile >> "CfgVehicles" >> typeOf _veh >> "side") != 3}) exitWith { false };
        true
    };
    if (WK_as_cfg get "undercover") then {
        [] spawn {
            waitUntil { sleep 1; !isNull player && {alive player} };
            private _was = false;
            while { true } do {
                sleep 2;
                private _ok = alive player && {time > (player getVariable ["WK_asBlown", 0])} && {call WK_fnc_asCivLook};
                if (_ok != _was) then {
                    _was = _ok;
                    player setCaptive _ok;
                    hint (["Вы больше не похожи на мирного: враг видит в вас бойца.", "Скрытно: в гражданском и без оружия вас принимают за мирного."] select _ok);
                };
            };
        };
    };

    [] spawn {
        waitUntil { sleep 1; !isNull player };
        player createDiaryRecord ["nf", ["Антистасис", format [
            "Вы — повстанцы (%1). У врага: %2.<br/>Отбивайте города, чтобы поднять поддержку жителей и получать людей для вербовки. Каждый убитый враг и потерянный им город поднимают агрессию; при высокой агрессии враг шлёт рейды на ваши города.<br/>%3%4",
            "WEST" call WK_fnc_asSideName, ((call WK_fnc_asEnemies) apply { _x call WK_fnc_asSideName }) joinString ", ",
            if (WK_as_cfg get "undercover") then { "В гражданской одежде, без жилета и оружия в руках вас принимают за мирного. Стрельба выдаёт вас на 2 минуты.<br/>" } else { "" },
            "Состояние войны и вербовка — в меню (раздел «Антистасис»)."]]];
    };

    if (!isNil "SX_menuRows") then {
        WK_fnc_asMenuRows = {
            private _rows = [["Антистасис: состояние войны", "as_status", "", call WK_fnc_asLevelText]];
            if (WK_as_cfg get "recruit") then {
                _rows pushBack [format ["Завербовать бойца (%1 очк., людей: %2)", WK_as_cfg get "recruitCost", missionNamespace getVariable ["WK_asHR", 0]],
                    "as_recruit", "", "Боец из местных добровольцев встанет в ваш отряд. Людей дают города с поддержкой жителей."];
            };
            _rows
        };
        SX_menuRows pushBack { call WK_fnc_asMenuRows };
        SX_menuDo set ["as_status", { hint (call WK_fnc_asLevelText) }];
        SX_menuDo set ["as_recruit", { [player] remoteExec ["WK_fnc_asRecruit", 2] }];
    };
};
