// Общие функции миссии. Грузится на сервере и на клиенте после config.sqf и world.sqf.
// Контракт описан в документации миссии.

// ["TAG", "текст"] → строка RPT «NAPF|TAG|текст»
NF_fnc_log = {
    params [["_tag", "LOG", [""]], ["_text", "", [""]]];
    diag_log text format ["NAPF|%1|%2", _tag, _text];
};

// РОЛИ И СТОРОНЫ. Строки "WEST" / "EAST" / "GUER" в движке — это роли лагерей, а не стороны Arma:
//   "WEST" — лагерь игроков, "EAST" — их противник, "GUER" — третья сила (ячейки).
// Настоящие стороны лежат в SX_sideW / SX_sideE / SX_sideG. По умолчанию west / east / resistance; стартовый выбор
// (sx\setup.sqf) меняет их по выбору командира, например игроки за east, противник — resistance, третья сила — west.
// В коде модулей не пишите west / east / resistance напрямую: только SX_sideW / SX_sideE / SX_sideG или NF_fnc_sideObj.
if (isNil "SX_sideW") then { SX_sideW = west };            // sx-sides: skip
if (isNil "SX_sideE") then { SX_sideE = east };            // sx-sides: skip
if (isNil "SX_sideG") then { SX_sideG = resistance };      // sx-sides: skip

// side / объект / группа → "WEST" | "EAST" | "GUER" | "CIV" (роль лагеря)
NF_fnc_sideStr = {
    private _s = _this;
    if (_s isEqualType objNull) then {                        // без группы (пустая машина, станок) — сторона самого объекта
        private _g = group _s;
        _s = if (isNull _g) then { side _s } else { side _g };
    };
    if (_s isEqualType grpNull) then { _s = side _s };
    if (_s isEqualType "") exitWith { _s };
    if (_s isEqualTo SX_sideW) exitWith { "WEST" };
    if (_s isEqualTo SX_sideE) exitWith { "EAST" };
    if (_s isEqualTo SX_sideG) exitWith { "GUER" };
    "CIV"
};

// роль лагеря → сторона Arma
NF_fnc_sideObj = {
    switch (toUpper _this) do {
        case "WEST": { SX_sideW };
        case "EAST": { SX_sideE };
        case "GUER": { SX_sideG };
        default { civilian };
    }
};

// "WEST" → "EAST", "EAST" → "WEST", прочее → "" (нейтральные в конфликте не участвуют)
NF_fnc_enemyOf = {
    switch (toUpper _this) do {
        case "WEST": { "EAST" };
        case "EAST": { "WEST" };
        default { "" };
    }
};

NF_fnc_warOn = { (missionNamespace getVariable ["A3W_running", false]) && {!isNil "A3W_gens"} };

// "WEST" → id генералов стороны (пусто, пока война не запущена)
NF_fnc_gensOf = {
    private _s = _this;
    if !(call NF_fnc_warOn) exitWith { [] };
    (missionNamespace getVariable ["A3W_genIds", []]) select { ((A3W_gens getOrDefault [_x, createHashMap]) getOrDefault ["sideStr", ""]) == _s }
};

// [сторона, текст] → событие в сводки всех генералов стороны
NF_fnc_eventSide = {
    params ["_side", "_text"];
    private _g = _side call NF_fnc_gensOf;
    if (_g isNotEqualTo [] && {!isNil "A3W_fnc_event"}) then { [_g, _text] call A3W_fnc_event };
};

// уведомление игрокам: [заголовок, текст]
NF_fnc_clientNotify = {
    params [["_title", ""], ["_text", ""]];
    if (!hasInterface) exitWith {};
    hint parseText format ["<t size='1.15' color='#ffd24a'>%1</t><br/>%2", _title, _text];
    systemChat format ["%1: %2", _title, _text];
};
NF_fnc_notify = {
    params [["_title", ""], ["_text", ""]];
    [_title, _text] remoteExec ["NF_fnc_clientNotify", 0];
    ["NOTIFY", format ["%1 — %2", _title, _text]] call NF_fnc_log;
};

