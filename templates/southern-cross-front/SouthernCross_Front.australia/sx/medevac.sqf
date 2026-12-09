// «Южный крест» · слой SX — медэвак: санитарный вертолёт забирает раненых группы, везёт на базу, там их лечат и возвращают
// в строй (таблица слияния, строка 23). Построен на воздушном десанте sx\airlift.sqf: берёт оттуда перелёт с посадкой
// (SX_fnc_airGoLand со сторожами), площадку (SX_fnc_airLZ), посадку/высадку у владельца (SX_fnc_airBoardCmd,
// SX_fnc_airForceIn, SX_fnc_airUnloadCmd), режим экипажа (SX_fnc_airCrewSetup). Автомат десанта SX_fnc_airRun не годится:
// он не сажает бойцов без сознания.
// Грузится на КАЖДОЙ машине (после sx\airlift.sqf и nf\squad.sqf). Решения принимает сервер, команды бойцам — у их владельца.
//
// Ход задания (сервер): вызов → борт поднимается с базы стороны → садится у вызвавшего → ходячие раненые (ИИ) садятся сами,
// лежачих переносят на борт по одному, игроки садятся сами → перелёт на базу → лечение (ACE: полное лечение; без ACE —
// setDamage 0 и выход из бессознательного) → если группа далеко от базы, борт везёт вылеченных ИИ обратно к ней и высаживает,
// иначе они выходят у базы и догоняют группу → борт садится на базе и убирается.
// Раненые определяются как в nf\squad.sqf: NF_fnc_sqHurt (0 цел, 1 ранен, 2 тяжело/без сознания), NF_fnc_sqDown.
//
// Меню «Южный крест»: «Медэвак к себе», пока борт в работе — «где борт», «взлетать, не ждать», «отменить».
// Публичные данные группы: SX_medId (id задания или ""), SX_medNote (что делает борт — текст для меню).
// Параметр лобби SX_medevac = 0 — выключен; без воздушного десанта (SX_airlift = 0) тоже выключен.

if (isNil "SX_med_cfg") then {
    SX_med_cfg = createHashMapFromArray [
        ["loadRadius", 250],    // м: раненые ИИ дальше от площадки не берутся
        ["carryGap",   7],      // с: перенос одного лежачего на борт (плюс 1 с на каждые 10 м)
        ["boardSoft",  40],     // с: ходячих раненых ближе 150 м после этого сажаем принудительно
        ["boardMax",   110],    // с: предел погрузки
        ["playerWait", 60],     // с: ждать раненых игроков группы (ближе 300 м), если они не на борту
        ["healTime",   45],     // с: лечение на базе
        ["returnMin",  1500],   // м: группа дальше от базы — борт везёт вылеченных обратно к ней
        ["returnWait", 20],     // с: игроки на борту решают, лететь ли обратно
        ["cool",       180],    // с: пауза между вызовами одной группы
        ["maxPerSide", 2],      // одновременно бортов медэвака у стороны (и не больше потолка "helis")
        ["deleteWait", 90]      // с: после возврата борт убирается, если рядом нет игроков
    ];
};
// санитарные вертолёты по ролям лагерей; первый существующий класс. Перед ними — санитарные борта выбранной фракции,
// после — транспортные вертолёты десанта (SX_air_classes) и ванильный запас.
if (isNil "SX_med_classes") then {
    SX_med_classes = createHashMapFromArray [
        ["WEST", ["RHS_UH60M_MEV2", "RHS_UH60M_MEV", "CUP_B_UH60M_Unarmed_FFV_MEV_US", "CUP_B_UH1Y_MEV_USMC", "B_Heli_Transport_01_F"]],
        ["EAST", ["CUP_O_Mi8_medevac_RU", "O_Heli_Transport_04_medevac_F", "O_Heli_Light_02_unarmed_F"]],
        ["GUER", ["CUP_I_UH60L_Unarmed_FFV_MEV_Racs", "I_Heli_Transport_02_F"]]
    ];
};

SX_fnc_medOn = { ("airlift" call SX_fnc_on) && {(["SX_medevac", 1] call SX_fnc_param) > 0} };

