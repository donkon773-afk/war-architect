// War Architect · уборка остатков. Обобщение sx\cleanup.sqf «Южного креста · Фронт» без его сюжетных меток и шины событий.
// Грузится на каждой машине: уборка — сервер, клиент только сообщает, где его камера (Зевс, беспилотник, наблюдение).
//
// Что убирается (сервер, раз в "cleanTick" с, не больше "cleanMax" за проход): тела, обломки техники, брошенное оружие
// и пустая техника — только дальше "cleanDist" м от всех игроков и их камер, вне их поля зрения и спустя задержку
// (тела "cleanBody", обломки "cleanWreck", оружие "cleanHolder", техника без экипажа "cleanEmpty" секунд; 0 — не убирать).
// Что не трогается никогда:
//   • всё с переменной AW_keep = true (её ставят и модули: глушилки РЭБ, ретрансляторы связи);
//   • именованные объекты редактора, прицепленные объекты, статичное оружие, корабли, выключенные декорации;
//   • техника, в которой сидели игроки, и техника их групп; техника ИИ-командующих (A3W_gen); станции РЭБ War Kit;
//   • пустая техника ближе "cleanBaseKeep" м к базам сторон;
//   • всё, что вернул обработчик сценария: AW_cleanKeep = { params ["_obj"]; true — не трогать }.
// Охраняемые тела и обломки вынимаются из сборщика движка (removeFromRemainsCollector).
// Сборщик движка (corpseManagerMode / wreckManagerMode в description.ext) работает как раньше — модуль его дополняет.

// ---------- клиент: камера далеко от тела (Зевс, беспилотник, наблюдатель) — сообщить серверу ----------
if (hasInterface && {isNil "AW_cleanCamLoop"}) then {
    AW_cleanCamLoop = [] spawn {
        waitUntil { uiSleep 1; !isNull player };
        private _sent = [];
        while { true } do {
            uiSleep 4;
            private _p = player;
            if (!isNull _p) then {
                private _cam = [];
                if (!isNull curatorCamera) then { _cam = getPosASL curatorCamera } else {
                    private _c = AGLToASL (positionCameraToWorld [0, 0, 0]);
                    if (!alive _p || {(_c vectorDistance (eyePos _p)) > 50}) then { _cam = _c };
                };
                // только серверу (2) и только при заметном сдвиге
                if ((_cam isEqualTo []) isNotEqualTo (_sent isEqualTo []) || {_cam isNotEqualTo [] && {(_cam vectorDistance _sent) > 100}}) then {
                    _sent = _cam;
                    _p setVariable ["AW_cleanCam", _cam, 2];
                };
            };
        };
    };
};

if (!isServer) exitWith {};
if (!isNil "AW_cleanLoop") exitWith {};

// наблюдатели: [[глаз ASL, дальность], …] — живые игроки, погибшие (смотрят от тела), камеры клиентов
AW_fnc_cleanObservers = {
    private _out = [];
    {
        private _u = _x;
        if (alive _u) then {
            private _v = vehicle _u;
            _out pushBack [eyePos _u, [3200, 6400] select ((_v isKindOf "Air") && {((getPosATL _v) select 2) > 30})];
        } else {
            _out pushBack [(getPosASL _u) vectorAdd [0, 0, 1.7], 3200];
        };
        private _cam = _u getVariable ["AW_cleanCam", []];
        if (_cam isEqualType [] && {count _cam == 3}) then { _out pushBack [_cam, 6400] };
    } forEach (call AW_fnc_players);
    _out
};

// [объект, наблюдатели] → кто-то его видит? (ближе 25 м — да; ближе 1800 м — луч с учётом домов и леса; дальше — только рельеф)
AW_fnc_cleanSeen = {
    params ["_o", "_obs"];
    private _tgt = (getPosASL _o) vectorAdd [0, 0, 1.2];
    (_obs findIf {
        _x params ["_eye", "_ovd"];
        private _d = _eye distance2D _tgt;
        if (_d > _ovd) then { false } else {
            if (_d < 25) then { true } else {
                if (_d < 1800) then {
                    // конец луча чуть ближе к глазу: собственная модель объекта не должна его заслонять
                    private _end = _tgt vectorAdd ((_eye vectorDiff _tgt) vectorMultiply (8 / ((_eye vectorDistance _tgt) max 1)));
                    ([objNull, "VIEW", _o] checkVisibility [_eye, _end]) > 0.15
                } else {
                    !(terrainIntersectASL [_eye, _tgt])
                };
            };
        };
    }) >= 0
};