// окно открыто — колёсико не листает меню действий под ним; окон может быть несколько
NF_fnc_uiWheel = {
    params ["_d", ["_key", ""]];
    if (isNull _d || {!hasInterface}) exitWith {};
    private _open = (uiNamespace getVariable ["NF_uiOpen", []]) select { !isNull _x };
    _open pushBackUnique _d;
    uiNamespace setVariable ["NF_uiOpen", _open];
    { inGameUISetEventHandler [_x, "true"] } forEach ["PrevAction", "NextAction", "Action"];
    _d displayAddEventHandler ["Unload", {
        params ["_c"];
        private _left = (uiNamespace getVariable ["NF_uiOpen", []]) select { !isNull _x && {_x isNotEqualTo _c} };
        uiNamespace setVariable ["NF_uiOpen", _left];
        if (_left isEqualTo []) then {
            // через кадр: последний оборот колёсика из окна не должен достаться меню действий
            [] spawn { uiSleep 0.15; if ((uiNamespace getVariable ["NF_uiOpen", []]) isEqualTo []) then { { inGameUISetEventHandler [_x, ""] } forEach ["PrevAction", "NextAction", "Action"] } };
        };
    }];
};

// [±очки, причина] → репутация группы: видна в строке состояния и в меню. Только сервер
NF_fnc_repAdd = {
    params [["_d", 0, [0]], ["_why", "", [""]]];
    if (!isServer || {_d == 0}) exitWith {};
    private _old = missionNamespace getVariable ["NF_rep", 0];
    NF_rep = ((round (_old + _d)) max -50) min 100;
    publicVariable "NF_rep";
    if (NF_rep != _old) then {
        ["Репутация", format ["%1%2 → %3 (%4)%5", ["", "+"] select (_d > 0), round _d, NF_rep, NF_rep call NF_fnc_repName, if (_why == "") then { "" } else { ". " + _why }]] call NF_fnc_notify;
    };
};
// репутация → звание
NF_fnc_repName = {
    private _i = [0, 10, 25, 45, 70] findIf { _this < _x };
    ["дурная слава", "новички на фронте", "надёжные", "профессионалы", "элита", "легенда"] select ([_i, 5] select (_i < 0))
};

// позиция → [имя ближайшего города, расстояние, [x,y]]
NF_fnc_nearestTown = {
    private _p = _this;
    private _best = ["", 1e9, [0, 0]];
    {
        private _d = (_x select 1) distance2D _p;
        if (_d < (_best select 1)) then { _best = [_x select 0, _d, +(_x select 1)] };
    } forEach NF_towns;
    _best
};

// позиция → расстояние и направление от ближайшего города из NF_towns
NF_fnc_placeName = {
    private _p = _this;
    (_p call NF_fnc_nearestTown) params ["_name", "_d", "_tp"];
    if (_d < 300) exitWith { format ["у %1", _name] };
    private _dir = _tp getDir _p;
    private _rose = ["С", "СВ", "В", "ЮВ", "Ю", "ЮЗ", "З", "СЗ"] select ((round (_dir / 45)) mod 8);
    format ["%1 км %2 от %3", (round (_d / 100)) / 10, _rose, _name]
};

// [["cls1","cls2"]] → первый существующий класс CfgVehicles или ""
NF_fnc_firstClass = {
    params [["_list", [], [[]]]];
    private _i = _list findIf { !isNil "_x" && {_x isEqualType ""} && {_x != ""} && {isClass (configFile >> "CfgVehicles" >> _x)} };
    if (_i < 0) then { "" } else { _list select _i }
};

// сторона → [x,y,0] её главной базы
NF_fnc_basePos = {
    private _s = toUpper _this;
    private _b = (NF_mcfg get "base") getOrDefault [_s, [0, 0]];
    private _g = _s call NF_fnc_gensOf;
    if (_g isNotEqualTo []) then {
        private _gb = (A3W_gens getOrDefault [_g select 0, createHashMap]) getOrDefault ["base", []];
        if (_gb isEqualType [] && {count _gb >= 2} && {(_gb select 0) isEqualType 0} && {(_gb select 1) isEqualType 0}) then { _b = _gb };
    };
    [_b select 0, _b select 1, 0]
};

// [юнит] → он в группе игрока?
NF_fnc_isPlayerGroup = {
    params [["_u", objNull]];
    if (isNull _u) exitWith { false };
    private _g = group _u;
    if (isNull _g) exitWith { false };
    (units _g) findIf { isPlayer _x } >= 0
};


