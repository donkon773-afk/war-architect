// War Architect · мост ИИ-командующего (только сервер). Один контракт для сценария и модулей и два адаптера под него:
//   • a3mcp_war (Arma3 MCP «Генералы»): крючки A3W_missionOrder / A3W_missionSitrep / A3W_missionBuyCheck;
//   • blackfox_bridge (ACW BlackFox Bridge, BFBridge_x64.dll + relay.py): обёртка BF_fnc_command и запуск вне сценария ACW.
// Адаптер включается сам, если его аддон загружен; нет ни одного — модуль молча выключен (одна строка в RPT).
//
// Контракт (сценарий добавляет свои обработчики; первый, кто ответил, решает):
//   ["order",  { params ["_src", "_who", "_verb", "_args", "_grp"]; … }] call AW_fnc_bridgeAdd
//        _src "a3mcp" | "blackfox", _who — id генерала или сторона строкой, _verb — приказ, _args — HashMap, _grp — группа или grpNull.
//        Ответ ["ok" | "error", "текст"] — приказ обработан сценарием; nil — не мой, идёт дальше в ядро моста.
//        Вызов бывает из unscheduled: без sleep и waitUntil.
//   ["sitrep", { params ["_side"]; "текст" }] call AW_fnc_bridgeAdd      — часть сводки для стороны ("" — нечего сказать)
//   ["buy",    { params ["_who", "_class", "_n"]; "" }] call AW_fnc_bridgeAdd — "" можно купить, текст — причина отказа
// Что модуль делает сам:
//   • приказ группе без связи (модуль radio, уровень ниже "radioMin") теряется: ИИ получает отказ с причиной; при слабой
//     связи приказ проходит, но группа начинает выполнять его с задержкой;
//   • в сводку добавляются связь, РЭБ, дроны и погода — от тех модулей, которые подключены;
//   • на стартовой паузе (модуль hold) покупки закрыты.
// Чего адаптеры не могут: у BlackFox Bridge нет покупок (в нём создание войск выключено) и он командует только группами,
// локальными серверу (на выделенном сервере с HC — не всеми); сводка в него уходит одной строкой в поле events.

if (!isServer) exitWith {};
if (!isNil "AW_bridgeHooks") exitWith {};
AW_bridgeHooks = createHashMapFromArray [["order", []], ["sitrep", []], ["buy", []]];
AW_bridgeTexts = createHashMap;         // str сторона → готовая сводка (пересчёт раз в 30 с, отдаётся мгновенно)

AW_fnc_bridgeAdd = {
    params [["_kind", "", [""]], ["_code", {}, [{}]]];
    if !(_kind in AW_bridgeHooks) exitWith { false };
    (AW_bridgeHooks get _kind) pushBack _code;
    true
};

// [источник, кто, приказ, аргументы, группа] → ["ok"|"error", текст] или nil (не обработано)
AW_fnc_bridgeOrder = {
    params [["_src", "", [""]], ["_who", "", [""]], ["_verb", "", [""]], ["_args", createHashMap, [createHashMap]], ["_grp", grpNull, [grpNull]]];
    private _res = [];
    {
        private _r = [_src, _who, _verb, _args, _grp] call _x;
        if (!isNil "_r" && {_r isEqualType []} && {count _r == 2} && {(_r select 0) in ["ok", "error"]} && {(_r select 1) isEqualType ""}) exitWith { _res = _r };
    } forEach (AW_bridgeHooks get "order");
    if (_res isNotEqualTo []) exitWith { _res };
    // связь: потерянный приказ до группы не доходит
    if (!isNull _grp && {!isNil "AW_fnc_radioOrder"} && {!((toLower _verb) in ["buy", "say", "stance", "formation"])}) then {
        if (([_grp] call AW_fnc_radioOrder) == "lost") then {
            _res = ["error", format ["%1: нет связи (%2) — приказ не дошёл. Подведите группу к узлу связи или повторите позже.", groupId _grp, _grp getVariable ["AW_radioWhy", "далеко от узлов"]]];
            ["BRIDGE", format ["%1 %2: приказ %3 группе %4 потерян — нет связи", _src, _who, _verb, groupId _grp]] call AW_fnc_log;
        };
    };
    if (_res isNotEqualTo []) exitWith { _res };
    nil
};

// [кто, класс, количество] → "" или причина отказа
AW_fnc_bridgeBuyCheck = {
    params [["_who", "", [""]], ["_class", "", [""]], ["_n", 1, [0]]];
    if (missionNamespace getVariable ["AW_hold", false]) exitWith { "идёт стартовая пауза — покупки откроются, когда ведущий начнёт бой" };
    private _why = "";
    {
        private _r = [_who, _class, _n] call _x;
        if (!isNil "_r" && {_r isEqualType ""} && {_r != ""}) exitWith { _why = _r };
    } forEach (AW_bridgeHooks get "buy");
    _why
};

