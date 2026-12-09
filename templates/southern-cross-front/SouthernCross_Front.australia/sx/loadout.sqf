// «Южный крест» · слой SX — «Снаряжение отряда»: полный Арсенал BIS для каждого бойца своей группы (таблица слияния, строка 21;
// перенос окна 8842 DCW). Грузится на КАЖДОЙ машине.
//
// Где вызывается: вкладка «Южный крест» командного меню и действие «Снаряжение отряда» на игроке. Доступно после стартового
// выбора сторон, только у базы, у развёрнутой КШМ или у ящика-арсенала (sx\arsenal.sqf). Ведущий выбора (SX_setupHost)
// после выбора получает подсказку.
//
// Кто кого снаряжает: себя — любой игрок; других бойцов своей группы (ИИ и игроков) — командир группы или ведущий выбора.
// Как: если боец — это вы или ИИ, локальный на вашей машине (ИИ под вашим командованием), Арсенал открывается прямо на нём.
// Иначе (ИИ на сервере/HC, другой игрок) Арсенал открывается на вас с его снаряжением; после закрытия набор уходит на сервер,
// сервер проверяет право и ставит его бойцу там, где тот локален (setUnitLoadout — локальный аргумент), ваше снаряжение возвращается.
// Параметр лобби SX_loadout = 0 — функция выключена.

if (isNil "SX_ld_cfg") then {
    SX_ld_cfg = createHashMapFromArray [
        ["baseR", 600],     // м: от места появления группы игроков или от базы её лагеря
        ["hqR",   150],     // м: от развёрнутой КШМ
        ["boxR",  30]       // м: от ящика-арсенала
    ];
};

SX_fnc_ldOn = { (["SX_loadout", 1] call SX_fnc_param) > 0 };

// [боец] → он у базы, у развёрнутой КШМ или у ящика-арсенала?
SX_fnc_ldNear = {
    params [["_u", objNull, [objNull]]];
    if (isNull _u) exitWith { false };
    private _cfg = SX_ld_cfg;
    if (((missionNamespace getVariable ["SX_arsenalBoxes", []]) findIf { !isNull _x && {_x distance2D _u < (_cfg get "boxR")} }) >= 0) exitWith { true };
    if (((missionNamespace getVariable ["NF_hqs", []]) findIf { !isNull _x && {_x call NF_fnc_hqDeployed} && {_x distance2D _u < (_cfg get "hqR")} }) >= 0) exitWith { true };
    private _role = _u call NF_fnc_sideStr;
    if !(_role in ["WEST", "EAST", "GUER"]) exitWith { false };
    if ((_u distance2D (_role call NF_fnc_basePos)) < (_cfg get "baseR")) exitWith { true };
    private _ps = NF_mcfg getOrDefault ["playerStart", []];
    _role == "WEST" && {_ps isEqualType []} && {count _ps >= 2} && {(_u distance2D [_ps select 0, _ps select 1, 0]) < (_cfg get "baseR")}
};

// [кто, кого] → можно ли менять снаряжение
SX_fnc_ldCanEdit = {
    params [["_by", objNull, [objNull]], ["_u", objNull, [objNull]]];
    if (isNull _by || {isNull _u} || {!alive _u}) exitWith { false };
    if (_by == _u) exitWith { true };
    if (group _by != group _u) exitWith { false };
    (leader group _u) == _by || {_by == (missionNamespace getVariable ["SX_setupHost", objNull])}
};

// ---------- у владельца бойца: поставить набор (зовёт только сервер) ----------
SX_fnc_ldSetLocal = {
    params [["_u", objNull, [objNull]], ["_lo", [], [[]]], ["_by", "", [""]]];
    if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};
    if (isNull _u || {!local _u} || {!alive _u} || {count _lo != 10}) exitWith {};
    _u setUnitLoadout _lo;
    if (hasInterface && {_u == player} && {_by != ""}) then {
        hint format ["%1 сменил ваше снаряжение.", _by];
    };
};

