// «Южный крест» · слой SX — воздушный десант: посадка пехоты в вертолёт, перелёт, высадка, возврат борта, эвакуация.
// Грузится на КАЖДОЙ машине (сервер, HC, клиенты): команды юниту исполняются у его владельца, автомат задания живёт на сервере.
//
// Главные вызовы (сервер; с клиента уходят на сервер сами):
//   [heli, cargo, dest, opts] call SX_fnc_airlift      -> id задания ("" — отказ). cargo — группа или массив бойцов.
//       opts (hashmap, всё необязательно): "mode" "insert"|"extract"; "rtb" bool (вернуть борт домой, по умолчанию true);
//       "home" [x,y,z]; "onDone" { params ["_job","_ok"]; }; "by" текст (кто заказал — в журнал)
//   [sideStr, cargoGroup, dest, mode] call SX_fnc_airRequest -> ["ok"|"error", текст для ответа штаба]
//       сам находит свободный транспортный вертолёт стороны (или поднимает с базы) и ставит задание
//   heli call SX_fnc_airStatus -> текст «борт в 3,2 км, заходит на посадку» или "" (для ответов штаба)
//   id call SX_fnc_airAbort    -> прервать задание: борт садится, где безопасно, и высаживает людей
//
// Почему так: ИИ-пилот «не высаживает» по трём причинам — уходит в бой и бросает маршрут; команда land выдана без площадки рядом
// (ИИ садится на ближайший helipad, поэтому под точку кладём невидимый Land_HelipadEmpty_F); команда исполнена не у владельца.
// У каждой стадии есть сторож: повторить приказ -> сменить площадку -> принудительное снижение.

if (isNil "SX_air_cfg") then {
    SX_air_cfg = createHashMapFromArray [
        ["alt",        70],     // м: высота перелёта
        ["lzRadius",   260],    // м: в каком радиусе от цели искать площадку
        ["lzClear",    14],     // м: свободный круг под вертолёт
        ["approach",   420],    // м: с какого расстояния начинать заход на посадку
        ["boardSoft",  75],     // с: сколько ждём, что бойцы сядут сами
        ["boardHard",  150],    // с: после этого ИИ в 150 м сажается принудительно, остальные остаются
        ["playerWait", 180],    // с: сколько ждать игроков из группы десанта
        ["landRetry",  40],     // с: повторить команду посадки
        ["landAlt",    95],     // с: сменить площадку
        ["landForce",  160],    // с: принудительное снижение
        ["unloadGap",  0.45],   // с: интервал между бойцами при высадке
        ["stuck",      45],     // с без продвижения — повторить приказ на перелёт
        ["flightMax",  1500],   // с: предел одного перелёта (карта большая)
        ["speed",      55]      // м/с: расчётная скорость для подлётного времени
    ];
};
if (isNil "SX_airJobs") then { SX_airJobs = createHashMap };
if (isNil "SX_airSeq") then { SX_airSeq = 1 };
if (isNil "SX_airHooks") then { SX_airHooks = [] };      // { params ["_job","_stage"]; } — зовётся на сервере при смене стадии

// ---------- общее: исполнить именованную функцию там, где объект локален ----------
SX_fnc_airDo = {
    params ["_target", "_fn", "_args"];
    if (isNull _target) exitWith {};
    [_target, _fn, _args] call SX_fnc_ownerDo;
};

SX_fnc_airLog = {
    params ["_text"];
    if (!isNil "SX_fnc_log") then { ["AIR", _text] call SX_fnc_log } else { diag_log text format ["SX|AIR|%1", _text] };
};

