// «Южный крест» · слой SX — личные очки игрока и звание (таблица переноса, строки 6 и 27).
// Грузится на КАЖДОЙ машине: учёт очков и начисления — на сервере, строки меню и звания на экране — у клиента.
//
// Пулы стороны Напфа (NF_pools) остаются для армии и генералов. Личные очки — у каждого игрока свои (как DCW_SCORE в старом ЮК,
// только по игроку): начисляются за задания, захваты городов, уничтоженного противника и участие в боях рядом,
// тратятся на покупку отрядов (sx\hcshop.sqf), огневую поддержку (sx\firemenu.sqf) и лагеря (sx\camps.sqf).
// Звание растёт от ЗАРАБОТАННЫХ очков (траты звание не снижают), ставится setRank и видно во вкладке «Южный крест».
// В режиме ЧВК (SX_pmc = true) названия званий условные: «оператор», «старший оператор», «командир группы» …
//
// Что даёт другим модулям (только сервер):
//   [ключИгрока|игрок|группа, очки, причина, тихо, вЗвание] call SX_fnc_scoreAdd → остаток на счету (для группы — сумма)
//       тихо = true — без строки в чате; вЗвание = false — очки не идут в «заработано» (возвраты)
//   [игрок, "own"|"pool", пул, ценаВПуле, ценаЛичными, причина] call SX_fnc_scorePay → [ok, текст, чек]
//   [чек] call SX_fnc_scoreRefund — вернуть списанное по чеку
//   ключ call SX_fnc_scoreGet → [на счету, заработано]; ключ call SX_fnc_scorePlayer → игрок в игре или objNull
//   ["WEST", пул] call SX_fnc_scorePoolFree → очки пула за вычетом обещанного заказам генералов
// На клиенте: player getVariable "SX_score" → [на счету, заработано, номер звания]; SX_payMode — "own" | "pool" (способ оплаты).
// Сохранение: ключ "score" в SX_saveHooks.

if (!isNil "SX_scoreLoaded") exitWith {};
SX_scoreLoaded = true;

SX_score_cfg = createHashMapFromArray [
    ["start",      400],     // личных очков у нового игрока
    ["killMan",    2],       // за бойца противника
    ["killCar",    6],       // за машину, катер
    ["killArmor",  15],      // за БТР, БМП, танк
    ["killAir",    20],      // за вертолёт, самолёт
    ["killStatic", 4],       // за станок, миномёт
    ["jobShare",   0.25],    // за задание: доля награды пулу …
    ["jobMin",     30],      // … но не меньше
    ["jobMax",     150],     // … и не больше
    ["jobOp",      1.5],     // множитель для операций и ночных заданий
    ["town",       50],      // захват города своей стороной: игрокам рядом
    ["townNear",   2500],    // м: «рядом» для захвата
    ["event",      5],       // участие: бой или удар своей стороны рядом с игроком (шина событий)
    ["eventNear",  1500],    // м
    ["eventGap",   180],     // с: не чаще для одного игрока
    ["tick",       10]       // с: сводка за бой, звания, публикация счёта
];

// Звания: [порог заработанных очков, звание движка, воинское, ЧВК]. Звание движка — для setRank.
SX_rankTable = [
    [0,    "PRIVATE",    "рядовой",   "оператор"],
    [100,  "CORPORAL",   "ефрейтор",  "старший оператор"],
    [300,  "SERGEANT",   "сержант",   "ведущий оператор"],
    [700,  "LIEUTENANT", "лейтенант", "командир группы"],
    [1400, "CAPTAIN",    "капитан",   "командир подразделения"],
    [2500, "MAJOR",      "майор",     "руководитель направления"],
    [4000, "COLONEL",    "полковник", "директор операций"]
];

// заработано → номер звания
SX_fnc_rankIndex = {
    private _e = _this;
    private _i = 0;
    { if (_e >= (_x select 0)) then { _i = _forEachIndex } } forEach SX_rankTable;
    _i
};

// номер звания → название (воинское или ЧВК)
SX_fnc_rankName = {
    private _row = SX_rankTable select ((_this max 0) min ((count SX_rankTable) - 1));
    _row select ([2, 3] select (missionNamespace getVariable ["SX_pmc", false]))
};