// [объект] → под охраной?
AW_fnc_cleanProtected = {
    params ["_o"];
    if (isNull _o) exitWith { true };
    if (_o getVariable ["AW_keep", false]) exitWith { true };
    if (!isNil "AW_cleanKeep" && {([_o] call AW_cleanKeep) isEqualTo true}) exitWith { true };
    if (_o isKindOf "CAManBase") exitWith { false };
    if (vehicleVarName _o != "") exitWith { true };
    if (!isNull attachedTo _o) exitWith { true };
    false
};

// [объект, охранять] → вынуть мёртвый объект из сборщика движка или вернуть в него
AW_fnc_cleanHold = {
    params ["_o", "_on"];
    if (_on) then {
        // повторяем каждый проход: движок мог занести объект в сборщик уже после обработчика гибели
        if (isInRemainsCollector _o) then { removeFromRemainsCollector [_o] };
        _o setVariable ["AW_cleanKept", true];
    } else {
        if (_o getVariable ["AW_cleanKept", false]) then {
            _o setVariable ["AW_cleanKept", nil];
            addToRemainsCollector [_o];
        };
    };
};

// один проход (scheduled) → [тел, обломков, оружия, пустой техники]
AW_fnc_cleanPass = {
    private _players = call AW_fnc_players;
    if (_players isEqualTo []) exitWith { [0, 0, 0, 0] };       // без наблюдателей ничего не удаляем
    private _dist = AW_cfg get "cleanDist";
    private _max = AW_cfg get "cleanMax";
    private _rayMax = AW_cfg get "cleanRays";
    private _obs = call AW_fnc_cleanObservers;
    private _eyes = _obs apply { _x select 0 };

    // техника игроков: в которой сидели они сами и которая числится за их группами
    {
        private _v = objectParent _x;
        if (!isNull _v) then { _v setVariable ["AW_cleanPlayer", true] };
        { private _a = assignedVehicle _x; if (!isNull _a) then { _a setVariable ["AW_cleanPlayer", true] } } forEach (units group _x);
    } forEach _players;

    private _bases = ((AW_cfg get "sides") apply { [_x] call AW_fnc_basePos }) select { _x isNotEqualTo [] };
    private _ewObjs = (missionNamespace getVariable ["BFW_ewStations", []]) apply { _x param [6, objNull] };
    private _rays = [0];                                        // счётчик лучей (массив: меняется из вложенного кода)
    private _del = 0;
    private _n = [0, 0, 0, 0];
    // [объект, порог возраста] → можно удалять сейчас? (возраст считается с первой встречи)
    private _ready = {
        params ["_o", "_age"];
        if (_age <= 0) exitWith { false };
        private _t0 = _o getVariable ["AW_cleanT", -1];
        if (_t0 < 0) exitWith { _o setVariable ["AW_cleanT", time]; false };
        if (time - _t0 < _age) exitWith { false };
        if ((_eyes findIf { (_x distance2D _o) < _dist }) >= 0) exitWith { false };
        if ((_rays select 0) >= _rayMax) exitWith { false };
        _rays set [0, (_rays select 0) + 1];
        !([_o, _obs] call AW_fnc_cleanSeen)
    };

    // 1. тела
    {
        private _b = _x;
        if (_del >= _max) exitWith {};
        if (isNull _b) then { continue };
        if ([_b] call AW_fnc_cleanProtected) then { [_b, true] call AW_fnc_cleanHold; continue };
        [_b, false] call AW_fnc_cleanHold;
        if ([_b, AW_cfg get "cleanBody"] call _ready) then {
            private _v = objectParent _b;
            if (isNull _v) then { deleteVehicle _b } else { _v deleteVehicleCrew _b };
            _del = _del + 1;
            _n set [0, (_n select 0) + 1];
            sleep 0.01;
        };
    } forEach allDeadMen;

    // 2. обломки техники
    {
        private _w = _x;
        if (_del >= _max) exitWith {};
        if (isNull _w || {_w isKindOf "CAManBase"} || {!(_w isKindOf "AllVehicles")}) then { continue };
        if ([_w] call AW_fnc_cleanProtected) then { [_w, true] call AW_fnc_cleanHold; continue };
        [_w, false] call AW_fnc_cleanHold;
        if (((crew _w) findIf { alive _x }) >= 0) then { continue };
        if ([_w, AW_cfg get "cleanWreck"] call _ready) then {
            deleteVehicleCrew _w;
            deleteVehicle _w;
            _del = _del + 1;
            _n set [1, (_n select 1) + 1];
            sleep 0.01;
        };
    } forEach (allDead - allDeadMen);

    // 3. брошенное оружие и снаряжение на земле
    private _holders = entities [["WeaponHolderSimulated", "GroundWeaponHolder", "WeaponHolder"], [], false, true];
    _holders = _holders arrayIntersect _holders;
    {
        private _h = _x;
        if (_del >= _max) exitWith {};
        if (isNull _h || {[_h] call AW_fnc_cleanProtected}) then { continue };
        if ([_h, AW_cfg get "cleanHolder"] call _ready) then {
            deleteVehicle _h;
            _del = _del + 1;
            _n set [2, (_n select 2) + 1];
            sleep 0.01;
        };
    } forEach _holders;

    // 4. пустая техника (наземная; авиация — только неспособная лететь)
    if ((AW_cfg get "cleanEmpty") > 0) then {
        private _keepR = AW_cfg get "cleanBaseKeep";
        {
            private _v = _x;
            if (_del >= _max) exitWith {};
            if (isNull _v || {!alive _v}) then { continue };
            if !((_v isKindOf "LandVehicle") || {(_v isKindOf "Air") && {!canMove _v}}) then { continue };
            if (_v isKindOf "StaticWeapon") then { continue };
            if (((crew _v) findIf { alive _x }) >= 0) then { _v setVariable ["AW_cleanT", nil]; continue };
            if ([_v] call AW_fnc_cleanProtected || {_v getVariable ["AW_cleanPlayer", false]} || {!isNil { _v getVariable "A3W_gen" }}
                || {!simulationEnabled _v} || {_v in _ewObjs} || {(_bases findIf { (_x distance2D _v) < _keepR }) >= 0}) then { continue };
            if ([_v, AW_cfg get "cleanEmpty"] call _ready) then {
                deleteVehicleCrew _v;
                deleteVehicle _v;
                _del = _del + 1;
                _n set [3, (_n select 3) + 1];
                sleep 0.01;
            };
        } forEach vehicles;
    };
    _n
};

// охрана с первой секунды: убитый охраняемый объект сразу выходит из сборщика движка
AW_cleanKilledEh = addMissionEventHandler ["EntityKilled", {
    params ["_o"];
    if (!isNull _o && {[_o] call AW_fnc_cleanProtected}) then { [_o, true] call AW_fnc_cleanHold };
}];

AW_cleanLoop = [] spawn {
    waitUntil { sleep 2; time > 20 };
    ["CLEAN", format ["уборка: раз в %1 с, дальше %2 м от игроков", AW_cfg get "cleanTick", AW_cfg get "cleanDist"]] call AW_fnc_log;
    while { true } do {
        sleep (AW_cfg get "cleanTick");
        if !(missionNamespace getVariable ["AW_hold", false]) then {
            private _t = diag_tickTime;
            private _n = call AW_fnc_cleanPass;
            if ((_n select 0) + (_n select 1) + (_n select 2) + (_n select 3) > 0) then {
                ["CLEAN", format ["убрано: тел %1, обломков %2, оружия %3, пустой техники %4 за %5 мс", _n select 0, _n select 1, _n select 2, _n select 3,
                    round ((diag_tickTime - _t) * 1000)]] call AW_fnc_log;
            };
        };
    };
};
