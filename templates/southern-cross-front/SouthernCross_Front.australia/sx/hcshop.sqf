// «Южный крест» · слой SX — покупка отрядов под High Command (таблица переноса, строки 7 и 17).
// Грузится на КАЖДОЙ машине: покупка и учёт — на сервере, hcSetGroup — у игрока (там, где его боец локален), строки меню — у клиента.
//
// Меню и каталог Напфа (nf\shop.sqf, nf\catalog.sqf) остаются как были. Здесь — отряды из старого «Южного креста»:
//   отряд создаётся на главной базе стороны игроков, состав — из фракций стартового окна (SX_setup: rosterP, затем rosterA,
//   затем составы патрулей коалиции), оплата личными очками (sx\score.sqf) или пулом «живая сила» — по SX_payMode.
//   Отряд попадает в NF_mySquads (его видит вкладка «Мои отряды» и сохраняет nf\save.sqf) и в High Command игрока (Ctrl+Space).
//   Хозяин отряда — переменная группы SX_hcOwner (ключ игрока); после возрождения и после загрузки записи отряды
//   возвращаются хозяину в High Command сами (цикл сервера раз в 10 с).
//
// Что даёт другим модулям: [игрок, ключСостава, "own"|"pool"] remoteExecCall ["SX_fnc_hcBuy", 2];
//   группа getVariable "SX_hcOwner" → ключ игрока-хозяина ("" — не отряд High Command).
// Нужен sx\score.sqf (загрузить раньше). Сохранение: ключ "hcshop" в SX_saveHooks.

if (!isNil "SX_hcLoaded") exitWith {};
SX_hcLoaded = true;

SX_hc_cfg = createHashMapFromArray [
    ["perPlayer", 4],      // отрядов под High Command у одного игрока
    ["gap",       3],      // с между покупками одного игрока
    ["pool",      "man"],  // пул стороны при оплате пулом
    ["module",    true]    // нет модуля High Command в миссии — клиент создаст его сам
];

// составы (из ЮК, acw\shop\fn_catalog.sqf): [ключ, название, роли, цена в пуле, цена личными]
// роли — как в SX_fnc_facRoster: sl, rifle, mg, at, medic, marksman, gl
SX_hcRecipes = [
    ["hc_rifle",   "Стрелковое отделение (6)",     ["sl", "mg", "gl", "medic", "at", "rifle"],          180, 420],
    ["hc_at",      "Противотанковая группа (4)",   ["sl", "at", "at", "medic"],                         120, 380],
    ["hc_recon",   "Разведгруппа (4)",             ["sl", "marksman", "at", "medic"],                   120, 450],
    ["hc_support", "Группа огневой поддержки (6)", ["sl", "marksman", "mg", "mg", "at", "medic"],       180, 520]
];
SX_hcRoleNames = createHashMapFromArray [
    ["sl", "командир"], ["rifle", "стрелок"], ["mg", "пулемётчик"], ["at", "гранатомётчик"],
    ["medic", "медик"], ["marksman", "марксман"], ["gl", "гренадёр"]
];

// ---------- клиент: High Command ----------
// модуль High Command: в mission.sqm его нет, поэтому создаётся один раз на этом клиенте и связывается с игроком
SX_fnc_hcModule = {
    if (!(SX_hc_cfg get "module") || {!isNil "SX_hcModuleDone"}) exitWith {};
    SX_hcModuleDone = true;
    if ((allMissionObjects "HighCommand") isEqualTo []) then {
        private _lg = createGroup [sideLogic, true];
        private _m = _lg createUnit ["HighCommand", [0, 0, 0], [], 0, "NONE"];
        if (!isNull _m) then { _m synchronizeObjectsAdd [player] };
        ["HC", format ["создан модуль High Command: %1", !isNull _m]] call SX_fnc_log;
    };
};