// Команды с локальным аргументом. Вызывающий сервер сохраняет игровое решение,
// владелец объекта выполняет только фиксированную команду; CODE по сети не передаётся.
// [object|group|objects, command, argument] call NF_fnc_netCall
NF_fnc_netCall = {
    params ["_target", "_op", ["_arg", []]];
    if (_target isEqualType []) exitWith {
        { [_x, _op, _arg] call NF_fnc_netCall } forEach _target;
    };
    if (isNull _target) exitWith {};
    // Эти настройки движок может потерять при setGroupOwner. Храним последнее
    // значение, а Local на новой машине восстанавливает его без нового приказа.
    if (_op in ["enableAI","disableAI","forceSpeed","forceWalk","setUnitPos","allowDamage","setCaptive",
        "setBehaviour","setBehaviourStrong","setCombatMode","setUnitCombatMode","setSpeedMode","setFormation",
        "setFormDir","enableAttack","setUnloadInCombat","enableGunLights","enableIRLasers"]) then {
        private _key = if (_op in ["enableAI","disableAI"]) then {"AI_" + _arg} else {_op};
        if (_op == "setBehaviourStrong") then {_key = "setBehaviour"};
        private _oldSettings = _target getVariable ["NF_utilSettings", []];
        private _settings = +_oldSettings;
        private _at = _settings findIf {(_x select 0) == _key};
        private _row = [_key, _op, _arg];
        if (_at < 0) then {_settings pushBack _row} else {_settings set [_at, _row]};
        if (_settings isNotEqualTo _oldSettings) then {_target setVariable ["NF_utilSettings", _settings, true]};
        if !(_target getVariable ["NF_utilTracking", false]) then {
            _target setVariable ["NF_utilTracking", true, true];
            [_target] remoteExecCall ["NF_fnc_utilTrack", 0, format ["NF_utilTrack_%1", netId _target]];
        };
    };
    if (local _target) exitWith { [_target, _op, _arg] call NF_fnc_utilLocal };
    private _owner = if (_target isEqualType grpNull) then {groupOwner _target} else {owner _target};
    if (_owner > 0) then { [_target, _op, _arg] remoteExecCall ["NF_fnc_utilLocal", _owner] };
};
NF_fnc_utilLocal = {
    params ["_target", "_op", ["_arg", []]];
    // Вложенный call на сервере наследует автора запроса клиента — это разрешённый путь.
    if (!isServer && {isRemoteExecuted && {!(remoteExecutedOwner in [0,2])}}) exitWith {};
    if (isNull _target || {!local _target}) exitWith {};
    switch (_op) do {
        case "landAt": {
            if (_arg isEqualType []) then {
                private _accepted = _target landAt _arg;
                if (isNil "_accepted") then {_accepted = true};
                _target setVariable ["NF_utilLanding", [_arg, _accepted, clientOwner], true];
            } else {_target landAt _arg};
        };
        case "setPosASL": { _target setPosASL _arg };
        case "setFormDir": { _target setFormDir _arg };
        case "enableAttack": { _target enableAttack _arg };
        case "setUnloadInCombat": { _target setUnloadInCombat _arg };
        case "addMagazines": { _target addMagazines _arg };
        case "doMove": { _target doMove _arg };
        case "doFollow": { _target doFollow _arg };
        case "doWatch": { _target doWatch _arg };
        case "doTarget": { _target doTarget _arg };
        case "doFire": { _target doFire _arg };
        case "doSuppressiveFire": { _target doSuppressiveFire _arg };
        case "commandMove": { _target commandMove _arg };
        case "assignAsCargo": { _target assignAsCargo _arg };
        case "assignAsDriver": { _target assignAsDriver _arg };
        case "assignAsGunner": { _target assignAsGunner _arg };
        case "assignAsCommander": { _target assignAsCommander _arg };
        case "assignAsTurret": { _target assignAsTurret _arg };
        case "orderGetIn": { [_target] orderGetIn _arg };
        case "enableAI": { _target enableAI _arg };
        case "disableAI": { _target disableAI _arg };
        case "setUnitPos": { _target setUnitPos _arg };
        case "setBehaviour": { _target setBehaviour _arg };
        case "setBehaviourStrong": { _target setBehaviourStrong _arg };
        case "setCombatMode": { _target setCombatMode _arg };
        case "setUnitCombatMode": { _target setUnitCombatMode _arg };
        case "setSpeedMode": { _target setSpeedMode _arg };
        case "setFormation": { _target setFormation _arg };
        case "forceSpeed": { _target forceSpeed _arg };
        case "forceWalk": { _target forceWalk _arg };
        case "playMove": { _target playMove _arg };
        case "playMoveNow": { _target playMoveNow _arg };
        case "switchMove": { _target switchMove _arg };
        case "action": { _target action _arg };
        case "forceWeaponFire": { _target forceWeaponFire _arg };
        case "enableGunLights": { _target enableGunLights _arg };
        case "enableIRLasers": { _target enableIRLasers _arg };
        case "setHitPointDamage": { _target setHitPointDamage _arg };
        case "setHitIndex": { _target setHitIndex _arg };
        case "setDamage": { _target setDamage _arg };
        case "engineOn": { _target engineOn _arg };
        case "addWeapon": { _target addWeapon _arg };
        case "removeWeapon": { _target removeWeapon _arg };
        case "setDir": { _target setDir _arg };
        case "setPosATL": { _target setPosATL _arg };
        case "setCaptive": { _target setCaptive _arg };
        case "setSkill": { _target setSkill _arg };
        case "setDestination": { _target setDestination _arg };
        case "allowDamage": { _target allowDamage _arg };
        case "allowFleeing": { _target allowFleeing _arg };
        case "setFuel": { _target setFuel _arg };
        case "setVehicleAmmo": { _target setVehicleAmmo _arg };
        case "setAmmo": { _target setAmmo _arg };
        case "setVelocity": { _target setVelocity _arg };
        case "setVelocityModelSpace": { _target setVelocityModelSpace _arg };
        case "setVectorUp": { _target setVectorUp _arg };
        case "flyInHeight": { _target flyInHeight _arg };
        case "land": { _target land _arg };
        case "moveInCargo": { _target moveInCargo _arg };
        case "moveInDriver": { _target moveInDriver _arg };
        case "moveInGunner": { _target moveInGunner _arg };
        case "moveInAny": { _target moveInAny _arg };
        case "moveInCommander": { _target moveInCommander _arg };
        case "moveInTurret": { _target moveInTurret _arg };
        case "setCurrentWaypoint": { _target setCurrentWaypoint _arg };
        case "addVehicle": { _target addVehicle _arg };
        case "reveal": { _target reveal _arg };
        case "joinSilent": { [_target] joinSilent _arg };
        case "doStop": { doStop _target };
        case "moveOut": { moveOut _target };
        case "unassignVehicle": { unassignVehicle _target };
        case "doGetOut": { doGetOut _target };
        case "reload": { reload _target };
        case "removeAllWeapons": { removeAllWeapons _target };
    };
};

