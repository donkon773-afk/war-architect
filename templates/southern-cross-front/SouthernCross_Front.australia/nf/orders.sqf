// «Южный крест · Фронт» — приказы и сводка миссии для генералов. Только сервер.
// A3W_missionOrder — ядро зовёт его для каждого приказа генерала ДО собственной обработки (unscheduled: без sleep и waitUntil):
//   supply(class) → самолёт снабжения, depot(at) → склад БК, ammo(g) → грузовик снабжения, rearm(g) → пополнение из пула БК;
//   buy с точкой at в мёртвой зоне или на чужой территории — отказ; остальное уходит в ядро (nil).
// A3W_missionSitrep — текст миссии в сводку генерала каждый ход: фаза, фронт, очки, снабжение, склады БК, связь.
// Чужие функции зовутся только при их наличии: модуль работает и без supply.sqf, ammo.sqf, radio.sqf.
if (!isServer) exitWith {};

NF_orders_cfg = createHashMapFromArray [
    ["sitrepMax", 2050],     // символов в сводке миссии, не больше
    ["frontMax",  800],      // символов на часть «ФРОНТ»
    ["econMax",   400],      // …«ОЧКИ»
    ["supplyMax", 200],      // …«СНАБЖЕНИЕ»
    ["depotsMax", 200],      // …«СКЛАДЫ БК»
    ["radioMax",  180],      // …«СВЯЗЬ»
    // Разделитель частей сводки. Настоящий перевод строки нельзя: ответ идёт в Python через журнал RPT построчно, и перевод
    // строки внутри текста рвёт запись. Здесь два символа — обратная косая и n; Python заменяет их на перевод строки.
    ["sep",       "\n"],
    ["notReady",  "служба снабжения ещё не готова"]
];

// [текст, предел] → текст не длиннее предела (по символам, а не по байтам)
NF_fnc_ordClip = {
    params [["_text", "", [""]], ["_max", 200, [0]]];
    private _chars = toArray _text;
    if (count _chars > _max) then { _text = (toString (_chars select [0, _max - 1])) + "…" };
    _text
};

// id генерала → строка его стороны или ""
NF_fnc_ordSide = {
    private _gen = _this;
    if (isNil "A3W_gens") exitWith { "" };
    if !(_gen in A3W_gens) exitWith { "" };
    (A3W_gens get _gen) getOrDefault ["sideStr", ""]
};

// [gen, глагол в нижнем регистре, аргументы, группа] → nil (приказ идёт в ядро) или ["ok"|"error", текст]
NF_fnc_ordHandle = {
    params ["_gen", "_v", "_h", "_grp"];
    private _notReady = ["error", NF_orders_cfg get "notReady"];

    if (_v == "supply") exitWith {
        private _cls = _h getOrDefault ["class", ""];
        if !(_cls isEqualType "") then { _cls = "" };
        if (isNil "NF_fnc_supplyRequest") then { _notReady } else { [_gen, toLower _cls] call NF_fnc_supplyRequest }
    };
    if (_v == "depot") exitWith {
        private _at = _h getOrDefault ["at", []];
        if !(_at isEqualType []) then { _at = [] };
        if (isNil "NF_fnc_depotBuild") then { _notReady } else { [_gen, _at] call NF_fnc_depotBuild }
    };
    if (_v == "ammo") exitWith {
        if (isNil "NF_fnc_ammoTruck") then { _notReady } else { [_gen, _grp] call NF_fnc_ammoTruck }
    };
    if (_v == "rearm") exitWith {
        // функция вернула nil — этот случай миссия не обрабатывает, пополняет ядро
        if (isNil "NF_fnc_rearm") then { _notReady } else { [_gen, _grp] call NF_fnc_rearm }
    };
    if (_v == "buy") exitWith {
        // покупка с точкой установки: только на своей территории и не в мёртвой зоне
        private _err = "";
        private _at = _h getOrDefault ["at", []];
        if (_at isEqualType [] && {count _at >= 2} && {(_at select 0) isEqualType 0} && {(_at select 1) isEqualType 0}) then {
            private _side = _gen call NF_fnc_ordSide;
            if (_side != "") then {
                if (!isNil "NF_fnc_isDead" && {_at call NF_fnc_isDead}) then {
                    _err = "точка at в мёртвой зоне у линии фронта — ставить можно только в своём тылу";
                } else {
                    if (!isNil "NF_fnc_ownerAt") then {
                        private _own = _at call NF_fnc_ownerAt;
                        if (_own == "" || {surfaceIsWater _at}) then { _err = "точка at в воде или за краем карты — ставить можно только на своей суше" };
                        if (_own != "" && {_own != _side}) then { _err = "точка at на территории противника — ставить можно только на своей" };
                    };
                };
            };
        };
        if (_err != "") exitWith { ["error", _err] };
        // очередь поставок (smooth.sqf): один кадр — одна единица; саму поставку очередь проводит через ядро
        private _cls = _h getOrDefault ["class", ""];
        if (isNil "NF_fnc_buyEnqueue" || {!(_cls isEqualType "")} || {NF_buyDirect != "" && {(_h getOrDefault ["nfq", ""]) isEqualTo NF_buyDirect}}) exitWith { nil };
        private _n = _h getOrDefault ["n", 1];
        if !(_n isEqualType 0) then { _n = 1 };
        [_gen, _cls, ((round _n) max 1) min 5, if (_at isEqualType []) then { _at } else { [] }] call NF_fnc_buyEnqueue
    };
    nil
};