// [группа] → в High Command этого игрока (зовёт сервер)
SX_fnc_hcAttach = {
    params [["_g", grpNull, [grpNull]]];
    if (!hasInterface || {isNull _g} || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
    if (isNull player || {!alive player}) exitWith {};
    call SX_fnc_hcModule;
    if !(_g in (hcAllGroups player)) then { player hcSetGroup [_g] };
    _g setVariable ["SX_hcAt", player call BIS_fnc_netId, true];
};

// [группа] → убрать из High Command этого игрока (отряд передан генералу или погиб)
SX_fnc_hcDetach = {
    params [["_g", grpNull, [grpNull]]];
    if (!hasInterface || {isNull _g} || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
    if (!isNull player && {_g in (hcAllGroups player)}) then { player hcRemoveGroup _g };
};

// ---------- сервер ----------
if (isServer) then {
    SX_hcNext = createHashMap;      // ключ игрока → time, раньше которого новая покупка не принимается
    SX_hcSeen = [];                 // группы High Command, о которых сервер уже знает (для снятия с учёта)

    // роль → класс бойца: состав своей фракции, союзной, патрулей коалиции; нет роли — стрелок
    SX_fnc_hcClassFor = {
        private _role = _this;
        private _srcs = [];
        { _srcs pushBack (_x call SX_fnc_setupRoster) } forEach ["rosterP", "rosterA"];
        if (!isNil "NF_amb_cls") then { _srcs pushBack (NF_amb_cls getOrDefault ["UK", createHashMap]) };
        private _out = "";
        {
            private _r = _x;
            {
                private _src = _x;
                if (_out == "") then {
                    private _v = _src getOrDefault [_r, []];
                    if (_v isEqualType "") then { _v = [_v] };
                    if (_v isEqualType []) then {
                        private _ok = _v select { _x isEqualType "" && {isClass (configFile >> "CfgVehicles" >> _x)} };
                        if (_ok isNotEqualTo []) then { _out = selectRandom _ok };
                    };
                };
            } forEach _srcs;
        } forEach [_role, "rifle"];
        if (_out == "") then { _out = [["B_Soldier_F", "O_Soldier_F", "I_soldier_F"]] call NF_fnc_firstClass };
        _out
    };

    // [игрок, ключСостава, способ] — покупка (с клиента remoteExecCall: выполняется одним куском, без двойных списаний)
    SX_fnc_hcBuy = {
        params [["_pl", objNull, [objNull]], ["_key", "", [""]], ["_how", "own", [""]]];
        if (isNull _pl || {!alive _pl} || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}}) exitWith {};
        private _say = { params ["_ok", "_t"]; [_ok, _t] remoteExec ["NF_fnc_shopReply", _pl] };
        if (side group _pl != SX_sideW) exitWith { [false, "отряды покупает только сторона игроков"] call _say };
        if ((missionNamespace getVariable ["NF_winner", ""]) != "") exitWith { [false, "война окончена"] call _say };
        if (missionNamespace getVariable ["NF_perfPlyBlock", false]) exitWith { [false, "на карте предел ИИ: покупка откроется после потерь"] call _say };
        private _i = SX_hcRecipes findIf { (_x select 0) == _key };
        if (_i < 0) exitWith { [false, "нет такого отряда"] call _say };
        (SX_hcRecipes select _i) params ["", "_title", "_roles", "_poolCost", "_ownCost"];
        private _k = _pl call NF_fnc_rpPlayerKey;
        if (time < (SX_hcNext getOrDefault [_k, 0])) exitWith { [false, "не так быстро"] call _say };
        SX_hcNext set [_k, time + (SX_hc_cfg get "gap")];
        private _live = (missionNamespace getVariable ["NF_mySquads", []]) select { !isNull _x && {({ alive _x } count units _x) > 0} };
        if (({ (_x getVariable ["SX_hcOwner", ""]) == _k } count _live) >= (SX_hc_cfg get "perPlayer")) exitWith {
            [false, format ["под вашим командованием уже %1 отряда — это предел", SX_hc_cfg get "perPlayer"]] call _say
        };
        if (count _live >= (NF_shop_cfg getOrDefault ["squadMax", 5]) * 2) exitWith { [false, "слишком много своих отрядов на карте"] call _say };
        private _base = "WEST" call NF_fnc_basePos;
        if (!isNil "NF_fnc_commOk" && {(_pl distance2D _base) > 1400} && {!(_pl call NF_fnc_commOk)}) exitWith { [false, "нет связи со штабом"] call _say };
        private _pay = [_pl, _how, SX_hc_cfg get "pool", _poolCost, _ownCost, "отряд «" + _title + "»"] call SX_fnc_scorePay;
        if !(_pay select 0) exitWith { [false, "не хватает очков: " + (_pay select 1)] call _say };
        private _p = [_base, "B_Soldier_F", 20, 140] call NF_fnc_shopSpot;
        if (_p isEqualTo []) then { _p = _base };
        private _g = createGroup [SX_sideW, true];
        private _made = [];
        if (!isNull _g) then {
            {
                private _u = [_g, [_x call SX_fnc_hcClassFor, _p, [], 6, "NONE"]] call NF_fnc_utilCreateMan;
                if (!isNull _u) then { _made pushBack _u };
            } forEach _roles;
        };
        if (isNull _g || {count _made < count _roles}) exitWith {
            { deleteVehicle _x } forEach _made;
            if (!isNull _g) then { deleteGroup _g };
            [_pay select 2] call SX_fnc_scoreRefund;
            [false, "не удалось создать полный состав, очки возвращены"] call _say;
        };
        [_g, "ВК " + _title] call NF_fnc_shopOwn;        // имя «Свой-N ВК …», учёт в NF_mySquads, публикация
        _g setVariable ["SX_hcOwner", _k, true];
        [_g, "setBehaviour", "AWARE"] call NF_fnc_netCall;
        [_g, "setCombatMode", "YELLOW"] call NF_fnc_netCall;
        SX_hcSeen pushBackUnique _g;
        [_g] remoteExecCall ["SX_fnc_hcAttach", _pl];
        ["HC", format ["%1 купил «%2» (%3) у базы, %4", name _pl, _title, groupId _g, _pay select 1]] call SX_fnc_log;
        [true, format ["%1: отряд у главной базы, %2. Управление — Ctrl+Space.", _title, _pay select 1]] call _say;
    };

    // [игрок] → заново отдать ему все его отряды в High Command (строка меню «Вернуть мои отряды»)
    SX_fnc_hcResync = {
        params [["_pl", objNull, [objNull]]];
        if (isNull _pl || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}}) exitWith {};
        private _k = _pl call NF_fnc_rpPlayerKey;
        private _n = 0;
        {
            if (!isNull _x && {(_x getVariable ["SX_hcOwner", ""]) == _k}) then { [_x] remoteExecCall ["SX_fnc_hcAttach", _pl]; _n = _n + 1 };
        } forEach (missionNamespace getVariable ["NF_mySquads", []]);
        [true, format ["в High Command возвращено отрядов: %1", _n]] remoteExec ["NF_fnc_shopReply", _pl];
    };

    // ---------- сохранение: какие из сохранённых отрядов — чьи отряды High Command ----------
    // Сами группы пишет и восстанавливает nf\save.sqf (NF_mySquads, имя группы сохраняется); здесь — только хозяин по имени.
    SX_fnc_hcSave = {
        ((missionNamespace getVariable ["NF_mySquads", []]) select { !isNull _x && {(_x getVariable ["SX_hcOwner", ""]) != ""} })
            apply { [groupId _x, _x getVariable ["SX_hcOwner", ""]] }
    };
    SX_fnc_hcLoad = {
        params [["_rows", [], [[]]]];
        private _n = 0;
        {
            if (_x isEqualType [] && {count _x == 2}) then {
                _x params [["_id", "", [""]], ["_k", "", [""]]];
                private _i = NF_mySquads findIf { !isNull _x && {groupId _x == _id} && {(_x getVariable ["SX_hcOwner", ""]) == ""} };
                if (_i >= 0 && {_k != ""}) then {
                    private _g = NF_mySquads select _i;
                    _g setVariable ["SX_hcOwner", _k, true];
                    _g setVariable ["SX_hcAt", "", true];
                    SX_hcSeen pushBackUnique _g;
                    _n = _n + 1;
                };
            };
        } forEach _rows;
        ["HC", format ["восстановлено отрядов High Command: %1 из %2", _n, count _rows]] call SX_fnc_log;
    };
    SX_saveHooks pushBack ["hcshop", "SX_fnc_hcSave", "SX_fnc_hcLoad"];

    // ---------- цикл: вернуть отряды хозяину после возрождения, снять с учёта переданные генералу ----------
    [] spawn {
        waitUntil { sleep 2; time > 5 };
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            private _mine = missionNamespace getVariable ["NF_mySquads", []];
            {
                private _g = _x;
                private _k = _g getVariable ["SX_hcOwner", ""];
                if (!isNull _g && {_k != ""} && {({ alive _x } count units _g) > 0}) then {
                    SX_hcSeen pushBackUnique _g;
                    private _pl = _k call SX_fnc_scorePlayer;
                    if (!isNull _pl && {alive _pl} && {(_g getVariable ["SX_hcAt", ""]) != (_pl call BIS_fnc_netId)}) then {
                        [_g] remoteExecCall ["SX_fnc_hcAttach", _pl];
                    };
                };
            } forEach _mine;
            // отряд ушёл из NF_mySquads (передан генералу) — убрать из High Command хозяина
            {
                private _g = _x;
                if (!isNull _g && {!(_g in _mine)}) then {
                    private _pl = (_g getVariable ["SX_hcOwner", ""]) call SX_fnc_scorePlayer;
                    if (!isNull _pl) then { [_g] remoteExecCall ["SX_fnc_hcDetach", _pl] };
                    _g setVariable ["SX_hcOwner", "", true];
                };
            } forEach SX_hcSeen;
            SX_hcSeen = SX_hcSeen select { !isNull _x && {_x in _mine} };
            sleep 10;
        };
    };
};

