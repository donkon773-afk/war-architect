// «Южный крест · Фронт» — побочные поручения оперативного отдела у линии фронта и в ближнем тылу.
// Сюжетные цепочки Напфа (дело, улики, разведданные) убраны; места считаются от игроков, линии фронта и NF_towns/SX_poi.

NF_fnc_misSafePos = {
    params ["_c", ["_min", 0], ["_max", 100], ["_objDist", 4], ["_grad", 0.3]];
    if (!isNil "SX_fnc_landPos" && {_min <= 0}) then {
        private _lp = [_c, _max, _objDist, _grad] call SX_fnc_landPos;
        if (_lp isNotEqualTo [] && {!([_lp, false] call NF_fnc_misOnRunway)}) exitWith { _lp };
    };
    private _p = [_c, _min, _max, _objDist, 0, _grad, 0, [], [[0, 0, 0], [0, 0, 0]]] call BIS_fnc_findSafePos;
    if ((_p select 0) == 0 && {(_p select 1) == 0}) exitWith { [] };
    [_p select 0, _p select 1, 0]
};

// [точка, начало отрезка, конец отрезка] → расстояние от точки до отрезка на плоскости
NF_fnc_misSegDist = {
    params ["_p", "_a", "_b"];
    private _ax = _a select 0;
    private _ay = _a select 1;
    private _dx = (_b select 0) - _ax;
    private _dy = (_b select 1) - _ay;
    private _l2 = _dx * _dx + _dy * _dy;
    private _t = 0;
    if (_l2 > 0) then { _t = (((((_p select 0) - _ax) * _dx) + (((_p select 1) - _ay) * _dy)) / _l2) max 0 min 1 };
    _p distance2D [_ax + _t * _dx, _ay + _t * _dy]
};

// → отрезки полос и рулёжек карты: [[начало, конец, полуширина запрета], ...] (из CfgWorlds, считается один раз)
NF_fnc_misRunways = {
    if (!isNil "NF_mis_runways") exitWith { NF_mis_runways };
    private _segs = [];
    private _w = configFile >> "CfgWorlds" >> worldName;
    private _ports = [_w] + ("true" configClasses (_w >> "SecondaryAirports"));
    {
        private _port = _x;
        private _ip = getArray (_port >> "ilsPosition");
        private _id = getArray (_port >> "ilsDirection");
        if (count _ip >= 2 && {count _id >= 3} && {(_ip select 0) isEqualType 0} && {(_id select 0) isEqualType 0} && {(_id select 2) isEqualType 0}) then {
            private _dx = _id select 0;
            private _dz = _id select 2;
            private _n = sqrt (_dx * _dx + _dz * _dz);
            if (_n > 0) then {
                _dx = _dx / _n;
                _dz = _dz / _n;
                _segs pushBack [
                    [(_ip select 0) - _dx * 2500, (_ip select 1) - _dz * 2500],
                    [(_ip select 0) + _dx * 2500, (_ip select 1) + _dz * 2500],
                    70
                ];
            };
        };
        {
            private _t = getArray (_port >> _x);
            if ((count _t) >= 4 && {(_t findIf { !(_x isEqualType 0) }) < 0}) then {
                for "_i" from 0 to ((count _t) - 4) step 2 do {
                    _segs pushBack [[_t select _i, _t select (_i + 1)], [_t select (_i + 2), _t select (_i + 3)], 40];
                };
            };
        } forEach ["ilsTaxiIn", "ilsTaxiOff"];
    } forEach _ports;
    NF_mis_runways = _segs;
    _segs
};

// [позиция, учитывать покрытие] → позиция на полосе, рулёжке или бетоне?
NF_fnc_misOnRunway = {
    params ["_p", ["_surf", true]];
    private _hit = false;
    if (_surf) then {
        private _st = toLower (surfaceType _p);
        _hit = ((_st find "concrete") >= 0) || {(_st find "asphalt") >= 0} || {(_st find "tarmac") >= 0} || {(_st find "runway") >= 0};
    };
    if (_hit) exitWith { true };
    ((call NF_fnc_misRunways) findIf { ([_p, _x select 0, _x select 1] call NF_fnc_misSegDist) < (_x select 2) }) >= 0
};

// [центр, мин, макс, до предметов, [[позиция, не ближе], ...]] → место у базы: ровно, не полоса, не дорога
NF_fnc_misBaseSpot = {
    params ["_c", "_min", "_max", ["_objDist", 6], ["_avoid", []]];
    private _res = [];
    for "_i" from 1 to 40 do {
        private _k = 1 + (floor (_i / 14)) * 0.75;
        private _p = [_c, _min, _max * _k, _objDist, 0.2] call NF_fnc_misSafePos;
        if (_p isNotEqualTo [] && {!([_p] call NF_fnc_misOnRunway)} && {!isOnRoad _p} && {(_avoid findIf { ((_x select 0) distance2D _p) < (_x select 1) }) < 0}) exitWith { _res = _p };
    };
    if (_res isEqualTo []) then {
        for "_i" from 1 to 20 do {
            private _p = [_c, _min, _max * 2.5, 3, 0.4] call NF_fnc_misSafePos;
            if (_p isNotEqualTo [] && {!([_p, false] call NF_fnc_misOnRunway)}) exitWith { _res = _p };
        };
    };
    if (_res isEqualTo []) then {
        private _q = _c getPos [_min + random (_max - _min), random 360];
        if (!isNil "SX_fnc_landPos") then {
            private _lp = [_q, 300, 4, 0.35] call SX_fnc_landPos;
            if (_lp isNotEqualTo []) then { _q = _lp };
        };
        _res = [_q select 0, _q select 1, 0];
    };
    _res
};

// [центр, радиус, свободныйРадиус, наклон] → сухая ровная точка не на полосе
NF_fnc_misLandPos = {
    params ["_c", ["_r", 300], ["_clear", 5], ["_grad", 0.3]];
    private _p = [];
    if (!isNil "SX_fnc_landPos") then { _p = [_c, _r, _clear, _grad] call SX_fnc_landPos };
    if (_p isNotEqualTo [] && {!([_p, false] call NF_fnc_misOnRunway)}) exitWith { _p };
    [_c, 15, _r, _clear, _grad] call NF_fnc_misSafePos
};

// Группа игроков (без опоры на глобальную NF_playerGroup из прежнего побега)
NF_fnc_misPlayerGroup = {
    private _pls = (call NF_fnc_utilPlayers) select { alive _x && {(side group _x) == SX_sideW} };
    if (_pls isNotEqualTo []) exitWith { group (_pls select 0) };
    private _all = call NF_fnc_utilPlayers;
    if (_all isNotEqualTo []) exitWith { group (_all select 0) };
    grpNull
};

// Точка опоры для выбора целей поручений: живой игрок коалиции либо офицер штаба / база Перта
NF_fnc_misAnchor = {
    private _pls = (call NF_fnc_utilPlayers) select { alive _x && {(side group _x) == SX_sideW} };
    if (_pls isNotEqualTo []) exitWith { getPosATL (_pls select 0) };
    if (!isNull (missionNamespace getVariable ["NF_jobHQ", objNull])) exitWith { getPosATL NF_jobHQ };
    "WEST" call NF_fnc_basePos
};

