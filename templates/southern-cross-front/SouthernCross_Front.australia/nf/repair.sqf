// Полевой ремонт техники: игрок с ремкомплектом или инженер; боец-инженер — по приказу голосом, по рации или из меню.
// Инженер восстанавливает машину полностью, ремкомплект без навыка — до 30 % повреждения (ездить и стрелять можно).
NF_repair_words = ["почини", "чини", "ремонт", "отремонтир", "ремонтир", "подлатай", "залатай"];

NF_fnc_repairEngineer = {
    params ["_u"];
    _u getUnitTrait "Engineer" || {(_u getVariable ["ACE_isEngineer", 0]) in [true, 1, 2]}
};
NF_fnc_repairCan = {
    params ["_u"];
    !isNull _u && {alive _u} && {(lifeState _u) != "INCAPACITATED"} && {!(_u getVariable ["ACE_isUnconscious", false])}
        && {[_u] call NF_fnc_repairEngineer || {"ToolKit" in items _u}}
};
NF_fnc_repairDamage = {
    params ["_v"];
    private _m = damage _v;
    { if (_x > _m) then { _m = _x } } forEach ((getAllHitPointsDamage _v) param [2, []]);
    _m
};
NF_fnc_repairVeh = {
    params ["_v"];
    !isNull _v && {alive _v} && {_v isKindOf "LandVehicle" || {_v isKindOf "Air"} || {_v isKindOf "Ship"}}
        && {abs (speed _v) < 3} && {([_v] call NF_fnc_repairDamage) > 0.05}
};
NF_fnc_repairFind = {
    params ["_from", "_r"];
    ((nearestObjects [_from, ["LandVehicle", "Air", "Ship"], _r]) select { [_x] call NF_fnc_repairVeh }) param [0, objNull]
};
NF_fnc_repairBusy = {
    params ["_v"];
    private _by = _v getVariable ["NF_repairBy", objNull];
    !isNull _by && {alive _by}
};
NF_fnc_repairTime = {
    params ["_v"];
    (10 + 2 * ({ _x > 0.05 } count ((getAllHitPointsDamage _v) param [2, []]))) min 45
};
// выполняется там, где машина локальна
NF_fnc_repairApply = {
    params ["_v", ["_floor", 0]];
    if (isNull _v || {!alive _v}) exitWith {};
    if (!local _v) exitWith { [_v, _floor] remoteExecCall ["NF_fnc_repairApply", _v] };
    if (_floor <= 0) exitWith { _v setDamage 0 };
    private _vals = +((getAllHitPointsDamage _v) param [2, []]);
    if (damage _v > _floor) then { _v setDamage _floor };
    { _v setHitIndex [_forEachIndex, _x min _floor] } forEach _vals;
};

// ---------- сам игрок ----------
NF_fnc_repairShow = {
    private _v = cursorObject;
    player distance _v < 12 && {[_v] call NF_fnc_repairVeh} && {[player] call NF_fnc_repairCan}
};
NF_fnc_repairSelf = {
    private _v = cursorObject;
    if !([_v] call NF_fnc_repairVeh && {player distance _v < 12}) then { _v = [player, 8] call NF_fnc_repairFind };
    if (isNull _v || {!([player] call NF_fnc_repairCan)}) exitWith { systemChat "Ремонт: нужна повреждённая стоящая машина рядом и ремкомплект." };
    if ([_v] call NF_fnc_repairBusy) exitWith { systemChat "Ремонт: эту машину уже чинят." };
    private _floor = [0.3, 0] select ([player] call NF_fnc_repairEngineer);
    if (([_v] call NF_fnc_repairDamage) <= _floor) exitWith { systemChat "Ремонт: без инженера лучше уже не сделать." };
    _v setVariable ["NF_repairBy", player, true];
    player playMoveNow "Acts_carFixingWheel";
    [[_v] call NF_fnc_repairTime, [_v, _floor, player], {
        (_this select 0) params ["_v", "_floor", "_pl"];
        [_v, _floor] call NF_fnc_repairApply;
        _v setVariable ["NF_repairBy", objNull, true];
        _pl switchMove "";
        systemChat (["Ремонт закончен: машина на ходу. Полностью восстановит только инженер.", "Ремонт закончен: машина исправна."] select (_floor <= 0));
    }, {
        (_this select 0) params ["_v", "", "_pl"];
        _v setVariable ["NF_repairBy", objNull, true];
        _pl switchMove "";
        systemChat "Ремонт прерван.";
    }, "Ремонт техники…", {
        (_this select 0) params ["_v", "", "_pl"];
        alive _v && {alive _pl} && {_pl distance _v < 14} && {abs (speed _v) < 3}
    }] call ace_common_fnc_progressBar;
};