// Мост передаёт целый пакет: ядру нужны соседние приказы этого же хода для перевозки.
NF_ordersBatches = createHashMap; // один последний билет на генерала: [id, готово, ответ ядра]
NF_ordersInstance = str systemTimeUTC;
NF_ordersQueue = [];
NF_ordersWorker = scriptNull;
NF_fnc_ordersSubmit = {
    params [["_gen","",[""]],["_orders",[],[[]]],["_id",0,[0]]];
    if (_id < 1 || {_id != floor _id} || {isNil "A3WX_fnc_orders" && {isNil "A3W_fnc_orders"}} || {isNil "A3W_gens"} || {!(_gen in A3W_gens)}) exitWith {false};
    private _last = NF_ordersBatches getOrDefault [_gen,[]];
    if (_last isNotEqualTo [] && {(_last select 0) == _id}) exitWith {true};
    if (_last isNotEqualTo [] && {_id < (_last select 0) || {!(_last select 1)}}) exitWith {false};
    NF_ordersBatches set [_gen,[_id,false,[]]];
    NF_ordersQueue pushBack [_gen,_orders,_id];
    if (scriptDone NF_ordersWorker) then {
        NF_ordersWorker = [] spawn {
            // Очередь конечная. Освобождение флага и проверка пустоты атомарны.
            private _job = [];
            while {true} do {
                isNil {
                    _job = if (NF_ordersQueue isEqualTo []) then { NF_ordersWorker = scriptNull; [] } else { NF_ordersQueue deleteAt 0 };
                };
                if (_job isEqualTo []) exitWith {};
                _job params ["_gen","_orders","_id"];
                private _result = [];
                try {
                    if (NF_winner != "" || {!(call NF_fnc_warOn)}) then {throw "война окончена"};
                    _result = if (isNil "A3WX_fnc_orders") then {
                        [_gen,_orders] call A3W_fnc_orders
                    } else {
                        [_gen,_orders] call A3WX_fnc_orders
                    };
                } catch {
                    { _result pushBack [_forEachIndex,"error",_exception] } forEach _orders;
                };
                if (isNil "_result" || {!(_result isEqualType [])}) then {
                    _result = [];
                    { _result pushBack [_forEachIndex,"error","ядро не вернуло ответ"] } forEach _orders;
                };
                NF_ordersBatches set [_gen,[_id,true,_result]];
                sleep 0.01;
            };
        };
    };
    true
};
NF_fnc_ordersResult = {
    params ["_gen","_id",["_missingCount",0]];
    private _last = NF_ordersBatches getOrDefault [_gen,[]];
    // После таймаута закрываем только недоставленный билет. Запоздавший Submit
    // встретит тот же id и не выполнит пакет. Уже принятый продолжает работать.
    if (_missingCount > 0 && {_last isEqualTo [] || {(_last select 0) < _id && {_last select 1}}}) exitWith {
        private _errors = [];
        for "_i" from 0 to (_missingCount - 1) do { _errors pushBack [_i,"error","Пакет не дошёл до штаба"] };
        NF_ordersBatches set [_gen,[_id,true,_errors]];
        [true,_errors]
    };
    if (_last isEqualTo [] || {(_last select 0) != _id} || {!(_last select 1)}) exitWith {[]};
    [true,_last select 2]
};

// Один обработчик сохраняет порядок радиограмм в пакете.
NF_ordersRadioQueue = [];
NF_ordersRadioJob = scriptNull;
// ---------- крючки ядра ----------