// allPlayers включает HC: игровой смысл имеют только люди.
NF_fnc_utilPlayers = { allPlayers select {!(_x isKindOf "HeadlessClient_F")} };

// HandleDamage ставится на каждой машине и остаётся готовым к смене владельца.
// JIP получает только последнее состояние защиты конкретного NPC.
NF_fnc_utilProtect = {
    params ["_u", "_on"];
    if (isNull _u || {isRemoteExecuted && {!(remoteExecutedOwner in [0,2])}}) exitWith {};
    private _eh = _u getVariable ["NF_utilProtectEH", -1];
    if (!_on) exitWith {
        if (_eh >= 0) then {_u removeEventHandler ["HandleDamage", _eh]};
        _u setVariable ["NF_utilProtectEH", -1];
    };
    if (_eh >= 0) exitWith {};
    _eh = _u addEventHandler ["HandleDamage", {
        params ["_unit", "_part", "_damage", "_source", "", "_index", "_instigator"];
        if !(_unit getVariable ["NF_utilProtected", false]) exitWith {_damage};
        private _actor = if (isNull _instigator) then {effectiveCommander _source} else {_instigator};
        if (isNull _actor) then {_actor = _source};
        if (!isNull _actor && {_actor != _unit} && {isPlayer _actor || {[_actor] call NF_fnc_isPlayerGroup}}) exitWith {
            _unit setVariable ["NF_rpShooter", [_actor,time], true];
            _damage
        };
        if (_index >= 0) then {_unit getHitIndex _index} else {damage _unit}
    }];
    _u setVariable ["NF_utilProtectEH", _eh];
};

// Синхронное создание: сервер создаёт во временной своей группе, затем переводит
// бойца в нужную группу. createUnit в чужой группе меняет сторону/теряет инициализацию.
NF_fnc_utilCreateMan = {
    params ["_g", "_args"];
    if (isNull _g) exitWith {objNull};
    if (local _g) exitWith {_g createUnit _args};
    if (!isServer) exitWith {objNull};
    private _staging = createGroup [side _g, true];
    if (isNull _staging) exitWith {objNull};
    private _u = _staging createUnit _args;
    if (!isNull _u) then {[_u] joinSilent _g};
    if (count units _staging == 0) then {deleteGroup _staging};
    _u
};