// ---------- сервер: проверить и применить набор ----------
// [кто, кому, набор getUnitLoadout]
SX_fnc_ldApply = {
    params [["_by", objNull, [objNull]], ["_u", objNull, [objNull]], ["_lo", [], [[]]]];
    if (!isServer) exitWith {};
    if (isNull _by || {isNull _u}) exitWith {};
    if (isRemoteExecuted && {remoteExecutedOwner != owner _by}) exitWith {
        ["LOADOUT", format ["отклонено: запрос не от %1", name _by]] call SX_fnc_log;
    };
    if !(call SX_fnc_ldOn) exitWith {};
    if !([_by, _u] call SX_fnc_ldCanEdit) exitWith {
        "Снаряжение другого бойца меняет только командир группы." remoteExecCall ["hint", _by];
    };
    if !([_by] call SX_fnc_ldNear) exitWith {
        "Снаряжение отряда — только у базы, у развёрнутой КШМ или у ящика-арсенала." remoteExecCall ["hint", _by];
    };
    if (count _lo != 10) exitWith {};
    [_u, "SX_fnc_ldSetLocal", [_u, _lo, if (_by == _u) then { "" } else { name _by }]] call SX_fnc_ownerDo;
    ["LOADOUT", format ["%1 сменил снаряжение бойца %2 (%3)", name _by, name _u, typeOf _u]] call SX_fnc_log;
};