// ================= клиент: строки меню =================
if (hasInterface) then {
    SX_menuRows pushBack {
        private _rows = [];
        private _own = (missionNamespace getVariable ["SX_payMode", "own"]) == "own";
        private _poolName = (SX_hc_cfg get "pool") call NF_fnc_menuName;
        {
            _x params ["_key", "_title", "_roles", "_pc", "_oc"];
            private _price = if (_own) then { format ["%1 личн.", _oc] } else { format ["%1 «%2»", _pc, _poolName] };
            _rows pushBack [format ["Отряд под High Command: %1 — %2", _title, _price], "sx_hcbuy", _key,
                format ["Отряд появится у главной базы и перейдёт под ваше управление High Command (Ctrl+Space).<br/><br/>Состав: %1.<br/>Бойцы — из фракции, выбранной в начале игры.<br/><br/>Цена: %2 личных очков или %3 из пула «%4». Способ оплаты переключается строкой «Способ оплаты».<br/><br/>Отряд виден и во вкладке «Мои отряды» и сохраняется вместе с кампанией.",
                    (_roles apply { SX_hcRoleNames getOrDefault [_x, _x] }) joinString ", ", _oc, _pc, _poolName]];
        } forEach SX_hcRecipes;
        private _k = player call NF_fnc_rpPlayerKey;
        private _n = { !isNull _x && {(_x getVariable ["SX_hcOwner", ""]) == _k} } count (missionNamespace getVariable ["NF_mySquads", []]);
        if (_n > 0) then {
            _rows pushBack [format ["Вернуть мои отряды в High Command (%1)", _n], "sx_hcfix", "", "Если отряды пропали из панели Ctrl+Space (например, после возрождения), нажмите «Выполнить»."];
        };
        _rows
    };
    SX_menuDo set ["sx_hcbuy", {
        params ["_kind", "_data", "_pick"];
        [player, _data, missionNamespace getVariable ["SX_payMode", "own"]] remoteExecCall ["SX_fnc_hcBuy", 2];
        ["заявка на отряд отправлена", true] call NF_fnc_menuNote;
    }];
    SX_menuDo set ["sx_hcfix", {
        [player] remoteExecCall ["SX_fnc_hcResync", 2];
    }];
};