// Виды поручений у линии фронта и в ближнем тылу (расстояния рассчитаны под карту Australia 40 км)
NF_jobTypes = [
    ["recon",   "Разведка переднего края",   "Выйдите в отмеченный квадрат у линии фронта, осмотрите позиции противника и удержитесь минуту для привязки целей.", "recon",   "air",      160],
    ["ambush",  "Перехват на трассе",        "Устройте засаду на патрульную машину противника у отмеченного участка дороги и уничтожьте группу.",                 "ambush",  "light",    200],
    ["strike",  "Огневая точка противника",  "Уничтожьте полевой склад боеприпасов и расчёт охранения противника вблизи линии фронта.",                           "strike",  "arty",     220],
    ["pilot",   "Сбитый экипаж",             "Найдите выжившего лётчика у места вынужденной посадки и доставьте его к офицеру штаба.",                            "escort",  "air",      190],
    ["evac",    "Сопровождение связного",    "Заберите связного с придорожной стоянки и сопроводите его живым к оперативному отделу.",                            "escort",  "man",      130],
    ["kit",     "Медицинский груз",          "Заберите уцелевший контейнер с медикаментами в прифронтовом посёлке и доставьте его на базу.",                      "parcel",  "man",      120],
    ["mail",    "Фельдъегерская сумка",      "На посту связи остались рабочие сводки. Заберите сумку и передайте офицеру штаба.",                                 "parcel",  "eng",      90],
    ["survey",  "Снятие показаний датчика",  "Снимите данные с полевого датчика в отмеченной точке у фронта и сдайте носитель в штаб.",                           "parcel",  "eng",      110],
    ["repair",  "Эвакуация бронемашины",     "Найдите повреждённую машину связистов у дороги, проведите полевой ремонт и пригоните её на базу.",                  "vehicle", "light",    170],
    ["truck",   "Возврат грузовика снабжения","Исправный грузовик остался в серой зоне. Доставьте именно эту машину к штабу.",                                    "vehicle", "eng",      160],
    ["tower",   "Ретранслятор связи",        "Прибудьте к отмеченной вышке связи и обеспечьте её переход под контроль коалиции.",                                 "tower",   "static",   150],
    ["depot",   "Захват полевого склада",    "Выйдите к полевому складу противника и удержите район до перехода склада под контроль коалиции.",                   "depot",   "a_ground", 200],
    ["flight",  "Приём борта снабжения",     "Встречайте транспортный борт на аэродроме базы и охраняйте стоянку до окончания разгрузки.",                        "flight",  "a_air",    140],
    ["clinic",  "Операция «Полевой госпиталь»","Заберите медукладку на первой точке, передайте врачу в другом населённом пункте и вывезите его в штаб.",          "operation","man",     320],
    ["archive", "Операция «Журнал связи»",   "Заберите блок записи на узле связи, встретьте инженера на второй точке и доставьте его к офицеру штаба.",           "operation","eng",     280]
];

// Совместимость со старыми вызовами расчёта ценности поручения (ops.sqf / menu.sqf)
NF_fnc_jobIntel = {
    params ["_offer"];
    private _key = _offer select 1;
    private _def = (missionNamespace getVariable ["NF_opDefs", createHashMap]) getOrDefault [_key, []];
    private _deep = (_def param [2, ""]) == "edeep";
    private _points = if (_deep) then { 4 } else {
        if ((_offer select 7) in ["night", "op", "air"]) then { 3 } else { [1, 2] select (_def isNotEqualTo []) }
    };
    if ((_offer select 8) == "coalition") then { 2 * (_offer param [11, _points]) } else { _points }
};