// ---------- клиент ----------
if (hasInterface) then {
    SX_fnc_ldDisplay = { uiNamespace getVariable ["SX_ldDisplayV", displayNull] };

    // ждать открытия и закрытия Арсенала (не дольше 15 с на открытие)
    SX_fnc_ldWaitArsenal = {
        private _t = diag_tickTime + 15;
        waitUntil { uiSleep 0.1; !isNull (uiNamespace getVariable ["BIS_fnc_arsenal_display", displayNull]) || {diag_tickTime > _t} };
        waitUntil { uiSleep 0.2; isNull (uiNamespace getVariable ["BIS_fnc_arsenal_display", displayNull]) };
    };

    // [боец] (scheduled) → Арсенал для бойца
    SX_fnc_ldEdit = {
        params [["_u", objNull, [objNull]]];
        if (missionNamespace getVariable ["SX_ldBusy", false]) exitWith {};
        if !([player, _u] call SX_fnc_ldCanEdit) exitWith { hint "Снаряжение другого бойца меняет только командир группы." };
        SX_ldBusy = true;
        if (_u == player || {local _u && {!isPlayer _u}}) then {
            // прямо на бойце: он локален этой машине, Арсенал меняет его сам
            ["Open", [true, objNull, _u]] spawn BIS_fnc_arsenal;
            call SX_fnc_ldWaitArsenal;
            ["LOADOUT", format ["%1: Арсенал на %2 закрыт", name player, name _u]] call SX_fnc_log;
        } else {
            // через себя: примерить его набор, отредактировать, отдать серверу, вернуть свой
            private _mine = getUnitLoadout player;
            player setUnitLoadout (getUnitLoadout _u);
            hint format ["Арсенал открыт с набором бойца %1. После закрытия набор уйдёт ему, ваше снаряжение вернётся.", name _u];
            ["Open", [true, objNull, player]] spawn BIS_fnc_arsenal;
            call SX_fnc_ldWaitArsenal;
            private _new = getUnitLoadout player;
            if (alive player) then { player setUnitLoadout _mine };
            if (alive _u) then { [player, _u, _new] remoteExecCall ["SX_fnc_ldApply", 2] };
        };
        SX_ldBusy = false;
    };

    // ---------- экран снаряжения перед боем (как LOADOUT_DIALOG «Гражданской войны»): камера, боец за бойцом ----------
    SX_prepCam = objNull;
    SX_prepUnit = objNull;
    SX_fnc_prepUnits = { (units group player) select { alive _x } };
    SX_fnc_prepCamOff = {
        if (!isNull SX_prepCam) then { SX_prepCam cameraEffect ["terminate", "back"]; camDestroy SX_prepCam; SX_prepCam = objNull };
    };
    // показать бойца: камера спереди, подпись
    SX_fnc_prepShow = {
        private _u = SX_prepUnit;
        if (isNull _u || {!alive _u}) then { _u = player; SX_prepUnit = _u };
        if (isNull SX_prepCam) then {
            SX_prepCam = "camera" camCreate (_u modelToWorld [0.5, 3.4, 1.4]);
            SX_prepCam cameraEffect ["internal", "back"];
            showCinemaBorder false;
        };
        SX_prepCam camSetPos (_u modelToWorld [0.5, 3.4, 1.4]);
        SX_prepCam camSetTarget (_u modelToWorld [0, 0, 1.15]);
        SX_prepCam camSetFov 0.55;
        SX_prepCam camCommit 0.5;
        private _d = uiNamespace getVariable ["SX_prepDisplay", displayNull];
        if (!isNull _d) then {
            private _all = call SX_fnc_prepUnits;
            private _call = _u getVariable ["SX_call", ""];
            (_d displayCtrl 4444) ctrlSetText format ["%1 из %2 · %3%4 — %5%6", (_all find _u) + 1, count _all, name _u,
                if (_call == "") then { "" } else { format [" «%1»", _call] },
                _u getVariable ["NF_npcRole", getText (configOf _u >> "displayName")], ["", " (вы)"] select (_u == player)];
        };
    };
    SX_fnc_prepSwitch = {
        params ["_dir"];
        private _all = call SX_fnc_prepUnits;
        if (_all isEqualTo []) exitWith {};
        private _n = count _all;
        SX_prepUnit = _all select ((((_all find SX_prepUnit) max 0) + ([-1, 1] select (_dir == "next")) + _n) mod _n);
        call SX_fnc_prepShow;
    };
    SX_fnc_prepOpen = {
        disableSerialization;
        if (!isNull (uiNamespace getVariable ["SX_prepDisplay", displayNull])) exitWith {};
        if !(createDialog "SX_LOADOUT_DIALOG") exitWith { diag_log text "SX|LOADOUT|экран снаряжения не открылся" };
        (findDisplay 8842) displayAddEventHandler ["KeyDown", { (_this select 1) == 1 }];   // Esc не закрывает: выход — «Начать»
        call SX_fnc_prepShow;
    };
    // «Снаряжение»: Арсенал на показанном бойце, потом обратно на экран
    SX_fnc_prepEdit = {
        if (missionNamespace getVariable ["SX_ldBusy", false]) exitWith {};
        private _u = SX_prepUnit;
        if (isNull _u || {!alive _u}) exitWith {};
        SX_prepInArsenal = true;
        closeDialog 0;
        call SX_fnc_prepCamOff;
        [_u] spawn {
            params ["_u"];
            [_u] call SX_fnc_ldEdit;
            SX_prepInArsenal = false;
            if (missionNamespace getVariable ["SX_ldPrep", false]) then { uiSleep 0.2; call SX_fnc_prepOpen };
        };
    };
    SX_fnc_prepStart = {
        SX_ldPrep = false;
        closeDialog 0;
        call SX_fnc_prepCamOff;
    };

    // заполнить список бойцов группы
    SX_fnc_ldFill = {
        private _d = call SX_fnc_ldDisplay;
        if (isNull _d) exitWith {};
        private _lb = _d getVariable ["sx_list", controlNull];
        private _units = (units group player) select { alive _x };
        lbClear _lb;
        {
            private _who = if (_x == player) then { "вы" } else { ["ИИ", "игрок"] select (isPlayer _x) };
            private _role = getText (configOf _x >> "displayName");
            private _i = _lb lbAdd format ["%1 — %2 (%3)", name _x, _role, _who];
            _lb lbSetValue [_i, _forEachIndex];
            if !([player, _x] call SX_fnc_ldCanEdit) then { _lb lbSetColor [_i, [0.55, 0.55, 0.55, 1]] };
        } forEach _units;
        _d setVariable ["sx_units", _units];
        if (_units isNotEqualTo []) then { _lb lbSetCurSel ((_units find player) max 0) };
    };

    // выбранный в списке боец или objNull
    SX_fnc_ldSel = {
        private _d = call SX_fnc_ldDisplay;
        if (isNull _d) exitWith { objNull };
        private _lb = _d getVariable ["sx_list", controlNull];
        private _i = lbCurSel _lb;
        if (_i < 0) exitWith { objNull };
        (_d getVariable ["sx_units", []]) param [_lb lbValue _i, objNull]
    };

    // кнопка «Арсенал»
    SX_fnc_ldPick = {
        private _u = call SX_fnc_ldSel;
        if (isNull _u) exitWith {};
        if !([player, _u] call SX_fnc_ldCanEdit) exitWith { hint "Снаряжение другого бойца меняет только командир группы." };
        SX_ldGoArsenal = true;                  // закрытие окна ради Арсенала не завершает подготовку отряда
        (call SX_fnc_ldDisplay) closeDisplay 1;
        [_u] spawn {
            params ["_u"];
            SX_ldGoArsenal = false;
            [_u] call SX_fnc_ldEdit;
            if (missionNamespace getVariable ["SX_ldPrep", false]) then { uiSleep 0.3; [] spawn SX_fnc_ldOpen };
        };
    };

    // кнопка «Моё снаряжение — бойцу»
    SX_fnc_ldCopy = {
        private _u = call SX_fnc_ldSel;
        if (isNull _u || {_u == player}) exitWith {};
        if !([player, _u] call SX_fnc_ldCanEdit) exitWith { hint "Снаряжение другого бойца меняет только командир группы." };
        [player, _u, getUnitLoadout player] remoteExecCall ["SX_fnc_ldApply", 2];
        hint format ["Ваш набор отправлен бойцу %1.", name _u];
    };

    // окно «Снаряжение отряда»
    SX_fnc_ldOpen = {
        if !(call SX_fnc_ldOn) exitWith { hint "Снаряжение отряда выключено в параметрах миссии." };
        if !(missionNamespace getVariable ["SX_setupDone", false]) exitWith { hint "Сначала завершите выбор сторон." };
        if (!alive player || {!isNull objectParent player}) exitWith { hint "Выйдите из машины." };
        if !([player] call SX_fnc_ldNear) exitWith { hint "Снаряжение отряда — только у базы, у развёрнутой КШМ или у ящика-арсенала." };
        if (!isNull (call SX_fnc_ldDisplay) || {missionNamespace getVariable ["SX_ldBusy", false]}) exitWith {};
        private _parent = findDisplay 46;
        if (isNull _parent) exitWith {};
        private _d = _parent createDisplay "RscDisplayEmpty";
        if (isNull _d) exitWith {};
        uiNamespace setVariable ["SX_ldDisplayV", _d];
        if (!isNil "NF_fnc_uiWheel") then { [_d] call NF_fnc_uiWheel };
        private _w = 0.40 * safezoneW;
        private _h = 0.58 * safezoneH;
        private _x0 = safezoneX + (safezoneW - _w) / 2;
        private _y0 = safezoneY + (safezoneH - _h) / 2;
        private _pad = 0.007 * safezoneW;
        private _row = 0.037 * safezoneH;
        private _mk = {
            params ["_cls", "_pos", ["_txt", ""], ["_bg", []]];
            private _c = _d ctrlCreate [_cls, -1];
            _c ctrlSetPosition _pos;
            if (_txt != "") then { _c ctrlSetText _txt };
            if (_bg isNotEqualTo []) then { _c ctrlSetBackgroundColor _bg };
            _c ctrlCommit 0;
            _c
        };
        ["RscText", [_x0, _y0, _w, _h], "", [0.05, 0.07, 0.1, 0.95]] call _mk;
        private _prep = missionNamespace getVariable ["SX_ldPrep", false];
        (["RscText", [_x0 + _pad, _y0 + _pad * 0.4, _w - 2 * _pad, _row], ["Снаряжение отряда", "Подготовка отряда перед боем"] select _prep] call _mk) ctrlSetTextColor [0.75, 0.88, 1, 1];
        _d displayAddEventHandler ["Unload", { if !(missionNamespace getVariable ["SX_ldGoArsenal", false]) then { SX_ldPrep = false } }];
        private _hint = ["RscStructuredText", [_x0 + _pad, _y0 + _row + _pad, _w - 2 * _pad, 1.6 * _row], "", [0, 0, 0, 0.4]] call _mk;
        _hint ctrlSetStructuredText parseText "<t size='0.85'>Выберите бойца и нажмите «Арсенал». Полный арсенал: всё снаряжение всех модов. Серые строки меняет только командир группы.</t>";
        private _yL = _y0 + 2.6 * _row + 2 * _pad;
        private _hL = _h - (_yL - _y0) - _row - 2 * _pad;
        private _lb = ["RscListBox", [_x0 + _pad, _yL, _w - 2 * _pad, _hL]] call _mk;
        _lb ctrlSetFontHeight (0.027 * safezoneH);
        _lb ctrlAddEventHandler ["LBDblClick", { call SX_fnc_ldPick }];
        private _yB = _y0 + _h - _row - _pad;
        private _wB = (_w - 4 * _pad) / 3;
        (["RscButtonMenu", [_x0 + _pad, _yB, _wB, _row], "Арсенал"] call _mk) ctrlAddEventHandler ["ButtonClick", { call SX_fnc_ldPick }];
        (["RscButtonMenu", [_x0 + 2 * _pad + _wB, _yB, _wB, _row], "Моё снаряжение — бойцу"] call _mk) ctrlAddEventHandler ["ButtonClick", { call SX_fnc_ldCopy }];
        (["RscButtonMenu", [_x0 + 3 * _pad + 2 * _wB, _yB, _wB, _row], ["Закрыть", "К бою"] select _prep] call _mk) ctrlAddEventHandler ["ButtonClick", { (call SX_fnc_ldDisplay) closeDisplay 2 }];
        _d setVariable ["sx_list", _lb];
        call SX_fnc_ldFill;
    };

    // вкладка «Южный крест» командного меню
    SX_menuRows pushBack {
        if !(call SX_fnc_ldOn) exitWith { [] };
        if !(missionNamespace getVariable ["SX_setupDone", false]) exitWith { [] };
        if (missionNamespace getVariable ["SX_ldHere", false]) then {
            [["Снаряжение отряда", "sx_ld", "", "Полный арсенал для каждого бойца вашей группы: себя, ИИ и (для командира) других игроков."]]
        } else {
            [["Снаряжение отряда (у базы, КШМ или ящика)", "sx_ld", "", "Доступно у базы, у развёрнутой КШМ или у ящика-арсенала."]]
        }
    };
    SX_menuDo set ["sx_ld", {
        if (!isNil "NF_fnc_menuDisplay") then { (call NF_fnc_menuDisplay) closeDisplay 1 };
        [] spawn { uiSleep 0.1; call SX_fnc_ldOpen };
    }];

    // действие на игроке (заново после возрождения) и признак «у базы» для меню и условия действия
    if (!isNil "SX_ldLoop") then { terminate SX_ldLoop };
    SX_ldLoop = [] spawn {
        waitUntil { uiSleep 1; !isNull player && {missionNamespace getVariable ["SX_setupDone", false]} };
        if !(call SX_fnc_ldOn) exitWith {};
        // ведущему выбора перед боем открывается экран снаряжения (SX_LOADOUT_DIALOG): камера на бойце, переключение по отряду,
        // Арсенал для каждого. Пока экран открыт, ведущий неуязвим; выход только кнопкой «Начать».
        if (player == (missionNamespace getVariable ["SX_setupHost", objNull])) then {
            [] spawn {
                private _t = diag_tickTime + 120;
                waitUntil {
                    uiSleep 1;
                    diag_tickTime > _t || {
                        alive player && {isNull (uiNamespace getVariable ["SX_setupDisplay", displayNull])} && {!isNull findDisplay 46}
                        && {isNull objectParent player}
                        && {!(missionNamespace getVariable ["SX_pmc", false]) || {(units group player) findIf { _x getVariable ["SX_pid", ""] != "" } >= 0}}
                    }
                };
                uiSleep 3;                       // дать модулям доодеть бойцов
                if (!alive player) exitWith { [] remoteExecCall ["SX_fnc_holdRelease", 2] };   // экрана не будет — паузу не держим
                SX_ldPrep = true;
                SX_prepInArsenal = false;
                SX_prepUnit = player;
                player allowDamage false;
                if (missionNamespace getVariable ["SX_hold", false]) then {
                    hint parseText "<t size='1.1' color='#9fd7ff'>Игра на паузе</t><br/>Мир стоит, пока вы подбираете снаряжение отряду. Пауза снимется кнопкой «Начать».";
                };
                private _tEnd = diag_tickTime + 1800;
                private _miss = 0;
                while { (missionNamespace getVariable ["SX_ldPrep", false]) && {alive player} && {diag_tickTime < _tEnd} && {_miss < 5} } do {
                    // экран закрылся не кнопкой и не ради Арсенала (другое окно, сбой) — открыть снова; не выходит пять раз — не держим
                    if (isNull (uiNamespace getVariable ["SX_prepDisplay", displayNull]) && {!SX_prepInArsenal} && {!dialog}) then {
                        call SX_fnc_prepOpen;
                        if (isNull (uiNamespace getVariable ["SX_prepDisplay", displayNull])) then { _miss = _miss + 1 };
                    };
                    uiSleep 0.5;
                };
                SX_ldPrep = false;
                call SX_fnc_prepCamOff;
                if (alive player) then { player allowDamage true };
                // конец стартовой паузы (sx\hold.sqf): мир размораживается, время идёт, War Kit получает старт РЭБ и дронов
                [] remoteExecCall ["SX_fnc_holdRelease", 2];
                hint parseText "<t size='1.1' color='#ffd24a'>В бой</t><br/>Пауза снята. Снаряжение можно менять и дальше: меню «Южный крест» → «Снаряжение отряда» или колесо действий у базы.";
            };
        };
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            private _p = player;
            if (!isNull _p && {alive _p}) then {
                SX_ldHere = [_p] call SX_fnc_ldNear;
                if (isNil { _p getVariable "SX_ldAct" }) then {
                    _p setVariable ["SX_ldAct", _p addAction ["<t color='#9fd7ff'>Снаряжение отряда</t>", { [] spawn SX_fnc_ldOpen }, nil, 1.3, false, true, "",
                        "_this == _target && {isNull objectParent _this} && {missionNamespace getVariable ['SX_ldHere', false]}", 3]];
                };
            };
            uiSleep 3;
        };
    };
};