// ---------- команды у владельца ----------
// пилот не отвлекается на бой, пока везёт людей; стрелки на борту работают как обычно
SX_fnc_airCrewSetup = {
    params ["_heli", "_on"];
    private _drv = driver _heli;
    if (isNull _drv) exitWith {};
    private _grp = group _drv;
    if (_on) then {
        _grp setVariable ["SX_airSaved", [behaviour _drv, combatMode _grp, speedMode _grp]];
        _grp setBehaviourStrong "CARELESS";
        _grp setCombatMode "YELLOW";
        _grp setSpeedMode "FULL";
        _grp allowFleeing 0;
        { _drv disableAI _x } forEach ["AUTOCOMBAT", "TARGET", "AUTOTARGET", "SUPPRESSION", "COVER"];
        _drv setSkill ["courage", 1];
        _heli allowCrewInImmobile true;
        // LAMBS Danger не должен перехватывать пилота (переменные мода; без мода ни на что не влияют)
        _drv setVariable ["lambs_danger_disableAI", true, true];
        _grp setVariable ["lambs_danger_disableGroupAI", true, true];
    } else {
        private _s = _grp getVariable ["SX_airSaved", ["AWARE", "YELLOW", "NORMAL"]];
        _grp setBehaviourStrong (_s select 0);
        _grp setCombatMode (_s select 1);
        _grp setSpeedMode (_s select 2);
        { _drv enableAI _x } forEach ["AUTOCOMBAT", "TARGET", "AUTOTARGET", "SUPPRESSION", "COVER"];
        _drv setVariable ["lambs_danger_disableAI", false, true];
        _grp setVariable ["lambs_danger_disableGroupAI", false, true];
    };
};

SX_fnc_airMoveCmd = {
    params ["_heli", "_pos", "_alt"];
    private _drv = driver _heli;
    if (isNull _drv) exitWith {};
    private _grp = group _drv;
    for "_i" from (count waypoints _grp - 1) to 0 step -1 do { deleteWaypoint [_grp, _i] };
    _heli land "NONE";
    _heli engineOn true;
    _heli flyInHeight _alt;
    _grp move _pos;
    _drv doMove _pos;
};

SX_fnc_airLandCmd = {
    params ["_heli", "_mode"];
    _heli land _mode;
};

// принудительное снижение: последний сторож, когда ИИ завис над площадкой
SX_fnc_airForceDown = {
    params ["_heli"];
    if (_heli getVariable ["SX_airDescending", false]) exitWith {};
    _heli setVariable ["SX_airDescending", true];
    [_heli] spawn {
        params ["_heli"];
        _heli flyInHeight 0;
        _heli land "LAND";
        private _t = time;
        while { alive _heli && { time - _t < 25 } && { !isTouchingGround _heli } && { ((getPosATL _heli) select 2) > 1 } } do {
            private _v = velocity _heli;
            private _h = (getPosATL _heli) select 2;
            _heli setVelocity [(_v select 0) * 0.85, (_v select 1) * 0.85, if (_h > 6) then { -4 } else { -1.6 }];
            sleep 0.1;
        };
        _heli setVariable ["SX_airDescending", false];
    };
};

SX_fnc_airEngine = {
    params ["_heli", "_on"];
    _heli engineOn _on;
};

// посадка бойцов (все бойцы массива локальны одной машине — их группа)
SX_fnc_airBoardCmd = {
    params ["_units", "_heli"];
    _units = _units select { alive _x && { local _x } && { vehicle _x != _heli } };
    if (_units isEqualTo []) exitWith {};
    { _x assignAsCargo _heli; _x allowGetIn true; _x setUnitPos "AUTO" } forEach _units;
    _units orderGetIn true;
    // бойцы под началом игрока слушают приказ командира, а не скрипт: дублируем как «приказ командира»
    private _ld = leader (_units select 0);
    if (isPlayer _ld && { local _ld }) then { _units orderGetIn true } else { { _x doMove (getPosATL _heli) } forEach (_units select { _x distance _heli > 60 }) };
};

SX_fnc_airForceIn = {
    params ["_unit", "_heli"];
    if (!alive _unit || { vehicle _unit == _heli }) exitWith {};
    _unit assignAsCargo _heli;
    _unit moveInCargo _heli;
    if (vehicle _unit != _heli) then { _unit moveInAny _heli };       // сиденья стрелков-пассажиров (FFV)
};

