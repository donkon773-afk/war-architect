// «Южный крест» · слой SX — уборка остатков (таблица слияния, строка 20). Бюджет ИИ и уборка Напфа (nf\perf.sqf), плавность
// (nf\smooth.sqf) и сборщик движка (description.ext: corpseManagerMode, wreckManagerMode) остаются; это добавка «Южного креста».
// Грузится на каждой машине: уборка — сервер, клиент только сообщает, где его камера (Зевс, беспилотник, наблюдение).
//
// Что убирается (сервер, раз в 30 с, порциями): тела, обломки техники, брошенное оружие на земле и пустая техника —
// только дальше 1,5 км от всех игроков и их камер, вне их поля зрения и спустя задержку (тела 5 мин, обломки 7 мин,
// оружие 4 мин, пустая техника 15 мин без экипажа).
// Что не трогается никогда:
//   • сюжетные персонажи и их тела: переменные NF_npcId, SX_pid, SX_keep (и SX_keepSim);
//   • техника игроков: купленная (NF_shopKey), КШМ (NF_hq), техника, в которой сидели игроки, и техника их групп;
//   • объекты событий мира: всё из SX_events → objs (пока событие в шине);
//   • именованные объекты редактора, прицепленные объекты, техника генералов (A3W_gen), борта десанта и медэвака в работе,
//     пустая техника у баз сторон (стоянки), статичное оружие, корабли и выключенные декорации (без симуляции).
// Охраняемые тела и обломки вынимаются из сборщика движка (removeFromRemainsCollector) и помечаются SX_keepSim — тогда и уборка
// Напфа (NF_fnc_perfCleanup) их не трогает. Когда охрана снята (событие ушло из шины), метки снимаются, объект снова общий.
// Параметр лобби SX_cleanup = 0 — выключено.

if (isNil "SX_cl_cfg") then {
    SX_cl_cfg = createHashMapFromArray [
        ["tick",      30],      // с: проход
        ["dist",      1500],    // м: ближе к игроку или его камере — не трогаем
        ["bodyAge",   300],     // с: тело лежит не меньше
        ["wreckAge",  420],     // с: обломок
        ["holderAge", 240],     // с: брошенное оружие
        ["emptyAge",  900],     // с: техника без экипажа
        ["baseKeep",  600],     // м: пустую технику у баз сторон не трогаем
        ["rayMax",    80],      // проверок видимости за проход
        ["delMax",    40],      // удалений за проход
        ["ovd",       3200],    // м: дальность видимости объектов у игрока на земле
        ["ovdAir",    6400],    // м: в воздухе
        ["losMin",    1800],    // м: ближе — луч с учётом домов и леса, дальше — только рельеф
        ["camEvery",  4]        // с: клиент сообщает положение камеры
    ];
};

SX_fnc_clOn = { (["SX_cleanup", 1] call SX_fnc_param) > 0 };

// ---------- клиент: камера далеко от тела (Зевс, беспилотник, наблюдатель) — сообщить серверу ----------
if (hasInterface) then {
    if (!isNil "SX_clCamLoop") then { terminate SX_clCamLoop };
    SX_clCamLoop = [] spawn {
        waitUntil { uiSleep 1; !isNull player };
        if !(call SX_fnc_clOn) exitWith {};
        private _sent = [];
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            uiSleep (SX_cl_cfg get "camEvery");
            private _p = player;
            if (!isNull _p) then {
                private _cam = [];
                if (!isNull curatorCamera) then {
                    _cam = getPosASL curatorCamera;
                } else {
                    private _c = AGLToASL (positionCameraToWorld [0, 0, 0]);
                    if (!alive _p || {(_c vectorDistance (eyePos _p)) > 50}) then { _cam = _c };
                };
                // только сервер (2): лишнего трафика нет; шлём при заметном сдвиге
                if ((_cam isEqualTo []) isNotEqualTo (_sent isEqualTo []) || {_cam isNotEqualTo [] && {(_cam vectorDistance _sent) > 100}}) then {
                    _sent = _cam;
                    _p setVariable ["SX_clCam", _cam, 2];
                };
            };
        };
    };
};

if (!isServer) exitWith {};

// ---------- сервер ----------
if (isNil "SX_clEv") then { SX_clEv = createHashMap };       // hashValue объектов событий шины