// ---------- у владельца бойца ----------
// погрузить раненого (в том числе без сознания): ACE — своей функцией погрузки, иначе обычная посадка в грузовой отсек
SX_fnc_medLoadLocal = {
    params ["_u", "_heli"];
    if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};
    if (isNull _u || {!local _u} || {!alive _u} || {vehicle _u == _heli}) exitWith {};
    if (!isNil "ace_common_fnc_loadPersonLocal") then { [_u, _heli, objNull] call ace_common_fnc_loadPersonLocal };
    if (vehicle _u != _heli) then { _u assignAsCargo _heli; _u moveInCargo _heli };
    if (vehicle _u != _heli) then { _u moveInAny _heli };
};

// вылечить бойца (ИИ или игрока) там, где он локален
SX_fnc_medHealLocal = {
    params ["_u"];
    if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};
    if (isNull _u || {!local _u} || {!alive _u}) exitWith {};
    if (!isNil "ace_medical_treatment_fnc_fullHealLocal") then {
        [_u, _u] call ace_medical_treatment_fnc_fullHealLocal;
    } else {
        _u setDamage 0;
        if ((lifeState _u) == "INCAPACITATED") then { _u setUnconscious false };
    };
    if (hasInterface && {_u == player}) then { hint "Медэвак: вам оказали помощь на базе." };
};

// сообщение игроку от медэвака (только с сервера)
SX_fnc_medHint = {
    params [["_t", "", [""]]];
    if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};
    if (!hasInterface || {_t == ""}) exitWith {};
    hint ("Медэвак: " + _t);
    systemChat ("Медэвак: " + _t);
};