SX_fnc_airUnloadCmd = {
    params ["_units", "_heli", "_away"];
    _units = _units select { alive _x && { local _x } && { vehicle _x == _heli } };
    if (_units isEqualTo []) exitWith {};
    [_units, _heli, _away] spawn {
        params ["_units", "_heli", "_away"];
        private _gap = SX_air_cfg get "unloadGap";
        {
            unassignVehicle _x;
            [_x] orderGetIn false;
            [_x] allowGetIn false;
            _x action ["GetOut", _heli];
            sleep _gap;
        } forEach _units;
        sleep 4;
        { if (alive _x && { vehicle _x == _heli }) then { moveOut _x } } forEach _units;       // кто застрял на сиденье
        sleep 1;
        private _out = _units select { alive _x && { vehicle _x == _x } };
        if (_out isEqualTo []) exitWith {};
        { _x allowGetIn true } forEach _out;
        private _grp = group (_out select 0);
        // отбежать от винта и занять круговую оборону; игрок-командир решает сам
        if (!isPlayer leader _grp) then {
            _grp setBehaviour "AWARE";
            { _x doMove (_away getPos [8 + random 14, random 360]) } forEach _out;
        };
    };
};

// ---------- сервер ----------
// число пассажирских мест (обычные + места стрелков-пассажиров)
SX_fnc_airSeats = {
    params ["_heli"];
    (count (fullCrew [_heli, "cargo", true])) + (count ((fullCrew [_heli, "turret", true]) select { _x select 4 }))
};

// площадка: ровно, пусто, не вода, подальше от деревьев/домов/проводов; чем ближе к цели, тем лучше
SX_fnc_airLZ = {
    params ["_center", ["_radius", 260]];
    private _c = [_center select 0, _center select 1, 0];
    private _clear = SX_air_cfg get "lzClear";
    private _best = [];
    private _bestScore = -1e9;
    for "_i" from 0 to 39 do {
        private _p = if (_i == 0) then { _c } else { _c getPos [_radius * (0.15 + 0.85 * (_i / 39)) * (0.6 + random 0.4), random 360] };
        if (!surfaceIsWater _p) then {
            private _f = _p isFlatEmpty [_clear, -1, 0.13, _clear, 0, false, objNull];
            if (_f isNotEqualTo []) then {
                private _obst = count (nearestTerrainObjects [_p, ["TREE", "SMALL TREE", "HOUSE", "BUILDING", "POWER LINES", "TRANSMITTER", "CHURCH", "WALL", "ROCK"], 24, false, true]);
                private _score = -(_p distance2D _c) - _obst * 45;
                if (_score > _bestScore) then { _bestScore = _score; _best = _p };
            };
        };
    };
    if (_best isEqualTo []) then {
        // ровного места нет: хотя бы свободное от объектов
        private _e = _c findEmptyPosition [0, _radius, "B_Heli_Transport_01_F"];
        _best = if (_e isEqualTo [] || { surfaceIsWater _e }) then { _c } else { _e };
    };
    [_best select 0, _best select 1, 0]
};

SX_fnc_airStage = {
    params ["_job", "_stage", ["_note", ""]];
    _job set ["stage", _stage];
    _job set ["note", _note];
    _job set ["tStage", time];
    private _heli = _job get "heli";
    if (!isNull _heli) then { _heli setVariable ["SX_airStage", _stage, true] };
    [format ["%1 %2 %3", _job get "id", _stage, _note]] call SX_fnc_airLog;
    { [_job, _stage] call _x } forEach SX_airHooks;
};

SX_fnc_airOk = {
    params ["_heli"];
    alive _heli && { canMove _heli } && { alive driver _heli } && { fuel _heli > 0.03 }
};