// у всех машин: звание бойцу (зовёт сервер через remoteExecCall на всех — так звание одинаково везде)
SX_fnc_scoreRankLocal = {
    params [["_u", objNull, [objNull]], ["_r", "PRIVATE", [""]]];
    if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};
    if (!isNull _u && {rank _u != _r}) then { _u setRank _r };
};

// клиент: строка о начислении или списании
SX_fnc_scoreNote = {
    params [["_d", 0, [0]], ["_why", "", [""]], ["_bal", 0, [0]]];
    if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
    systemChat format ["%1%2 личн. очков — %3 (на счету %4)", ["", "+"] select (_d >= 0), round _d, _why, round _bal];
};

// клиент: новое звание
SX_fnc_scoreRankNote = {
    params [["_idx", 0, [0]]];
    if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
    private _n = _idx call SX_fnc_rankName;
    hint parseText format ["<t size='1.15' color='#ffd24a'>Новое звание</t><br/>%1", _n];
    systemChat format ["Присвоено звание: %1", _n];
};

// ================= сервер =================
if (isServer) then {
    if (isNil "SX_score") then { SX_score = createHashMap };    // ключ игрока → [на счету, заработано всего]
    SX_scorePending = createHashMap;                            // ключ → [очки, уничтожено] за бой, ещё не показанные
    SX_scoreEvLast = createHashMap;                             // ключ → serverTime последней награды за участие
    SX_scoreJobs = createHashMap;                               // id задания → [название, награда, режим, вид]

    // игрок | ключ → ключ
    SX_fnc_scoreKeyOf = {
        if (_this isEqualType "") exitWith { _this };
        if (_this isEqualType objNull && {!isNull _this}) exitWith { _this call NF_fnc_rpPlayerKey };
        ""
    };

    // ключ → игрок в игре или objNull
    SX_fnc_scorePlayer = {
        private _k = _this;
        private _all = call NF_fnc_utilPlayers;
        private _i = _all findIf { (_x call NF_fnc_rpPlayerKey) == _k };
        if (_i < 0) then { objNull } else { _all select _i }
    };

    // ключ → запись [на счету, заработано] (создаёт новую со стартовым счётом)
    SX_fnc_scoreRec = {
        private _r = SX_score getOrDefault [_this, []];
        if (_r isEqualTo []) then { _r = [SX_score_cfg get "start", 0]; SX_score set [_this, _r] };
        _r
    };
    SX_fnc_scoreGet = { +(_this call SX_fnc_scoreRec) };

    // [ключ] → счёт на бойце игрока (публичная переменная) и его звание
    SX_fnc_scorePublish = {
        params ["_k"];
        private _pl = _k call SX_fnc_scorePlayer;
        if (isNull _pl) exitWith {};
        private _r = _k call SX_fnc_scoreRec;
        private _idx = (_r select 1) call SX_fnc_rankIndex;
        private _pub = [round (_r select 0), round (_r select 1), _idx];
        if ((_pl getVariable ["SX_score", []]) isNotEqualTo _pub) then { _pl setVariable ["SX_score", _pub, true] };
        private _eng = (SX_rankTable select _idx) select 1;
        if (alive _pl && {rank _pl != _eng}) then { [_pl, _eng] remoteExecCall ["SX_fnc_scoreRankLocal", 0] };
    };

    // [кто, очки, причина, тихо, вЗвание] → остаток
    SX_fnc_scoreAdd = {
        params [["_who", "", ["", objNull, grpNull]], ["_pts", 0, [0]], ["_why", "", [""]], ["_quiet", false, [false]], ["_earn", true, [false]]];
        if (_who isEqualType grpNull) exitWith {
            private _sum = 0;
            { _sum = _sum + ([_x, _pts, _why, _quiet, _earn] call SX_fnc_scoreAdd) } forEach ((units _who) select { isPlayer _x });
            _sum
        };
        private _k = _who call SX_fnc_scoreKeyOf;
        if (_k == "" || {_pts == 0}) exitWith { 0 };
        private _r = _k call SX_fnc_scoreRec;
        private _old = (_r select 1) call SX_fnc_rankIndex;
        _r set [0, ((_r select 0) + _pts) max 0];
        if (_pts > 0 && {_earn}) then { _r set [1, (_r select 1) + _pts] };
        private _new = (_r select 1) call SX_fnc_rankIndex;
        ["SCORE", format ["%1: %2%3 (%4) → на счету %5, заработано %6", _k, ["", "+"] select (_pts >= 0), round _pts, _why, round (_r select 0), round (_r select 1)]] call SX_fnc_log;
        [_k] call SX_fnc_scorePublish;
        private _pl = _k call SX_fnc_scorePlayer;
        if (!isNull _pl) then {
            if (!_quiet) then { [_pts, _why, _r select 0] remoteExecCall ["SX_fnc_scoreNote", _pl] };
            if (_new > _old) then { [_new] remoteExecCall ["SX_fnc_scoreRankNote", _pl] };
        };
        _r select 0
    };

    // [сторона, пул] → очки пула минус обещанное заказам генералов этой стороны (как проверка в NF_fnc_hqCheck)
    SX_fnc_scorePoolFree = {
        params [["_side", "WEST", [""]], ["_pool", "", [""]]];
        private _cash = [_side, _pool] call NF_fnc_poolGet;
        private _gens = missionNamespace getVariable ["A3W_gens", createHashMap];
        {
            if (_x isEqualType [] && {(_x param [4, ""]) isEqualTo _pool} && {((_gens getOrDefault [_x param [0, ""], createHashMap]) getOrDefault ["sideStr", ""]) == _side}) then {
                _cash = _cash - (_x param [5, 0]);
            };
        } forEach ((missionNamespace getVariable ["NF_buyQ", []]) + (missionNamespace getVariable ["NF_buyNow", []]));
        _cash
    };

    // [игрок, способ, пул, ценаВПуле, ценаЛичными, причина] → [ok, текст, чек]. Списывает сразу (вызывать вне кадра нельзя — атомарно).
    SX_fnc_scorePay = {
        params [["_pl", objNull, [objNull]], ["_how", "own", [""]], ["_pool", "", [""]], ["_poolCost", 0, [0]], ["_ownCost", 0, [0]], ["_why", "", [""]]];
        if (isNull _pl) exitWith { [false, "нет игрока", []] };
        if (_how == "pool") exitWith {
            private _cash = ["WEST", _pool] call SX_fnc_scorePoolFree;
            if (_cash < _poolCost) exitWith { [false, format ["в пуле «%1» доступно %2, нужно %3", _pool call NF_fnc_econName, floor _cash, _poolCost], []] };
            ["WEST", _pool, -_poolCost, _why] call NF_fnc_poolAdd;
            publicVariable "NF_pools";
            [true, format ["−%1 «%2»", _poolCost, _pool call NF_fnc_econName], ["pool", _pool, _poolCost, _why]]
        };
        private _k = _pl call NF_fnc_rpPlayerKey;
        private _r = _k call SX_fnc_scoreRec;
        if ((_r select 0) < _ownCost) exitWith { [false, format ["личных очков %1, нужно %2", floor (_r select 0), _ownCost], []] };
        [_k, -_ownCost, _why, true] call SX_fnc_scoreAdd;
        [true, format ["−%1 личн. очков", _ownCost], ["own", _k, _ownCost, _why]]
    };

    // [чек] → вернуть списанное
    SX_fnc_scoreRefund = {
        params [["_chk", [], [[]]]];
        if (count _chk < 4) exitWith {};
        _chk params ["_how", "_what", "_n", "_why"];
        if (_how == "pool") then {
            ["WEST", _what, _n, "возврат: " + _why] call NF_fnc_poolAdd;
            publicVariable "NF_pools";
        } else {
            [_what, _n, "возврат: " + _why, false, false] call SX_fnc_scoreAdd;
        };
    };

    // ---------- начисления ----------

    // убитый противник: очки игроку-стрелку, лидеру-игроку группы стрелка или хозяину отряда High Command
    SX_fnc_scoreKill = {
        params ["_killed", "_killer", "_inst"];
        if (isNull _killed) exitWith {};
        private _pts = 0;
        private _foe = false;
        if (_killed isKindOf "CAManBase") then {
            private _g = group _killed;
            _foe = !isNull _g && {side _g == SX_sideE};
            _pts = SX_score_cfg get "killMan";
        } else {
            if (_killed isKindOf "AllVehicles") then {
                _foe = ((crew _killed) findIf { !isNull (group _x) && {side (group _x) == SX_sideE} }) >= 0;
                _pts = SX_score_cfg get (call {
                    if (_killed isKindOf "Air") exitWith { "killAir" };
                    if (_killed isKindOf "Tank" || {_killed isKindOf "Wheeled_APC_F"}) exitWith { "killArmor" };
                    if (_killed isKindOf "StaticWeapon") exitWith { "killStatic" };
                    "killCar"
                });
            };
        };
        if (!_foe || {_pts <= 0}) exitWith {};
        private _src = if (!isNull _inst) then { _inst } else { effectiveCommander _killer };
        if (isNull _src || {_src == _killed}) exitWith {};
        private _sg = group _src;
        if (isNull _sg || {side _sg != SX_sideW}) exitWith {};
        private _k = "";
        if (isPlayer _src) then { _k = _src call NF_fnc_rpPlayerKey } else {
            if (isPlayer (leader _sg)) then { _k = (leader _sg) call NF_fnc_rpPlayerKey } else { _k = _sg getVariable ["SX_hcOwner", ""] };
        };
        if (_k == "") exitWith {};
        private _p = SX_scorePending getOrDefault [_k, [0, 0]];
        SX_scorePending set [_k, [(_p select 0) + _pts, (_p select 1) + 1]];
    };
    addMissionEventHandler ["EntityKilled", {
        params ["_killed", "_killer", "_inst"];
        [_killed, _killer, _inst] call SX_fnc_scoreKill;
    }];

    // задание завершено (опрос NF_jobOpen: в NF_fnc_jobFinish нет точки подключения)
    SX_fnc_scoreJobDone = {
        params ["_id", "_row"];
        _row params ["_title", "_pay", "_mode", "_slot"];
        private _st = _id call BIS_fnc_taskState;
        if (_st != "SUCCEEDED") exitWith {};
        if !(_pay isEqualType 0) then { _pay = 0 };
        private _c = SX_score_cfg;
        private _pts = ((_pay * (_c get "jobShare")) max (_c get "jobMin")) min (_c get "jobMax");
        if (_slot in ["op", "night"] || {_mode find "x_" == 0}) then { _pts = _pts * (_c get "jobOp") };
        _pts = round _pts;
        { [_x, _pts, format ["задание «%1»", _title]] call SX_fnc_scoreAdd } forEach ((call NF_fnc_utilPlayers) select { side group _x == SX_sideW });
    };

    // захват города своей стороной: игрокам рядом
    NF_townHooks pushBack {
        params ["_nm", "_new", "_old"];
        if (_new != "WEST") exitWith {};
        private _i = NF_towns findIf { (_x select 0) == _nm };
        if (_i < 0) exitWith {};
        private _tp = (NF_towns select _i) select 1;
        {
            if (alive _x && {side group _x == SX_sideW} && {(_x distance2D _tp) < (SX_score_cfg get "townNear")}) then {
                [_x, SX_score_cfg get "town", format ["взят город %1", _nm]] call SX_fnc_scoreAdd;
            };
        } forEach (call NF_fnc_utilPlayers);
    };

    // шина событий: бой или удар своей стороны рядом с игроком (не за свои же заявки огня: у них data «sxfire»)
    SX_eventHooks pushBack {
        params ["_e"];
        if ((_e getOrDefault ["side", ""]) != "WEST" || {_e getOrDefault ["open", false]}) exitWith {};
        if !((_e getOrDefault ["kind", ""]) in ["strike", "shooting", "raid", "airlift"]) exitWith {};
        private _data = _e getOrDefault ["data", []];
        if (_data isEqualType [] && {"sxfire" in _data}) exitWith {};
        private _txt = _e getOrDefault ["text", ""];
        if (["сорван", "свёрнут", "отошло"] findIf { (_txt find _x) >= 0 } >= 0) exitWith {};
        private _p = _e getOrDefault ["pos", [0, 0, 0]];
        private _c = SX_score_cfg;
        {
            private _k = _x call NF_fnc_rpPlayerKey;
            if (alive _x && {side group _x == SX_sideW} && {(_x distance2D _p) < (_c get "eventNear")} && {serverTime - (SX_scoreEvLast getOrDefault [_k, -1e6]) > (_c get "eventGap")}) then {
                SX_scoreEvLast set [_k, serverTime];
                [_x, _c get "event", "участие в бою рядом"] call SX_fnc_scoreAdd;
            };
        } forEach (call NF_fnc_utilPlayers);
    };

    // ---------- сохранение ----------
    SX_fnc_scoreSave = { SX_score toArray false };
    SX_fnc_scoreLoad = {
        params [["_rows", [], [[]]]];
        private _ok = _rows select { _x isEqualType [] && {count _x == 2} && {(_x select 0) isEqualType ""} && {(_x select 1) isEqualType []} && {count (_x select 1) == 2} };
        SX_score = createHashMapFromArray (_ok apply { [_x select 0, [((_x select 1) select 0) max 0, ((_x select 1) select 1) max 0]] });
        { [_x call NF_fnc_rpPlayerKey] call SX_fnc_scorePublish } forEach (call NF_fnc_utilPlayers);
        ["SCORE", format ["восстановлено счетов игроков: %1", count SX_score]] call SX_fnc_log;
    };
    SX_saveHooks pushBack ["score", "SX_fnc_scoreSave", "SX_fnc_scoreLoad"];

    // ---------- цикл: сводка за бой, задания, звания ----------
    [] spawn {
        waitUntil { sleep 2; time > 5 };
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            // сводка уничтоженного за последние секунды — одной строкой
            private _pend = createHashMap;
            isNil { _pend = SX_scorePending; SX_scorePending = createHashMap };    // одним куском: обработчик убийств не потеряет очки
            { [_x, _y select 0, format ["за бой (уничтожено: %1)", _y select 1]] call SX_fnc_scoreAdd } forEach _pend;
            // завершённые задания: были открыты, а теперь нет
            private _now = createHashMap;
            {
                private _o = _y getOrDefault ["offer", []];
                if (_o isEqualType [] && {count _o >= 7}) then { _now set [_o select 0, [_o select 2, _o select 6, _y getOrDefault ["mode", ""], _x]] };
            } forEach (missionNamespace getVariable ["NF_jobOpen", createHashMap]);
            { if !(_x in _now) then { [_x, _y] call SX_fnc_scoreJobDone } } forEach SX_scoreJobs;
            SX_scoreJobs = _now;
            // счёт и звание каждому игроку своей стороны (после возрождения боец новый — звание ставится заново)
            { if (side group _x == SX_sideW) then { [_x call NF_fnc_rpPlayerKey] call SX_fnc_scorePublish } } forEach (call NF_fnc_utilPlayers);
            sleep (SX_score_cfg get "tick");
        };
    };
};