// ---------- сервер ----------
if (isServer) then {
    if (isNil "SX_medJobs") then { SX_medJobs = createHashMap };
    if (isNil "SX_medSeq") then { SX_medSeq = 1 };

    // ["текст", кому (объект или массив)] — сказать игрокам
    SX_fnc_medSay = {
        params ["_t", "_to"];
        if (_to isEqualType objNull) then { _to = [_to] };
        _to = _to select { !isNull _x && {isPlayer _x} };
        if (_to isNotEqualTo []) then { [_t] remoteExecCall ["SX_fnc_medHint", _to] };
    };

    SX_fnc_medStage = {
        params ["_job", "_stage", ["_note", ""]];
        _job set ["stage", _stage];
        _job set ["tStage", time];
        private _g = _job get "grp";
        if (!isNull _g) then { _g setVariable ["SX_medNote", _note, true] };
        ["MED", format ["%1 %2 %3", _job get "id", _stage, _note]] call SX_fnc_log;
    };

    // санитарные вертолёты выбранной фракции (один раз на роль; пусто, если фракция не выбрана)
    SX_fnc_medFacHelis = {
        params ["_role"];
        private _key = ["rosterP", "rosterE"] select (_role == "EAST");
        if !(_role in ["WEST", "EAST"]) exitWith { [] };
        private _cache = missionNamespace getVariable ["SX_medFacCache", createHashMap];
        if (_role in _cache) exitWith { _cache get _role };
        private _out = [];
        private _heli = (_key call SX_fnc_setupRoster) getOrDefault ["heli", []];
        {
            private _cfg = configFile >> "CfgVehicles" >> _x;
            private _t = toLower (_x + " " + getText (_cfg >> "displayName"));
            if (getNumber (_cfg >> "attendant") > 0 || {(["medevac", "mev", "med", "санит", "медиц"] findIf { (_t find _x) >= 0 }) >= 0}) then { _out pushBack _x };
        } forEach _heli;
        _cache set [_role, _out];
        SX_medFacCache = _cache;
        _out
    };

    // поднять санитарный борт на базе стороны: [роль, база] → вертолёт или objNull
    SX_fnc_medSpawn = {
        params ["_role", "_home"];
        private _classes = ([_role] call SX_fnc_medFacHelis) + (SX_med_classes getOrDefault [_role, []])
            + ((missionNamespace getVariable ["SX_air_classes", createHashMap]) getOrDefault [_role, []]) + ["B_Heli_Transport_01_F"];
        private _cls = [_classes] call NF_fnc_firstClass;
        if (_cls == "") exitWith { objNull };
        private _p = [_home, 220] call SX_fnc_airLZ;
        private _heli = createVehicle [_cls, _p, [], 0, "NONE"];
        if (isNull _heli) exitWith { objNull };
        private _grp = createGroup [_role call NF_fnc_sideObj, true];
        createVehicleCrew _heli;
        private _crew = crew _heli;
        if (_crew isEqualTo []) exitWith { deleteVehicle _heli; objNull };
        private _old = group (_crew select 0);
        _crew joinSilent _grp;
        if (!isNull _old && {_old != _grp} && {(units _old) isEqualTo []}) then { deleteGroup _old };
        _grp addVehicle _heli;
        _grp deleteGroupWhenEmpty true;
        [_grp] call SX_fnc_noHC;                       // сервер ведёт борт локальными командами
        _grp setVariable ["SX_role", "medevac", true];
        _heli lockDriver true;
        _heli setVariable ["SX_airNoLift", true, true]; // десант этот борт не берёт
        _heli setVariable ["SX_medHeli", true, true];
        _heli setAmmoCargo 0;
        ["MED", format ["поднят санитарный борт %1 для %2", _cls, _role]] call SX_fnc_log;
        _heli
    };

    // где сейчас группа: вызвавший игрок, иначе командир
    SX_fnc_medWhere = {
        params ["_job"];
        private _c = _job get "caller";
        private _g = _job get "grp";
        if (!isNull _c && {alive _c} && {group _c == _g}) exitWith { getPosATL (vehicle _c) };
        if (!isNull _g && {alive leader _g}) exitWith { getPosATL (vehicle leader _g) };
        []
    };

    // раненые ИИ группы рядом с точкой, тяжёлые первыми
    SX_fnc_medPatients = {
        params ["_g", "_pos", "_r"];
        private _l = (units _g) select { alive _x && {!isPlayer _x} && {([_x] call NF_fnc_sqHurt) >= 1} && {_x distance2D _pos < _r} };
        [_l, [], { [_x] call NF_fnc_sqHurt }, "DESCEND"] call BIS_fnc_sortBy
    };

    // погрузка у площадки → массив погруженных ИИ
    SX_fnc_medBoard = {
        params ["_job"];
        private _cfg = SX_med_cfg;
        private _heli = _job get "heli";
        private _g = _job get "grp";
        private _seats = [_heli] call SX_fnc_airSeats;
        private _cands = ([_g, getPosATL _heli, _cfg get "loadRadius"] call SX_fnc_medPatients) select [0, _seats];
        { _x setVariable ["SX_medId", _job get "id"] } forEach _cands;
        _job set ["patients", _cands];
        private _down = _cands select { [_x] call NF_fnc_sqDown };
        private _walk = _cands - _down;
        if (_walk isNotEqualTo []) then { [_walk select 0, "SX_fnc_airBoardCmd", [_walk, _heli]] call SX_fnc_airDo };
        private _pl = (units _g) select { isPlayer _x && {alive _x} };
        [format ["борт на площадке, %1 м от вас. Раненых ИИ к погрузке: %2 (лежачих %3). Раненые игроки — садитесь сами. Взлёт по готовности или «Медэвак: взлетать».",
            round ((_pl param [0, _heli]) distance2D _heli), count _cands, count _down], _pl] call SX_fnc_medSay;
        private _t = time;
        private _re = time;
        private _carryNext = time + 4;
        private _done = false;
        while { !_done && {[_heli] call SX_fnc_airOk} && {!(_job get "abort")} } do {
            sleep 2;
            private _el = time - _t;
            // лежачих переносят по одному
            _down = _down select { alive _x && {vehicle _x != _heli} };
            if (time > _carryNext && {_down isNotEqualTo []}) then {
                private _u = _down deleteAt 0;
                if (_u distance2D _heli < (_cfg get "loadRadius")) then { [_u, "SX_fnc_medLoadLocal", [_u, _heli]] call SX_fnc_airDo };
                _carryNext = time + (_cfg get "carryGap") + (_u distance2D _heli) / 10;
            };
            // ходячие: повтор приказа, затем принудительно
            _walk = _walk select { alive _x && {vehicle _x != _heli} };
            if (time - _re > 20 && {_walk isNotEqualTo []}) then { _re = time; [_walk select 0, "SX_fnc_airBoardCmd", [_walk, _heli]] call SX_fnc_airDo };
            if (_el > (_cfg get "boardSoft")) then {
                { if (_x distance _heli < 150) then { [_x, "SX_fnc_airForceIn", [_x, _heli]] call SX_fnc_airDo } } forEach _walk;
                // кто не дошёл и потерял сознание по пути — в лежачие
                { if ([_x] call NF_fnc_sqDown) then { _down pushBackUnique _x } } forEach _walk;
            };
            // раненые игроки рядом, ещё не на борту
            private _plLeft = (units _g) select { isPlayer _x && {alive _x} && {vehicle _x != _heli} && {_x distance2D _heli < 300} && {([_x] call NF_fnc_sqHurt) >= 1} };
            if (_el > (_cfg get "playerWait")) then { _plLeft = [] };
            private _aiLeft = (_down + _walk) select { alive _x && {vehicle _x != _heli} };
            if (_el > (_cfg get "boardMax")) then { _aiLeft = []; _plLeft = [] };
            if (_job getOrDefault ["go", false]) then { _aiLeft = []; _plLeft = [] };
            _done = (_aiLeft isEqualTo []) && {_plLeft isEqualTo []} && {_el > 6};
        };
        sleep 2;
        _cands select { alive _x && {vehicle _x == _heli} }
    };

    // высадить ИИ медэвака из борта (у владельца группы) и дождаться
    SX_fnc_medUnload = {
        params ["_job", "_units"];
        private _heli = _job get "heli";
        private _in = _units select { alive _x && {vehicle _x == _heli} };
        if (_in isEqualTo []) exitWith { [] };
        private _away = (getPosATL _heli) getPos [25, (getDir _heli) + 90];
        [_in select 0, "SX_fnc_airUnloadCmd", [_in, _heli, _away]] call SX_fnc_airDo;
        private _t = time;
        waitUntil { sleep 1; ((_in findIf { alive _x && {vehicle _x == _heli} }) < 0) || {time - _t > 40} || {!alive _heli} };
        _in select { alive _x && {vehicle _x != _heli} }
    };

    // автомат задания (scheduled)
    SX_fnc_medRun = {
        params ["_job"];
        private _cfg = SX_med_cfg;
        private _heli = _job get "heli";
        private _g = _job get "grp";
        private _home = _job get "home";
        private _role = _job get "side";
        [_heli, "SX_fnc_airCrewSetup", [_heli, true]] call SX_fnc_airDo;
        private _aboard = [];
        private _healed = [];
        private _ok = true;

        // 1. к группе
        private _to = [_job] call SX_fnc_medWhere;
        if (_to isEqualTo []) then { _ok = false };
        if (_ok) then {
            [_job, "inbound", format ["борт идёт к вам, %1 км", (round ((_heli distance2D _to) / 100)) / 10]] call SX_fnc_medStage;
            _ok = ([_job, _to, "GET IN"] call SX_fnc_airGoLand) select 0;
        };
        // 2. погрузка
        if (_ok && {!(_job get "abort")}) then {
            [_job, "board", "борт на площадке, идёт погрузка раненых"] call SX_fnc_medStage;
            _aboard = [_job] call SX_fnc_medBoard;
        };
        private _players = (crew _heli) select { isPlayer _x };
        if (_ok && {_aboard isEqualTo []} && {_players isEqualTo []}) then {
            [_job, "empty", "на борт никто не сел, борт возвращается"] call SX_fnc_medStage;
        };
        // 3. на базу (и при отмене — тоже на базу)
        _ok = [_heli] call SX_fnc_airOk;
        if (_ok) then {
            [_job, "fly", format ["на борту раненых %1, курс на базу", count _aboard + count _players]] call SX_fnc_medStage;
            _job set ["abort", false];
            _ok = ([_job, _home, "LAND"] call SX_fnc_airGoLand) select 0;
        };
        // 4. лечение на базе
        if (_ok && {(_aboard + _players) isNotEqualTo []}) then {
            [_job, "heal", "на базе, раненым оказывают помощь"] call SX_fnc_medStage;
            [_heli, "SX_fnc_airEngine", [_heli, false]] call SX_fnc_airDo;
            private _t = time;
            waitUntil { sleep 3; time - _t > (_cfg get "healTime") || {!alive _heli} };
            private _who = ((crew _heli) select { alive _x && {isPlayer _x || {_x in _aboard}} }) + (_aboard select { alive _x && {_x distance2D _heli < 80} });
            _who = _who arrayIntersect _who;
            { [_x, "SX_fnc_medHealLocal", [_x]] call SX_fnc_ownerDo; _x setVariable ["SX_medId", nil] } forEach _who;
            _healed = _who;
            sleep 3;
            private _pos = getPosATL _heli;
            ["medevac", _pos, format ["Санитарный вертолёт доставил на базу раненых: %1, им оказана помощь", count _who],
                [["side", _role], ["witnesses", count (allPlayers select { _x distance2D _pos < 1500 })], ["objs", [_heli] + _who], ["scale", 1]]
            ] call SX_fnc_event;
        };
        // 5. возврат в строй
        private _ai = _healed select { alive _x && {!isPlayer _x} && {group _x == _g} };
        if (_ok && {_ai isNotEqualTo []}) then {
            private _gp = [_job] call SX_fnc_medWhere;
            if (_gp isNotEqualTo [] && {(_gp distance2D _home) > (_cfg get "returnMin")} && {[_heli] call SX_fnc_airOk}) then {
                private _pl = (crew _heli) select { isPlayer _x };
                [format ["лечение окончено. Через %1 с борт везёт бойцов обратно к группе — кто летит, оставайтесь на борту.", _cfg get "returnWait"], _pl] call SX_fnc_medSay;
                sleep (_cfg get "returnWait");
                [_heli, "SX_fnc_airEngine", [_heli, true]] call SX_fnc_airDo;
                _gp = [_job] call SX_fnc_medWhere;
                if (_gp isNotEqualTo []) then {
                    [_job, "return", format ["везёт вылеченных к группе: %1", count _ai]] call SX_fnc_medStage;
                    private _r = [_job, _gp, "GET OUT"] call SX_fnc_airGoLand;
                    if (_r select 0) then {
                        private _out = [_job, _ai] call SX_fnc_medUnload;
                        private _pl2 = (crew _heli) select { isPlayer _x };
                        if (_pl2 isNotEqualTo []) then { ["высадка! Покиньте борт.", _pl2] call SX_fnc_medSay };
                        sleep 8;
                        [format ["вылеченные бойцы вернулись в группу: %1", count _out], units _g] call SX_fnc_medSay;
                    };
                    // возврат борта на базу
                    if ([_heli] call SX_fnc_airOk) then {
                        [_job, "rtb", "борт возвращается на базу"] call SX_fnc_medStage;
                        ([_job, _home, "LAND"] call SX_fnc_airGoLand) params ["_landed"];
                        if (_landed) then { [_heli, "SX_fnc_airEngine", [_heli, false]] call SX_fnc_airDo };
                    };
                };
            } else {
                // группа рядом с базой: бойцы выходят и догоняют её сами
                private _out = [_job, _ai] call SX_fnc_medUnload;
                [format ["вылеченные бойцы вышли у базы и идут к группе: %1", count _out], units _g] call SX_fnc_medSay;
            };
        };

        // итог
        if (alive _heli) then { [_heli, "SX_fnc_airCrewSetup", [_heli, false]] call SX_fnc_airDo };
        if (!isNull _heli && {!alive _heli}) then {
            private _pos = getPosATL _heli;
            ["crash", _pos, "Санитарный вертолёт потерян", [
                ["side", _role], ["witnesses", count (allPlayers select { _x distance2D _pos < 3000 })], ["objs", [_heli]], ["scale", 1]
            ]] call SX_fnc_event;
            [_role, "Санитарный вертолёт потерян"] call NF_fnc_eventSide;
            ["санитарный вертолёт потерян.", units _g] call SX_fnc_medSay;
        };
        { deleteVehicle _x } forEach (_job get "pads");
        { if (!isNull _x) then { _x setVariable ["SX_medId", nil] } } forEach (_job getOrDefault ["patients", []]);
        [_job, "done", format ["вылечено %1", count _healed]] call SX_fnc_medStage;
        if (!isNull _g) then {
            _g setVariable ["SX_medId", "", true];
            _g setVariable ["SX_medNote", "", true];
            _g setVariable ["SX_medT", time + (_cfg get "cool")];
        };
        SX_medJobs deleteAt (_job get "id");
        // борт поднимался под задание — убрать, когда рядом и внутри нет игроков
        [_heli] spawn {
            params ["_h"];
            private _t = time;
            waitUntil {
                sleep 15;
                isNull _h || {!alive _h} || {(time - _t > (SX_med_cfg get "deleteWait")) && {((call NF_fnc_utilPlayers) findIf { _x distance _h < 400 }) < 0}}
            };
            if (!isNull _h && {alive _h}) then {
                { _h deleteVehicleCrew _x } forEach (crew _h);
                deleteVehicle _h;
            };
        };
    };

    // заявка игрока: [игрок]
    SX_fnc_medRequest = {
        params [["_caller", objNull, [objNull]]];
        if (!isServer || {isNull _caller}) exitWith {};
        if (isRemoteExecuted && {remoteExecutedOwner != owner _caller}) exitWith {};
        if !(call SX_fnc_medOn) exitWith { ["медэвак выключен в параметрах миссии.", _caller] call SX_fnc_medSay };
        private _g = group _caller;
        private _id = _g getVariable ["SX_medId", ""];
        if (_id != "" && {_id in SX_medJobs}) exitWith { [format ["борт уже в работе: %1", _g getVariable ["SX_medNote", ""]], _caller] call SX_fnc_medSay };
        private _wait = (_g getVariable ["SX_medT", 0]) - time;
        if (_wait > 0) exitWith { [format ["следующий вызов через %1 с.", ceil _wait], _caller] call SX_fnc_medSay };
        private _role = _caller call NF_fnc_sideStr;
        if !(_role in ["WEST", "EAST", "GUER"]) exitWith { ["у вашей стороны нет медэвака.", _caller] call SX_fnc_medSay };
        private _active = { (_x get "side") == _role } count (values SX_medJobs);
        if (_active >= ((SX_med_cfg get "maxPerSide") min ("helis" call SX_fnc_budget))) exitWith {
            [format ["все санитарные борта заняты (%1). Повторите позже.", _active], _caller] call SX_fnc_medSay;
        };
        private _pos = getPosATL (vehicle _caller);
        private _pat = [_g, _pos, (SX_med_cfg get "loadRadius") + 150] call SX_fnc_medPatients;
        private _plHurt = (units _g) select { isPlayer _x && {alive _x} && {([_x] call NF_fnc_sqHurt) >= 1} };
        if (_pat isEqualTo [] && {_plHurt isEqualTo []}) exitWith { ["раненых рядом с вами нет — борт не вылетает.", _caller] call SX_fnc_medSay };
        if (surfaceIsWater _pos) exitWith { ["над водой посадки нет — выйдите на сушу.", _caller] call SX_fnc_medSay };
        private _home = _role call SX_fnc_basePos;
        private _heli = [_role, _home] call SX_fnc_medSpawn;
        if (isNull _heli) exitWith { ["санитарного вертолёта у стороны нет.", _caller] call SX_fnc_medSay };
        private _id2 = format ["med%1", SX_medSeq];
        SX_medSeq = SX_medSeq + 1;
        private _job = createHashMapFromArray [
            ["id", _id2], ["heli", _heli], ["grp", _g], ["caller", _caller], ["side", _role], ["home", _home],
            ["pads", []], ["lz", []], ["abort", false], ["go", false], ["patients", []], ["stage", "start"], ["tStage", time], ["t0", time]
        ];
        SX_medJobs set [_id2, _job];
        _heli setVariable ["SX_airJob", _id2, true];          // свободным для десанта не считается
        _g setVariable ["SX_medId", _id2, true];
        _g setVariable ["SX_medNote", "борт поднимается", true];
        [_job] spawn SX_fnc_medRun;
        private _d = _heli distance2D _pos;
        private _eta = ceil ((_d / (SX_air_cfg get "speed") + 60) / 60);
        [format ["%1 вылетел к вам: %2 км, подлёт около %3 мин. Раненых ИИ: %4, игроков: %5. Обозначьте площадку, держите её свободной.",
            getText (configOf _heli >> "displayName"), (round (_d / 100)) / 10, _eta, count _pat, count _plHurt], units _g] call SX_fnc_medSay;
        ["MED", format ["%1: вызов от %2 (%3), раненых ИИ %4, игроков %5, борт %6", _id2, name _caller, _role, count _pat, count _plHurt, typeOf _heli]] call SX_fnc_log;
    };

    // [игрок, "go"|"cancel"|"status"]
    SX_fnc_medCmd = {
        params [["_caller", objNull, [objNull]], ["_cmd", "", [""]]];
        if (!isServer || {isNull _caller}) exitWith {};
        if (isRemoteExecuted && {remoteExecutedOwner != owner _caller}) exitWith {};
        private _g = group _caller;
        private _job = SX_medJobs getOrDefault [_g getVariable ["SX_medId", ""], createHashMap];
        if (count _job == 0) exitWith { ["борта в работе нет.", _caller] call SX_fnc_medSay };
        private _heli = _job get "heli";
        switch (_cmd) do {
            case "go": { _job set ["go", true]; ["взлёт без ожидания.", units _g] call SX_fnc_medSay };
            case "cancel": {
                if ((_job get "stage") in ["inbound", "board"]) then {
                    _job set ["abort", true];
                    ["вызов отменён, борт возвращается на базу.", units _g] call SX_fnc_medSay;
                } else {
                    ["раненые уже на борту — отменить нельзя.", _caller] call SX_fnc_medSay;
                };
            };
            default {
                private _d = if (isNull _heli) then { 0 } else { _heli distance2D (vehicle _caller) };
                [format ["%1; от вас %2 км.", _g getVariable ["SX_medNote", ""], (round (_d / 100)) / 10], _caller] call SX_fnc_medSay;
            };
        };
    };
    // сохранение не нужно: задание живёт минуты, борт поднимается под вызов и после него убирается
};