// долететь до площадки у точки и сесть. Возвращает [удалось, площадка]
SX_fnc_airGoLand = {
    params ["_job", "_pos", "_mode"];
    private _heli = _job get "heli";
    private _cfg = SX_air_cfg;
    private _alt = _cfg get "alt";
    private _lz = [_pos, _cfg get "lzRadius"] call SX_fnc_airLZ;
    private _pad = createVehicle ["Land_HelipadEmpty_F", _lz, [], 0, "CAN_COLLIDE"];
    (_job get "pads") pushBack _pad;
    _job set ["lz", _lz];
    [_heli, "SX_fnc_airMoveCmd", [_heli, _lz, _alt]] call SX_fnc_airDo;

    // перелёт
    private _tStart = time;
    private _tStuck = time;
    private _dLast = _heli distance2D _lz;
    private _near = _dLast < (_cfg get "approach");
    while { !_near && { [_heli] call SX_fnc_airOk } && { !(_job get "abort") } && { time - _tStart < (_cfg get "flightMax") } } do {
        sleep 2;
        private _d = _heli distance2D _lz;
        if (_d < _dLast - 60) then { _dLast = _d; _tStuck = time };
        if (time - _tStuck > (_cfg get "stuck")) then {
            _tStuck = time;
            [format ["%1 нет продвижения, повтор приказа (до площадки %2 м)", _job get "id", round _d]] call SX_fnc_airLog;
            [_heli, "SX_fnc_airMoveCmd", [_heli, _lz, _alt]] call SX_fnc_airDo;
        };
        _near = _d < (_cfg get "approach");
    };
    if (!([_heli] call SX_fnc_airOk)) exitWith { [false, _lz] };
    if (_job get "abort") exitWith { [false, _lz] };

    // посадка
    [_heli, "SX_fnc_airLandCmd", [_heli, _mode]] call SX_fnc_airDo;
    private _t = time;
    private _re = time;
    private _changed = false;
    private _forced = false;
    private _down = false;
    while { !_down && { [_heli] call SX_fnc_airOk } && { time - _t < (_cfg get "landForce") + 45 } } do {
        sleep 1;
        _down = (isTouchingGround _heli) || { ((getPosATL _heli) select 2) < 1.2 && { (abs (speed _heli)) < 5 } };
        if (!_down) then {
            if (time - _re > (_cfg get "landRetry")) then {
                _re = time;
                [_heli, "SX_fnc_airLandCmd", [_heli, _mode]] call SX_fnc_airDo;
            };
            if (!_changed && { time - _t > (_cfg get "landAlt") }) then {
                _changed = true;
                _lz = [getPosATL _heli, 180] call SX_fnc_airLZ;          // ближайшая годная площадка под бортом
                private _pad2 = createVehicle ["Land_HelipadEmpty_F", _lz, [], 0, "CAN_COLLIDE"];
                (_job get "pads") pushBack _pad2;
                _job set ["lz", _lz];
                [format ["%1 смена площадки", _job get "id"]] call SX_fnc_airLog;
                [_heli, "SX_fnc_airMoveCmd", [_heli, _lz, 30]] call SX_fnc_airDo;
                sleep 8;
                [_heli, "SX_fnc_airLandCmd", [_heli, _mode]] call SX_fnc_airDo;
                _re = time;
            };
            if (!_forced && { time - _t > (_cfg get "landForce") }) then {
                _forced = true;
                [format ["%1 принудительное снижение", _job get "id"]] call SX_fnc_airLog;
                [_heli, "SX_fnc_airForceDown", [_heli]] call SX_fnc_airDo;
            };
        };
    };
    [_down && { [_heli] call SX_fnc_airOk } , _lz]
};

// посадить бойцов. Возвращает массив севших.
SX_fnc_airBoard = {
    params ["_job", "_units"];
    private _heli = _job get "heli";
    private _cfg = SX_air_cfg;
    private _seats = [_heli] call SX_fnc_airSeats;
    _units = _units select { alive _x && { lifeState _x != "INCAPACITATED" } };
    private _already = _units select { vehicle _x == _heli };
    private _free = (_seats - (count ((crew _heli) select { !(_x in _units) && { (assignedVehicleRole _x) param [0, ""] == "cargo" } }))) max 0;
    private _want = _already + ((_units - _already) select [0, (_free - count _already) max 0]);
    private _order = {
        private _byGrp = createHashMap;
        { private _k = netId (group _x); (_byGrp getOrDefault [_k, [], true]) pushBack _x } forEach (_want select { !isPlayer _x && { vehicle _x != _heli } });
        { [_y select 0, "SX_fnc_airBoardCmd", [_y, _heli]] call SX_fnc_airDo } forEach _byGrp;
    };
    call _order;
    private _players = _want select { isPlayer _x };
    if (_players isNotEqualTo []) then {
        ["Борт ждёт вас на площадке. Садитесь — взлёт, когда все на борту."] remoteExecCall ["hint", _players];
    };
    private _t = time;
    private _re = time;
    private _done = false;
    while { !_done && { [_heli] call SX_fnc_airOk } && { !(_job get "abort") } } do {
        sleep 2;
        _want = _want select { alive _x };
        private _left = _want select { vehicle _x != _heli };
        private _aiLeft = _left select { !isPlayer _x };
        private _plLeft = _left select { isPlayer _x };
        private _el = time - _t;
        if (time - _re > 20 && { _aiLeft isNotEqualTo [] }) then { _re = time; call _order };
        if (_el > (_cfg get "boardSoft")) then {
            { if (_x distance _heli < 60) then { [_x, "SX_fnc_airForceIn", [_x, _heli]] call SX_fnc_airDo } } forEach _aiLeft;
        };
        if (_el > (_cfg get "boardHard")) then {
            { if (_x distance _heli < 150) then { [_x, "SX_fnc_airForceIn", [_x, _heli]] call SX_fnc_airDo } } forEach _aiLeft;
            _aiLeft = [];                                       // кто дальше 150 м — остаётся
        };
        if (_el > (_cfg get "playerWait")) then { _plLeft = [] };
        // командир на борту сказал «взлетаем» — не ждём отставших
        if (_job getOrDefault ["go", false]) then { _aiLeft = []; _plLeft = [] };
        _done = (_aiLeft isEqualTo []) && { _plLeft isEqualTo [] };
    };
    sleep 2;
    _want select { alive _x && { vehicle _x == _heli } }
};