// [сторона] → сводка модулей и сценария одной строкой (части разделены парой символов \n — так её читает мост a3mcp)
AW_fnc_bridgeSitrep = {
    params [["_side", sideUnknown, [sideUnknown]]];
    AW_bridgeTexts getOrDefault [str _side, ""]
};

// scheduled: пересчитать сводку стороны
AW_fnc_bridgeBuild = {
    params ["_side"];
    private _parts = [];
    if (missionNamespace getVariable ["AW_hold", false]) then { _parts pushBack "ПАУЗА: идёт подбор снаряжения, бой ещё не начат." };
    if (!isNil "AW_fnc_radioText") then {
        private _t = [_side] call AW_fnc_radioText;
        if (_t != "") then { _parts pushBack ("СВЯЗЬ: " + _t) };
    };
    private _own = 0;
    private _foe = 0;
    if (!isNil "AW_fnc_ewList") then {
        { if ((_x select 1) isEqualTo _side) then { _own = _own + 1 } else { _foe = _foe + 1 } } forEach ([] call AW_fnc_ewList);
    };
    { if ((_x select 3) > 1) then { if ((_x select 0) isEqualTo _side) then { _own = _own + 1 } } } forEach (missionNamespace getVariable ["BFW_ewStations", []]);
    private _known = { (_x select 0) isEqualTo _side } count (missionNamespace getVariable ["BFW_ewKnown", []]);
    if (_own + _foe + _known > 0) then {
        _parts pushBack format ["РЭБ: своих станций %1%2. В зоне чужой станции дроны падают, связь слабеет.", _own, ["", format [", засечено станций противника %1", _known]] select (_known > 0)];
    };
    if (!isNil "AW_fnc_fpvCount") then {
        _parts pushBack format ["БПЛА: ударных дронов в воздухе %1 из %2.", [_side] call AW_fnc_fpvCount, AW_cfg get "fpvCap"];
    };
    private _wx = missionNamespace getVariable ["AW_wx", []];
    if (count _wx >= 2) then {
        private _next = missionNamespace getVariable ["AW_wxNext", []];
        _parts pushBack format ["ПОГОДА: %1%2.", _wx select 1, ["", format [", дальше %1", _next param [1, ""]]] select (count _next >= 2)];
    };
    {
        private _r = [_side] call _x;
        if (!isNil "_r" && {_r isEqualType ""} && {_r != ""}) then { _parts pushBack _r };
    } forEach (AW_bridgeHooks get "sitrep");
    private _text = _parts joinString "\n";
    if (count _text > 1700) then { _text = (_text select [0, 1699]) + "…" };
    AW_bridgeTexts set [str _side, _text];
    _text
};

private _hasA3w = isClass (configFile >> "CfgPatches" >> "a3mcp_war");
private _hasBf = isClass (configFile >> "CfgPatches" >> "blackfox_bridge");
AW_bridgeMode = ((["a3mcp"] select [0, parseNumber _hasA3w]) + (["blackfox"] select [0, parseNumber _hasBf])) joinString "+";
publicVariable "AW_bridgeMode";
if (AW_bridgeMode == "") exitWith { ["BRIDGE", "мост ИИ выключен: не загружены ни a3mcp_war, ни blackfox_bridge"] call AW_fnc_log };
["BRIDGE", format ["мост ИИ: %1", AW_bridgeMode]] call AW_fnc_log;