// ---------- боец: сервер ведёт ремонт, команды уходят текущему владельцу ----------
NF_fnc_repairSay = {
    params ["_u", "_text"];
    [_u, _text] remoteExec ["groupChat", group _u];
};
NF_fnc_repairNpc = {
    params ["_u", "_v"];
    if (!isServer) exitWith {};
    _v setVariable ["NF_repairBy", _u, true];
    [_u, _v] spawn {
        params ["_u", "_v"];
        if ((_u getVariable ["NF_ob", ""]) != "") then { [_u] call NF_fnc_obFree; sleep 1 };
        if (!isNull objectParent _u) then { [_u, "unassignVehicle", []] call NF_fnc_netCall; [[_u], "orderGetIn", false] call NF_fnc_netCall; [_u, "moveOut", []] call NF_fnc_netCall; sleep 1 };
        private _near = (((sizeOf typeOf _v) / 2) max 3) + 2.5;
        [_u, "enableAI", "MOVE"] call NF_fnc_netCall;
        [_u, "enableAI", "PATH"] call NF_fnc_netCall;
        [_u, "setUnitPos", "UP"] call NF_fnc_netCall;
        [_u, "forceSpeed", -1] call NF_fnc_netCall;
        private _end = time + 45;
        private _next = 0;
        while { alive _u && {alive _v} && {_u distance2D _v > _near} && {time < _end} } do {
            if (time >= _next) then { [_u, "doMove", (_v getPos [_near - 2, _v getDir _u])] call NF_fnc_netCall; _next = time + 6 };
            sleep 0.5;
        };
        if (!([_u] call NF_fnc_repairCan) || {!alive _v} || {_u distance2D _v > _near + 6}) exitWith {
            _v setVariable ["NF_repairBy", objNull, true];
            [_u, "setUnitPos", "AUTO"] call NF_fnc_netCall;
            if (alive _u) then { [_u, "doFollow", (leader _u)] call NF_fnc_netCall; [_u, "Не могу подобраться к машине."] call NF_fnc_repairSay };
        };
        [_u, "doStop", []] call NF_fnc_netCall;
        [_u, "disableAI", "PATH"] call NF_fnc_netCall;
        [_u, "setDir", (_u getDir _v)] call NF_fnc_netCall;
        [_u, "playMoveNow", "Acts_carFixingWheel"] call NF_fnc_netCall;
        [_u, format ["Чиню: %1.", getText (configOf _v >> "displayName")]] call NF_fnc_repairSay;
        private _done = time + ([_v] call NF_fnc_repairTime);
        while { time < _done && {[_u] call NF_fnc_repairCan} && {alive _v} && {abs (speed _v) < 3} } do { sleep 0.5 };
        private _ok = time >= _done;
        _v setVariable ["NF_repairBy", objNull, true];
        if (!alive _u) exitWith {};
        [_u, "switchMove", ""] call NF_fnc_netCall;
        [_u, "enableAI", "PATH"] call NF_fnc_netCall;
        [_u, "setUnitPos", "AUTO"] call NF_fnc_netCall;
        [_u, "doFollow", (leader _u)] call NF_fnc_netCall;
        if (_ok) then {
            private _floor = [0.3, 0] select ([_u] call NF_fnc_repairEngineer);
            [_v, _floor] call NF_fnc_repairApply;
            [_u, "Готово, машина на ходу."] call NF_fnc_repairSay;
        } else { [_u, "Ремонт прерван."] call NF_fnc_repairSay };
    };
};