// высадить всех пассажиров задания
SX_fnc_airUnload = {
    params ["_job"];
    private _heli = _job get "heli";
    private _inside = (crew _heli) select { _x in (_job get "cargo") };
    private _away = (getPosATL _heli) getPos [28, (getDir _heli) + 90];
    private _byGrp = createHashMap;
    { private _k = netId (group _x); (_byGrp getOrDefault [_k, [], true]) pushBack _x } forEach (_inside select { !isPlayer _x });
    { [_y select 0, "SX_fnc_airUnloadCmd", [_y, _heli, _away]] call SX_fnc_airDo } forEach _byGrp;
    private _players = _inside select { isPlayer _x };
    if (_players isNotEqualTo []) then { ["Высадка! Покиньте борт."] remoteExecCall ["hint", _players] };
    private _t = time;
    waitUntil {
        sleep 1;
        private _still = (crew _heli) select { _x in _inside && { alive _x } };
        private _ai = _still select { !isPlayer _x };
        private _pl = _still select { isPlayer _x };
        ((_ai isEqualTo []) && { _pl isEqualTo [] || { time - _t > 30 } }) || { time - _t > 45 } || { !alive _heli }
    };
    _inside select { alive _x && { vehicle _x != _heli } }
};

SX_fnc_airRun = {
    params ["_job"];
    private _heli = _job get "heli";
    private _mode = _job get "mode";
    private _dest = _job get "dest";
    [_heli, "SX_fnc_airCrewSetup", [_heli, true]] call SX_fnc_airDo;
    private _ok = true;
    private _delivered = [];
    private _pending = (_job get "cargo") select { alive _x };
    private _lifts = 0;

    while { _ok && { _pending isNotEqualTo [] } && { _lifts < 4 } && { !(_job get "abort") } } do {
        _lifts = _lifts + 1;
        // 1. забрать людей
        private _outside = _pending select { vehicle _x != _heli };
        if (_outside isNotEqualTo []) then {
            private _c = getPosATL (_outside select 0);
            private _onGround = (isTouchingGround _heli) && { _heli distance2D _c < 120 };
            if (!_onGround) then {
                [_job, "pickup", format ["к группе, %1 м", round (_heli distance2D _c)]] call SX_fnc_airStage;
                private _r = [_job, _c, "GET IN"] call SX_fnc_airGoLand;
                _ok = _r select 0;
            };
        };
        if (!_ok) exitWith {};
        [_job, "board", format ["посадка, рейс %1", _lifts]] call SX_fnc_airStage;
        private _aboard = [_job, _pending] call SX_fnc_airBoard;
        if (_aboard isEqualTo []) exitWith { _ok = false; _job set ["note", "никто не сел"] };
        _job set ["go", false];
        // 2. перелёт и посадка
        [_job, "fly", format ["на борту %1, до точки %2 м", count _aboard, round (_heli distance2D _dest)]] call SX_fnc_airStage;
        private _r2 = [_job, _dest, "GET OUT"] call SX_fnc_airGoLand;
        if (!(_r2 select 0) && { !alive _heli || { !canMove _heli } }) exitWith { _ok = false };
        // 3. высадка (и при срыве посадки — где сели)
        [_job, "unload", ""] call SX_fnc_airStage;
        private _out = [_job] call SX_fnc_airUnload;
        _delivered append _out;
        if (_out isNotEqualTo []) then {
            private _pos = getPosATL _heli;
            private _side = if (_pending isEqualTo []) then { "" } else { [group (_pending select 0)] call NF_fnc_sideStr };
            private _witnesses = allPlayers select { _x distance2D _pos < 1200 };
            ["airlift", _pos, format ["Вертолёт доставил десант: %1 бойцов", count _out],
                [["side", _side], ["witnesses", count _witnesses], ["objs", [_heli] + _out], ["scale", 1]]
            ] call SX_fnc_event;
        };
        _pending = (_pending - _aboard) select { alive _x && { vehicle _x != _heli } };
        _ok = [_heli] call SX_fnc_airOk;
    };
    _job set ["delivered", _delivered];

    // 4. возврат борта
    if (_ok && { _job get "rtb" } && { [_heli] call SX_fnc_airOk }) then {
        [_job, "rtb", "возврат на базу"] call SX_fnc_airStage;
        private _r3 = [_job, _job get "home", "LAND"] call SX_fnc_airGoLand;
        if (_r3 select 0) then { [_heli, "SX_fnc_airEngine", [_heli, false]] call SX_fnc_airDo };
    };

    if (alive _heli) then { [_heli, "SX_fnc_airCrewSetup", [_heli, false]] call SX_fnc_airDo };
    if (!isNull _heli && {!alive _heli}) then {
        private _pos = getPosATL _heli;
        private _witnesses = allPlayers select { _x distance2D _pos < 3000 };
        ["crash", _pos, "Транспортный вертолёт потерян", [
            ["side", if ((_job get "cargo") isEqualTo []) then { "" } else { [group ((_job get "cargo") select 0)] call NF_fnc_sideStr }],
            ["witnesses", count _witnesses], ["objs", [_heli]], ["scale", 1]
        ]] call SX_fnc_event;
    };
    private _crewGroup = _job getOrDefault ["crewGroup", grpNull];
    if (!isNull _crewGroup) then {
        { _crewGroup setVariable [_x select 0, _x select 1, true] } forEach (_job getOrDefault ["crewNoHC", []]);
    };
    { deleteVehicle _x } forEach (_job get "pads");
    private _fine = _ok && { _delivered isNotEqualTo [] };
    [_job, if (_fine) then { "done" } else { "lost" }, format ["доставлено %1", count _delivered]] call SX_fnc_airStage;
    _heli setVariable ["SX_airJob", nil, true];
    _job set ["tEnd", time];
    private _cb = _job getOrDefault ["onDone", {}];
    [_job, _fine] call _cb;
};