if (isServer) then {
    // параметр лобби SX_jobs: 0 — «только война» (AW_warOnly); по умолчанию то, что задал сценарий конструктора
    if (!isNil "SX_fnc_param") then {
        AW_warOnly = (["SX_jobs", [1, 0] select (missionNamespace getVariable ["AW_warOnly", false])] call SX_fnc_param) == 0;
    };
    // клиентам: отдельная переменная — aw_scenario.sqf на клиенте снова ставит AW_warOnly из сценария и затёр бы JIP-значение
    AW_warOnlyNow = missionNamespace getVariable ["AW_warOnly", false];
    publicVariable "AW_warOnlyNow";
    NF_jobBoard = [];
    NF_jobOpen = createHashMap;
    NF_jobSerial = 0;
    NF_jobReqQueue = [];
    NF_rep = 10;
    publicVariable "NF_rep";
    NF_jobHQ = objNull;
    NF_jobMedic = objNull;
    NF_jobStarted = false;
    NF_jobCleanup = [];

    // Владелец точки по сетке фронта (если модуль фронта ещё не готов — по ближайшему городу)
    NF_fnc_jobOwnerAt = {
        params ["_p"];
        if (!isNil "NF_fnc_ownerAt") exitWith { _p call NF_fnc_ownerAt };
        private _best = ["WEST", 1e9];
        {
            private _d = (_x select 1) distance2D _p;
            if (_d < (_best select 1)) then { _best = [_x select 2, _d] };
        } forEach NF_towns;
        _best select 0
    };

    // Расстояние до линии фронта (если нет NF_fnc_frontDist — оценка по границе городов разных сторон)
    NF_fnc_jobFrontDist = {
        params ["_p"];
        if (!isNil "NF_fnc_frontDist") exitWith { [_p, _p call NF_fnc_ownerAt] call NF_fnc_frontDist };   // [позиция, сторона]
        private _own = [_p] call NF_fnc_jobOwnerAt;
        private _dMin = 1e9;
        {
            if ((_x select 2) != _own) then {
                private _d = ((_x select 1) distance2D _p) * 0.5;
                if (_d < _dMin) then { _dMin = _d };
            };
        } forEach NF_towns;
        _dMin
    };

    // Точка у линии фронта в разумном радиусе от игрока/базы: _wantSide = "WEST" | "EAST" | "" (любая)
    NF_fnc_jobFrontSpot = {
        params [["_wantSide", ""], ["_needRoad", false]];
        private _anchor = call NF_fnc_misAnchor;
        private _base = "WEST" call NF_fnc_basePos;
        private _pts = [];
        if (!isNil "NF_fnc_frontPoints") then {
            _pts = ([] call NF_fnc_frontPoints) select {
                _x isEqualType [] && {count _x >= 2} && {(_x distance2D _anchor) < 19000} && {(_x distance2D _base) > 1400}
            };
        };
        private _cand = [];
        if (_pts isNotEqualTo []) then {
            private _shuf = _pts call BIS_fnc_arrayShuffle;
            {
                if (count _cand >= 8) exitWith {};
                private _probe = _x getPos [250 + random 1400, random 360];
                private _lp = [_probe, 450, 5, 0.3] call NF_fnc_misLandPos;
                if (_lp isNotEqualTo [] && {(_lp distance2D _base) > 1400}) then {
                    private _ow = [_lp] call NF_fnc_jobOwnerAt;
                    if (_wantSide == "" || {_ow == _wantSide}) then {
                        if (_needRoad) then {
                            private _rds = _lp nearRoads 700;
                            if (_rds isNotEqualTo []) then { _cand pushBack (getPosATL (selectRandom _rds)) };
                        } else {
                            _cand pushBack _lp;
                        };
                    };
                };
            } forEach _shuf;
        };
        if (_cand isEqualTo []) then {
            private _towns = (NF_towns call BIS_fnc_arrayShuffle) select {
                private _tp = _x select 1;
                private _ow = [_tp] call NF_fnc_jobOwnerAt;
                (_tp distance2D _base) > 1500 && {(_tp distance2D _anchor) < 20000} &&
                {_wantSide == "" || {_ow == _wantSide}} && {([_tp] call NF_fnc_jobFrontDist) < 9000}
            };
            if (_towns isEqualTo []) then {
                _towns = NF_towns select { ((_x select 1) distance2D _base) > 1500 && {((_x select 1) distance2D _anchor) < 22000} };
            };
            if (_towns isNotEqualTo []) then {
                private _tp = (selectRandom _towns) select 1;
                private _lp = [_tp, 550, 5, 0.3] call NF_fnc_misLandPos;
                if (_lp isNotEqualTo []) then {
                    if (_needRoad) then {
                        private _rds = _lp nearRoads 800;
                        if (_rds isNotEqualTo []) then { _cand pushBack (getPosATL (selectRandom _rds)) } else { _cand pushBack _lp };
                    } else {
                        _cand pushBack _lp;
                    };
                };
            };
        };
        if (_cand isEqualTo []) exitWith { [] };
        selectRandom _cand
    };

    // Населённый пункт или место SX_poi на нашей или прифронтовой стороне (масштаб Австралии — до 18 км)
    NF_fnc_jobTown = {
        params ["_exclude"];
        private _anchor = call NF_fnc_misAnchor;
        private _base = "WEST" call NF_fnc_basePos;
        private _pool = [];
        {
            _x params ["_nm", "_tp"];
            if (_nm != _exclude && {(_tp distance2D _base) > 1200} && {(_tp distance2D _anchor) < 18500}) then {
                private _ow = [_tp] call NF_fnc_jobOwnerAt;
                private _fd = [_tp] call NF_fnc_jobFrontDist;
                if (_ow == "WEST" || {_fd < 5500}) then { _pool pushBack [_nm, _tp] };
            };
        } forEach NF_towns;
        if (!isNil "SX_poi") then {
            {
                _x params ["_kind", "_nm", "_tp"];
                if (_kind in ["roadhouse", "airstrip", "camp", "industry"] && {_nm != _exclude} &&
                    {(_tp distance2D _base) > 1200} && {(_tp distance2D _anchor) < 18500}) then {
                    if (([_tp] call NF_fnc_jobOwnerAt) == "WEST" || {([_tp] call NF_fnc_jobFrontDist) < 5000}) then {
                        _pool pushBack [_nm, _tp];
                    };
                };
            } forEach SX_poi;
        };
        if (_pool isEqualTo []) then {
            _pool = (NF_towns select { (_x select 0) != _exclude && {((_x select 1) distance2D _base) > 1000} }) apply { [_x select 0, _x select 1] };
        };
        if (_pool isEqualTo []) exitWith { ["Перт", [5445, 18695]] };
        selectRandom _pool
    };

    // Запись события поручения в общую шину мира SX_fnc_event
    NF_fnc_jobBusEvent = {
        params ["_kind", "_pos", "_text", ["_objs", []], ["_open", false], ["_scale", 1]];
        if (isNil "SX_fnc_event") exitWith { createHashMap };
        private _liveObjs = _objs select { !isNull _x };
        private _wit = { alive _x && {(_x distance2D _pos) < 650} } count allUnits;
        [_kind, _pos, _text, [
            ["side", "WEST"],
            ["witnesses", _wit],
            ["objs", _liveObjs],
            ["scale", _scale],
            ["open", _open]
        ]] call SX_fnc_event
    };

    // Цели вышек, складов, рейсов и боевых выходов у линии фронта
    NF_fnc_jobTarget = {
        params ["_mode", ["_key", ""]];
        private _pool = switch (_mode) do {
            case "tower": { (missionNamespace getVariable ["NF_towers", []]) select {
                (_x getOrDefault ["side", ""]) != "WEST" && {alive (_x getOrDefault ["obj", objNull])} } };
            case "depot": { (missionNamespace getVariable ["NF_depots", []]) select {
                !(_x get "main") && {_x get "alive"} && {(_x get "side") == "EAST"} } };
            default { [] };
        };
        if (_mode find "x_" == 0) exitWith {
            if (isNil "NF_fnc_opTarget") exitWith { [] };
            [_mode, _key] call NF_fnc_opTarget
        };
        if (_mode == "flight") exitWith {
            if (isNil "NF_fnc_supplyPlane") exitWith { [] };
            private _plane = "WEST" call NF_fnc_supplyPlane;
            if (isNull _plane || {!(("WEST" call NF_fnc_supplyState) in ["inbound", "landing", "unloading"])}) exitWith { [] };
            private _bp = "WEST" call NF_fnc_basePos;
            [_bp call NF_fnc_placeName, _bp, _plane]
        };
        if (_mode in ["tower", "depot"]) exitWith {
            if (_pool isEqualTo []) exitWith { [] };
            private _anchor = call NF_fnc_misAnchor;
            private _nearPool = _pool select { ((_x get "pos") distance2D _anchor) < 22000 };
            private _site = selectRandom ([_pool, _nearPool] select (_nearPool isNotEqualTo []));
            [(_site get "pos") call NF_fnc_placeName, _site get "pos", _site]
        };
        if (_mode in ["recon", "strike"]) exitWith {
            private _fp = ["EAST", false] call NF_fnc_jobFrontSpot;
            if (_fp isEqualTo []) exitWith { [] };
            [_fp call NF_fnc_placeName, _fp, objNull]
        };
        if (_mode == "ambush") exitWith {
            private _fp = ["EAST", true] call NF_fnc_jobFrontSpot;
            if (_fp isEqualTo []) then { _fp = ["", true] call NF_fnc_jobFrontSpot };
            if (_fp isEqualTo []) exitWith { [] };
            [_fp call NF_fnc_placeName, _fp, objNull]
        };
        if (_key in ["pilot", "survey", "truck"]) exitWith {
            private _fp = ["", _key == "truck"] call NF_fnc_jobFrontSpot;
            if (_fp isEqualTo []) exitWith { [] };
            [_fp call NF_fnc_placeName, _fp, objNull]
        };
        private _town = [""] call NF_fnc_jobTown;
        private _p = [_town select 1, 320, 4, 0.35] call NF_fnc_misLandPos;
        if (_p isEqualTo []) exitWith { [] };
        [_town select 0, _p, objNull]
    };

    NF_fnc_jobOffers = {
        params [["_urgent", false]];
        if (missionNamespace getVariable ["AW_warOnly", false]) exitWith {};
        NF_jobBoard = NF_jobBoard select { time < (_x select 9) };
        private _types = NF_jobTypes call BIS_fnc_arrayShuffle;
        private _n = { (_x select 7) == "job" } count NF_jobBoard;
        private _busy = (values NF_jobOpen) apply { (_x get "offer") select 1 };
        {
            _x params ["_key", "_title", "_story", "_mode", "_pool", "_pay"];
            private _slot = if (!isNil "NF_fnc_opSlot") then { [_key, _mode] call NF_fnc_opSlot } else { if (_mode == "operation") then { "op" } else { "job" } };
            if (_slot in ["air", "night"]) then { continue };
            private _tag = if (_urgent) then { "urgent" } else { _slot };
            if ((_slot == "op" && {_urgent || {NF_jobBoard findIf { (_x select 7) == "op" } >= 0}}) ||
                {_slot == "job" && {_n >= 5} && {!_urgent || {NF_jobBoard findIf { (_x select 8) == "job" } < 0}}} || {_key in _busy} ||
                {NF_jobBoard findIf { (_x select 1) == _key } >= 0}) then { continue };
            private _target = [_mode, _key] call NF_fnc_jobTarget;
            if (_target isEqualTo []) then { continue };
            if (_urgent && {_n >= 5}) then {
                NF_jobBoard deleteAt (NF_jobBoard findIf { (_x select 8) == "job" });
                _n = _n - 1;
            };
            NF_jobSerial = NF_jobSerial + 1;
            private _id = format ["NF_contract_%1", NF_jobSerial];
            NF_jobBoard pushBack [_id, _key, _title, _story, _target select 1, _pool, _pay, _slot, _tag, time + 480 + 120 * _n + random 120, _target select 0];
            NF_jobRefs set [_id, _target select 2];
            if (_slot == "job") then { _n = _n + 1 };
            if (_urgent) exitWith {};
        } forEach _types;
        private _keep = NF_jobBoard apply { _x select 0 };
        { if !(_x in _keep) then { NF_jobRefs deleteAt _x } } forEach (keys NF_jobRefs);
        publicVariable "NF_jobBoard";
    };

    // Серверный API постановки заявки штаба в очередь (сохранена сигнатура без NF_case)
    NF_fnc_jobRequest = {
        params [["_key", "", [""]], ["_text", "", [""]], ["_points", 0, [0]]];
        if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith { false };
        if (NF_winner != "" || {_text == ""} || {NF_jobTypes findIf { (_x select 0) == _key } < 0}) exitWith { false };
        if (NF_jobReqQueue findIf { (_x select 0) == _key } >= 0 || {(values NF_jobOpen) findIf { ((_x get "offer") select 1) == _key } >= 0}) exitWith { false };
        NF_jobReqQueue pushBack [_key, _text, round _points];
        true
    };

    NF_fnc_jobPostRequests = {
        if (NF_jobReqQueue isEqualTo []) exitWith {};
        {
            _x params ["_key", "_text", "_points"];
            private _i = NF_jobBoard findIf { (_x select 1) == _key };
            if (_i >= 0 && {((NF_jobBoard select _i) select 8) == "coalition"}) then { continue };
            private _ti = NF_jobTypes findIf { (_x select 0) == _key };
            if (_ti < 0) then { continue };
            private _type = NF_jobTypes select _ti;
            _type params ["", "_title", "_story", "_mode", "_pool", "_pay"];
            private _slot = if (!isNil "NF_fnc_opSlot") then { [_key, _mode] call NF_fnc_opSlot } else { "job" };
            if (!isNil "NF_fnc_opMay" && {([objNull, _slot] call NF_fnc_opMay) != ""}) then { continue };
            private _row = [];
            if (_i >= 0) then { _row = NF_jobBoard select _i } else {
                private _cap = switch (_slot) do { case "op": { 1 }; case "air": { 4 }; case "night": { 3 }; default { 5 } };
                private _full = { (_x select 7) == _slot } count NF_jobBoard >= _cap;
                private _replace = NF_jobBoard findIf { (_x select 7) == _slot && {(_x select 8) != "coalition"} };
                if (_full && {_replace < 0}) exitWith {};
                private _target = [_mode, _key] call NF_fnc_jobTarget;
                if (_target isNotEqualTo []) then {
                    if (_full) then { NF_jobBoard deleteAt _replace };
                    NF_jobSerial = NF_jobSerial + 1;
                    private _id = format ["NF_contract_%1", NF_jobSerial];
                    _row = [_id, _key, _title, _story, _target select 1, _pool, _pay, _slot, _slot, time + 1800, _target select 0];
                    NF_jobBoard pushBack _row;
                    NF_jobRefs set [_id, _target select 2];
                };
            };
            if (_row isEqualTo []) then { continue };
            private _base = [_row] call NF_fnc_jobIntel;
            if (_points > 0) then { _base = (_points max 1) min 5 };
            _row set [3, _text + " — " + _story];
            _row set [8, "coalition"];
            _row set [9, time + 1800];
            _row set [11, _base];
            publicVariable "NF_jobBoard";
        } forEach +NF_jobReqQueue;
    };

    NF_fnc_jobAuthorized = {
        params ["_pl"];
        alive _pl && {isPlayer _pl} && {(side group _pl) == SX_sideW} &&
        {!isRemoteExecuted || {owner _pl == remoteExecutedOwner}} && {NF_winner == ""}
    };

    NF_fnc_jobActor = {
        params ["_pos", "_pilot"];
        private _sp = [_pos, 80, 3, 0.35] call NF_fnc_misLandPos;
        if (_sp isEqualTo []) then { _sp = _pos };
        private _cls = if (_pilot) then {
            [["B_Helipilot_F", "B_Pilot_F", "B_Soldier_F"]] call NF_fnc_firstClass
        } else {
            [["B_medic_F", "B_Soldier_lite_F", "B_Soldier_F"]] call NF_fnc_firstClass
        };
        private _g = createGroup [SX_sideW, true];
        private _u = [_g, [_cls, _sp, [], 2, "NONE"]] call NF_fnc_utilCreateMan;
        private _objs = [];
        if (!isNull _u) then {
            [_u, "removeAllWeapons", []] call NF_fnc_netCall;
            [_u, "setCaptive", true] call NF_fnc_netCall;
            _u setVariable ["NF_npcRole", ["special", "pilot"] select _pilot, true];
            [_u, "doStop", []] call NF_fnc_netCall;
            _objs pushBack _u;
            if (_pilot) then {
                private _wCls = [["Land_Wreck_Heli_Attack_01_F", "Land_Wreck_HMMWV_F"]] call NF_fnc_firstClass;
                private _wp = [_sp getPos [18 + random 15, random 360], 35, 5, 0.35] call NF_fnc_misLandPos;
                if (_wCls != "" && {_wp isNotEqualTo []}) then {
                    private _wr = createVehicle [_wCls, _wp, [], 0, "NONE"];
                    _objs pushBack _wr;
                };
            };
        };
        [_u, _objs]
    };

    // Создание отряда противника для боевых поручений у фронта (разведка, засада, удар по складу)
    NF_fnc_jobEnemyGroup = {
        params ["_pos", ["_count", 4], ["_patrol", 80]];
        private _g = createGroup [SX_sideE, true];
        private _menCls = [
            [["O_Soldier_SL_F", "O_Soldier_F"]] call NF_fnc_firstClass,
            [["O_Soldier_AR_F", "O_Soldier_F"]] call NF_fnc_firstClass,
            [["O_Soldier_LAT_F", "O_Soldier_F"]] call NF_fnc_firstClass,
            [["O_Soldier_F"]] call NF_fnc_firstClass,
            [["O_medic_F", "O_Soldier_F"]] call NF_fnc_firstClass
        ];
        private _units = [];
        for "_i" from 0 to (_count - 1) do {
            private _c = _menCls select (_i mod (count _menCls));
            if (_c != "") then {
                private _u = [_g, [_c, _pos, [], 6, "NONE"]] call NF_fnc_utilCreateMan;
                if (!isNull _u) then { _units pushBack _u };
            };
        };
        if (_units isNotEqualTo []) then {
            if (_patrol > 0) then {
                [[_g, _pos, _patrol], "taskPatrol"] call NF_fnc_utilTaskCall;
            } else {
                [[_g, _pos], "taskDefend"] call NF_fnc_utilTaskCall;
            };
        } else {
            deleteGroup _g;
        };
        [_g, _units]
    };

    NF_fnc_jobDeploySite = {
        params ["_m"];
        private _offer = _m get "offer";
        private _key = _offer select 1;
        private _ti = NF_jobTypes findIf { (_x select 0) == _key };
        if (_ti < 0) exitWith { false };
        private _mode = (NF_jobTypes select _ti) select 3;
        private _pos = [_m get "dest", 120, 4, 0.35] call NF_fnc_misLandPos;
        if (_pos isEqualTo []) then { _pos = _m get "dest" };
        private _nextPos = [];
        if (_mode == "operation") then {
            private _town = [_offer select 10] call NF_fnc_jobTown;
            _nextPos = [_town select 1, 260, 4, 0.35] call NF_fnc_misLandPos;
        };
        if (_mode == "operation" && {_nextPos isEqualTo []}) exitWith { false };

        private _actor = objNull;
        private _spawned = [];
        private _evKind = "raid";
        private _evText = "";

        switch (_mode) do {
            case "parcel";
            case "operation": {
                private _cCls = if (_key in ["kit", "clinic"]) then {
                    [["Land_FirstAidKit_01_open_F", "Box_NATO_Support_F"]] call NF_fnc_firstClass
                } else {
                    [["Land_Suitcase_F", "Land_FilePhotos_F"]] call NF_fnc_firstClass
                };
                if (_cCls != "") then {
                    _actor = createVehicle [_cCls, _pos, [], 0, "NONE"];
                    _spawned pushBack _actor;
                };
                _evKind = "missing";
                _evText = format ["В районе обнаружен оставленный контейнер (%1)", _offer select 2];
            };
            case "vehicle": {
                private _roads = _pos nearRoads 450;
                if (_roads isNotEqualTo []) then { _pos = getPosATL (_roads select 0) };
                private _vCls = if (_key == "truck") then {
                    [["B_Truck_01_transport_F", "C_Van_01_transport_F"]] call NF_fnc_firstClass
                } else {
                    [["B_MRAP_01_F", "C_Offroad_01_F"]] call NF_fnc_firstClass
                };
                if (_vCls != "") then {
                    _actor = createVehicle [_vCls, _pos, [], 2, "NONE"];
                    if (_key == "repair") then {
                        [_actor, "setFuel", 0] call NF_fnc_netCall;
                        [_actor, "setDamage", 0.45] call NF_fnc_netCall;
                    };
                    _spawned pushBack _actor;
                };
                _evKind = "accident";
                _evText = if (_key == "repair") then { "На обочине стоит повреждённая машина связистов" } else { "У дороги оставлен без присмотра грузовик снабжения" };
            };
            case "recon": {
                private _campCls = [["Land_Cargo_House_V1_F", "CamoNet_OPFOR_open_F", "Land_TentDome_F"]] call NF_fnc_firstClass;
                if (_campCls != "") then {
                    _actor = createVehicle [_campCls, _pos, [], 0, "NONE"];
                    _spawned pushBack _actor;
                };
                ([_pos, 4, 90] call NF_fnc_jobEnemyGroup) params ["", "_men"];
                _spawned append _men;
                _evKind = "raid";
                _evText = "На переднем крае замечен наблюдательный пост Восточного блока";
            };
            case "strike": {
                private _boxCls = [["O_supplyCrate_F", "Box_East_AmmoVeh_F", "Box_East_Ammo_F"]] call NF_fnc_firstClass;
                if (_boxCls != "") then {
                    _actor = createVehicle [_boxCls, _pos, [], 0, "NONE"];
                    _spawned pushBack _actor;
                };
                private _netCls = [["CamoNet_OPFOR_big_F", "Land_TentA_F"]] call NF_fnc_firstClass;
                if (_netCls != "") then {
                    private _net = createVehicle [_netCls, _pos, [], 4, "NONE"];
                    _spawned pushBack _net;
                };
                ([_pos, 5, 0] call NF_fnc_jobEnemyGroup) params ["", "_men"];
                _spawned append _men;
                _evKind = "strike";
                _evText = "Полевой склад боеприпасов Восточного блока развёрнут под охраной расчёта";
            };
            case "ambush": {
                private _roads = _pos nearRoads 600;
                private _rPos = if (_roads isNotEqualTo []) then { getPosATL (_roads select 0) } else { _pos };
                private _vCls = [["O_MRAP_02_hmg_F", "O_MRAP_02_F", "O_Truck_02_covered_F"]] call NF_fnc_firstClass;
                if (_vCls != "") then {
                    _actor = createVehicle [_vCls, _rPos, [], 2, "NONE"];
                    _spawned pushBack _actor;
                    private _g = createGroup [SX_sideE, true];
                    private _dCls = [["O_Soldier_F"]] call NF_fnc_firstClass;
                    private _drv = [_g, [_dCls, _rPos, [], 4, "NONE"]] call NF_fnc_utilCreateMan;
                    private _gun = [_g, [_dCls, _rPos, [], 4, "NONE"]] call NF_fnc_utilCreateMan;
                    if (!isNull _drv) then { [_drv, "moveInDriver", _actor] call NF_fnc_netCall; _spawned pushBack _drv };
                    if (!isNull _gun) then {
                        [_gun, "moveInGunner", _actor] call NF_fnc_netCall;
                        [_gun, "moveInAny", _actor] call NF_fnc_netCall;
                        _spawned pushBack _gun;
                    };
                    for "_k" from 1 to 2 do {
                        private _p = [_g, [_dCls, _rPos, [], 5, "NONE"]] call NF_fnc_utilCreateMan;
                        if (!isNull _p) then { [_p, "moveInCargo", _actor] call NF_fnc_netCall; _spawned pushBack _p };
                    };
                    private _farRoads = (_rPos getPos [1200, random 360]) nearRoads 700;
                    private _wpPos = if (_farRoads isNotEqualTo []) then { getPosATL (selectRandom _farRoads) } else { _rPos getPos [900, random 360] };
                    [[_g, _wpPos, 450], "taskPatrol"] call NF_fnc_utilTaskCall;
                };
                _evKind = "convoy";
                _evText = "Патрульная бронемашина Восточного блока вышла на маршрут у линии фронта";
            };
        };

        if (isNull _actor && {_spawned isEqualTo []}) exitWith { false };
        private _markPos = if (!isNull _actor) then { getPosATL _actor } else { _pos };
        _m set ["actor", _actor];
        _m set ["objs", _spawned];
        _m set ["mode", _mode];
        _m set ["next", _nextPos];
        _m set ["dest", _markPos];
        [_offer select 0, _markPos] call BIS_fnc_taskSetDestination;
        private _ev = [_evKind, _markPos, _evText, _spawned, true, [1, 2] select (_mode in ["strike", "ambush"])] call NF_fnc_jobBusEvent;
        _m set ["busEv", _ev];
        true
    };

    NF_fnc_jobAccept = {
        if (!isServer) exitWith {};
        params ["_pl", "_id"];
        if !([_pl] call NF_fnc_jobAuthorized && {_pl distance2D NF_jobHQ < 12 || {_pl call NF_fnc_commOk}}) exitWith {
            ["Штаб", "Нет связи со штабом: задание не принято."] remoteExecCall ["NF_fnc_clientNotify", _pl]
        };
        private _i = NF_jobBoard findIf { (_x select 0) == _id && {time < (_x select 9)} };
        if (_i < 0) exitWith {};
        private _offer = NF_jobBoard select _i;
        _offer params ["", "_key", "_title", "_story", "_pos", "_pool", "_pay", "_slot"];
        if (_slot in NF_jobOpen) exitWith {
            ["Штаб", "Сначала завершите или отмените действующее задание этого вида."] remoteExecCall ["NF_fnc_clientNotify", _pl]
        };
        private _ti = NF_jobTypes findIf { (_x select 0) == _key };
        if (_ti < 0) exitWith {};
        private _mode = (NF_jobTypes select _ti) select 3;
        private _bad = if (!isNil "NF_fnc_opMay") then { [_pl, _slot] call NF_fnc_opMay } else { "" };
        if (_bad != "") exitWith { ["Штаб", _bad] remoteExecCall ["NF_fnc_clientNotify", _pl] };
        private _op = createHashMap;
        if (_mode find "x_" == 0 && {!isNil "NF_fnc_opStart"}) then { _op = [_offer] call NF_fnc_opStart };
        if (_mode find "x_" == 0 && {count _op == 0}) exitWith {
            ["Штаб", "Обстановка изменилась: задание снято."] remoteExecCall ["NF_fnc_clientNotify", _pl];
            NF_jobBoard deleteAt _i;
            publicVariable "NF_jobBoard";
        };
        private _ref = NF_jobRefs getOrDefault [_id, objNull];
        if (_mode == "escort") then { _mode = "waitingActor" };
        if (_mode in ["parcel", "operation", "vehicle", "recon", "strike", "ambush"]) then { _mode = "waitingSite" };
        private _record = createHashMapFromArray [
            ["offer", _offer], ["mode", _mode], ["ref", _ref], ["op", _op], ["actor", objNull],
            ["objs", []], ["step", 0], ["next", []], ["dest", _pos], ["attended", false], ["reconT", 0], ["busEv", createHashMap]
        ];
        NF_jobOpen set [_slot, _record];
        if ((_offer select 8) == "coalition") then {
            NF_jobReqQueue = NF_jobReqQueue select { (_x select 0) != _key };
        };
        NF_jobBoard deleteAt _i;
        publicVariable "NF_jobBoard";
        [SX_sideW, _id, [_story, _title, ""], _op getOrDefault ["mark", _pos], "ASSIGNED", 2, true, "meet", true] call BIS_fnc_taskCreate;
        ["TASK", format ["Принято %1 (%2)", _id, _key]] call NF_fnc_log;
        if (["NF_jobDeskTask"] call BIS_fnc_taskExists && {!(["NF_jobDeskTask"] call BIS_fnc_taskCompleted)}) then {
            ["NF_jobDeskTask", "SUCCEEDED", false] call BIS_fnc_taskSetState
        };
    };

    NF_fnc_jobFinish = {
        params ["_slot", "_status"];
        private _m = NF_jobOpen deleteAt _slot;
        if (isNil "_m") exitWith {};
        (_m get "offer") params ["_id", "_key", "_title", "", "", "_pool", "_pay"];
        [_id, _status, true] call BIS_fnc_taskSetState;
        if (_status == "SUCCEEDED") then {
            ["WEST", _pool, _pay, _title] call NF_fnc_poolAdd;
            ["Штаб", format ["%1. Награда %2 очков (%3).", _title, _pay, _pool call NF_fnc_econName]] call NF_fnc_notify;
            [switch (_slot) do { case "op": { 3 }; case "night": { 3 }; case "air": { 2 }; default { [1, 2] select ((_m get "mode") find "x_" == 0) } }, _title] call NF_fnc_repAdd;
        } else {
            [-1, "сорвано: " + _title] call NF_fnc_repAdd;
        };
        if ((_m get "mode") find "x_" == 0 && {!isNil "NF_fnc_opEnd"}) then { [_m, _status] call NF_fnc_opEnd };

        private _prevEv = _m getOrDefault ["busEv", createHashMap];
        if (count _prevEv > 0) then { _prevEv set ["open", false] };
        private _objs = (_m getOrDefault ["objs", []]) select { !isNull _x };
        private _actor = _m get "actor";
        if (!isNull _actor) then { _objs pushBackUnique _actor };
        if (_objs isNotEqualTo [] || {count _prevEv > 0}) then {
            private _evPos = if (!isNull _actor) then { getPosATL _actor } else { _m get "dest" };
            private _outText = switch (_status) do {
                case "SUCCEEDED": { format ["Группа коалиции выполнила задачу «%1»", _title] };
                case "CANCELED":  { format ["Операция коалиции «%1» свёрнута по приказу", _title] };
                default           { format ["Задача коалиции «%1» сорвана в ходе боя", _title] };
            };
            private _evKind = if (_key in ["strike", "ambush"]) then { "shooting" } else { if (_key == "pilot") then { "medevac" } else { "raid" } };
            [_evKind, _evPos, _outText, _objs, false, [1, 2] select (_status == "SUCCEEDED" && {_key in ["strike", "ambush", "clinic", "archive"]})] call NF_fnc_jobBusEvent;
        };

        if (!isNull _actor) then {
            if (_actor isKindOf "Man" && {[_actor] call NF_fnc_isPlayerGroup}) then {
                [[_actor], "joinSilent", (createGroup [SX_sideW, true])] call NF_fnc_netCall;
                [_actor, "doStop", []] call NF_fnc_netCall;
            };
            NF_jobCleanup pushBack [_actor, time + 30];
        };
        {
            if (!isNull _x && {_x != _actor}) then { NF_jobCleanup pushBack [_x, time + 90] };
        } forEach (_m getOrDefault ["objs", []]);
        NF_jobCleanup pushBack [_id, time + 180];
        ["TASK", format ["%1 %2", _id, _status]] call NF_fnc_log;
    };

    NF_fnc_jobInteract = {
        if (!isServer) exitWith {};
        params ["_pl", "_slot", "_id", "_cmd"];
        if !([_pl] call NF_fnc_jobAuthorized && {_slot in NF_jobOpen}) exitWith {};
        private _m = NF_jobOpen get _slot;
        private _offer = _m get "offer";
        if ((_offer select 0) != _id) exitWith {};
        if (_cmd == "cancel") exitWith {
            if (_pl distance2D NF_jobHQ < 12 || {_pl call NF_fnc_commOk}) then { [_slot, "CANCELED"] call NF_fnc_jobFinish }
        };
        private _actor = _m get "actor";
        if (isNull _actor || {_pl distance _actor > 9}) exitWith {};
        private _step = _m get "step";
        private _mode = _m get "mode";
        private _dest = getPosATL NF_jobHQ;
        if (_mode == "operation" && {_step == 0}) exitWith {
            deleteVehicle _actor;
            _m set ["actor", objNull];
            _m set ["mode", "waitingActor"];
            _m set ["step", 1];
            _m set ["dest", _m get "next"];
            [_id, _m get "next"] call BIS_fnc_taskSetDestination;
            ["Штаб", "Груз получен. На карте отмечена точка встречи со вторым участником."] call NF_fnc_notify;
        };
        if (_step > 0 && {!(_mode == "operation" && {_step == 1})}) exitWith {};
        if (_mode in ["escort", "operation"]) then {
            private _pg = group _pl;
            [[_actor], "joinSilent", _pg] call NF_fnc_netCall;
            [_actor, "doFollow", (leader _pg)] call NF_fnc_netCall;
        };
        if (_mode == "parcel") then { deleteVehicle _actor; _m set ["mode", "parcelHome"] };
        if (_mode == "vehicle") then { [_actor, "setDamage", 0] call NF_fnc_netCall; [_actor, "setFuel", 0.85] call NF_fnc_netCall };
        _m set ["step", 2];
        _m set ["dest", _dest];
        [_id, _dest] call BIS_fnc_taskSetDestination;
        ["Штаб", "Возвращайтесь к офицеру на базе для завершения поручения."] call NF_fnc_notify;
    };

    NF_fnc_jobTick = {
        private _players = (call NF_fnc_utilPlayers) select { alive _x && {(side group _x) == SX_sideW} };
        private _view = [];
        {
            private _slot = _x;
            private _m = NF_jobOpen get _slot;
            private _mode = _m get "mode";
            private _step = _m get "step";
            private _offer = _m get "offer";
            private _actor = _m get "actor";
            private _ref = _m get "ref";
            private _home = _players findIf { _x distance2D NF_jobHQ < 65 } >= 0;
            private _near = _players findIf { _x distance2D (_m get "dest") < 220 } >= 0;
            private _success = false;
            private _failed = false;
            switch (_mode) do {
                case "waitingSite": {
                    if (_players findIf { _x distance2D (_m get "dest") < 1400 } >= 0) then {
                        _failed = !([_m] call NF_fnc_jobDeploySite);
                        _actor = _m get "actor";
                    };
                };
                case "waitingActor": {
                    if (_players findIf { _x distance2D (_m get "dest") < 1400 } >= 0) then {
                        private _isPilot = (_offer select 1) == "pilot";
                        ([_m get "dest", _isPilot] call NF_fnc_jobActor) params ["_u", "_objs"];
                        _actor = _u;
                        _failed = isNull _actor;
                        _m set ["actor", _actor];
                        _m set ["objs", (_m getOrDefault ["objs", []]) + _objs];
                        _m set ["mode", ["escort", "operation"] select (_step == 1)];
                        if (!_failed) then {
                            private _evTxt = if (_isPilot) then { "У обломков подаёт сигнал аварийный маяк лётчика коалиции" } else { "В условленном месте ожидает эвакуации специалист коалиции" };
                            private _ev = [["missing", "crash"] select _isPilot, getPosATL _actor, _evTxt, _objs, true, [1, 2] select _isPilot] call NF_fnc_jobBusEvent;
                            _m set ["busEv", _ev];
                        };
                    };
                };
                case "recon": {
                    if (_players findIf { _x distance2D (_m get "dest") < 180 } >= 0) then {
                        private _rt = (_m getOrDefault ["reconT", 0]) + 5;
                        _m set ["reconT", _rt];
                        if (_rt == 5) then { ["Штаб", "Наблюдение начато: удерживайтесь в районе цели около минуты."] call NF_fnc_notify };
                        if (_rt >= 55) then { _success = true };
                    };
                };
                case "strike": {
                    private _menLeft = { _x isKindOf "Man" && {alive _x} } count (_m getOrDefault ["objs", []]);
                    private _boxDead = isNull _actor || {!alive _actor} || {(damage _actor) > 0.85};
                    _success = _boxDead && {_menLeft == 0};
                };
                case "ambush": {
                    if (!isNull _actor && {alive _actor}) then {
                        private _ap = getPosATL _actor;
                        if ((_m get "dest") distance2D _ap > 60) then {
                            _m set ["dest", _ap];
                            [_offer select 0, _ap] call BIS_fnc_taskSetDestination;
                        };
                    };
                    private _menLeft = { _x isKindOf "Man" && {alive _x} } count (_m getOrDefault ["objs", []]);
                    private _vehOut = isNull _actor || {!alive _actor} || {!canMove _actor && {_menLeft == 0}};
                    _success = _vehOut && {_menLeft == 0};
                };
                case "tower": { _failed = !alive (_ref get "obj"); _success = _near && {(_ref get "side") == "WEST"} };
                case "depot": { _failed = !(_ref get "alive"); _success = _near && {(_ref get "side") == "WEST"} };
                case "flight": {
                    if ((_m getOrDefault ["restoreFlight", -1]) > time && {isNull _ref}) then {
                        _ref = "WEST" call NF_fnc_supplyPlane;
                        _m set ["ref", _ref];
                    };
                    private _waiting = isNull _ref && {(_m getOrDefault ["restoreFlight", -1]) > time};
                    private _same = ("WEST" call NF_fnc_supplyPlane) isEqualTo _ref;
                    private _flightState = "WEST" call NF_fnc_supplyState;
                    if (_same && {_flightState == "unloading"} && {alive _ref}) then {
                        private _apron = getPosATL _ref;
                        if ((_m get "dest") distance2D _apron > 5) then {
                            _m set ["dest", _apron];
                            [_offer select 0, _apron] call BIS_fnc_taskSetDestination;
                        };
                        if ((_players findIf { _x distance2D _ref < 120 }) >= 0) then { _m set ["attended", true] };
                    };
                    _success = _same && {_m get "attended"} && {_near} && {_flightState == "outbound"};
                    _failed = !_waiting && {!alive _ref || {!_same}};
                };
                case "parcel": { _success = _step == 2 && {_home}; _failed = _step == 0 && {isNull _actor} };
                case "parcelHome": { _success = _home };
                default {
                    if (_mode find "x_" == 0 && {!isNil "NF_fnc_opTick"}) exitWith {
                        private _r = [_m] call NF_fnc_opTick;
                        _success = _r == "win";
                        _failed = _r == "fail";
                    };
                    _failed = !alive _actor;
                    _success = _step == 2 && {_home} && {_actor distance2D NF_jobHQ < 80};
                };
            };
            if (((NF_jobOpen getOrDefault [_slot, createHashMap]) getOrDefault ["offer", []]) isNotEqualTo _offer) then {
                if (_mode in ["waitingActor", "waitingSite"] && {!isNull _actor}) then { NF_jobCleanup pushBack [_actor, time] };
                continue
            };
            if (_failed || {_success}) then {
                [_slot, ["SUCCEEDED", "FAILED"] select _failed] call NF_fnc_jobFinish
            } else {
                private _actObj = if (_mode in ["parcel", "vehicle", "escort", "operation"]) then { _actor } else { objNull };
                _view pushBack [_slot, _offer select 0, _offer select 2, _actObj, _step];
            };
        } forEach (keys NF_jobOpen);
        if (_view isNotEqualTo (missionNamespace getVariable ["NF_jobView", []])) then {
            NF_jobView = _view;
            publicVariable "NF_jobView";
        };
    };

    NF_fnc_jobStart = {
        if (NF_jobStarted) exitWith {};
        NF_jobStarted = true;
        NF_jobRefs = createHashMap;
        private _base = "WEST" call NF_fnc_basePos;
        private _p = [_base, 55, 135] call NF_fnc_misBaseSpot;
        private _g = createGroup [SX_sideW, true];
        [_g] call SX_fnc_noHC;
        private _offCls = [["B_officer_F", "B_Soldier_SL_F"]] call NF_fnc_firstClass;
        private _medCls = [["B_medic_F", "B_Soldier_F"]] call NF_fnc_firstClass;
        NF_jobHQ = [_g, [_offCls, _p, [], 0, "NONE"]] call NF_fnc_utilCreateMan;
        private _mp = [_p getPos [10, 90], 20, 2, 0.3] call NF_fnc_misLandPos;
        if (_mp isEqualTo []) then { _mp = _p getPos [10, 90] };
        NF_jobMedic = [_g, [_medCls, _mp, [], 0, "NONE"]] call NF_fnc_utilCreateMan;
        {
            [_x, "allowDamage", false] call NF_fnc_netCall;
            [_x, "disableAI", "PATH"] call NF_fnc_netCall;
            [_x, "setCaptive", true] call NF_fnc_netCall;
        } forEach [NF_jobHQ, NF_jobMedic];
        NF_jobHQ setVariable ["NF_npcRole", "ops", true];
        NF_jobMedic setVariable ["NF_npcRole", "medic", true];
        publicVariable "NF_jobHQ";
        publicVariable "NF_jobMedic";

        private _box = createVehicle ["B_supplyCrate_F", _p getPos [10, 180], [], 0, "NONE"];
        if (!isNil "ace_arsenal_fnc_initBox") then { [_box, true, true] call ace_arsenal_fnc_initBox }
        else { ["AmmoboxInit", [_box, true]] call BIS_fnc_arsenal };

        private _marker = createMarker ["NF_jobDesk", _p];
        _marker setMarkerType "mil_flag";
        _marker setMarkerColor "ColorWEST";
        _marker setMarkerText "Оперативный отдел — задания";
        if (missionNamespace getVariable ["AW_warOnly", false]) then { _marker setMarkerText "Штаб: пополнение и медпомощь" };

        if !(missionNamespace getVariable ["AW_warOnly", false]) then {
        [SX_sideW, "NF_jobDeskTask", [
            "Задания — в командном меню (колёсико мыши, Ctrl+M) при наличии связи со штабом либо у офицера оперативного отдела на базе в Перте (синий флаг на карте). У офицера — пополнение группы, у медика — лечение, в ящике — арсенал.",
            "Взять задание в оперативном отделе",
            "Штаб"
        ], NF_jobHQ, "ASSIGNED", 2, true, "talk", true] call BIS_fnc_taskCreate;
        ["Штаб Перта", "Задания и покупки — в командном меню (колёсико мыши, Ctrl+M). Офицер оперативного отдела отмечен на карте синим флагом."] call NF_fnc_notify;
        } else {
            ["Штаб", "Режим «только война»: побочных заданий нет. Захватывайте территорию и сектора, удерживайте свою базу."] call NF_fnc_notify;
        };

        private _park = [_p, 18, 65] call NF_fnc_misBaseSpot;
        private _carCls = [["B_MRAP_01_F", "C_Offroad_01_F"]] call NF_fnc_firstClass;
        private _car = createVehicle [_carCls, _park, [], 0, "NONE"];
        private _replace = -1;
        private _refresh = 0;
        private _urgent = time + 720;
        while { NF_winner == "" } do {
            // Architect War, режим «только война» (AW_warOnly): доски заданий и операций нет — только фронт, снабжение, база
            private _warOnly = missionNamespace getVariable ["AW_warOnly", false];
            if (!_warOnly && {time >= _refresh}) then { [] call NF_fnc_jobOffers; call NF_fnc_jobPostRequests; _refresh = time + 30 };
            if (!_warOnly && {time >= _urgent}) then {
                [true] call NF_fnc_jobOffers;
                _urgent = time + 720;
                if (NF_jobBoard findIf { (_x select 8) == "urgent" } >= 0) then { ["Штаб", "На доске появилось срочное поручение у линии фронта."] call NF_fnc_notify };
            };
            [] call NF_fnc_jobTick;
            if (!_warOnly && {!isNil "NF_fnc_opBoard"}) then { [] call NF_fnc_opBoard };
            if (!alive _car) then {
                if (_replace < 0) then { _replace = time + 600 };
                if (time >= _replace) then { _car = createVehicle [_carCls, _park, [], 6, "NONE"]; _replace = -1 };
            };
            NF_jobCleanup = NF_jobCleanup select { _x call NF_fnc_jobKeep };
            sleep 5;
        };
    };

    NF_fnc_jobKeep = {
        params ["_item", "_when"];
        if (time < _when) exitWith { true };
        if (_item isEqualType "") exitWith { [_item] call BIS_fnc_deleteTask; false };
        if (isNull _item) exitWith { false };
        if (crew _item findIf { isPlayer _x } >= 0 || {(call NF_fnc_utilPlayers) findIf { _x distance2D _item < 150 } >= 0}) exitWith { true };
        private _g = if (_item isKindOf "Man") then { group _item } else { grpNull };
        deleteVehicle _item;
        if (!isNull _g && {count units _g == 0}) then { deleteGroup _g };
        false
    };

    // Война идёт сразу с первой секунды
    [] spawn NF_fnc_jobStart;
};