NF_fnc_utilBehaviour = {
    params ["_u"];
    if (local _u) then {behaviour _u} else {_u getVariable ["NF_utilBehaviour", "AWARE"]}
};
if (isNil "NF_utilStateLoop") then {
    NF_utilStateLoop = [] spawn {
        while {(missionNamespace getVariable ["NF_winner", ""]) == ""} do {
            {
                if (local _x) then {
                    private _b = behaviour _x;
                    if (_b != (_x getVariable ["NF_utilBehaviour", ""])) then {_x setVariable ["NF_utilBehaviour", _b, true]};
                    if (_x getVariable ["NF_civ", false]) then {
                        private _source = _x getVariable ["ace_medical_lastDamageSource", objNull];
                        if (_source != (_x getVariable ["NF_utilLastDamage", objNull])) then {_x setVariable ["NF_utilLastDamage", _source, true]};
                    };
                };
            } forEach allUnits;
            sleep 10;
        };
    };
};

NF_fnc_utilCivFireEH = {
    params ["_obj"];
    if (isNull _obj || {isRemoteExecuted && {!(remoteExecutedOwner in [0,2])}} || {!isNil {_obj getVariable "NF_utilCivFireEH"}}) exitWith {};
    private _id = _obj addEventHandler ["FiredNear", {
        params ["_obj", "_firer", "_dist"];
        private _u = if (_obj isKindOf "CAManBase") then {_obj} else {driver _obj};
        if (local _obj && {_dist < 70} && {!isNull _u} && {!isPlayer _u} && {!(_u getVariable ["NF_civ_fled", false])}) then {
            [_obj, _firer, _dist] remoteExecCall ["NF_fnc_civNearFire", 2];
        };
    }];
    _obj setVariable ["NF_utilCivFireEH", _id];
};

if (isServer && {isNil "NF_utilDeleteEH"}) then {
    NF_utilDeleteEH = addMissionEventHandler ["EntityDeleted", {
        params ["_u"];
        private _id = netId _u;
        if (_id != "" && {_id != "0:0"}) then {
            remoteExec ["", format ["NF_rpProtect_%1", _id]];
            remoteExec ["", format ["NF_civFire_%1", _id]];
            remoteExec ["", format ["NF_utilTrack_%1", _id]];
        };
    }];
};

NF_fnc_utilTrack = {
    params ["_target"];
    if (isNull _target || {!isNil {_target getVariable "NF_utilLocalEH"}}) exitWith {};
    private _id = _target addEventHandler ["Local", {
        params ["_target", "_isLocal"];
        if (_isLocal) then {[_target] call NF_fnc_utilReapply};
    }];
    _target setVariable ["NF_utilLocalEH", _id];
    if (local _target) then {[_target] call NF_fnc_utilReapply};
};
NF_fnc_utilReapply = {
    params ["_target"];
    if (isNull _target || {!local _target}) exitWith {};
    {
        _x params ["", "_op", "_arg"];
        [_target, _op, _arg] call NF_fnc_utilLocal;
    } forEach (_target getVariable ["NF_utilSettings", []]);
};

// BIS-защита/патруль содержат локальные приказы внутри. Выполняем целиком у
// владельца группы, scheduled; из серверного крючка этот вызов не приостанавливается.
NF_fnc_utilTaskCall = {
    params ["_args", "_op"];
    private _g = _args param [0, grpNull];
    if (isNull _g) exitWith {};
    if (local _g) exitWith {
        if (canSuspend) then {[_args, _op] call NF_fnc_utilTaskLocal}
        else {[_args, _op] spawn NF_fnc_utilTaskLocal};
    };
    private _to = groupOwner _g;
    if (_to > 0) then {[_args, _op] remoteExec ["NF_fnc_utilTaskLocal", _to]};
};
NF_fnc_utilTaskLocal = {
    params ["_args", "_op"];
    if (!isServer && {isRemoteExecuted && {!(remoteExecutedOwner in [0,2])}}) exitWith {};
    private _g = _args param [0, grpNull];
    if (isNull _g || {!local _g}) exitWith {};
    switch (_op) do {
        case "taskDefend": {_args call BIS_fnc_taskDefend};
        case "taskPatrol": {_args call BIS_fnc_taskPatrol};
    };
};
