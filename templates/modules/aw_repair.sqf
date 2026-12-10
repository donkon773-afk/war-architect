// War Architect · полевой ремонт техники. Обобщение nf\repair.sqf (Напф, «Фронт») без голосовых приказов и рации.
// Игрок с ремкомплектом (ToolKit) или навыком инженера чинит стоящую повреждённую машину действием «Починить технику».
// Инженер восстанавливает полностью, ремкомплект без навыка — до AW_cfg "repairKitFloor" (0,3: ездить и стрелять можно).
// Действие «Инженер: почини эту машину» отправляет ближайшего бойца своей группы, который умеет чинить.
// ACE не обязателен: с ним — его полоса хода, без него — ремонт идёт по времени, отойти от машины значит прервать.
// Ремонт применяется там, где машина локальна (сервер, HC или клиент), команды бойцу — у его владельца.

AW_fnc_repairEngineer = {
    params ["_u"];
    _u getUnitTrait "Engineer" || {(_u getVariable ["ACE_isEngineer", 0]) in [true, 1, 2]}
};
AW_fnc_repairCan = {
    params ["_u"];
    !isNull _u && {alive _u} && {(lifeState _u) != "INCAPACITATED"} && {!(_u getVariable ["ACE_isUnconscious", false])}
        && {[_u] call AW_fnc_repairEngineer || {"ToolKit" in (items _u)}}
};
// [машина] → наибольшее повреждение среди узлов и общего
AW_fnc_repairDamage = {
    params ["_v"];
    private _m = damage _v;
    { if (_x > _m) then { _m = _x } } forEach ((getAllHitPointsDamage _v) param [2, []]);
    _m
};
AW_fnc_repairVeh = {
    params ["_v"];
    !isNull _v && {alive _v} && {_v isKindOf "LandVehicle" || {_v isKindOf "Air"} || {_v isKindOf "Ship"}}
        && {abs (speed _v) < 3} && {([_v] call AW_fnc_repairDamage) > 0.05}
};
AW_fnc_repairFind = {
    params ["_from", "_r"];
    ((nearestObjects [_from, ["LandVehicle", "Air", "Ship"], _r]) select { [_x] call AW_fnc_repairVeh }) param [0, objNull]
};
AW_fnc_repairBusy = {
    params ["_v"];
    private _by = _v getVariable ["AW_repairBy", objNull];
    !isNull _by && {alive _by}
};
AW_fnc_repairTime = {
    params ["_v"];
    (10 + 2 * ({ _x > 0.05 } count ((getAllHitPointsDamage _v) param [2, []]))) min 45
};
// [машина, до какого повреждения] — выполняется там, где машина локальна
AW_fnc_repairApply = {
    params [["_v", objNull, [objNull]], ["_floor", 0, [0]]];
    if (isNull _v || {!alive _v}) exitWith {};
    if (!local _v) exitWith { if (!isRemoteExecuted || {isServer}) then { [_v, _floor] remoteExecCall ["AW_fnc_repairApply", _v] } };
    if (_floor <= 0) exitWith { _v setDamage 0 };
    private _vals = +((getAllHitPointsDamage _v) param [2, []]);
    if (damage _v > _floor) then { _v setDamage _floor };
    { _v setHitIndex [_forEachIndex, _x min _floor] } forEach _vals;
};
// у владельца бойца: [боец, команда, аргумент]
AW_fnc_repairDo = {
    params [["_u", objNull, [objNull]], ["_cmd", "", [""]], ["_arg", [], [[], "", objNull]]];
    if (isNull _u || {!local _u}) exitWith {};
    switch (_cmd) do {
        case "out":    { unassignVehicle _u; moveOut _u };
        case "go":     { _u enableAI "MOVE"; _u enableAI "PATH"; _u setUnitPos "UP"; _u forceSpeed -1; _u doMove _arg };
        case "work":   { _u disableAI "PATH"; _u setDir (_u getDir _arg); _u playMoveNow "Acts_carFixingWheel" };
        case "free":   { _u switchMove ""; _u enableAI "PATH"; _u setUnitPos "AUTO"; _u doFollow (leader _u) };
    };
};

// ---------- игрок ----------
AW_fnc_repairShow = {
    private _v = cursorObject;
    player distance _v < 12 && {[_v] call AW_fnc_repairVeh} && {[player] call AW_fnc_repairCan}
};
AW_fnc_repairSelf = {
    private _v = cursorObject;
    if !([_v] call AW_fnc_repairVeh && {player distance _v < 12}) then { _v = [player, 8] call AW_fnc_repairFind };
    if (isNull _v || {!([player] call AW_fnc_repairCan)}) exitWith { systemChat "Ремонт: нужна повреждённая стоящая машина рядом и ремкомплект." };
    if ([_v] call AW_fnc_repairBusy) exitWith { systemChat "Ремонт: эту машину уже чинят." };
    private _floor = [AW_cfg get "repairKitFloor", 0] select ([player] call AW_fnc_repairEngineer);
    if (([_v] call AW_fnc_repairDamage) <= _floor) exitWith { systemChat "Ремонт: без инженера лучше уже не сделать." };
    _v setVariable ["AW_repairBy", player, true];
    player playMoveNow "Acts_carFixingWheel";
    private _done = {
        params ["_v", "_floor", "_ok"];
        _v setVariable ["AW_repairBy", objNull, true];
        player switchMove "";
        if (_ok) then {
            [_v, _floor] call AW_fnc_repairApply;
            systemChat (["Ремонт закончен: машина на ходу. Полностью восстановит только инженер.", "Ремонт закончен: машина исправна."] select (_floor <= 0));
        } else { systemChat "Ремонт прерван." };
    };
    private _fine = { params ["_v"]; alive _v && {alive player} && {player distance _v < 14} && {abs (speed _v) < 3} };
    if (!isNil "ace_common_fnc_progressBar") exitWith {
        [[_v] call AW_fnc_repairTime, [_v, _floor, _done, _fine],
            { (_this select 0) params ["_v", "_floor", "_done"]; [_v, _floor, true] call _done },
            { (_this select 0) params ["_v", "_floor", "_done"]; [_v, _floor, false] call _done },
            "Ремонт техники…",
            { (_this select 0) params ["_v", "", "", "_fine"]; [_v] call _fine }] call ace_common_fnc_progressBar;
    };
    [_v, _floor, _done, _fine] spawn {
        params ["_v", "_floor", "_done", "_fine"];
        private _total = [_v] call AW_fnc_repairTime;
        private _end = time + _total;
        while { time < _end && {[_v] call _fine} } do {
            hintSilent format ["Ремонт техники… %1 %2", round (100 * (1 - (_end - time) / _total)), "%"];
            sleep 0.5;
        };
        hintSilent "";
        [_v, _floor, time >= _end] call _done;
    };
};