// ================= клиент: строки меню =================
if (hasInterface) then {
    if (isNil "SX_payMode") then { SX_payMode = "own" };
    SX_menuRows pushBack {
        private _s = player getVariable ["SX_score", []];
        if (_s isEqualTo []) exitWith { [["Личные очки: ждём ответа сервера…", "none", "", "Счёт появится через несколько секунд."]] };
        _s params ["_bal", "_earned", "_idx"];
        private _next = SX_rankTable param [_idx + 1, []];
        private _tail = if (_next isEqualTo []) then { "Это высшее звание." } else {
            format ["До звания «%1» осталось заработать %2.", (_idx + 1) call SX_fnc_rankName, ((_next select 0) - _earned) max 0]
        };
        [
            [format ["Звание: %1 · личные очки: %2", _idx call SX_fnc_rankName, _bal], "none", "",
                format ["Личные очки начисляются за задания, захват городов, уничтоженного противника и участие в боях.<br/>Тратятся на отряды под High Command, огневую поддержку и лагеря.<br/><br/>На счету: %1<br/>Заработано всего: %2<br/>%3<br/><br/>Звание растёт от заработанного, траты его не снижают.", _bal, _earned, _tail]],
            [format ["Способ оплаты: %1", ["пул стороны", "личные очки"] select (SX_payMode == "own")], "sx_paymode", "",
                "Нажмите «Выполнить», чтобы переключить.<br/>Личные очки — ваш счёт.<br/>Пул стороны — общие очки армии (те же, что в магазине и штабе)."]
        ]
    };
    SX_menuDo set ["sx_paymode", {
        SX_payMode = ["own", "pool"] select (SX_payMode == "own");
        [format ["Оплата: %1", ["пул стороны", "личные очки"] select (SX_payMode == "own")], true] call NF_fnc_menuNote;
    }];
};