// ---------- клиент: вкладка «Южный крест» ----------
if (hasInterface) then {
    SX_menuRows pushBack {
        if !(call SX_fnc_medOn) exitWith { [] };
        private _id = (group player) getVariable ["SX_medId", ""];
        if (_id == "") then {
            [["Медэвак к себе", "sx_med_call", "", "Санитарный вертолёт сядет у вас, заберёт раненых бойцов группы (лежачих перенесут), отвезёт на базу, там их вылечат и вернут в строй. Раненые игроки садятся сами."]]
        } else {
            [
                [format ["Медэвак: %1", (group player) getVariable ["SX_medNote", "в работе"]], "sx_med_status", "", "Где борт и что он делает."],
                ["Медэвак: взлетать, не ждать", "sx_med_go", "", "Борт взлетит с теми, кто уже на борту."],
                ["Медэвак: отменить вызов", "sx_med_cancel", "", "Пока раненых не погрузили, борт вернётся на базу."]
            ]
        }
    };
    SX_menuDo set ["sx_med_call",   { [player] remoteExecCall ["SX_fnc_medRequest", 2]; if (!isNil "NF_fnc_menuNote") then { ["вызов медэвака отправлен", true] call NF_fnc_menuNote } }];
    SX_menuDo set ["sx_med_status", { [player, "status"] remoteExecCall ["SX_fnc_medCmd", 2] }];
    SX_menuDo set ["sx_med_go",     { [player, "go"] remoteExecCall ["SX_fnc_medCmd", 2] }];
    SX_menuDo set ["sx_med_cancel", { [player, "cancel"] remoteExecCall ["SX_fnc_medCmd", 2] }];
};