// ---------- адаптер a3mcp_war ----------
if (_hasA3w) then {
    // id генерала → его сторона
    AW_fnc_bridgeA3wSide = {
        params [["_gen", "", [""]]];
        private _rec = (missionNamespace getVariable ["A3W_gens", createHashMap]) getOrDefault [_gen, createHashMap];
        if (_rec isEqualType createHashMap) then { _rec getOrDefault ["side", sideUnknown] } else { sideUnknown }
    };
    [] spawn {
        // дать сценарию объявить свои крючки: наши встают перед ними, а не вместо них
        waitUntil { sleep 1; time > 15 };
        AW_bridgeA3wOrder = missionNamespace getVariable ["A3W_missionOrder", {}];
        AW_bridgeA3wSitrep = missionNamespace getVariable ["A3W_missionSitrep", { "" }];
        AW_bridgeA3wBuy = missionNamespace getVariable ["A3W_missionBuyCheck", { "" }];
        A3W_missionOrder = {
            params [["_gen", "", [""]], ["_verb", "", [""]], ["_h", createHashMap, [createHashMap]], ["_grp", grpNull, [grpNull]]];
            private _r = ["a3mcp", _gen, _verb, _h, _grp] call AW_fnc_bridgeOrder;
            if (!isNil "_r") exitWith { _r };
            _this call AW_bridgeA3wOrder
        };
        A3W_missionSitrep = {
            params [["_gen", "", [""]]];
            private _own = _this call AW_bridgeA3wSitrep;
            if (isNil "_own" || {!(_own isEqualType "")}) then { _own = "" };
            private _mine = [[_gen] call AW_fnc_bridgeA3wSide] call AW_fnc_bridgeSitrep;
            ([_own, _mine] select { _x != "" }) joinString "\n"
        };
        A3W_missionBuyCheck = {
            params [["_gen", "", [""]], ["_class", "", [""]], ["_n", 1, [0]]];
            private _why = [_gen, _class, _n] call AW_fnc_bridgeBuyCheck;
            if (_why != "") exitWith { _why };
            private _r = _this call AW_bridgeA3wBuy;
            if (isNil "_r" || {!(_r isEqualType "")}) then { _r = "" };
            _r
        };
        ["BRIDGE", "a3mcp_war: крючки приказа, сводки и покупки установлены (сводка видна ИИ при mission_sitrep в настройках партии)"] call AW_fnc_log;
    };
};

// ---------- адаптер blackfox_bridge ----------
if (_hasBf) then {
    [] spawn {
        waitUntil { sleep 2; time > 30 };
        if (isNil "BF_fnc_command") exitWith { ["BRIDGE", "blackfox_bridge: аддон загружен, но его функции не объявлены — адаптер выключен"] call AW_fnc_log };
        // Аддон написан под сценарий ACW и ждёт его переменные. В другом сценарии (ACW_ready не объявлена вовсе) даём их сами.
        if (isNil "ACW_ready") then {
            if (isNil "SIDE_ENEMY") then {
                private _ai = AW_cfg get "bridgeAiSide";
                if !(_ai in [west, east, resistance]) then { _ai = (AW_cfg get "sides") param [1, east] };
                SIDE_ENEMY = _ai;
            };
            if ((AW_cfg get "bridgeBfSitrep") && {isNil "ACW_war"}) then {
                // поля, которые читает аддон; в "strength" уходит наша сводка
                ACW_war = createHashMapFromArray [["sectors", []], ["hq", [0]], ["supportUntil", 0], ["strength", ""], ["control", []]];
                AW_bridgeBfStub = true;
            };
            ACW_ready = true;
            ["BRIDGE", format ["blackfox_bridge: сценарий не ACW — мост запущен модулем, ИИ командует стороной %1", SIDE_ENEMY]] call AW_fnc_log;
        };
        AW_bridgeBfCommand = BF_fnc_command;
        BF_fnc_command = {
            params ["_command"];
            private _pass = true;
            private _ok = false;
            if (_command isEqualType [] && {count _command == 4}) then {
                _command params ["", "_action", "_gid", "_arg"];
                if (_action isEqualType "" && {_gid isEqualType ""} && {_action in ["move", "waypoint", "patrol", "hold", "attack", "stance", "formation"]}) then {
                    private _g = (missionNamespace getVariable ["BF_groups", createHashMap]) getOrDefault [_gid, grpNull];
                    private _r = ["blackfox", str (missionNamespace getVariable ["SIDE_ENEMY", sideUnknown]), _action, createHashMapFromArray [["g", _gid], ["to", _arg]], _g] call AW_fnc_bridgeOrder;
                    if (!isNil "_r") then { _pass = false; _ok = (_r select 0) == "ok" };
                };
            };
            if (_pass) exitWith { _this call AW_bridgeBfCommand };
            _ok
        };
        ["BRIDGE", "blackfox_bridge: приказы группам идут через контракт модуля"] call AW_fnc_log;
    };
};

// сводки сторон — раз в 30 с
AW_bridgeLoop = [] spawn {
    waitUntil { sleep 2; time > 20 };
    while { true } do {
        { [_x] call AW_fnc_bridgeBuild; sleep 0.05 } forEach (AW_cfg get "sides");
        if (missionNamespace getVariable ["AW_bridgeBfStub", false]) then {
            private _t = [missionNamespace getVariable ["SIDE_ENEMY", sideUnknown]] call AW_fnc_bridgeSitrep;
            // в этот мост сводка идёт одной строкой: пары символов \n заменяем на «; »
            ACW_war set ["strength", (_t regexReplace ["\\n", "; "]) select [0, 600]];
        };
        sleep 30;
    };
};