SX_fnc_airlift = {
    params [["_heli", objNull], ["_cargo", []], ["_dest", [0, 0, 0]], ["_opts", createHashMap]];
    if (!isServer) exitWith { _this remoteExecCall ["SX_fnc_airlift", 2]; "" };
    if !("airlift" call SX_fnc_on) exitWith { "" };
    if (isNull _heli || { !([_heli] call SX_fnc_airOk) }) exitWith { "" };
    if ((_heli getVariable ["SX_airJob", ""]) != "") exitWith { "" };
    if (_cargo isEqualType grpNull) then { _cargo = units _cargo };
    _cargo = _cargo select { alive _x };
    if (_cargo isEqualTo []) exitWith { "" };
    private _id = format ["air%1", SX_airSeq];
    SX_airSeq = SX_airSeq + 1;
    private _job = createHashMapFromArray [
        ["id", _id], ["heli", _heli], ["cargo", _cargo], ["dest", [_dest select 0, _dest select 1, 0]],
        ["mode", _opts getOrDefault ["mode", "insert"]], ["rtb", _opts getOrDefault ["rtb", true]],
        ["home", _opts getOrDefault ["home", getPosATL _heli]], ["onDone", _opts getOrDefault ["onDone", {}]],
        ["by", _opts getOrDefault ["by", ""]], ["stage", "start"], ["note", ""], ["t0", time], ["tStage", time],
        ["pads", []], ["abort", false], ["go", false], ["lz", []]
    ];
    SX_airJobs set [_id, _job];
    _heli setVariable ["SX_airJob", _id, true];
    private _crewGroup = group (driver _heli);
    if (!isNull _crewGroup) then {
        private _flags = ["A3OPT_noTransfer", "A3OPT_noHC", "NF_noHC", "acex_headless_blacklist"];
        private _saved = _flags apply { [_x, _crewGroup getVariable [_x, false]] };
        _job set ["crewGroup", _crewGroup];
        _job set ["crewNoHC", _saved];
        [_crewGroup] call SX_fnc_noHC;
    };
    [_job] spawn SX_fnc_airRun;
    _id
};