NF_fnc_jobCare = {
    if (!isServer) exitWith {};
    params ["_pl", "_kind"];
    if !([_pl] call NF_fnc_jobAuthorized) exitWith {};
    private _pg = group _pl;
    if (_kind == "medic" && {_pl distance NF_jobMedic < 10}) then {
        {
            if (alive _x && {_x distance NF_jobMedic < 30}) then {
                if (!isNil "ace_medical_treatment_fnc_fullHealLocal") then { [_x, _x] remoteExecCall ["ace_medical_treatment_fnc_fullHealLocal", _x] };
                [_x, "setDamage", 0] call NF_fnc_netCall;
            };
        } forEach units _pg;
    };
    if (_kind == "roster" && {_pl distance NF_jobHQ < 10}) then {
        if (time < (missionNamespace getVariable ["NF_nextRefill", 0])) exitWith {
            ["Штаб", "Пополнение ещё в пути."] remoteExecCall ["NF_fnc_clientNotify", _pl]
        };
        private _want = 5 - ({ alive _x } count units _pg);
        if (_want > 0) then {
            NF_nextRefill = time + 600;
            [_pg, getPosATL NF_jobHQ, _want] remoteExecCall ["NF_fnc_jobRefill", groupOwner _pg];
        };
    };
};

NF_fnc_jobRefill = {
    if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};
    params ["_g", "_pos", "_n"];
    if (isNull _g || {!local _g} || {(units _g) findIf { isPlayer _x } < 0}) exitWith {};
    private _wait = if (isMultiplayer) then { { !alive _x } count (call NF_fnc_utilPlayers) } else { 0 };
    private _sCls = [["B_Soldier_F", "B_Soldier_lite_F"]] call NF_fnc_firstClass;
    for "_i" from 1 to (_n min (5 - ({ alive _x } count units _g) - _wait)) do {
        private _u = [_g, [_sCls, _pos, [], 5, "NONE"]] call NF_fnc_utilCreateMan;
        if (!isMultiplayer && {!isNull _u}) then { addSwitchableUnit _u };
    };
};