// ---------- сервер: боец чинит по просьбе игрока ----------
AW_fnc_repairNpc = {
    params ["_u", "_v"];
    if (!isServer) exitWith {};
    _v setVariable ["AW_repairBy", _u, true];
    [_u, _v] spawn {
        params ["_u", "_v"];
        private _say = { params ["_text"]; [_u, _text] remoteExecCall ["groupChat", (units group _u) select { isPlayer _x }] };
        if (!isNull objectParent _u) then { [_u, "out"] remoteExecCall ["AW_fnc_repairDo", _u]; sleep 1.5 };
        private _near = (((sizeOf typeOf _v) / 2) max 3) + 2.5;
        private _end = time + 45;
        private _next = 0;
        while { alive _u && {alive _v} && {_u distance2D _v > _near} && {time < _end} } do {
            if (time >= _next) then { [_u, "go", _v getPos [_near - 2, _v getDir _u]] remoteExecCall ["AW_fnc_repairDo", _u]; _next = time + 6 };
            sleep 0.5;
        };
        if (!([_u] call AW_fnc_repairCan) || {!alive _v} || {_u distance2D _v > _near + 6}) exitWith {
            _v setVariable ["AW_repairBy", objNull, true];
            if (alive _u) then { [_u, "free"] remoteExecCall ["AW_fnc_repairDo", _u]; ["Не могу подобраться к машине."] call _say };
        };
        [_u, "work", _v] remoteExecCall ["AW_fnc_repairDo", _u];
        [format ["Чиню: %1.", getText (configOf _v >> "displayName")]] call _say;
        private _done = time + ([_v] call AW_fnc_repairTime);
        while { time < _done && {[_u] call AW_fnc_repairCan} && {alive _v} && {abs (speed _v) < 3} } do { sleep 0.5 };
        private _ok = time >= _done;
        _v setVariable ["AW_repairBy", objNull, true];
        if (!alive _u) exitWith {};
        [_u, "free"] remoteExecCall ["AW_fnc_repairDo", _u];
        if (_ok) then {
            [_v, [AW_cfg get "repairKitFloor", 0] select ([_u] call AW_fnc_repairEngineer)] call AW_fnc_repairApply;
            ["Готово, машина на ходу."] call _say;
        } else { ["Ремонт прерван."] call _say };
    };
};
// из действия игрока: ближайший боец его группы, который умеет чинить; инженеры первыми
AW_fnc_repairOrder = {
    params [["_pl", objNull, [objNull]], ["_v", objNull, [objNull]]];
    if (!isServer || {isNull _pl}) exitWith {};
    if (isRemoteExecuted && {remoteExecutedOwner != owner _pl}) exitWith {};
    if !([_v] call AW_fnc_repairVeh) exitWith {};
    if ([_v] call AW_fnc_repairBusy) exitWith { "Ремонт: эту машину уже чинят." remoteExecCall ["systemChat", _pl] };
    private _l = ((units group _pl) select { !isPlayer _x && {[_x] call AW_fnc_repairCan} && {_x distance _v < 80} })
        apply { [[1, 0] select ([_x] call AW_fnc_repairEngineer), _x distance _v, _x] };
    if (_l isEqualTo []) exitWith { "Рядом нет бойца, который может чинить (нужен инженер или ремкомплект)." remoteExecCall ["systemChat", _pl] };
    _l sort true;
    [(_l select 0) select 2, _v] call AW_fnc_repairNpc;
};

if (!hasInterface) exitWith {};
if (!isNil "AW_repairLoop") exitWith {};
// действия висят на теле игрока; после возрождения тело новое — раз в 5 с проверяем и вешаем заново
AW_repairLoop = [] spawn {
    while { true } do {
        private _p = player;
        if (!isNull _p && {alive _p} && {(_p getVariable ["AW_repairActs", []]) isEqualTo []}) then {
            private _a = _p addAction ["<t color='#7FD4FF'>Починить технику</t>", { [] call AW_fnc_repairSelf }, nil, 5.5, true, true, "",
                "_this == _target && {isNull objectParent _this} && {[] call AW_fnc_repairShow}"];
            private _b = _p addAction ["<t color='#7FD4FF'>Инженер: почини эту машину</t>", { [player, cursorObject] remoteExecCall ["AW_fnc_repairOrder", 2] }, nil, 5.4, true, true, "",
                "_this == _target && {isNull objectParent _this} && {_this distance cursorObject < 15} && {[cursorObject] call AW_fnc_repairVeh} && {(units group _this) findIf { !isPlayer _x } >= 0}"];
            _p setVariable ["AW_repairActs", [_a, _b]];
        };
        sleep 5;
    };
};