// приказ генерала до ядра: nil — не обработано, ["ok"|"error", текст] — обработано миссией
A3W_missionOrder = {
    params [["_gen", "", [""]], ["_verb", "", [""]], ["_h", createHashMap, [createHashMap]], ["_grp", grpNull, [grpNull]]];
    if (!isNil "NF_fnc_radioTap" && {_verb != "buy"}) then {
        NF_ordersRadioQueue pushBack [_gen,_verb,_h];
        if (scriptDone NF_ordersRadioJob) then {
            NF_ordersRadioJob = [] spawn {
                private _entry = [];
                while {true} do {
                    isNil {
                        _entry = if (NF_ordersRadioQueue isEqualTo []) then { NF_ordersRadioJob = scriptNull; [] } else { NF_ordersRadioQueue deleteAt 0 };
                    };
                    if (_entry isEqualTo []) exitWith {};
                    _entry call NF_fnc_radioTap;
                    sleep 0.01;
                };
            };
        };
    };
    private _v = toLower _verb;
    private _r = [_gen, _v, _h, _grp] call NF_fnc_ordHandle;
    if (isNil "_r") exitWith { nil };
    if !(_r isEqualType [] && {count _r == 2} && {(_r select 0) in ["ok","error"]} && {(_r select 1) isEqualType ""}) then {
        _r = ["error", format ["миссия вернула непонятный ответ на %1", _v]];
    };
    ["ORDER", format ["%1 %2 → %3: %4", _gen, _v, _r select 0, _r select 1]] call NF_fnc_log;
    _r
};

// Во время первого фонового обхода мост сразу получает статус подготовки.
A3W_missionSitrep = {
    params [["_gen", "", [""]]];
    private _c = (missionNamespace getVariable ["NF_sitCache", createHashMap]) getOrDefault [_gen, []];
    private _winner = missionNamespace getVariable ["NF_winner",""];
    if (_winner != "") exitWith { format ["Война окончена. Победа стороны %1.",_winner] };
    if (_c isEqualTo []) exitWith { "Штаб готовит первую сводку." };
    _c select 1
};

// текст миссии в сводку генерала
NF_sitSide = createHashMap;                 // общие для стороны части, чтобы не считать четырежды за проход
NF_fnc_sitBuild = {
    params [["_gen", "", [""]]];
    private _side = _gen call NF_fnc_ordSide;
    private _parts = [];
    // [заголовок, текст (или nil), предел] — добавить часть, если текст есть
    private _add = {
        params ["_title", "_text", "_max"];
        if (isNil "_text") exitWith {};
        if !(_text isEqualType "") exitWith {};
        if (_text == "") exitWith {};
        _parts pushBack (_title + " " + ([_text, _max] call NF_fnc_ordClip));
    };

    // фаза и статус миссии
    private _status = format ["фаза %1", (missionNamespace getVariable ["NF_phase", 2]) max 2];
    if (call NF_fnc_warOn) then {
        _status = _status + format [", %1-я минута войны", (ceil ((time - (missionNamespace getVariable ["A3W_t0", time])) / 60)) max 1];
    };
    private _winner = missionNamespace getVariable ["NF_winner", ""];
    if (_winner != "") then {
        _status = _status + format ["; война окончена, победила сторона %1", _winner];
    } else {
        _status = _status + "; идут боевые действия";
        if (missionNamespace getVariable ["NF_perfBuyBlock", false]) then { _status = _status + "; покупки временно закрыты (на карте исчерпан бюджет ИИ)" };
    };
    ["МИССИЯ:", _status, 200] call _add;

    if (_side != "") then {
        if (!isNil "NF_fnc_frontText") then { ["ФРОНТ:", (if (_side in NF_sitSide) then { NF_sitSide get _side } else { private _ft = _side call NF_fnc_frontText; NF_sitSide set [_side, _ft]; _ft }), NF_orders_cfg get "frontMax"] call _add };
        if (!isNil "NF_fnc_econText") then { ["ОЧКИ:", _gen call NF_fnc_econText, NF_orders_cfg get "econMax"] call _add };
        private _key = _side + "_services";
        if !(_key in NF_sitSide) then {
            private _parts = [];
            if (!isNil "NF_fnc_supplyText") then { ["СНАБЖЕНИЕ:", _side call NF_fnc_supplyText, NF_orders_cfg get "supplyMax"] call _add };
            if (!isNil "NF_fnc_depotsText") then { ["СКЛАДЫ БК:", _side call NF_fnc_depotsText, NF_orders_cfg get "depotsMax"] call _add };
            if (!isNil "NF_fnc_cellText") then { ["ЗЕЛЁНЫЕ:", _side call NF_fnc_cellText, 230] call _add };
            if (!isNil "NF_fnc_radioText") then { ["СВЯЗЬ:", _side call NF_fnc_radioText, NF_orders_cfg get "radioMax"] call _add };
            NF_sitSide set [_key,_parts];
        };
        _parts append (NF_sitSide get _key);
    };
    [_parts joinString (NF_orders_cfg get "sep"), NF_orders_cfg get "sitrepMax"] call NF_fnc_ordClip
};

["ORDER", "крючки приказов и сводки миссии установлены"] call NF_fnc_log;