if (hasInterface) then {
    [] spawn {
        waitUntil {
            sleep 5;
            !isNull player && {!isNull (missionNamespace getVariable ["NF_jobHQ", objNull])}
                && {!isNull (missionNamespace getVariable ["NF_jobMedic", objNull])}
        };
        NF_jobHQ addAction ["Пополнить группу", { [_this select 1, "roster"] remoteExecCall ["NF_fnc_jobCare", 2] }, nil, 1.5, false, true, "", "true", 7];
        NF_jobMedic addAction ["Медпомощь группе", { [_this select 1, "medic"] remoteExecCall ["NF_fnc_jobCare", 2] }, nil, 1.5, false, true, "", "true", 7];
        private _old = [];
        private _actions = [];
        while { NF_winner == "" } do {
            private _board = (missionNamespace getVariable ["NF_jobBoard", []]) select { time < (_x select 9) };
            private _view = missionNamespace getVariable ["NF_jobView", []];
            private _snapshot = [_board, _view, player];
            if (_snapshot isNotEqualTo _old) then {
                { (_x select 0) removeAction (_x select 1) } forEach _actions;
                _old = _snapshot;
                _actions = [];
                {
                    _x params ["_id", "", "_title", "_story", "_pos", "_pool", "_pay", "_slot", "_tag", "", "_town"];
                    private _prefix = switch (_tag) do {
                        case "urgent":    { "СРОЧНО: " };
                        case "coalition": { "ЗАПРОС ШТАБА: " };
                        default           { "" };
                    };
                    private _label = format ["%1%2 — %3 (%4 км, +%5 %6)", _prefix, _title, _town, (round ((NF_jobHQ distance2D _pos) / 100)) / 10, _pay, _pool];
                    private _a = NF_jobHQ addAction [_label, {
                        params ["", "_pl", "", "_data"];
                        _data params ["_id", "_story"];
                        systemChat _story;
                        [_pl, _id] remoteExecCall ["NF_fnc_jobAccept", 2];
                    }, [_id, _story], 2, false, true, "", "true", 7];
                    _actions pushBack [NF_jobHQ, _a];
                } forEach _board;
                {
                    _x params ["_slot", "_id", "_title", "_actor", "_stage"];
                    private _args = [_slot, _id, "cancel"];
                    private _a = NF_jobHQ addAction ["Отказаться: " + _title, {
                        ([(_this select 1)] + (_this select 3)) remoteExecCall ["NF_fnc_jobInteract", 2]
                    }, _args, 1, false, true, "", "true", 7];
                    _actions pushBack [NF_jobHQ, _a];
                    if (!isNull _actor && {_stage < 2}) then {
                        _a = _actor addAction ["Выполнить: " + _title, {
                            ([(_this select 1)] + (_this select 3)) remoteExecCall ["NF_fnc_jobInteract", 2]
                        }, [_slot, _id, "use"], 4, true, true, "", "true", 8];
                        _actions pushBack [_actor, _a];
                    };
                } forEach _view;
            };
            sleep 5;
        };
    };
};