SX_fnc_airAbort = {
    params ["_id"];
    if (!isServer) exitWith { _this remoteExecCall ["SX_fnc_airAbort", 2] };
    private _job = SX_airJobs getOrDefault [_id, createHashMap];
    if (count _job == 0) exitWith {};
    _job set ["abort", true];
};

// «взлетаем, не ждём отставших»
SX_fnc_airGo = {
    params ["_heli"];
    if (!isServer) exitWith { _this remoteExecCall ["SX_fnc_airGo", 2] };
    private _job = SX_airJobs getOrDefault [_heli getVariable ["SX_airJob", ""], createHashMap];
    if (count _job > 0) then { _job set ["go", true] };
};

// текст о состоянии борта — для ответов штаба и рации
SX_fnc_airStatus = {
    params ["_heli", ["_from", []]];
    private _job = SX_airJobs getOrDefault [_heli getVariable ["SX_airJob", ""], createHashMap];
    if (count _job == 0) exitWith { "" };
    private _st = _job get "stage";
    private _lz = _job get "lz";
    private _ref = if (_from isEqualTo []) then { _lz } else { _from };
    private _dist = if (_ref isEqualTo []) then { 0 } else { _heli distance2D _ref };
    private _km = (round (_dist / 100)) / 10;
    private _eta = ceil ((_dist / (SX_air_cfg get "speed") + 40) / 60);
    switch (_st) do {
        case "pickup": { format ["борт идёт за вами, %1 км, подлётное время около %2 мин", _km, _eta] };
        case "board":  { "борт на площадке, ждёт посадки" };
        case "fly":    { format ["борт с десантом в воздухе, до площадки %1 км, около %2 мин", _km, _eta] };
        case "unload": { "борт на площадке, идёт высадка" };
        case "rtb":    { "борт возвращается на базу" };
        default        { "" };
    }
};

// ---------- подбор борта ----------
if (isNil "SX_air_classes") then {
    // запасные списки транспортных вертолётов; первый существующий класс. Сценарий может заменить через SX_air_classes.
    SX_air_classes = createHashMapFromArray [
        ["WEST", ["RHS_UH60M", "RHS_UH60M_d", "CUP_B_UH60M_US", "UK3CB_BAF_Merlin_HC3_18", "RHS_CH_47F", "B_Heli_Transport_01_F", "B_Heli_Transport_03_F"]],
        ["EAST", ["RHS_Mi8mt_vvsc", "RHS_Mi8mt_vvs", "CUP_O_Mi8_RU", "RHS_Mi8AMT_vvsc", "O_Heli_Light_02_unarmed_F", "O_Heli_Transport_04_covered_F"]],
        ["GUER", ["I_Heli_Transport_02_F", "I_Heli_light_03_unarmed_F"]]
    ];
};

SX_fnc_airSideObj = {
    params ["_s"];
    switch (toUpper _s) do { case "WEST": { SX_sideW }; case "EAST": { SX_sideE }; case "GUER": { SX_sideG }; default { civilian } }
};

// свободный транспортный борт стороны с экипажем ИИ и нужным числом мест; ближайший к точке
SX_fnc_airFindFree = {
    params ["_sideStr", "_pos", "_need"];
    private _side = [_sideStr] call SX_fnc_airSideObj;
    private _c = (vehicles select {
        _x isKindOf "Helicopter" && { alive _x } && { side group driver _x == _side } && { !isPlayer driver _x }
        && { (_x getVariable ["SX_airJob", ""]) == "" } && { [_x] call SX_fnc_airOk }
        && { !(_x getVariable ["SX_airNoLift", false]) } && { ([_x] call SX_fnc_airSeats) >= (_need min 6) }
        && { !(unitIsUAV _x) }
    });
    if (_c isEqualTo []) exitWith { objNull };
    _c = [_c, [], { _x distance2D _pos }, "ASCEND"] call BIS_fnc_sortBy;
    _c select 0
};