// ---------- сервер: кому и что чинить ----------
NF_fnc_repairOrder = {
    params ["_pl", "_u", ["_v", objNull]];
    if ((group _u) isNotEqualTo (group _pl) || {isPlayer _u} || {!([_u] call NF_fnc_repairCan)}) exitWith { false };
    if !([_v] call NF_fnc_repairVeh) then { _v = [_u, 40] call NF_fnc_repairFind };
    if (isNull _v) then { _v = [_pl, 25] call NF_fnc_repairFind };
    if (isNull _v) exitWith { [_u, "Не вижу рядом стоящей повреждённой машины."] call NF_fnc_repairSay; false };
    if ([_v] call NF_fnc_repairBusy) exitWith { false };
    [_u, _v] call NF_fnc_repairNpc;
    true
};
// из меню игрока: ближайший боец, который умеет чинить, инженеры первыми
NF_fnc_repairOrderVeh = {
    if (!isServer) exitWith {};
    params [["_pl", objNull, [objNull]], ["_v", objNull, [objNull]]];
    if !([_pl] call NF_fnc_rpOwn && {[_v] call NF_fnc_repairVeh}) exitWith {};
    private _l = ((units group _pl) select { !isPlayer _x && {[_x] call NF_fnc_repairCan} && {_x distance _v < 80} })
        apply { [[1, 0] select ([_x] call NF_fnc_repairEngineer), _x distance _v, _x] };
    if (_l isEqualTo []) exitWith { "Рядом нет бойца, который может чинить." remoteExec ["systemChat", _pl] };
    _l sort true;
    [_pl, (_l select 0) select 2, _v] call NF_fnc_repairOrder;
};
NF_fnc_repairAsked = {
    private _w = (_this call NF_fnc_talkWords) apply { toString _x };
    private _i = _w findIf { private _word = _x; (NF_repair_words findIf { (_word find _x) == 0 }) >= 0 };
    _i >= 0 && {!(_i > 0 && {(_w select (_i - 1)) == "не"})}
};

if (isServer) then {
    if (isNil "NF_repairOrigAsk") then { NF_repairOrigAsk = NF_fnc_talkAsk };
    NF_fnc_talkAsk = {
        params [["_pl", objNull, [objNull]], ["_u", objNull, [objNull]], ["_text", "", [""]]];
        if (!isNull _pl && {!isNull _u} && {[_pl] call NF_fnc_rpOwn} && {_text call NF_fnc_repairAsked}
            && {_pl distance _u <= (NF_talk_cfg get "distClose")}) then { [_pl, _u] call NF_fnc_repairOrder };
        _this call NF_repairOrigAsk
    };
    if (isNil "NF_repairOrigSqd") then { NF_repairOrigSqd = NF_fnc_sqdAsk };
    NF_fnc_sqdAsk = {
        params ["_pl", "_text", "_ai"];
        if (_text call NF_fnc_repairAsked) then {
            private _l = (_ai select { [_x] call NF_fnc_repairCan }) apply { [[1, 0] select ([_x] call NF_fnc_repairEngineer), _pl distance _x, _x] };
            if (_l isNotEqualTo []) then { _l sort true; [_pl, (_l select 0) select 2] call NF_fnc_repairOrder };
        };
        _this call NF_repairOrigSqd
    };
    if (isNil "NF_repairOrigFacts") then { NF_repairOrigFacts = NF_fnc_talkFacts };
    NF_fnc_talkFacts = {
        private _res = _this call NF_repairOrigFacts;
        params ["_u", "_pl"];
        if ((group _u) isEqualTo (group _pl)) then {
            (_res select 0) pushBack (if ([_u] call NF_fnc_repairCan) then {
                "Ты можешь чинить технику своим инструментом, запасные колёса для этого не нужны. Если командир велит чинить, игра сама выполняет ремонт: подтверди коротко и не задавай вопросов о запчастях."
            } else { "Чинить технику тебе нечем: нет ни навыка инженера, ни ремкомплекта." });
        };
        _res
    };
};

if (hasInterface) then {
    if (!isNil "NF_repairLoop") then { terminate NF_repairLoop };
    NF_repairLoop = [] spawn {
        while {NF_winner == ""} do {
            private _p = player;
            if (!isNull _p && {alive _p} && {(_p getVariable ["NF_repairActs", []]) isEqualTo []}) then {
                private _a = _p addAction ["<t color='#7FD4FF'>Починить технику</t>", { [] call NF_fnc_repairSelf }, nil, 5.5, true, true, "",
                    "_this == _target && {isNull objectParent _this} && {[] call NF_fnc_repairShow}"];
                private _b = _p addAction ["<t color='#7FD4FF'>Инженер: почини эту машину</t>", { [player, cursorObject] remoteExec ["NF_fnc_repairOrderVeh", 2] }, nil, 5.4, true, true, "",
                    "_this == _target && {isNull objectParent _this} && {_this distance cursorObject < 15} && {[cursorObject] call NF_fnc_repairVeh}"];
                _p setVariable ["NF_repairActs", [_a, _b]];
            };
            sleep 5;
        };
    };
};