// наблюдатели: [[глаз ASL, дальность], …] — живые игроки, погибшие (смотрят от тела), камеры клиентов
SX_fnc_clObservers = {
    private _cfg = SX_cl_cfg;
    private _out = [];
    {
        private _u = _x;
        if (alive _u) then {
            private _v = vehicle _u;
            private _air = (_v isKindOf "Air") && {((getPosATL _v) select 2) > 30};
            _out pushBack [eyePos _u, _cfg get (["ovd", "ovdAir"] select _air)];
        } else {
            _out pushBack [(getPosASL _u) vectorAdd [0, 0, 1.7], _cfg get "ovd"];
        };
        private _cam = _u getVariable ["SX_clCam", []];
        if (_cam isEqualType [] && {count _cam == 3}) then { _out pushBack [_cam, _cfg get "ovdAir"] };
    } forEach (call NF_fnc_utilPlayers);
    _out
};

// [объект, наблюдатели] → кто-то его видит? (ближе 25 м — видит без луча; ближе losMin — луч с учётом домов и леса; дальше — рельеф)
SX_fnc_clSeen = {
    params ["_o", "_obs"];
    private _los = SX_cl_cfg get "losMin";
    private _tgt = (getPosASL _o) vectorAdd [0, 0, 1.2];
    (_obs findIf {
        _x params ["_eye", "_ovd"];
        private _d = _eye distance2D _tgt;
        if (_d > _ovd) then { false } else {
            if (_d < 25) then { true } else {
                if (_d < _los) then {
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

// [объект] → под охраной? (сюжет, игроки, события мира). Тела игроков не охраняются.
SX_fnc_clProtected = {
    params ["_o"];
    if (isNull _o) exitWith { true };
    if ((_o getVariable ["NF_npcId", ""]) isNotEqualTo "") exitWith { true };
    if (!isNil { _o getVariable "SX_pid" }) exitWith { true };
    if (_o getVariable ["SX_keep", false]) exitWith { true };
    if ((hashValue _o) in SX_clEv) exitWith { true };
    if (_o isKindOf "CAManBase") exitWith { false };
    // дальше — техника и предметы
    if ((_o getVariable ["NF_shopKey", ""]) isNotEqualTo "") exitWith { true };
    if (_o getVariable ["NF_hq", false]) exitWith { true };
    if (vehicleVarName _o != "") exitWith { true };
    if (!isNull attachedTo _o) exitWith { true };
    false
};

// снять/поставить охрану мёртвого объекта от уборки движка и Напфа
SX_fnc_clHold = {
    params ["_o", "_on"];
    if (_on) then {
        // повторяем каждый проход: движок мог занести объект в сборщик уже после обработчика гибели
        if (isInRemainsCollector _o) then { removeFromRemainsCollector [_o] };
        if !(_o getVariable ["SX_clKept", false]) then {
            _o setVariable ["SX_keepSim", true];
            _o setVariable ["SX_clKept", true];
        };
    } else {
        if (_o getVariable ["SX_clKept", false]) then {
            _o setVariable ["SX_keepSim", nil];
            _o setVariable ["SX_clKept", nil];
            addToRemainsCollector [_o];
        };
    };
};

// пустая техника может быть удалена? (кроме общих правил охраны)
SX_fnc_clEmptyOk = {
    params ["_v", "_bases"];
    if (_v getVariable ["SX_plVeh", false]) exitWith { false };
    if (!isNil { _v getVariable "A3W_gen" }) exitWith { false };
    if ((_v getVariable ["SX_airJob", ""]) != "") exitWith { false };
    if (_v getVariable ["SX_arsenal", ""] isNotEqualTo "") exitWith { false };
    if (!simulationEnabled _v) exitWith { false };
    if ((_bases findIf { (_x distance2D _v) < (SX_cl_cfg get "baseKeep") }) >= 0) exitWith { false };
    true
};

// один проход уборки (scheduled)
SX_fnc_clPass = {
    private _cfg = SX_cl_cfg;
    private _dist = _cfg get "dist";
    private _players = call NF_fnc_utilPlayers;
    if (_players isEqualTo []) exitWith { [0, 0, 0, 0] };      // без наблюдателей ничего не удаляем
    private _obs = call SX_fnc_clObservers;
    private _eyes = _obs apply { _x select 0 };
    private _far = { params ["_o"]; (_eyes findIf { (_x distance2D _o) < _dist }) < 0 };

    // объекты событий шины
    private _ev = createHashMap;
    {
        { if (_x isEqualType objNull && {!isNull _x}) then { _ev set [hashValue _x, true] } } forEach (_x getOrDefault ["objs", []]);
    } forEach (missionNamespace getVariable ["SX_events", []]);
    SX_clEv = _ev;

    // техника игроков: в которой сидели они сами и которая числится за их группами
    {
        private _v = objectParent _x;
        if (!isNull _v) then { _v setVariable ["SX_plVeh", true] };
        { private _a = assignedVehicle _x; if (!isNull _a) then { _a setVariable ["SX_plVeh", true] } } forEach (units group _x);
    } forEach _players;

    private _bases = ["WEST", "EAST", "GUER"] apply { _x call NF_fnc_basePos };
    private _ps = NF_mcfg getOrDefault ["playerStart", []];
    if (_ps isEqualType [] && {count _ps >= 2}) then { _bases pushBack [_ps select 0, _ps select 1, 0] };

    private _rays = [0];                                       // счётчик лучей (массив: меняется из вложенного кода)
    private _del = 0;
    private _n = [0, 0, 0, 0];                                 // тела, обломки, оружие, пустая техника
    // [объект, порог возраста] → можно удалять сейчас? (возраст считается с первой встречи)
    private _ready = {
        params ["_o", "_age"];
        private _t0 = _o getVariable ["SX_clT", -1];
        if (_t0 < 0) exitWith { _o setVariable ["SX_clT", time]; false };
        if (time - _t0 < _age) exitWith { false };
        if !([_o] call _far) exitWith { false };
        if ((_rays select 0) >= (_cfg get "rayMax")) exitWith { false };
        _rays set [0, (_rays select 0) + 1];
        !([_o, _obs] call SX_fnc_clSeen)
    };

    // 1. тела
    {
        private _b = _x;
        if (_del >= (_cfg get "delMax")) exitWith {};
        if (isNull _b) then { continue };
        if ([_b] call SX_fnc_clProtected) then { [_b, true] call SX_fnc_clHold; continue };
        [_b, false] call SX_fnc_clHold;
        if ([_b, _cfg get "bodyAge"] call _ready) then {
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
        if (_del >= (_cfg get "delMax")) exitWith {};
        if (isNull _w || {_w isKindOf "CAManBase"} || {!(_w isKindOf "AllVehicles")}) then { continue };
        if ([_w] call SX_fnc_clProtected) then { [_w, true] call SX_fnc_clHold; continue };
        [_w, false] call SX_fnc_clHold;
        if (((crew _w) findIf { alive _x }) >= 0) then { continue };
        if ([_w, _cfg get "wreckAge"] call _ready) then {
            { _w deleteVehicleCrew _x } forEach (crew _w);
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
        if (_del >= (_cfg get "delMax")) exitWith {};
        if (isNull _h || {[_h] call SX_fnc_clProtected}) then { continue };
        if ([_h, _cfg get "holderAge"] call _ready) then {
            deleteVehicle _h;
            _del = _del + 1;
            _n set [2, (_n select 2) + 1];
            sleep 0.01;
        };
    } forEach _holders;

    // 4. пустая техника (наземная; авиация — только неспособная лететь)
    {
        private _v = _x;
        if (_del >= (_cfg get "delMax")) exitWith {};
        if (isNull _v || {!alive _v}) then { continue };
        if !((_v isKindOf "LandVehicle") || {(_v isKindOf "Air") && {!canMove _v}}) then { continue };
        if (_v isKindOf "StaticWeapon") then { continue };
        if (((crew _v) findIf { alive _x }) >= 0) then { _v setVariable ["SX_clT", nil]; continue };
        if ([_v] call SX_fnc_clProtected || {!([_v, _bases] call SX_fnc_clEmptyOk)}) then { continue };
        if ([_v, _cfg get "emptyAge"] call _ready) then {
            { _v deleteVehicleCrew _x } forEach (crew _v);
            deleteVehicle _v;
            _del = _del + 1;
            _n set [3, (_n select 3) + 1];
            sleep 0.01;
        };
    } forEach vehicles;
    _n
};

// охрана с первой секунды: убитый сюжетный персонаж или объект события сразу выходит из сборщика движка
if (isNil "SX_clKilledEh") then {
    SX_clKilledEh = addMissionEventHandler ["EntityKilled", {
        params ["_o"];
        if (!isNull _o && {[_o] call SX_fnc_clProtected}) then { removeFromRemainsCollector [_o]; [_o, true] call SX_fnc_clHold };
    }];
};

if (isNil "SX_clLoop") then {
    SX_clLoop = [] spawn {
        waitUntil { sleep 2; time > 20 };
        if !(call SX_fnc_clOn) exitWith { ["CLEAN", "уборка остатков выключена параметром SX_cleanup"] call SX_fnc_log };
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            sleep (SX_cl_cfg get "tick");
            private _t = diag_tickTime;
            private _n = call SX_fnc_clPass;
            if ((_n select 0) + (_n select 1) + (_n select 2) + (_n select 3) > 0) then {
                ["CLEAN", format ["убрано: тел %1, обломков %2, оружия %3, пустой техники %4 за %5 мс", _n select 0, _n select 1, _n select 2, _n select 3,
                    round ((diag_tickTime - _t) * 1000)]] call SX_fnc_log;
            };
        };
    };
};