// поднять борт с базы стороны
SX_fnc_airSpawn = {
    params ["_sideStr", "_home"];
    private _fallback = switch (toUpper _sideStr) do {
        case "WEST": { "B_Heli_Transport_01_F" };
        case "EAST": { "O_Heli_Light_02_unarmed_F" };
        default { "I_Heli_Transport_02_F" };
    };
    private _classes = (SX_air_classes getOrDefault [toUpper _sideStr, []]) + [_fallback];
    private _cls = [_classes] call NF_fnc_firstClass;
    if (_cls == "") exitWith { objNull };
    private _p = [_home, 200] call SX_fnc_airLZ;
    private _heli = createVehicle [_cls, _p, [], 0, "NONE"];
    private _grp = createGroup [[_sideStr] call SX_fnc_airSideObj, true];
    createVehicleCrew _heli;
    (crew _heli) joinSilent _grp;
    _grp addVehicle _heli;
    _heli setVariable ["SX_airSpawned", true, true];
    _grp setVariable ["SX_role", "airlift", true];
    [format ["поднят борт %1 для %2", _cls, _sideStr]] call SX_fnc_airLog;
    _heli
};

// заявка «нужен борт»: находит или поднимает вертолёт и ставит задание. Возвращает ["ok"|"error", текст].
SX_fnc_airOrder = {
    params ["_sideStr", "_group", "_destPos", ["_mode", "insert"]];
    [_sideStr, _group, _destPos, _mode, "генерал"] call SX_fnc_airRequest
};

SX_fnc_airRequest = {
    params ["_sideStr", "_cargoGrp", "_dest", ["_mode", "insert"], ["_by", ""]];
    if (!isServer) exitWith { ["error", "заявка на борт принимается сервером"] };
    if !("airlift" call SX_fnc_on) exitWith { ["error", "воздушный десант выключен"] };
    private _units = (units _cargoGrp) select { alive _x };
    if (_units isEqualTo []) exitWith { ["error", "в группе нет живых бойцов"] };
    private _from = getPosATL (leader _cargoGrp);
    private _home = if (!isNil "SX_fnc_basePos") then { [_sideStr] call SX_fnc_basePos } else { _from };
    private _heli = [_sideStr, _from, count _units] call SX_fnc_airFindFree;
    private _spawned = false;
    if (isNull _heli) then { _heli = [_sideStr, _home] call SX_fnc_airSpawn; _spawned = true };
    if (isNull _heli) exitWith { ["error", "свободных бортов нет и поднять с базы нечего"] };
    private _opts = createHashMapFromArray [["mode", _mode], ["rtb", true], ["home", _home], ["by", _by]];
    if (_spawned) then {
        // поднятый под задание борт после возврата убирается, чтобы не копить технику
        _opts set ["onDone", {
            params ["_job", "_ok"];
            private _h = _job get "heli";
            [_h] spawn {
                params ["_h"];
                sleep 120;
                if (alive _h && { (_h getVariable ["SX_airJob", ""]) == "" } && { (allPlayers findIf { _x distance _h < 400 }) < 0 }) then {
                    { deleteVehicle _x } forEach crew _h;
                    deleteVehicle _h;
                };
            };
        }];
    };
    // эвакуация: везём на базу, если точка не названа
    private _to = if (_mode == "extract" && { _dest isEqualTo [] }) then { _home } else { _dest };
    private _id = [_heli, _units, _to, _opts] call SX_fnc_airlift;
    if (_id == "") exitWith { ["error", "борт не может принять задание"] };
    private _d = _heli distance2D _from;
    private _eta = ceil ((_d / (SX_air_cfg get "speed") + 60) / 60);
    private _name = getText (configFile >> "CfgVehicles" >> typeOf _heli >> "displayName");
    ["ok", format ["%1 вышел к вам: %2 км, подлётное время около %3 мин. Мест %4.", _name, (round (_d / 100)) / 10, _eta, [_heli] call SX_fnc_airSeats]]
};
