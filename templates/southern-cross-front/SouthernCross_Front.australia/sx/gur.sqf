// «Южный крест · Фронт» — группа ГУР «Warhammer» и запросы коалиции для ЧВК Sharp End International (группа Хансман).
// Люди — sx\pmc_roster.sqf (w1…w8, резерв w9…w12, сюжетные лица SX_storyPeople); разговор и нейросеть «wh» — sx\pmc.sqf.
//
// Warhammer — живой отряд стороны игроков (не под HC). Он всю войну занят своим: разведка у фронта, отдых в тылу, бой.
// Его можно встретить случайно (Кобзарь окликнет в 300 м) или найти намеренно — значок «Warhammer» на карте после первой встречи.
//
// Сюжет (только в режиме ЧВК) — линия ГУР МО из Australia2038 (Акт I и «Чёрный журнал»), перенесённая в апрель 2035.
// Warhammer идёт по ней сам; группе Хансман приходят задачи, где нужна её помощь. Стадии SX_gurStage:
//   0 «Чужая война»       — Warhammer находит консула Литвина в Леоноре и передаёт Хансману, тот везёт его в Перт;
//   1 «Северный берег»    — Вилларе под штурмом: Warhammer вытаскивает Ткача, Бондара, Олейника, Ткача везёт Хансман;
//                           до этого боя Warhammer первым не стреляет (SX_gurEngaged), после — участник войны;
//   2 «Рубеж»             — застава на северной дороге: удержать вместе с Warhammer 4 минуты, три волны;
//   3 «Сорок секунд»      — ноутбук репортёра Уолша на посту у Налларбора;
//   4 «Мачта»             — совместно: генератор глушилки в Кубер-Педи; затем высадка малой части НАТО;
//   5 «Человек с камерой» — Warhammer вытаскивает Уолша из Алис-Спрингса, Хансман везёт в Перт;
//   6 «Чёрный журнал»     — терминал у Налларбора: оригинал журнала перед обстрелом Порт-Линкольна;
//   7 развилка по доле фронта (NF_frontShare): ≥ 0,55 — «Белая полоса» (свидетель Мэтт Коул, путь к хорошей концовке),
//                           ≤ 0,40 — «Немой эфир» (рейд на аппаратную, путь к плохой); через час решает перевес в половину;
//   8 «Открытый протокол» или «Окно тишины»; 9 «Между флагами» (Ноа Рид); 10 «Ответственность» — сверка архива;
//   11 — сюжет окончен (SX_gurEnd = "good" | "bad" | "lost"). Warhammer после концовки остаётся на континенте.
// Провал без гибели главного человека — дело остаётся, предложат позже; гибель человека — линия идёт дальше с потерей.
// Между стадиями 10–20 минут; группа может сама попросить следующую задачу (меню или «что дальше» в канале ГУР).
//
// Второстепенные запросы раз в 20–35 минут: ГУР (помощь в бою, раненый, совместный налёт) и коалиция (сопровождение и передача
// человека группе ГУР, обучение расчёта FPV, чувствительная разведка). Задачи коалиции — рекомендации: можно отказаться,
// но доверие штаба (SX_gurTrust, 0…100) от отказов и провалов падает. Принять — меню «Южный крест» или «принял» в канале ГУР.

SX_gur_cfg = createHashMapFromArray [
    ["intro", 75],            // вступление через, с после старта
    ["storyGap", 600],        // пауза между стадиями сюжета, с (+ до 600 случайно)
    ["reqMin", 1200], ["reqMax", 2100],   // второстепенные запросы, с
    ["offerLife", 300],       // второстепенный запрос ждёт ответа, с (сюжетный — пока не возьмут)
    ["meetR", 300],           // оклик при случайной встрече, м
    ["greetGap", 1800],       // не чаще для одного игрока, с
    ["contactR", 600],        // противник ближе — Warhammer в бою
    ["helpGap", 900],         // просьба о помощи в бою не чаще, с
    ["roamEvery", 600],       // новая своя задача Warhammer, с
    ["reinf", 1200],          // пополнение из резерва после гибели группы, с
    ["good", 0.55], ["bad", 0.40], ["forkWait", 3600]
];
SX_gurStageNames = ["Чужая война", "Северный берег", "Рубеж", "Сорок секунд", "Мачта", "Человек с камерой", "Чёрный журнал",
    "Белая полоса · Немой эфир", "Открытый протокол · Окно тишины", "Между флагами", "Ответственность", "Расследование закрыто"];

// ---------------------------------------------------------------- сервер
if (isServer) then {
    if (isNil "SX_gurStage") then { SX_gurStage = 0 };
    if (isNil "SX_gurEnd") then { SX_gurEnd = "" };
    if (isNil "SX_gurTrust") then { SX_gurTrust = 50 };
    if (isNil "SX_gurJobs") then { SX_gurJobs = createHashMap };     // id → задача
    if (isNil "SX_gurJobSeq") then { SX_gurJobSeq = 0 };
    if (isNil "SX_gurWipes") then { SX_gurWipes = 0 };
    if (isNil "SX_gurMet") then { SX_gurMet = false };
    if (isNil "SX_gurGreetT") then { SX_gurGreetT = createHashMap };
    if (isNil "SX_gurHeal") then { SX_gurHeal = [] };              // [pid, когда вернётся в строй]
    if (isNil "SX_gurAct") then { SX_gurAct = createHashMapFromArray [["what", "rest"], ["pos", []], ["until", 0]] };
    if (isNil "SX_gurEngaged") then { SX_gurEngaged = !SX_story };    // «первыми не стреляем» до боя в Вилларе (без режима ЧВК сюжета нет)
    if (isNil "SX_gurEvidence") then { SX_gurEvidence = 0 };      // линия репортёра: 0…3
    if (isNil "SX_gurBranch") then { SX_gurBranch = "" };        // "WITNESS" | "RELAY"
    if (isNil "SX_gurDone") then { SX_gurDone = [] };            // коды сделанных сюжетных задач
    if (isNil "SX_gurDead") then { SX_gurDead = [] };            // коды задач, где погиб главный человек
    if (isNil "SX_gurBeats") then { SX_gurBeats = [] };          // сыгранные сцены в эфире
    if (isNil "SX_gurLanded") then { SX_gurLanded = false };
    SX_gurBeatQ = [];
    SX_gurOwn = [];                                               // [точка, что делает] — своё дело Warhammer на стадии
    SX_gurStoryT = time + 1e9;    // ставится вступлением или загрузкой
    SX_gurReqT = time + (SX_gur_cfg get "reqMin");
    SX_gurHelpT = 0;
    SX_gurForkT = -1;
    SX_gurContact = [];
    publicVariable "SX_gurContact";

    // ---- речь
    // режим "gur": отряд игрока — группа ГУР МО «Оберег», обращения «Хансман» в репликах заменяются её именем
    SX_fnc_gurName = {
        if (missionNamespace getVariable ["SX_pmc", false]) exitWith { _this };
        _this regexReplace ["Хансман", missionNamespace getVariable ["SX_originName", "Оберег"]]
    };
    SX_fnc_gurSay = {
        params [["_u", objNull], ["_text", ""]];
        _text = _text call SX_fnc_gurName;
        if (isNull _u) then { _u = ["wh"] call SX_fnc_pmcLeader };
        ["wh", _u, _text] call SX_fnc_pmcSay;
    };
    SX_fnc_gurHq = {
        params [["_text", ""]];
        if (_text == "") exitWith {};
        _text = _text call SX_fnc_gurName;
        private _log = SX_pmcLog getOrDefault ["wh", [], true];
        _log pushBack ("Штаб коалиции: " + _text);
        if (!isNil "NF_fnc_radioEmit") then { ["WEST", "gur", format ["Штаб коалиции · %1", (SX_storyPeople get "liaison") select 0], _text, "", "W_gur"] call NF_fnc_radioEmit };
        (format ["[Штаб коалиции · %1] %2", (SX_storyPeople get "liaison") select 0, _text]) remoteExecCall ["systemChat", call SX_fnc_pmcTo];
    };
    SX_fnc_gurDiaryAll = {
        params ["_title", "_text"];
        SX_gurDiaryN = (missionNamespace getVariable ["SX_gurDiaryN", 0]) + 1;
        [_title, _text call SX_fnc_gurName] remoteExecCall ["SX_fnc_gurDiary", 0, format ["SX_gurDiary_%1", SX_gurDiaryN]];
    };

    // ---- места
    SX_fnc_gurHqPos = {
        private _h = missionNamespace getVariable ["NF_jobHQ", objNull];
        if (!isNull _h) exitWith { getPosATL _h };
        "WEST" call NF_fnc_basePos
    };
    SX_fnc_gurLand = {
        params ["_c", ["_r", 300]];
        private _p = if (isNil "NF_fnc_misLandPos") then { [] } else { [_c, _r, 5, 0.3] call NF_fnc_misLandPos };
        if (_p isEqualType [] && {count _p >= 2}) then { [_p select 0, _p select 1, 0] } else { [_c select 0, _c select 1, 0] }
    };
    // точка у линии фронта на стороне "WEST" | "EAST"; не нашлось — в 1,5 км от Warhammer или базы
    SX_fnc_gurFront = {
        params [["_side", "EAST"]];
        private _r = if (isNil "NF_fnc_jobFrontSpot") then { [] } else { [_side] call NF_fnc_jobFrontSpot };
        if (_r isEqualType [] && {count _r >= 2} && {(_r select 0) isEqualType 0}) exitWith { [_r select 0, _r select 1, 0] };
        private _l = ["wh"] call SX_fnc_pmcLeader;
        private _c = if (isNull _l) then { "WEST" call NF_fnc_basePos } else { getPosATL _l };
        [_c getPos [1500, random 360], 400] call SX_fnc_gurLand
    };
    // живые бойцы ЧВК: игроки стороны и группы Омега и Гамма
    SX_fnc_gurPmcUnits = {
        private _u = (call SX_fnc_pmcTo) select { alive _x };
        { _u append ([_y getOrDefault ["grp", grpNull]] call SX_fnc_pmcAlive) } forEach SX_pmcU;
        _u
    };
    SX_fnc_gurNear = {
        params ["_p", "_r", ["_onlyPlayers", false]];
        private _l = if (_onlyPlayers) then { (call SX_fnc_pmcTo) select { alive _x } } else { call SX_fnc_gurPmcUnits };
        (_l findIf { _x distance2D _p < _r }) >= 0
    };
    SX_fnc_gurFoesAt = {
        params ["_p", "_r"];
        { alive _x && {side group _x == SX_sideE} && {!captive _x} && {_x distance2D _p < _r} } count allUnits
    };

    // ---- отряд
    SX_fnc_gurSpawn = {
        params ["_pos", ["_people", []]];
        private _g = ["wh", _pos, _people, [], true] call SX_fnc_pmcSpawn;
        if (isNull _g) exitWith { grpNull };
        { _x setSkill (0.7 + random 0.15) } forEach units _g;
        SX_gurGrp = _g;
        publicVariable "SX_gurGrp";
        SX_gurAct set ["until", 0];
        _g
    };
    // [что, точка] — move, hold, attack, recon, rest, help
    SX_fnc_gurGo = {
        params ["_what", "_pos"];
        private _g = missionNamespace getVariable ["SX_gurGrp", grpNull];
        if (isNull _g || {_pos isEqualTo []}) exitWith {};
        // до боя в Вилларе — только ответный огонь (GREEN): Warhammer не сторона войны и первым не стреляет
        private _cm = { ["GREEN", _this] select SX_gurEngaged };
        switch (_what) do {
            case "attack"; case "help": { [_g, _pos, "SAD", "COMBAT", "FULL", "RED" call _cm] call SX_fnc_pmcWp };
            case "recon": { [_g, _pos, "MOVE", "STEALTH", "LIMITED", "GREEN"] call SX_fnc_pmcWp };
            case "hold": { [_g, _pos, "HOLD", "AWARE", "NORMAL", "YELLOW" call _cm] call SX_fnc_pmcWp };
            case "rest": { [_g, _pos, "HOLD", "SAFE", "LIMITED", "YELLOW" call _cm] call SX_fnc_pmcWp };
            default { [_g, _pos, "MOVE", "AWARE", "NORMAL", "YELLOW" call _cm] call SX_fnc_pmcWp };
        };
        SX_gurAct set ["what", _what];
        SX_gurAct set ["own", ""];
        SX_gurAct set ["pos", _pos];
        SX_gurAct set ["until", time + (SX_gur_cfg get "roamEvery") + random 300];
    };
    SX_fnc_gurActText = {
        if ((missionNamespace getVariable ["SX_gurContact", []]) isNotEqualTo []) exitWith { "ведём бой" };
        switch (SX_gurAct getOrDefault ["what", ""]) do {
            case "recon": { if ((SX_gurAct getOrDefault ["own", ""]) != "") then { "работаем: " + (SX_gurAct get "own") } else { "ведём разведку у линии фронта" } };
            case "rest": { "отдыхаем и пополняемся в тылу" };
            case "attack": { "идём на штурм" };
            case "help": { "идём вам на помощь" };
            case "hold": { "ждём на точке" };
            default { "выдвигаемся" };
        }
    };
    // доклад Warhammer для разговора и меню
    SX_fnc_gurReport = {
        private _g = missionNamespace getVariable ["SX_gurGrp", grpNull];
        private _al = [_g] call SX_fnc_pmcAlive;
        if (_al isEqualTo []) exitWith { "связи с группой нет" };
        private _l = ["wh"] call SX_fnc_pmcLeader;
        private _a = call SX_fnc_pmcAlpha;
        format ["в строю %1, %2; квадрат %3%4", count _al, call SX_fnc_gurActText, mapGridPosition _l,
            if (isNull _a) then { "" } else { format [", от вас %1 м на %2", round (_a distance _l), [_a, _l] call NF_fnc_sqSide] }]
    };
    SX_fnc_gurFacts = {
        private _f = [
            "Вы — отделение военной разведки Украины (ГУР МО), группа «Warhammer». Командир — майор Остап Гнатюк, «Кобзарь», заместитель — Андрей Кравец, «Кум». 5 апреля вы прилетели под Перт инструкторами на совместные учения по договору Киева с Пертом о военном сотрудничестве: это не союз и не обязательство воевать.",
            "7 апреля неизвестные обстреляли Порт-Линкольн, 8 апреля в 04:25 Восточный блок перешёл в наступление, глушилки отрезали материк от мира. Киев не отвечает, последний приказ — действовать по обстановке. ГУР действует сам: выяснить, кто обстрелял Порт-Линкольн, вывезти граждан Украины, вести разведку.",
            if (SX_gurEngaged) then { "После боя в Вилларе вы для всех участники войны." } else { "Правило: первыми не стреляем. Вы не сторона этой войны, и первый выстрел подтвердит всё, что о вас говорит противник." },
            "Штаб коалиции в Перте вам не командует, только просит: дежурный «Перт», капитан Грег Холт, и офицер связи, польский майор Марек Мазур, «Висла».",
            format ["Вы говорите по открытому каналу с командиром группы Хансман частной военной компании %1. Вы вместе учили расчёты FPV коалиции. Коалиция дала вам этот канал: ЧВК помогает по вашей просьбе, вы — им. Приказывать друг другу вы не можете, только договариваться.", SX_pmcCompany],
            if (SX_gurLanded) then { "В Перт дошла только малая часть сил НАТО: в союзе спорят о вводе войск, срок следующей волны не подтверждён." } else { "У коалиции не хватает людей: основные силы НАТО ещё в пути." },
            format ["Сюжет: «%1». Линия репортёра: %2 из 3. Доверие штаба коалиции к Хансману — %3 из 100.", SX_gurStageNames select (SX_gurStage min 11), SX_gurEvidence, SX_gurTrust],
            "Состояние группы: " + (call SX_fnc_gurReport) + "."
        ];
        private _open = (values SX_gurJobs) select { (_x get "state") in ["offer", "active"] };
        if (_open isNotEqualTo []) then { _f pushBack ("Открытые задачи: " + ((_open apply { format ["%1 (%2)", _x get "title", ["ждёт ответа", "идёт"] select ((_x get "state") == "active")] }) joinString "; ") + ".") };
        private _l = ["wh"] call SX_fnc_pmcLeader;
        if (!isNull _l) then {
            private _foes = [_l, 1500] call SX_fnc_pmcFoes;
            _f pushBack (if (_foes isEqualTo []) then { "Противника рядом не видно." } else {
                format ["Видим противника: %1.", ((_foes select [0, 3]) apply { format ["%1 в %2 м", _x select 2, round (_l distance2D (_x select 1))] }) joinString "; "]
            });
        };
        _f
    };

    // ---- люди заданий: [ключ, позиция, сторона группы, классы] → человек в своей группе, под защитой (captive)
    SX_fnc_gurPerson = {
        params ["_key", "_pos", ["_side", civilian], ["_classes", []]];
        private _cls = [_classes + ["C_man_polo_1_F"]] call NF_fnc_firstClass;
        private _g = createGroup [_side, true];
        private _u = _g createUnit [_cls, _pos, [], 3, "NONE"];
        if (isNull _u) exitWith { objNull };
        _u setCaptive true;
        _u allowFleeing 0;
        _u setBehaviour "CARELESS";
        [_g] call SX_fnc_noHC;
        private _st = SX_storyPeople getOrDefault [_key, [_key, ""]];
        _u setVariable ["NF_npcName", _st select 0, true];
        _u setVariable ["SX_story", _key, true];
        [_u, [_st select 0, _st select 0, _st select 0]] remoteExecCall ["setName", 0, _u];
        if (_key in ["trainee", "liaison"]) then {
            _u setVariable ["NF_npcSex", "f", true];
            private _fu = call SX_fnc_pmcFemaleUniform;
            if (_fu != "") then { _u forceAddUniform _fu };
            [_u, "max_female3", ""] remoteExecCall ["NF_fnc_applyAppearance", 0, _u];
        };
        removeAllWeapons _u;
        _u
    };
    // охрана противника у точки
    SX_fnc_gurGuards = {
        params ["_pos", ["_n", 6], ["_defend", true]];
        private _cls = createHashMap;
        if (!isNil "NF_fnc_ambArmy" && {!isNil "NF_amb_cls"}) then {
            private _nat = [_pos, "EAST"] call NF_fnc_ambArmy;
            _cls = NF_amb_cls getOrDefault [_nat, createHashMap];
            if (count _cls == 0) then { _cls = NF_amb_cls getOrDefault ["RU", createHashMap] };
        };
        private _roles = ["sl", "mg", "rifle", "at", "rifle", "marksman", "gl", "medic", "rifle", "mg"];
        private _g = createGroup [SX_sideE, true];
        for "_i" from 0 to (_n - 1) do {
            private _c = _cls getOrDefault [_roles select (_i min 9), _cls getOrDefault ["rifle", "O_Soldier_F"]];
            _g createUnit [_c, _pos getPos [5 + random 30, random 360], [], 0, "NONE"];
        };
        if ((units _g) isEqualTo []) exitWith { deleteGroup _g; grpNull };
        if (!isNil "BFW_fnc_fixSide") then { _g = [_g, SX_sideE] call BFW_fnc_fixSide };
        if (_defend) then { [_g, _pos] call BIS_fnc_taskDefend };
        _g
    };

    // ---- задачи
    // [вид, кто ("gur"|"hq"), стадия сюжета (-1 — второстепенная), заголовок, текст, точка, [[ключ, значение]…]] → задача
    SX_fnc_gurOffer = {
        params ["_kind", "_by", "_stage", "_title", "_text", "_pos", ["_extra", []]];
        SX_gurJobSeq = SX_gurJobSeq + 1;
        private _id = format ["sx_gur_%1", SX_gurJobSeq];
        private _j = createHashMapFromArray [
            ["id", _id], ["n", SX_gurJobSeq], ["kind", _kind], ["by", _by], ["stage", _stage], ["title", _title], ["text", _text], ["pos", _pos],
            ["state", "offer"], ["offT", if (_stage >= 0) then { 1e9 } else { time + (SX_gur_cfg get "offerLife") }],
            ["dead", 1e9], ["acc", 0], ["objs", []], ["gurPos", []], ["gurMode", "hold"], ["person", objNull], ["phase", ""], ["who", ""]
        ];
        { _j set [_x select 0, _x select 1] } forEach _extra;
        SX_gurJobs set [_id, _j];
        private _ask = format ["%1. %2 Ответ — меню «Южный крест» или «принял» / «отказ» в канале ГУР (%3).", _title, _text, ["WEST", "gur"] call NF_fnc_radioFreqText];
        if (_by == "gur") then { [objNull, "Хансман, есть дело. " + _ask] call SX_fnc_gurSay } else { [(["Просьба штаба: ", "Сюжетная задача: "] select (_stage >= 0)) + _ask] call SX_fnc_gurHq };
        call SX_fnc_gurPub;
        _j
    };
    SX_fnc_gurOpen = { (values SX_gurJobs) select { (_x get "state") in ["offer", "active"] } };
    SX_fnc_gurStoryOpen = { ((call SX_fnc_gurOpen) findIf { (_x get "stage") >= 0 }) >= 0 };

    // [игрок, id, да?] — ответ на предложение (меню и канал ГУР)
    SX_fnc_gurAnswer = {
        params [["_pl", objNull, [objNull]], ["_id", "", [""]], ["_yes", true, [true]]];
        if (isNull _pl || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}}) exitWith {};
        private _j = SX_gurJobs getOrDefault [_id, createHashMap];
        if (count _j == 0 || {(_j get "state") != "offer"}) exitWith { "Эта задача уже не актуальна." remoteExecCall ["hint", _pl] };
        if (_yes) then { [_j, _pl] call SX_fnc_gurStart } else {
            _j set ["state", "declined"];
            _j call SX_fnc_gurDrop;
            if ((_j get "by") == "hq") then { SX_gurTrust = (SX_gurTrust - 2) max 0; ["Понял. Задача снята, ищем других."] call SX_fnc_gurHq }
            else { [objNull, "Понял, справимся сами."] call SX_fnc_gurSay };
            if ((_j get "stage") >= 0) then { SX_gurStoryT = time + 600 };   // сюжет вернётся позже
            call SX_fnc_gurPub;
        };
    };
    SX_fnc_gurStart = {
        params ["_j", ["_pl", objNull]];
        _j set ["state", "active"];
        _j set ["t0", time];
        _j set ["tasked", true];
        private _id = _j get "id";
        private _kind = _j get "kind";
        private _dead = switch (_kind) do { case "support": { 900 }; case "meet": { 3600 }; case "train": { 2700 }; case "hold": { 1800 }; case "joint": { 4500 }; default { 3600 } };
        _j set ["dead", time + _dead];
        switch (_kind) do {
            case "deliver": { _j call SX_fnc_gurDeliverSetup };
            case "joint": {
                private _p = _j get "pos";
                private _jam = objNull;
                private _cls = [(_j getOrDefault ["objCls", []]) + ["Land_TTowerSmall_2_F", "Land_TTowerSmall_1_F", "Land_Communication_F"], "CfgVehicles"] call SX_fnc_pmcFirstItem;
                if (_cls != "") then { _jam = createVehicle [_cls, _p, [], 0, "CAN_COLLIDE"] };
                private _g = [_p, _j getOrDefault ["guards", 6]] call SX_fnc_gurGuards;
                _j set ["obj", _jam];
                _j set ["objs", [_jam] + (if (isNull _g) then { [] } else { units _g })];
                if (!isNull _jam) then { [_jam] remoteExec ["SX_fnc_gurChargeAct", 0, _jam] };
                private _l = ["wh"] call SX_fnc_pmcLeader;
                private _from = if (isNull _l) then { call SX_fnc_gurHqPos } else { getPosATL _l };
                _j set ["gurPos", [_p getPos [450, _p getDir _from], 200] call SX_fnc_gurLand];
                _j set ["gurMode", "hold"];
                _j set ["attackT", time + 900];
            };
            case "raid": {
                private _g = [_j get "pos", 5] call SX_fnc_gurGuards;
                _j set ["objs", if (isNull _g) then { [] } else { units _g }];
                _j set ["gurPos", _j get "pos"];
                _j set ["gurMode", "attack"];
            };
            case "train": {
                private _u = ["trainee", [call SX_fnc_gurHqPos getPos [20, random 360], 60] call SX_fnc_gurLand, SX_sideW, ["B_officer_F", "B_Soldier_F"]] call SX_fnc_gurPerson;
                _j set ["person", _u];
                _j set ["objs", [_u]];
                _j set ["pos", getPosATL _u];
            };
            case "hold": {
                _j set ["gurPos", _j get "pos"];
                _j set ["gurMode", "hold"];
            };
            case "intel": {
                // ноутбук или терминал на земле у точки; охрана — если задана
                private _cls = [(_j getOrDefault ["objCls", []]) + ["Land_Laptop_unfolded_F", "Land_Laptop_F"], "CfgVehicles"] call SX_fnc_pmcFirstItem;
                private _p = [_j get "pos", 60] call SX_fnc_gurLand;
                private _o = if (_cls == "") then { objNull } else { createVehicle [_cls, _p, [], 0, "CAN_COLLIDE"] };
                if (!isNull _o) then { _j set ["obj", _o]; _j set ["objs", [_o]]; _j set ["pos", getPosATL _o] };
                if ((_j getOrDefault ["guards", 0]) > 0) then {
                    private _g = [_j get "pos", _j get "guards"] call SX_fnc_gurGuards;
                    if (!isNull _g) then { _j set ["objs", (_j get "objs") + units _g] };
                };
            };
            case "meet": {
                _j set ["gurPos", _j get "pos"];
                _j set ["gurMode", "hold"];
            };
            case "support": {
                _j set ["gurPos", _j get "pos"];
                _j set ["gurMode", "hold"];
            };
        };
        private _type = switch (_kind) do { case "joint"; case "raid": { "destroy" }; case "deliver": { "meet" }; case "support"; case "hold": { "defend" }; case "sensitive": { "scout" }; case "intel": { "intel" }; default { "move" } };
        [SX_sideW, _id, [_j get "text", _j get "title", ""], _j get "pos", "ASSIGNED", 3, true, _type, true] call BIS_fnc_taskCreate;
        private _by = if (isNull _pl) then { "Хансман" } else { name _pl };
        if ((_j get "by") == "gur") then { [objNull, format ["Принято, %1. Работаем.", _by]] call SX_fnc_gurSay } else { [format ["Принято, %1. Спасибо, Хансман.", _by]] call SX_fnc_gurHq };
        ["GUR", format ["задача %1 «%2» принята", _id, _j get "title"]] call SX_fnc_log;
        SX_gurAct set ["until", 0];
        call SX_fnc_gurPub;
    };
    // доставка человека: откуда (hq — штаб коалиции, gur — у Warhammer, here — точка pos), куда (gur | hq)
    SX_fnc_gurDeliverSetup = {
        private _j = _this;
        private _from = _j getOrDefault ["from", "hq"];
        private _key = _j getOrDefault ["personKey", "source"];
        switch (_from) do {
            case "hq": {
                private _u = [_key, [call SX_fnc_gurHqPos getPos [25, random 360], 60] call SX_fnc_gurLand, civilian, _j getOrDefault ["classes", []]] call SX_fnc_gurPerson;
                _j set ["person", _u]; _j set ["objs", [_u]]; _j set ["phase", "wait"]; _j set ["pos", getPosATL _u];
                // Warhammer ждёт в своём тылу
                private _l = ["wh"] call SX_fnc_pmcLeader;
                if (!isNull _l) then { _j set ["gurPos", [_l getPos [200, random 360], 200] call SX_fnc_gurLand]; _j set ["gurMode", "hold"] };
            };
            case "gur": {
                // Warhammer сначала забирает человека у capPos (там может стоять охрана противника), потом ждёт на встрече
                _j set ["phase", "gur"]; _j set ["gurPos", _j get "capPos"]; _j set ["gurMode", "attack"]; _j set ["capT", time + 1200];
                if ((_j getOrDefault ["guards", 0]) > 0) then {
                    private _g = [_j get "capPos", _j get "guards"] call SX_fnc_gurGuards;
                    if (!isNull _g) then { _j set ["guardsGrp", _g] };
                };
            };
            case "pos": {
                // человек ждёт у точки задачи, Хансман забирает его сам
                private _u = [_key, [_j get "pos", 40] call SX_fnc_gurLand, civilian, _j getOrDefault ["classes", []]] call SX_fnc_gurPerson;
                _j set ["person", _u]; _j set ["objs", [_u]]; _j set ["phase", "wait"];
                if (!isNull _u) then { _j set ["pos", getPosATL _u] };
            };
            case "here": { _j set ["phase", "wait"] };
        };
    };
    SX_fnc_gurFinish = {
        params ["_j", ["_res", "done"], ["_note", ""]];
        if !((_j get "state") in ["active", "offer"]) exitWith {};
        _j set ["state", _res];
        private _id = _j get "id";
        private _story = (_j get "stage") >= 0;
        if (_j getOrDefault ["tasked", false]) then { [_id, ["SUCCEEDED", "FAILED", "CANCELED"] select (((["done", "failed", "void"] find _res) max 0) min 2)] call BIS_fnc_taskSetState };
        if (_res != "done") then { _j call SX_fnc_gurDrop };
        switch (_res) do {
            case "done": {
                SX_gurTrust = (SX_gurTrust + ([5, 8] select ((_j get "by") == "hq")) + ([0, 4] select _story)) min 100;
                if (!isNil "SX_fnc_scoreAdd") then {
                    private _a = call SX_fnc_pmcAlpha;
                    if (!isNull _a) then { [group _a, [80, 150] select _story, "задача: " + (_j get "title")] call SX_fnc_scoreAdd };
                };
            };
            case "failed": { SX_gurTrust = (SX_gurTrust - 10) max 0 };
        };
        if (_note != "") then { if ((_j get "by") == "gur") then { [objNull, _note] call SX_fnc_gurSay } else { [_note] call SX_fnc_gurHq } };
        // люди и предметы задачи уходят со сцены, если их не забрали в группы
        {
            private _o = _x;
            if (!isNull _o) then {
                private _keep = (_o isKindOf "CAManBase") && {group _o == (missionNamespace getVariable ["SX_gurGrp", grpNull]) || {isPlayer leader group _o} || {side group _o == SX_sideE}};
                if (!_keep) then { [_o] spawn { sleep 120; private _o = _this select 0; if (!isNull _o && {!isPlayer leader group _o}) then { deleteVehicle _o } } };
            };
        } forEach (_j get "objs");
        // охрана противника остаётся воевать; уборщик мира подберёт
        if (_story) then {
            if (_res in ["done", "failed"]) then { [_j, _res] call SX_fnc_gurStoryNext } else { SX_gurStoryT = time + 600 };
        };
        ["GUR", format ["задача %1 «%2» — %3; доверие %4", _id, _j get "title", _res, SX_gurTrust]] call SX_fnc_log;
        SX_gurAct set ["until", 0];
        call SX_fnc_gurPub;
    };
    // раненый ГУР, которого не забрали, — группа выносит сама
    SX_fnc_gurDrop = {
        private _j = _this;
        if !(_j getOrDefault ["wounded", false]) exitWith {};
        private _w = _j getOrDefault ["person", objNull];
        if (isNull _w || {!alive _w} || {isPlayer leader group _w}) exitWith {};
        _w setUnconscious false;
        _w setCaptive false;
        private _g = missionNamespace getVariable ["SX_gurGrp", grpNull];
        if (!isNull _g && {([_g] call SX_fnc_pmcAlive) isNotEqualTo []}) then { [_w] joinSilent _g; [objNull, format ["%1 — вынесем сами.", _j get "who"]] call SX_fnc_gurSay };
    };
    SX_fnc_gurCancelAll = {
        { if ((_x get "state") in ["offer", "active"]) then { [_x, "void"] call SX_fnc_gurFinish } } forEach (values SX_gurJobs);
    };

    // ---- сюжет ГУР МО
    // Канон — Australia2038: Акт I и расследование «Чёрный журнал» (G:\Architect War\docs\australia2038\ACT1_CONTRACT_RU.md;
    // missions\Australia2038.australia\functions\sofAct\fn_sofActPlan, fn_sofActLines, fn_sofActPrologue; sofStory\fn_sofStoryPlan).
    // Перенесён в мир «Южного креста»: ноябрь 2038 → апрель 2035 (те же промежутки до старта), НАТО как сторона → коалиция,
    // ОСПД → Восточный блок, ОРА → ополченцы Восточного блока, группа «Оберег» → «Warhammer». Warhammer идёт по линии сам,
    // группе Хансман приходят задачи, где без неё никак: передача людей, совместные операции, работа за линией.
    // [имя из NF_towns, радиус, сторона для запасной точки] → точка на суше рядом с городом
    SX_fnc_gurTown = {
        params ["_name", ["_r", 300], ["_side", "EAST"]];
        private _i = NF_towns findIf { (_x select 0) == _name };
        if (_i < 0) exitWith { _side call SX_fnc_gurFront };
        private _c = (NF_towns select _i) select 1;
        [[_c select 0, _c select 1, 0], _r] call SX_fnc_gurLand
    };
    // [кто, текст]: "kum" — заместитель Warhammer (нет его — командир), "kobzar" — командир, "perth" и "vistula" — штаб коалиции в Перте
    SX_fnc_gurLine = {
        params ["_who", "_text"];
        switch (_who) do {
            case "kum": {
                private _u = (([missionNamespace getVariable ["SX_gurGrp", grpNull]] call SX_fnc_pmcAlive) select { (_x getVariable ["SX_pid", ""]) == "w2" }) param [0, objNull];
                [_u, _text] call SX_fnc_gurSay;
            };
            case "kobzar": { [objNull, _text] call SX_fnc_gurSay };
            case "perth"; case "vistula": {
                private _st = SX_storyPeople getOrDefault [_who, [_who, ""]];
                private _log = SX_pmcLog getOrDefault ["wh", [], true];
                _log pushBack format ["%1 (%2): %3", _st select 0, _st select 1, _text];
                (format ["[%1] %2", _st select 0, _text]) remoteExecCall ["systemChat", call SX_fnc_pmcTo];
            };
            default { [_text] call SX_fnc_gurHq };
        };
    };
    // [код] — сцена в эфире, один раз; сцены идут одной очередью без наложения
    SX_fnc_gurBeat = {
        params ["_code"];
        if (_code in SX_gurBeats) exitWith {};
        SX_gurBeats pushBack _code;
        private _rows = [_code] call SX_fnc_gurBeatLines;
        if (_rows isEqualTo []) exitWith {};
        SX_gurBeatQ append _rows;
        if (isNil "SX_gurBeatH" || {scriptDone SX_gurBeatH}) then {
            SX_gurBeatH = [] spawn {
                while { SX_gurBeatQ isNotEqualTo [] } do {
                    (SX_gurBeatQ deleteAt 0) params ["_who", "_text", ["_pause", 5]];
                    [_who, _text] call SX_fnc_gurLine;
                    sleep _pause;
                };
            };
        };
    };
    SX_fnc_gurBeatLines = {
        params ["_code"];
        switch (_code) do {
            case "INTRO": {[
                ["kum", "Командир, сеанс с Киевом опять пустой. Четвёртые сутки один шум на всех частотах.", 5],
                ["kum", "Приказ всё тот же, от 8 апреля: по обстановке. Значит, решаем сами.", 5],
                ["perth", "Warhammer, я Перт. Слышу вас. Приказывать не могу, вы не в моём подчинении. Сказать, где горит, могу.", 6],
                ["vistula", "Warhammer, я Висла. По бумагам вы участники учений, а не воюющая сторона. Пока так, огнём коалиции прикрыть вас не смогу.", 6],
                ["kum", "На западе три дела: осколки, консул, запись с беспилотника. Людей предупредил: огонь только в ответ.", 5],
                ["kobzar", "Хансман, осколки и запись берём на себя. Консул в Леоноре, на него рук не хватает. Найдём — позову.", 4]
            ]};
            case "S1_DONE": {
                private _r = [
                    ["vistula", "Warhammer, я Висла. Материалы получил. Били калибром 155: такие стволы есть и у коалиции, и у Восточного блока. Кто стрелял, пока не ясно.", 6],
                    ["kum", "Нас обвинили сразу, а доказать никто ничего не может. Ни они, ни мы.", 5]
                ];
                if ("CONSUL" in SX_gurDead) then { _r pushBack ["kobzar", "Литвина не уберегли. Список остался у его водителя, Павла Гуменюка. Его вывезем сами.", 5] };
                _r pushBack ["perth", "Warhammer, я Перт. Леонора и Налларбор пока стоят. Есть разговор про север, Висла выйдет на вас отдельно.", 5];
                _r
            };
            case "S2_START": {[
                ["vistula", "Warhammer, я Висла. Это просьба, не приказ. В Вилларе ваш гражданин, Роман Ткач. Говорит, что снял батарею у Порт-Линкольна накануне обстрела.", 6],
                ["vistula", "С ним ещё двое ваших. Нашим офицерам он не верит, своим поверит. И других групп на севере у меня всё равно нет.", 6],
                ["perth", "Город штурмуют ополченцы Восточного блока, их авиация работает по кварталам. Гарнизон держится.", 6],
                ["kum", "Тихо там не будет, командир. Первыми не стреляем, но если начнут они, ответим.", 5]
            ]};
            case "S2_ENGAGED": {[
                ["kum", "По нам работают, командир! Это не шальные, бьют прицельно. Отвечаем!", 3],
                ["perth", "Warhammer, я Перт. Контакт принял. Теперь запрашивайте поддержку как все: что смогу, дам.", 5],
                ["vistula", "Warhammer, я Висла. Записал: первым огонь открыл противник, вы ответили. Но в сводке вы теперь участники боя, и обратно это не отыграть.", 6],
                ["kum", "Вот и всё. Были гостями, стали стороной. Людей выводим, остальное потом.", 4]
            ]};
            case "S2_DONE": {
                private _r = if ("NORTHSHORE" in SX_gurDead) then {[
                    ["perth", "Warhammer, я Перт. Бондара и Олейника принял. Жаль Ткача. Гарнизон Вилларе ещё на связи, но ненадолго.", 6],
                    ["vistula", "Бондар привёз копию. Ночь, четыре орудия, знаков нет. Ткач стоял с пультом у дороги и слышал расчёт: говорили по-английски. Но без Ткача запись оспорят: снимал он, и подтвердить это некому.", 7]
                ]} else {[
                    ["perth", "Warhammer, я Перт. Людей принял. Гарнизон Вилларе ещё на связи, но ненадолго.", 6],
                    ["vistula", "Записи Ткача посмотрели. Ночь, четыре орудия на гравийной площадке за городом, знаков нет. Сам он стоял с пультом у дороги и слышал расчёт: говорили по-английски. Кто это, он не знает. И мы пока тоже.", 7]
                ]};
                _r append [
                    ["perth", "В порту выгружается механизированная рота морпехов, первая техника за неделю. На рубеже нужны все.", 5],
                    ["kum", "Наши инструкторы уже пошли на рубеж к гарнизонам. Договор договором, а стреляют теперь и по ним.", 5]
                ];
                _r
            };
            case "S3_DONE": {[
                ["perth", "Warhammer, я Перт. Подступы держатся. В порту высаживается британская и канадская пехота, пойдут на Налларбор и в Леонору.", 6]
            ]};
            case "REPORTER_1": {[
                ["perth", "Файл с поста получен. Уолш успел передать сорок секунд видео из Кубер-Педи. Заметки ведут туда же.", 5],
                ["vistula", "Обороной это не закончить. У Восточного блока склад топлива на северной дороге, глушилка в Кубер-Педи и резервы в центре, а мы их не видим.", 6]
            ]};
            case "S4_START": {[
                ["perth", "Теперь за линию. Мачта в Кубер-Педи, склад у северной дороги, посты в центре. На подступах надо выводить людей.", 6],
                ["vistula", "Поддержка за линией будет слабее, чем на рубеже. Рассчитывайте на себя и докладывайте всё, что видите.", 5],
                ["kum", "За линию ходить мы умеем. Воды берём вдвое: тут на сто километров один колодец.", 5]
            ]};
            case "ACT_END": {
                private _r = [["perth", "Всем, я Перт. Первые корабли основных сил в переходе, порт готов их принять. Рубеж удержан. Спасибо, отдыхайте по очереди.", 6]];
                if ("MAST" in SX_gurDone) then {
                    _r append [
                        ["kum", "Командир, Киев пробился! Секунд десять, потом опять шум. Передали одно: решение подтверждаем, дальше по обстановке.", 6],
                        ["kum", "Договор, значит, всё ещё не союз. Но работать можно.", 40]
                    ];
                } else {
                    _r append [
                        ["kum", "Киев молчит, командир. Мачта в Кубер-Педи так и работает: пока она там, сеанса не будет.", 5],
                        ["kum", "Приказ тот же, по обстановке. Договор всё ещё не союз. Но работать можно.", 40]
                    ];
                };
                _r
            };
            case "LANDING": {[
                ["perth", "Всем, я Перт. Первый транспорт у причала. Дошла малая часть того, что обещали.", 5],
                ["vistula", "В НАТО всё ещё спорят о вводе сил. Европейские правительства держат боеспособные части дома: боятся, что РФ ударит, пока те здесь.", 6],
                ["perth", "Срок следующей волны не подтверждён. Наступаем тем, что есть.", 5],
                ["kum", "Знакомая песня, командир. Дома мы её слушали четыре года.", 4]
            ]};
            case "REPORTER_2": {[
                ["perth", "Запись сверили. Противник ищет двух журналистов с камерой. В последний раз их видели в Алис-Спрингсе.", 5]
            ]};
            case "REPORTER_3": {
                if ("REPORTER_3" in SX_gurDead) then {[
                    ["vistula", "Киран Уолш погиб. Накано ушёл с картой памяти, Warhammer его вытащил. Запись цела. Кубер-Педи, 9 апреля: задержанных выводят к отвалам и расстреливают. Рядом стоят советники Восточного блока.", 7],
                    ["vistula", "Копии уйдут первым бортом в Брюссель и в редакции. Что там решат, не знаю. Промолчать будет труднее.", 6]
                ]} else {[
                    ["vistula", "Уолш у нас, запись цела. Кубер-Педи, 9 апреля: задержанных выводят к отвалам и расстреливают. Рядом стоят советники Восточного блока.", 7],
                    ["vistula", "Копии уйдут первым бортом в Брюссель и в редакции. Что там решат, не знаю. Промолчать будет труднее.", 6]
                ]}
            };
            case "HOLD_RELEASE": {[
                ["vistula", "После видео из Кубер-Педи два парламента проголосовали иначе. Часть тяжёлых рот, которые держали дома, получила приказ грузиться.", 6],
                ["perth", "Первая партия идёт в Перт. Сроки предварительные, на них пока не рассчитывайте.", 5]
            ]};
            case "LEDGER": {[
                ["vistula", "Оригинал журнала у нас. Отметку ставили с подписью, но подпись могли подменить. Ни одна версия пока не доказана.", 6],
                ["kum", "Хоть что-то настоящее. Дальше надо понять, кто нажимал кнопку.", 4]
            ]};
            case "FORK_WITNESS": {[
                ["vistula", "Фронт держится, у штаба есть время разбирать журнал открыто. Нужен свидетель: связист Мэтт Коул в Леоноре.", 6],
                ["perth", "Людей у меня на одно дело. Вывезем Коула — рейд на аппаратную отменяю.", 5]
            ]};
            case "FORK_RELAY": {[
                ["perth", "Фронт сыплется, разбирать журнал некогда. Идём силой: аппаратная в Вилларе.", 5],
                ["vistula", "Без работающей аппаратуры цепочку приказов будет труднее проверить. Но людей на свидетеля у штаба уже нет.", 6]
            ]};
            case "COLE_LOST": {[
                ["vistula", "Коул погиб. Открыто разбирать дело теперь нечем. Остаётся силовой путь: аппаратура в Пайн-Гэпе.", 6]
            ]};
            case "RECKON_GOOD": {[
                ["vistula", "Сверка закончена. Сохранённые показания позволяют комиссии отделить подменённые сообщения от приказов, которые действительно подтвердили офицеры.", 7],
                ["kum", "Это конец расследования, командир, а не победа. Война идёт дальше.", 5],
                ["kobzar", "Хансман, спасибо. Без вас мы бы это не вытянули.", 4]
            ]};
            case "RECKON_BAD": {[
                ["vistula", "Сверка закончена. После силового рейда в документах остаются пробелы. Штаб укажет, что осталось недоказанным, и передаст материалы дальше.", 7],
                ["kum", "Кого-то назовут, кого-то нет. Это конец расследования, а не победа.", 5],
                ["kobzar", "Хансман, спасибо, что были рядом. Сделали, что могли.", 4]
            ]};
            default { [] };
        };
    };
    // хроника 5–12 апреля для журнала (пролог линии ГУР)
    SX_fnc_gurChronicle = {
        private _p = [
            ["Договор", "Киев подписал с Пертом договор о военном сотрудничестве. Это не союз и не обязательство воевать: инструкторы, опыт, совместные учения."],
            ["5 апреля", "Отделение ГУР МО «Warhammer» и ещё 60 инструкторов, ветеранов войны 2022–2026 годов, прилетели на совместные учения под Перт. План был простой: месяц показывать коалиции, как сегодня работают беспилотники и малые группы, и домой. Расчёты FPV учили вместе с подрядчиками " + SX_pmcCompany + "."],
            ["7 апреля", "Обстрелян Порт-Линкольн, город на южном побережье. Кто стрелял, неизвестно. Коалиция обвиняет Восточный блок, тот — коалицию и участников учений, и в его новостях украинские инструкторы уже наводят орудия."],
            ["8 апреля, 04:25", "Восточный блок наступает на всех направлениях. За четыре дня потеряны центр, юг и восток. Участники учений с тяжёлыми потерями отходят на запад. Warhammer отходит с ними, отвечая только тем, кто стреляет по нему."],
            ["Глушилки", "Глушилки режут внешнюю связь. Спутник и короткие волны забиты шумом. Последнее, что пришло из Киева 8 апреля: действовать по обстановке, беречь людей. С тех пор на вызовы никто не отвечает."],
            ["12 апреля, 05:00", "Киев молчит. ГУР МО решает действовать само: выяснить, кто обстрелял Порт-Линкольн, найти и вывезти граждан Украины, вести разведку. Коалиция Warhammer не командует, штаб в Перте может только просить: дежурный «Перт», капитан Грег Холт, и офицер связи, польский майор Марек Мазур, «Висла». Правило одно: первыми не стреляем. Мы не сторона этой войны, и если начнём мы, подтвердим всё, что о нас говорят."]
        ];
        (_p apply { format ["<font color='#9fd0ff'>%1</font><br/>%2", _x select 0, _x select 1] }) joinString "<br/><br/>"
    };

    SX_fnc_gurStoryNext = {
        params ["_j", "_res"];
        if (SX_gurEnd != "") exitWith {};
        private _st = _j get "stage";
        private _code = _j getOrDefault ["code", ""];
        // провал без гибели главного человека: дело остаётся, к нему вернутся позже
        if (_res != "done" && {!(_j getOrDefault ["lost", false])}) exitWith {
            SX_gurStoryT = time + 600;
            [objNull, "Не вышло. Дело за нами остаётся, вернёмся к нему позже."] call SX_fnc_gurSay;
        };
        if (_res == "done") then { SX_gurDone pushBackUnique _code } else { SX_gurDead pushBackUnique _code };
        switch (_st) do {
            case 0: { ["S1_DONE"] call SX_fnc_gurBeat };
            case 1: {
                if (!SX_gurEngaged) then { SX_gurEngaged = true; ["S2_ENGAGED"] call SX_fnc_gurBeat };
                ["S2_DONE"] call SX_fnc_gurBeat;
                ["Северный берег", "В Вилларе Warhammer попал под огонь и ответил. Нейтралитет кончился: в сводках коалиции и Восточного блока ГУР теперь участник боёв. Записи Ткача: ночь перед обстрелом Порт-Линкольна, четыре орудия без знаков, расчёт говорил по-английски. Кто это, пока неизвестно."] call SX_fnc_gurDiaryAll;
            };
            case 2: { ["S3_DONE"] call SX_fnc_gurBeat };
            case 3: { SX_gurEvidence = SX_gurEvidence max 1; ["REPORTER_1"] call SX_fnc_gurBeat };
            case 4: {
                ["ACT_END"] call SX_fnc_gurBeat;
                ["LANDING"] call SX_fnc_gurBeat;
                SX_gurLanded = true;
                if ("MAST" in SX_gurDone && {missionNamespace getVariable ["SX_pmc", false]}) then {
                    [] spawn {
                        sleep 30;
                        (format ["[%1 · Арбитр] Хансман… слышим… договор с коалицией… подтверждаем… (связь потеряна)", SX_pmcCompany]) remoteExecCall ["systemChat", call SX_fnc_pmcTo];
                        sleep 6;
                        "Окно связи закрылось. Протокол полной автономии остаётся в силе." remoteExecCall ["systemChat", call SX_fnc_pmcTo];
                    };
                };
                ["Высадка", "Рубеж удержан. В Перт дошла только малая часть сил НАТО: в союзе спорят о вводе войск, европейские правительства держат боеспособные части дома из-за угрозы РФ, срок следующей волны не подтверждён." +
                    (["", " Глушилка в Кубер-Педи замолчала: Киев на десять секунд пробился к Warhammer, Арбитр — к Хансману."] select ("MAST" in SX_gurDone))] call SX_fnc_gurDiaryAll;
            };
            case 5: {
                SX_gurEvidence = 3;
                ["REPORTER_3"] call SX_fnc_gurBeat;
                ["HOLD_RELEASE"] call SX_fnc_gurBeat;
                if (!isNil "NF_fnc_poolAdd") then { ["WEST", "heavy", 250, "тяжёлые роты НАТО после видео из Кубер-Педи"] call NF_fnc_poolAdd };
                ["Кубер-Педи", "Запись из Кубер-Педи вывезена: 9 апреля задержанных выводили к отвалам и расстреливали, рядом стояли советники Восточного блока. Копии ушли в Брюссель и в редакции. Часть тяжёлых рот НАТО получила приказ грузиться."] call SX_fnc_gurDiaryAll;
                ["story", call SX_fnc_gurHqPos, "Видео из Кубер-Педи ушло в Брюссель: часть тяжёлых рот НАТО получила приказ грузиться.", [["side", "WEST"], ["scale", 3]]] call SX_fnc_event;
            };
            case 6: { ["LEDGER"] call SX_fnc_gurBeat };
            case 7: {
                // свидетель погиб — открытого пути больше нет
                if (SX_gurBranch == "WITNESS" && {"WITNESS" in SX_gurDead}) then { SX_gurBranch = "RELAY"; ["COLE_LOST"] call SX_fnc_gurBeat };
            };
            case 10: { call SX_fnc_gurEnding };
        };
        if (_st < 10) then {
            SX_gurStage = (_st + 1) max SX_gurStage;
            SX_gurStoryT = time + (SX_gur_cfg get "storyGap") + random 600;
            if (SX_gurStage == 7) then { SX_gurForkT = time };
        };
        SX_gurOwn = [];
        publicVariable "SX_gurStage";
    };
    SX_fnc_gurEnding = {
        private _good = SX_gurBranch == "WITNESS";
        SX_gurEnd = ["bad", "good"] select _good;
        SX_gurStage = 11;
        publicVariable "SX_gurStage";
        publicVariable "SX_gurEnd";
        if (_good) then {
            ["RECKON_GOOD"] call SX_fnc_gurBeat;
            ["Ответственность", "Показания Мэтта Коула и открытый протокол ушли комиссии. Подменённые сообщения отделены от приказов, которые действительно подтвердили офицеры. Это конец расследования, а не победа: исход войны решают стороны. Warhammer остаётся на континенте."] call SX_fnc_gurDiaryAll;
            ["story", call SX_fnc_gurHqPos, "Комиссия получила показания о подмене журнала перед обстрелом Порт-Линкольна.", [["side", "WEST"], ["scale", 3]]] call SX_fnc_event;
        } else {
            ["RECKON_BAD"] call SX_fnc_gurBeat;
            ["Ответственность", "Аппаратная отключена силой, обвинения появились раньше доказательств. В документах остаются пробелы: штаб укажет, что осталось недоказанным, и передаст материалы дальше. Это конец расследования, а не победа. Warhammer остаётся на континенте."] call SX_fnc_gurDiaryAll;
            ["story", call SX_fnc_gurHqPos, "Расследование обстрела Порт-Линкольна закрыто с пробелами в доказательствах.", [["side", "WEST"], ["scale", 2]]] call SX_fnc_event;
        };
        ["GUR", "КОНЦОВКА: " + SX_gurEnd] call SX_fnc_log;
    };
    // следующая сюжетная задача
    SX_fnc_gurStoryOffer = {
        if (!SX_story || {SX_gurEnd != ""} || {call SX_fnc_gurStoryOpen}) exitWith { false };
        private _l = ["wh"] call SX_fnc_pmcLeader;
        if (isNull _l) exitWith { false };
        private _civ = ["C_man_polo_2_F", "C_man_polo_1_F", "C_man_1"];
        switch (SX_gurStage) do {
            case 0: {
                private _p = ["Леонора", 400, "WEST"] call SX_fnc_gurTown;
                SX_gurOwn = [["Налларбор", 500, "WEST"] call SX_fnc_gurTown, "осколки и запись с полигона у Налларбора"];
                ["deliver", "gur", 0, "Консул", format ["Тарас Литвин, почётный консул Украины в Перте, 9 апреля поехал в Леонору собирать наших людей и застрял. У него единственный полный список граждан Украины на западе и севере. Warhammer заберёт его в Леоноре (%1) и передаст вам на точке рядом. Довезите консула до штаба коалиции в Перте, лучше на машине. Если он погибнет, список придётся искать заново.", [_p] call SX_fnc_placeText], _p,
                    [["code", "CONSUL"], ["from", "gur"], ["dest", "hq"], ["personKey", "consul"], ["who", "Тарас Литвин"], ["capPos", _p], ["classes", _civ]]] call SX_fnc_gurOffer;
            };
            case 1: {
                private _p = ["Вилларе", 300, "WEST"] call SX_fnc_gurTown;
                ["S2_START"] call SX_fnc_gurBeat;
                ["deliver", "gur", 1, "Трое в Вилларе", format ["В Вилларе (%1) трое граждан Украины. Оператор аэросъёмки Роман Ткач в ночь на 7 апреля снимал причалы Порт-Линкольна для страховщиков и случайно снял батарею за городом. Утром фирма вывезла сотрудников самолётом на свою базу в Вилларе, а 8 апреля север отрезали. С ним геодезист Данило Бондар и судовой механик Степан Олейник. Город штурмуют ополченцы Восточного блока. Warhammer идёт за людьми, Бондара и Олейника выведет сам, Ткача передаст вам у города. Довезите его до штаба коалиции в Перте. Ткач нужен живым.", [_p] call SX_fnc_placeText], _p,
                    [["code", "NORTHSHORE"], ["from", "gur"], ["dest", "hq"], ["personKey", "tkach"], ["who", "Роман Ткач"], ["capPos", _p], ["guards", 8], ["classes", _civ]]] call SX_fnc_gurOffer;
            };
            case 2: {
                private _c = ["Леонора", 300, "WEST"] call SX_fnc_gurTown;
                private _n = ["Вилларе", 300, "WEST"] call SX_fnc_gurTown;
                private _p = [_c getPos [1500, _c getDir _n], 300] call SX_fnc_gurLand;
                ["hold", "gur", 2, "Застава на северной дороге", format ["Нейтралитет кончился в Вилларе: наши инструкторы теперь на рубеже вместе с гарнизонами. Застава на северной дороге (%1) закрывает подход к Перту. Со стороны Вилларе идут группы противника по четыре-шесть человек, тремя волнами. Warhammer уже там. Выйдите к заставе и держитесь не дальше 400 м от неё: через четыре минуты подойдёт смена.", [_p] call SX_fnc_placeText], _p,
                    [["code", "POST_N"], ["secs", 240], ["waves", 3], ["doneNote", "Смена подошла. Застава стоит, дорога на Перт закрыта."]]] call SX_fnc_gurOffer;
            };
            case 3: {
                private _p = ["Налларбор", 400, "WEST"] call SX_fnc_gurTown;
                SX_gurOwn = [["Леонора", 800, "WEST"] call SX_fnc_gurTown, "перехват диверсантов на подступах"];
                ["intel", "hq", 3, "Сорок секунд", format ["Австралийский репортёр Киран Уолш и оператор Том Накано снимали в Кубер-Педи, когда туда вошёл Восточный блок. 10 апреля Уолш вышел на связь с постом в Налларборе, успел передать сорок секунд видео и свои заметки, и канал упал. Всё это осталось на ноутбуке поста (%1). Скопируйте файлы: станет ясно, где его искать и почему его ищет противник. Warhammer ловит диверсантов на подступах.", [_p] call SX_fnc_placeText], _p,
                    [["code", "REPORTER_1"], ["doneNote", "Файлы у нас. Уходите с поста."]]] call SX_fnc_gurOffer;
            };
            case 4: {
                private _p = ["Кубер-Педи", 400, "EAST"] call SX_fnc_gurTown;
                ["S4_START"] call SX_fnc_gurBeat;
                ["joint", "gur", 4, "Мачта", format ["Глушилка, которая режет внешнюю связь на западе, сидит на мачте ретранслятора в Кубер-Педи (%1). Питается от отдельного генератора, при нём шестеро охраны. Warhammer ждёт у точки сбора и пойдёт, когда вы подойдёте. Снимите охрану и выведите генератор из строя. Саму мачту не трогайте: ретранслятор нужен для перехвата. Окно внешней связи получат Перт и Киев, а может быть, и ваш Арбитр.", [_p] call SX_fnc_placeText], _p,
                    [["code", "MAST"], ["objCls", ["Land_PowerGenerator_F", "Land_Portable_generator_F", "Land_TTowerSmall_2_F"]], ["guards", 6], ["doneNote", "Генератор готов. Мачта стоит, глушилка молчит. Уходим."]]] call SX_fnc_gurOffer;
            };
            case 5: {
                private _p = ["Алис-Спрингс", 300, "EAST"] call SX_fnc_gurTown;
                SX_gurEvidence = SX_gurEvidence max 2;
                ["REPORTER_2"] call SX_fnc_gurBeat;
                ["deliver", "gur", 5, "Человек с камерой", format ["Радар перехватил 83,5 МГц: Киран Уолш прячется в Алис-Спрингсе (%1). У него полная запись из Кубер-Педи: что ополченцы и советники Восточного блока сделали с задержанными. Город у противника. Warhammer пойдёт за ним тихо и передаст вам на точке у города. Довезите Уолша до штаба коалиции в Перте: только он подтвердит, где и когда это снято.", [_p] call SX_fnc_placeText], _p,
                    [["code", "REPORTER_3"], ["from", "gur"], ["dest", "hq"], ["personKey", "walsh"], ["who", "Киран Уолш"], ["capPos", _p], ["guards", 6], ["classes", _civ]]] call SX_fnc_gurOffer;
            };
            case 6: {
                private _p = ["Налларбор", 600, "WEST"] call SX_fnc_gurTown;
                ["intel", "hq", 6, "Чёрный журнал", format ["В Перт дошла только часть сил НАТО, но людей на расследование всё же нашли. Дежурный «Перт» передал обрывок журнала: перед обстрелом Порт-Линкольна 7 апреля гражданский маршрут получил военную отметку. Найдите оставленный терминал у Налларбора (%1) и скопируйте оригинал. Отметку могли подменить, поставить по ошибке или подтвердить сознательно. Ни одна версия пока не доказана.", [_p] call SX_fnc_placeText], _p,
                    [["code", "LEDGER"], ["objCls", ["Land_DataTerminal_01_F", "Land_Laptop_unfolded_F"]], ["doneNote", "Оригинал журнала скопирован, данные ушли в Перт."]]] call SX_fnc_gurOffer;
            };
            case 7: {
                // развилку решает фронт: держится — открытый путь, сыплется — силовой; через час решает перевес хотя бы в половину
                if (SX_gurBranch == "") then {
                    private _share = (missionNamespace getVariable ["NF_frontShare", createHashMap]) getOrDefault ["WEST", 0.5];
                    private _late = SX_gurForkT > 0 && {time - SX_gurForkT > (SX_gur_cfg get "forkWait")};
                    if (_share >= (SX_gur_cfg get "good") || {_late && {_share >= 0.5}}) then { SX_gurBranch = "WITNESS" };
                    if (SX_gurBranch == "" && {_share <= (SX_gur_cfg get "bad") || {_late}}) then { SX_gurBranch = "RELAY" };
                    if (SX_gurBranch != "") then { [["FORK_RELAY", "FORK_WITNESS"] select (SX_gurBranch == "WITNESS")] call SX_fnc_gurBeat };
                };
                if (SX_gurBranch == "") exitWith { SX_gurStoryT = time + 300 };
                if (SX_gurBranch == "WITNESS") then {
                    private _p = ["Леонора", 300, "WEST"] call SX_fnc_gurTown;
                    ["deliver", "hq", 7, "Белая полоса", format ["Мэтт Коул дежурил на линии гражданской эвакуации из Порт-Линкольна. Он видел, как после обстрела заменили журнал, но не знает, кто это приказал. Найдите связиста в Леоноре (%1) и довезите до штаба коалиции в Перте. Его жизнь важнее аппаратуры: с его показаниями дело можно разбирать открыто.", [_p] call SX_fnc_placeText], _p,
                        [["code", "WITNESS"], ["from", "pos"], ["dest", "hq"], ["personKey", "cole"], ["who", "Мэтт Коул"], ["classes", ["B_Soldier_unarmed_F", "B_Soldier_F"]]]] call SX_fnc_gurOffer;
                } else {
                    private _p = ["Вилларе", 400, "WEST"] call SX_fnc_gurTown;
                    ["joint", "gur", 7, "Немой эфир", format ["Перехват связывает подмену отметок с отдельной аппаратной в Вилларе (%1). Вместе с Warhammer выведите из строя её генератор. Узел потеряет снабжение, штаб получит направление на Пайн-Гэп, но без работающей аппаратуры цепочку приказов будет труднее проверить.", [_p] call SX_fnc_placeText], _p,
                        [["code", "RELAY"], ["objCls", ["Land_PowerGenerator_F", "Land_Portable_generator_F", "Land_TTowerSmall_2_F"]], ["guards", 6], ["doneNote", "Аппаратная обесточена. Уходим."]]] call SX_fnc_gurOffer;
                };
            };
            case 8: {
                if (SX_gurBranch == "WITNESS") then {
                    ["intel", "hq", 8, "Открытый протокол", "У терминала в штабе коалиции в Перте загрузите записи и показания Коула в архив комиссии. Публикация поднимет доверие местных и откроет путь к переговорам. Война на этом не кончится: её исход решают стороны.", call SX_fnc_gurHqPos,
                        [["code", "DISCLOSE"], ["objCls", ["Land_DataTerminal_01_F", "Land_Laptop_unfolded_F"]], ["doneNote", "Протокол в архиве комиссии."]]] call SX_fnc_gurOffer;
                } else {
                    private _p = ["Пайн-Гэп", 400, "EAST"] call SX_fnc_gurTown;
                    ["joint", "gur", 8, "Окно тишины", format ["Пайн-Гэп (%1). Вместе с Warhammer выведите из строя аппаратуру, которая подмешивает цели в очередь ударов. Местное снабжение ослабнет, дальние вылеты противника остановятся.", [_p] call SX_fnc_placeText], _p,
                        [["code", "DENY"], ["objCls", ["Land_DataTerminal_01_F", "Land_PowerGenerator_F", "Land_TTowerSmall_2_F"]], ["guards", 8], ["doneNote", "Аппаратура молчит. Уходим, пока не опомнились."]]] call SX_fnc_gurOffer;
                };
            };
            case 9: {
                private _p = ["Алис-Спрингс", 400, "EAST"] call SX_fnc_gurTown;
                ["deliver", "gur", 9, "Между флагами", format ["%1В Алис-Спрингсе (%2) остался муниципальный техник Ноа Рид. Он поддерживал ополченцев, но сохранил журнал гражданских каналов: по нему люди смогут искать пропавших. Warhammer заберёт его и передаст вам у города. Довезите Рида до штаба коалиции в Перте. Разделять ваши взгляды он не обязан.",
                    ["После отключения узла обвинения появились раньше доказательств. ", "После публикации протокола жители требуют назвать ответственных. "] select (SX_gurBranch == "WITNESS"), [_p] call SX_fnc_placeText], _p,
                    [["code", "AFTERMATH"], ["from", "gur"], ["dest", "hq"], ["personKey", "reed"], ["who", "Ноа Рид"], ["capPos", _p], ["guards", 4], ["classes", _civ]]] call SX_fnc_gurOffer;
            };
            case 10: {
                ["intel", "hq", 10, "Ответственность", "В штабе коалиции в Перте собран архив эвакуации, перехватов и показаний. Подойдите к отмеченному терминалу и завершите сверку. Это конец расследования, а не победа.", call SX_fnc_gurHqPos,
                    [["code", "RECKONING"], ["objCls", ["Land_DataTerminal_01_F", "Land_Laptop_unfolded_F"]], ["doneNote", ""]]] call SX_fnc_gurOffer;
            };
        };
        true
    };
    // [игрок] — «что дальше?» из меню или канала
    SX_fnc_gurNext = {
        params [["_pl", objNull, [objNull]]];
        if (isNull _pl || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}}) exitWith {};
        if (SX_gurEnd != "") exitWith { [objNull, "Расследование закрыто, Хансман. Но мы на связи."] call SX_fnc_gurSay };
        if (call SX_fnc_gurStoryOpen) exitWith { [objNull, "Сначала закончим начатое."] call SX_fnc_gurSay };
        SX_gurStoryT = time + 300;
        call SX_fnc_gurStoryOffer;
        if (SX_gurStage == 7 && {!(call SX_fnc_gurStoryOpen)}) then { [objNull, "Штаб ждёт, как повернётся фронт. Пока рано."] call SX_fnc_gurSay };
    };

    // ---- второстепенные запросы
    SX_fnc_gurSideOffer = {
        if (!SX_story || {SX_gurEnd == "lost"}) exitWith {};
        if (({ (_x get "stage") < 0 } count (call SX_fnc_gurOpen)) >= 2) exitWith {};
        private _l = ["wh"] call SX_fnc_pmcLeader;
        private _al = [missionNamespace getVariable ["SX_gurGrp", grpNull]] call SX_fnc_pmcAlive;
        private _hq = call SX_fnc_gurHqPos;
        private _c = [];
        if (!isNull _l && {count _al >= 4} && {_l distance2D _hq > 1500}) then { _c pushBack "medevac" };
        if (!isNull _l) then { _c append ["raid", "escort"] };
        _c append ["train", "sensitive", "sensitive"];
        switch (selectRandom _c) do {
            case "medevac": {
                private _w = selectRandom (_al - [leader (missionNamespace getVariable ["SX_gurGrp", grpNull])]);
                if (isNil "_w") exitWith {};
                private _g = createGroup [SX_sideW, true];
                [_w] joinSilent _g;
                [_g] call SX_fnc_noHC;
                _w setCaptive true;
                _w setDamage 0.6;
                _w setUnconscious true;
                private _who = _w getVariable ["NF_npcName", name _w];
                ["deliver", "gur", -1, "Раненый ГУР", format ["%1 тяжело ранен, группа не может его нести и уходить от погони. Квадрат %2. Заберите и доставьте к медикам коалиции.", _who, mapGridPosition _w], getPosATL _w,
                    [["from", "here"], ["dest", "hq"], ["person", _w], ["objs", []], ["who", _who], ["wounded", true]]] call SX_fnc_gurOffer;
            };
            case "raid": {
                private _p = "EAST" call SX_fnc_gurFront;
                ["raid", "gur", -1, "Совместный налёт", format ["Warhammer идёт на позицию противника, %1. Лишние стволы пригодятся.", [_p] call SX_fnc_placeText], _p] call SX_fnc_gurOffer;
            };
            case "escort": {
                private _who = selectRandom ["связист коалиции лейтенант Ник Харди", "инженер ПВО коалиции Дана Мейс", "переводчик коалиции Алекс Тан"];
                ["deliver", "hq", -1, "Передать человека ГУР", format ["Штаб просит доставить группе Warhammer: %1. Ждёт у штаба коалиции.", _who], _hq,
                    [["from", "hq"], ["dest", "gur"], ["personKey", _who], ["who", _who], ["classes", ["B_officer_F", "B_Soldier_unarmed_F"]]]] call SX_fnc_gurOffer;
            };
            case "train": {
                ["train", "hq", -1, "Обучение расчёта FPV", format ["Расчёт %1 разучился летать под глушением. Нужен ваш оператор FPV рядом с ней у штаба коалиции три минуты.", (SX_storyPeople get "trainee") select 0], _hq] call SX_fnc_gurOffer;
            };
            case "sensitive": {
                private _p = "EAST" call SX_fnc_gurFront;
                ["sensitive", "hq", -1, "Чувствительная разведка", format ["Нужны глаза на %1. Без шума: подойти на 120 м и наблюдать 45 секунд. Подойдёт и Гамма.", [_p] call SX_fnc_placeText], _p] call SX_fnc_gurOffer;
            };
        };
    };
    // ГУР в бою просит помощи
    SX_fnc_gurAskHelp = {
        if (!SX_story || {time < SX_gurHelpT} || {SX_gurEnd == "lost"}) exitWith {};
        if (((call SX_fnc_gurOpen) findIf { (_x get "kind") == "support" }) >= 0) exitWith {};
        SX_gurHelpT = time + (SX_gur_cfg get "helpGap");
        private _p = missionNamespace getVariable ["SX_gurContact", []];
        if (_p isEqualTo []) exitWith {};
        ["support", "gur", -1, "Warhammer в бою", format ["Нас прижали, %1, квадрат %2. Подойдите, кто может.", [_p] call SX_fnc_placeText, mapGridPosition _p], _p] call SX_fnc_gurOffer;
    };
    // [игрок, точка] — «Warhammer, нужна помощь»
    SX_fnc_gurHelpReq = {
        params [["_pl", objNull, [objNull]], ["_pos", [], [[]]]];
        if (isNull _pl || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}}) exitWith {};
        private _l = ["wh"] call SX_fnc_pmcLeader;
        if (isNull _l) exitWith { "Warhammer не отвечает." remoteExecCall ["hint", _pl] };
        if (((call SX_fnc_gurOpen) findIf { (_x get "state") == "active" && {(_x get "gurPos") isNotEqualTo []} }) >= 0) exitWith {
            [objNull, "Сейчас не можем — у нас задача. Освободимся — подойдём."] call SX_fnc_gurSay;
        };
        if (count _pos < 2) then { _pos = getPosATL _pl };
        private _d = _l distance2D _pos;
        if (_d > 6000) exitWith { [objNull, format ["Далеко, %1 км. Пешком не успеем.", round (_d / 1000)]] call SX_fnc_gurSay };
        ["help", _pos] call SX_fnc_gurGo;
        SX_gurAct set ["until", time + 1200];
        [objNull, format ["Идём к вам, %1 м. Держитесь.", round _d]] call SX_fnc_gurSay;
    };

    // ---- проверка задач (каждые 5 с)
    SX_fnc_gurTick = {
        params ["_j"];
        if ((_j get "state") == "offer") exitWith { if (time > (_j get "offT")) then { _j set ["state", "expired"]; _j call SX_fnc_gurDrop; call SX_fnc_gurPub } };
        if ((_j get "state") != "active") exitWith {};
        if (time > (_j get "dead")) exitWith { [_j, "failed", "Время вышло."] call SX_fnc_gurFinish };
        private _l = ["wh"] call SX_fnc_pmcLeader;
        private _kind = _j get "kind";
        if (isNull _l && {_kind in ["meet", "joint", "raid", "support", "hold"]}) exitWith { [_j, "failed", ""] call SX_fnc_gurFinish };
        switch (_kind) do {
            case "meet": {
                private _g = [SX_gurGrp] call SX_fnc_pmcAlive;
                if (((call SX_fnc_pmcTo) select { alive _x }) findIf { private _p = _x; (_g findIf { _x distance _p < 40 }) >= 0 } >= 0) then { [_j, "done", ""] call SX_fnc_gurFinish };
            };
            case "deliver": { _j call SX_fnc_gurDeliverTick };
            case "joint": {
                private _jam = _j getOrDefault ["obj", objNull];
                if (isNull _jam || {!alive _jam} || {_jam getVariable ["SX_blown", false]}) exitWith { [_j, "done", _j getOrDefault ["doneNote", "Цель уничтожена. Уходим."]] call SX_fnc_gurFinish };
                private _p = getPosATL _jam;
                if ((_j get "gurMode") == "hold" && {[_p, 600] call SX_fnc_gurNear || {time > (_j get "attackT")}}) then {
                    _j set ["gurPos", _p]; _j set ["gurMode", "attack"]; SX_gurAct set ["until", 0];
                    [objNull, "Вижу вас. Начинаем, Хансман, — идём на цель."] call SX_fnc_gurSay;
                };
                // сапёр ГУР сам ставит заряд, когда у узла никого из противника
                if (!(_jam getVariable ["SX_charging", false]) && {([_p, 120] call SX_fnc_gurFoesAt) == 0}) then {
                    private _sap = ([SX_gurGrp] call SX_fnc_pmcAlive) select { _x distance _p < 35 };
                    if (_sap isNotEqualTo []) then {
                        _jam setVariable ["SX_charging", true, true];
                        [_sap select 0, "Ставлю заряд. Двадцать пять секунд — все назад!"] call SX_fnc_gurSay;
                        [_jam] spawn { sleep 25; private _o = _this select 0; if (!isNull _o) then { "HelicopterExploSmall" createVehicle (getPosATL _o); _o setDamage 1; _o setVariable ["SX_blown", true, true] } };
                    };
                };
            };
            case "raid": {
                private _p = _j get "pos";
                private _g = (_j get "objs") select { alive _x };
                if (_g isEqualTo [] || {([_p, 200] call SX_fnc_gurFoesAt) == 0 && {_l distance2D _p < 150 || {[_p, 150] call SX_fnc_gurNear}}}) then {
                    [_j, "done", "Позиция чистая. Хорошо сработали."] call SX_fnc_gurFinish;
                };
            };
            case "support": {
                if ([getPosATL _l, 700] call SX_fnc_gurNear) then { _j set ["helped", true] };
                if (([getPosATL _l, 500] call SX_fnc_gurFoesAt) == 0) then { _j set ["acc", (_j get "acc") + 5] } else { _j set ["acc", 0] };
                if ((_j get "acc") >= 45 && {_j getOrDefault ["helped", false]}) exitWith { [_j, "done", "Отбились. Спасибо, Хансман, — с нас причитается."] call SX_fnc_gurFinish };
                if ((_j get "acc") >= 120) exitWith { [_j, "void", "Отбились сами. Отбой."] call SX_fnc_gurFinish };
            };
            case "train": {
                private _u = _j get "person";
                if (isNull _u || {!alive _u}) exitWith { [_j, "failed", "Мы потеряли командира расчёта."] call SX_fnc_gurFinish };
                private _op = (call SX_fnc_gurPmcUnits) select { (_x getVariable ["SX_role", ""]) == "fpv" && {_x distance _u < 40} };
                if (_op isNotEqualTo []) then {
                    _j set ["acc", (_j get "acc") + 5];
                    if ((_j get "acc") == 5) then { [format ["Ро докладывает: оператор %1 на месте, занятие началось.", (_op select 0) getVariable ["SX_call", name (_op select 0)]]] call SX_fnc_gurHq };
                };
                if ((_j get "acc") >= 180) then { [_j, "done", "Расчёт Ро снова летает. Спасибо за инструктора."] call SX_fnc_gurFinish };
            };
            case "sensitive": {
                private _p = _j get "pos";
                if ([_p, 120] call SX_fnc_gurNear) then { _j set ["acc", (_j get "acc") + 5] };
                if ((_j get "acc") >= 45) then {
                    {
                        private _m = format ["SX_gurIntel_%1_%2", _j get "id", _forEachIndex];
                        createMarker [_m, getPosATL _x];
                        _m setMarkerType "o_inf";
                        _m setMarkerColor "ColorOPFOR";
                        _m setMarkerText "разведка ЧВК";
                        [_m] spawn { sleep 900; deleteMarker (_this select 0) };
                    } forEach ((allUnits select { alive _x && {side group _x == SX_sideE} && {_x distance2D _p < 1200} && {leader group _x == _x} }) select [0, 12]);
                    [_j, "done", "Получили. Метки противника у вас на карте на 15 минут."] call SX_fnc_gurFinish;
                };
            };
            case "hold": {
                // время идёт, пока игрок ЧВК не дальше 400 м от точки; волны противника — равными долями времени
                private _p = _j get "pos";
                if ([_p, 400, true] call SX_fnc_gurNear) then { _j set ["acc", (_j get "acc") + 5] };
                private _secs = _j getOrDefault ["secs", 240];
                private _waves = _j getOrDefault ["waves", 3];
                private _sent = _j getOrDefault ["sent", 0];
                if (_sent < _waves && {(_j get "acc") > 0} && {(_j get "acc") >= _sent * _secs / _waves}) then {
                    _j set ["sent", _sent + 1];
                    private _g = [_p getPos [700 + random 200, random 360], 4 + floor random 3, false] call SX_fnc_gurGuards;
                    if (!isNull _g) then {
                        private _w = _g addWaypoint [_p, 30];
                        _w setWaypointType "SAD";
                        _w setWaypointBehaviour "COMBAT";
                    };
                    if (_sent == 0) then { [objNull, "Идут. Держим заставу, Хансман."] call SX_fnc_gurSay };
                };
                if ((_j get "acc") >= _secs) then { [_j, "done", _j getOrDefault ["doneNote", "Смена подошла. Отбой."]] call SX_fnc_gurFinish };
            };
            case "intel": {
                // скопировать файлы: игрок ЧВК в 6 м от ноутбука или терминала 30 с
                private _p = _j get "pos";
                private _o = _j getOrDefault ["obj", objNull];
                if (!isNull _o) then { _p = getPosATL _o };
                private _near = (call SX_fnc_pmcTo) select { alive _x && {_x distance2D _p < 6} };
                if (_near isNotEqualTo []) then {
                    if ((_j get "acc") == 0) then { "Копируем файлы. Держитесь рядом 30 секунд." remoteExecCall ["hint", _near] };
                    _j set ["acc", (_j get "acc") + 5];
                };
                if ((_j get "acc") >= 30) then { [_j, "done", _j getOrDefault ["doneNote", "Файлы у нас."]] call SX_fnc_gurFinish };
            };
        };
    };
    SX_fnc_gurDeliverTick = {
        private _j = _this;
        private _l = ["wh"] call SX_fnc_pmcLeader;
        if ((_j get "phase") == "gur") exitWith {
            // Warhammer берёт человека у capPos
            if (isNull _l) exitWith { [_j, "failed", ""] call SX_fnc_gurFinish };
            if (_l distance2D (_j get "capPos") < 120 || {time > (_j get "capT")}) then {
                private _u = [_j get "personKey", _l getPos [4, random 360], civilian, _j getOrDefault ["classes", []]] call SX_fnc_gurPerson;
                if (isNull _u) exitWith { [_j, "failed", ""] call SX_fnc_gurFinish };
                [_u] joinSilent SX_gurGrp;
                _j set ["person", _u]; _j set ["objs", [_u]]; _j set ["phase", "wait"];
                private _a = call SX_fnc_pmcAlpha;
                private _meet = if (isNull _a) then { getPosATL _l } else { [(getPosATL _l) vectorAdd (((getPosATL _a) vectorDiff (getPosATL _l)) vectorMultiply 0.4), 300] call SX_fnc_gurLand };
                _j set ["gurPos", _meet]; _j set ["gurMode", "hold"]; SX_gurAct set ["until", 0];
                [_j get "id", _meet] call BIS_fnc_taskSetDestination;
                [objNull, format ["%1 у нас. Ждём вас на точке передачи — %2.", _j get "who", [_meet] call SX_fnc_placeText]] call SX_fnc_gurSay;
            };
        };
        private _u = _j get "person";
        if (isNull _u || {!alive _u}) exitWith { _j set ["lost", true]; [_j, "failed", format ["%1 погиб.", _j get "who"]] call SX_fnc_gurFinish };
        switch (_j get "phase") do {
            case "wait": {
                private _pl = ((call SX_fnc_pmcTo) select { alive _x && {_x distance _u < 12} }) param [0, objNull];
                if (!isNull _pl) then {
                    if (_j getOrDefault ["wounded", false]) then { _u setUnconscious false; _u setDamage 0.4 };
                    [_u] joinSilent (group _pl);
                    _j set ["phase", "carry"];
                    private _dest = if ((_j get "dest") == "gur") then { _l } else { call SX_fnc_gurHqPos };
                    [_j get "id", _dest] call BIS_fnc_taskSetDestination;
                    (format ["%1 с вами. Доставьте %2.", _j get "who", ["в штаб коалиции", "группе Warhammer"] select ((_j get "dest") == "gur")]) remoteExecCall ["hint", _pl];
                    // встреча с Warhammer засчитывает знакомство
                    if (!isNull _l && {_l distance _pl < 300}) then { SX_gurMet = true };
                };
            };
            case "carry": {
                if ((_j get "dest") == "gur") then {
                    if (!isNull _l && {_u distance _l < 30}) then {
                        [_u] joinSilent SX_gurGrp;
                        if ((_j get "personKey") == "source") then { SX_gurSource = _u };
                        [_j, "done", format ["%1 у нас. Принято, Хансман.", _j get "who"]] call SX_fnc_gurFinish;
                    };
                } else {
                    if (_u distance2D (call SX_fnc_gurHqPos) < 50) then {
                        private _pid = _u getVariable ["SX_pid", ""];
                        if (_pid != "") then { SX_gurHeal pushBack [_pid, time + 1500] };
                        [_u] joinSilent (createGroup [civilian, true]);
                        _u setCaptive true;
                        [_u] spawn { sleep 40; deleteVehicle (_this select 0) };
                        [_j, "done", format ["%1 — в штабе. Принято.", _j get "who"]] call SX_fnc_gurFinish;
                    };
                };
            };
        };
    };

    // [игрок, узел] — заряд от игрока
    SX_fnc_gurCharge = {
        params [["_pl", objNull, [objNull]], ["_o", objNull, [objNull]]];
        if (isNull _pl || {isNull _o} || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}} || {_pl distance _o > 8}) exitWith {};
        if (_o getVariable ["SX_charging", false]) exitWith {};
        _o setVariable ["SX_charging", true, true];
        "Заряд установлен. 25 секунд." remoteExecCall ["hint", _pl];
        [_o] spawn { sleep 25; private _o = _this select 0; if (!isNull _o) then { "HelicopterExploSmall" createVehicle (getPosATL _o); _o setDamage 1; _o setVariable ["SX_blown", true, true] } };
    };

    // ---- канал ГУР: [игрок, текст, точка] (из sx\pmc.sqf)
    SX_fnc_gurHear = {
        params ["_pl", "_text", ["_aim", []]];
        private _t = " " + (_text call NF_fnc_talkLower) + " ";
        private _has = { (_this findIf { (_t find _x) >= 0 }) >= 0 };
        private _log = SX_pmcLog getOrDefault ["wh", [], true];
        _log pushBack format ["Командир Хансмана: %1", _text];
        if (isNull (["wh"] call SX_fnc_pmcLeader)) exitWith { "Warhammer не отвечает." remoteExecCall ["hint", _pl] };
        private _offers = ((call SX_fnc_gurOpen) select { (_x get "state") == "offer" }) apply { [_x get "n", _x get "id"] };
        _offers sort true;
        _offers = _offers apply { [_x select 1] };
        switch (true) do {
            case ([" где вы", " доклад", " обстановк", " статус", " как вы", " где сейчас"] call _has): {
                [objNull, "Докладываю: " + (call SX_fnc_gurReport) + "."] call SX_fnc_gurSay;
            };
            case (_offers isNotEqualTo [] && {[" принял", " принимаем", " берём", " берем", " беремся", " берёмся", " согласен", " сделаем", " да "] call _has}): {
                [_pl, (_offers select 0) select 0, true] call SX_fnc_gurAnswer;
            };
            case (_offers isNotEqualTo [] && {[" отказ", " не можем", " не сможем", " не возьм", " нет "] call _has}): {
                [_pl, (_offers select 0) select 0, false] call SX_fnc_gurAnswer;
            };
            case ([" что дальше", " есть задач", " есть работ", " задачу", " следующ"] call _has): { [_pl] call SX_fnc_gurNext };
            case ([" помог", " поддерж", " нужна помощь", " прикрой", " подойдите", " к нам"] call _has): { [_pl, _aim] call SX_fnc_gurHelpReq };
            default { [_pl, "wh", _text, _aim] call SX_fnc_pmcAsk };
        };
    };

    // ---- Warhammer живёт сам (каждые 20 с)
    SX_fnc_gurThink = {
        private _g = missionNamespace getVariable ["SX_gurGrp", grpNull];
        private _al = [_g] call SX_fnc_pmcAlive;
        if (_al isEqualTo []) exitWith {};
        private _l = leader _g;
        // бой
        private _foes = [_l, SX_gur_cfg get "contactR"] call SX_fnc_pmcFoes;
        if (_foes isNotEqualTo []) then {
            if (SX_gurContact isEqualTo []) then { SX_gurContactT = time };
            // бой в Вилларе: по группе открыли огонь — нейтралитет кончился
            if (!SX_gurEngaged && {((call SX_fnc_gurOpen) findIf { (_x getOrDefault ["code", ""]) == "NORTHSHORE" && {(_x get "state") == "active"} }) >= 0}) then {
                SX_gurEngaged = true;
                ["S2_ENGAGED"] call SX_fnc_gurBeat;
                [SX_gurAct get "what", SX_gurAct get "pos"] call SX_fnc_gurGo;
            };
            SX_gurContact = getPosATL _l;
            publicVariable "SX_gurContact";
            if (time - (missionNamespace getVariable ["SX_gurContactT", time]) > 40) then { call SX_fnc_gurAskHelp };
        } else {
            if (SX_gurContact isNotEqualTo []) then { SX_gurContact = []; publicVariable "SX_gurContact" };
        };
        // задача, где Warhammer нужен на точке
        private _job = ((call SX_fnc_gurOpen) select { (_x get "state") == "active" && {(_x get "gurPos") isNotEqualTo []} }) param [0, createHashMap];
        if (count _job > 0) exitWith {
            private _gp = _job get "gurPos";
            private _gm = _job get "gurMode";
            if (_gp isNotEqualTo (SX_gurAct get "pos") || {_gm != (SX_gurAct get "what")}) then { [_gm, _gp] call SX_fnc_gurGo };
        };
        if (time < (SX_gurAct get "until")) exitWith {};
        // своё: дело своей стадии сюжета, разведка у фронта или отдых в тылу
        if ((SX_gurAct get "what") != "rest" && {random 1 < 0.35 || {count _al < 5}}) then {
            ["rest", [_g] call SX_fnc_pmcSafeSpot] call SX_fnc_gurGo;
        } else {
            if (SX_gurOwn isNotEqualTo [] && {random 1 < 0.6}) then {
                ["recon", SX_gurOwn select 0] call SX_fnc_gurGo;
                SX_gurAct set ["own", SX_gurOwn select 1];
            } else {
                private _p = "EAST" call SX_fnc_gurFront;
                ["recon", _l getPos [((_l distance2D _p) - 400) max 0, _l getDir _p]] call SX_fnc_gurGo;
            };
        };
    };
    // оклик при встрече
    SX_fnc_gurGreet = {
        private _l = ["wh"] call SX_fnc_pmcLeader;
        if (isNull _l) exitWith {};
        {
            private _k = _x call NF_fnc_rpPlayerKey;
            if (alive _x && {_x distance _l < (SX_gur_cfg get "meetR")} && {time > (SX_gurGreetT getOrDefault [_k, 0])}) then {
                SX_gurGreetT set [_k, time + (SX_gur_cfg get "greetGap")];
                private _first = !SX_gurMet;
                SX_gurMet = true;
                private _line = if (_first) then {
                    format ["Свои! Не стреляйте — ГУР, группа Warhammer. Хансман, живые! Последний раз виделись на полигоне у Перта, с расчётами FPV. %1 тоже без связи?", SX_pmcCompany]
                } else {
                    selectRandom ["Хансман, привет. Мимо идёте или к нам?", "О, подрядчики. Живы — уже хорошо.", "Свои на месте. Как дела у вас?", "Опять встретились. Остров маленький."]
                };
                [_l, _line] call SX_fnc_gurSay;
            };
        } forEach (call SX_fnc_pmcTo);
    };
    // гибель и пополнение
    SX_fnc_gurLife = {
        private _g = missionNamespace getVariable ["SX_gurGrp", grpNull];
        if (SX_gurEnd == "lost") exitWith {};
        if (!isNull _g && {([_g] call SX_fnc_pmcAlive) isNotEqualTo []}) exitWith {
            // выздоровевшие возвращаются в строй
            private _back = SX_gurHeal select { time > (_x select 1) };
            if (_back isNotEqualTo []) then {
                SX_gurHeal = SX_gurHeal - _back;
                private _people = _back apply { [_x select 0] call SX_fnc_pmcPerson } select { _x isNotEqualTo [] };
                private _l = leader _g;
                private _tmp = ["wh", [_l getPos [120, (getDir _l) + 180], 80] call SX_fnc_gurLand, _people, [], true] call SX_fnc_pmcSpawn;
                if (!isNull _tmp) then { (units _tmp) joinSilent _g; deleteGroup _tmp; [objNull, "Наши из госпиталя вернулись."] call SX_fnc_gurSay };
            };
        };
        if (isNil "SX_gurGrp") exitWith {};
        if ((missionNamespace getVariable ["SX_gurWipeT", -1]) < 0) then {
            SX_gurWipes = SX_gurWipes + 1;
            SX_gurWipeT = time + (SX_gur_cfg get "reinf");
            SX_gurContact = []; publicVariable "SX_gurContact";
            if (SX_gurWipes >= 2) exitWith {
                SX_gurEnd = "lost";
                SX_gurStage = 11;
                publicVariable "SX_gurStage"; publicVariable "SX_gurEnd";
                call SX_fnc_gurCancelAll;
                ["Warhammer больше не выходит на связь. Группа ГУР потеряна."] call SX_fnc_gurHq;
                ["Warhammer потерян", "Группа ГУР «Warhammer» погибла. Сюжет ГУР окончен."] call SX_fnc_gurDiaryAll;
            };
            ["Warhammer не отвечает. ГУР собирает новую группу из резерва — около двадцати минут."] call SX_fnc_gurHq;
            { if ((_x get "state") == "active" && {(_x get "gurPos") isNotEqualTo []}) then { [_x, "failed", ""] call SX_fnc_gurFinish } } forEach (values SX_gurJobs);
        };
        if (SX_gurEnd != "lost" && {time > SX_gurWipeT}) then {
            SX_gurWipeT = -1;
            private _p = [("WEST" call NF_fnc_basePos) getPos [300, random 360], 200] call SX_fnc_gurLand;
            private _g2 = [_p, SX_gurReserve] call SX_fnc_gurSpawn;
            if (!isNull _g2) then { [objNull, "Warhammer снова в эфире. Новая группа, старое имя. Кобзаря с нами нет — командует Север."] call SX_fnc_gurSay };
        };
    };

    // ---- вид для меню и значок на карте
    SX_fnc_gurPub = {
        private _l = ["wh"] call SX_fnc_pmcLeader;
        private _jobs = (call SX_fnc_gurOpen) apply { [_x get "id", _x get "kind", _x get "by", _x get "title", _x get "text", _x get "state", _x get "stage"] };
        SX_gurView = [SX_gurStage, SX_gurEnd, SX_gurTrust, call SX_fnc_gurReport, if (isNull _l) then { [] } else { getPosATL _l }, _jobs, SX_gurMet];
        publicVariable "SX_gurView";
        if (!isNull _l && {SX_gurMet}) then {
            if (markerType "SX_gurMk" == "") then { createMarker ["SX_gurMk", getPosATL _l]; "SX_gurMk" setMarkerType "b_recon"; "SX_gurMk" setMarkerColor "ColorBLUFOR" };
            "SX_gurMk" setMarkerPos getPosATL _l;
            "SX_gurMk" setMarkerText format ["Warhammer · %1", [dayTime, "HH:MM"] call BIS_fnc_timeToString];
        } else { if (markerType "SX_gurMk" != "") then { deleteMarker "SX_gurMk" } };
    };

    // ---- запись
    SX_fnc_gurSave = {
        private _g = missionNamespace getVariable ["SX_gurGrp", grpNull];
        [SX_gurStage, SX_gurEnd, SX_gurTrust, SX_gurWipes, SX_gurMet,
            ([_g] call SX_fnc_pmcAlive) apply { [_x getVariable ["SX_pid", ""], getPosATL _x, getUnitLoadout _x] } select { (_x select 0) != "" },
            SX_gurHeal apply { [_x select 0, ((_x select 1) - time) max 0] },
            if ((missionNamespace getVariable ["SX_gurWipeT", -1]) < 0) then { -1 } else { (SX_gurWipeT - time) max 0 },
            SX_gurEngaged, SX_gurEvidence, SX_gurBranch, SX_gurDone, SX_gurDead, SX_gurBeats, SX_gurLanded]
    };
    SX_fnc_gurLoad = {
        params ["_v"];
        if !(_v isEqualType [] && {count _v >= 6}) exitWith {};
        _v params ["_stage", "_end", "_trust", "_wipes", "_met", "_rows", ["_heal", []], ["_wipeIn", -1],
            ["_engaged", false, [false]], ["_evidence", 0, [0]], ["_branch", "", [""]], ["_done", [], [[]]], ["_dead", [], [[]]], ["_beats", [], [[]]], ["_landed", false, [false]]];
        SX_gurLoaded = true;
        SX_gurEngaged = _engaged || {!SX_story} || {_stage >= 2}; SX_gurEvidence = _evidence; SX_gurBranch = _branch;
        SX_gurDone = _done; SX_gurDead = _dead; SX_gurBeats = _beats; SX_gurLanded = _landed; SX_gurOwn = [];
        // открытые задачи прошлой записи не восстанавливаются: сюжет предложит свою стадию заново
        { { if (!isNull _x && {!isPlayer _x}) then { deleteVehicle _x } } forEach (_x get "objs"); [_x get "id", "CANCELED"] call BIS_fnc_taskSetState } forEach (call SX_fnc_gurOpen);
        SX_gurJobs = createHashMap;
        SX_gurStage = _stage; SX_gurEnd = _end; SX_gurTrust = _trust; SX_gurWipes = _wipes; SX_gurMet = _met;
        SX_gurHeal = _heal apply { [_x select 0, time + (_x select 1)] };
        publicVariable "SX_gurStage"; publicVariable "SX_gurEnd";
        private _old = missionNamespace getVariable ["SX_gurGrp", grpNull];
        if (!isNull _old) then { { deleteVehicle _x } forEach units _old; deleteGroup _old };
        SX_gurGrp = grpNull;
        SX_gurWipeT = -1;
        private _people = _rows apply { [_x select 0] call SX_fnc_pmcPerson } select { _x isNotEqualTo [] };
        if (_end != "lost" && {_people isEqualTo []}) then { SX_gurWipeT = time + ([_wipeIn, SX_gur_cfg get "reinf"] select (_wipeIn < 0)) };
        if (_end != "lost" && {_people isNotEqualTo []}) then {
            [(_rows select 0) select 1, _people] call SX_fnc_gurSpawn;
            { private _r = _x; { if ((_x getVariable ["SX_pid", ""]) == (_r select 0)) then { _x setPosATL (_r select 1); [_x, _r select 2] remoteExecCall ["setUnitLoadout", _x] } } forEach units SX_gurGrp } forEach _rows;
        };
        SX_gurStoryT = time + 120;
        if (SX_gurStage == 7) then { SX_gurForkT = time };
        call SX_fnc_gurPub;
        ["GUR", format ["восстановлено: стадия %1, концовка «%2», доверие %3", SX_gurStage, SX_gurEnd, SX_gurTrust]] call SX_fnc_log;
    };
    if ((SX_saveHooks findIf { (_x select 0) == "gur" }) < 0) then { SX_saveHooks pushBack ["gur", "SX_fnc_gurSave", "SX_fnc_gurLoad"] };

    // гибель бойца Warhammer — слово в канале
    if (!isNil "SX_gurKillEH") then { removeMissionEventHandler ["EntityKilled", SX_gurKillEH] };
    SX_gurKillEH = addMissionEventHandler ["EntityKilled", {
        params ["_u"];
        if !(_u isKindOf "CAManBase") exitWith {};
        if ((_u getVariable ["SX_unit", ""]) != "wh") exitWith {};
        private _al = [group _u] call SX_fnc_pmcAlive;
        if (_al isNotEqualTo []) then { [_al select 0, format [selectRandom ["Потеряли %1.", "%1 — всё.", "%1 погиб. Работаем дальше."], _u getVariable ["SX_call", name _u]]] call SX_fnc_gurSay };
    }];

    // ---- запуск
    if (SX_story) then {
        SX_gurChan = radioChannelCreate [[0.45, 0.75, 1, 1], "ГУР · Warhammer", "%UNIT_NAME", [], true];
        publicVariable "SX_gurChan";
    };
    if (!isNil "SX_gurLoop") then { terminate SX_gurLoop };
    SX_gurLoop = [] spawn {
        waitUntil { sleep 2; time > 20 };
        // отряд появляется у линии фронта на своей стороне (если загрузка записи его ещё не создала)
        if (isNull (missionNamespace getVariable ["SX_gurGrp", grpNull]) && {SX_gurEnd != "lost"} && {!(missionNamespace getVariable ["SX_gurLoaded", false])}) then {
            [("WEST" call SX_fnc_gurFront) getPos [600, random 360], []] call SX_fnc_gurSpawn;
            ["GUR", format ["Warhammer на острове: %1", call SX_fnc_gurReport]] call SX_fnc_log;
        };
        // вступление
        if (SX_story && {SX_gurStage == 0}) then {
            [] spawn {
                sleep ((SX_gur_cfg get "intro") max 0);
                if (SX_gurStage != 0) exitWith {};
                if (missionNamespace getVariable ["SX_pmc", false]) then {
                    (format ["[%1 · Арбитр] Хансман… приём… отключаем… держитесь контракта… (связь потеряна)", SX_pmcCompany]) remoteExecCall ["systemChat", call SX_fnc_pmcTo];
                    sleep 8;
                    "Связь с Арбитром потеряна. Протокол полной автономии: все решения — за командиром группы Хансман." remoteExecCall ["systemChat", call SX_fnc_pmcTo];
                    sleep 10;
                    ["Хансман, говорит штаб коалиции. Контрактов на прямые боестолкновения у вас нет — наши задачи для вас рекомендации. Предлагаем временный договор о взаимопомощи: мы — полное обеспечение, вы — важные для нас поручения. Людей у нас мало, основные силы НАТО ещё в пути."] call SX_fnc_gurHq;
                    sleep 10;
                    ["Открываю вам канал с группой ГУР «Warhammer». Поддержите их, если попросят. Вместе вы готовили наших операторов FPV — вам будет проще."] call SX_fnc_gurHq;
                    ["Протокол автономии", format ["Война застала группу Хансман врасплох: противник заглушил связь острова с материком, оперативный центр %1 («Арбитр») не отвечает. Действует протокол полной автономии — решения принимает командир.<br/><br/>Коалиция (офицер связи — %2) предложила временный договор о взаимопомощи: полное обеспечение в обмен на важные поручения. Прямых боевых контрактов нет, задачи коалиции — рекомендации.<br/><br/>Открыт канал «ГУР · Warhammer» (в рации — %3): группа ГУР майора Гнатюка просит поддержки по требованию.", SX_pmcCompany, (SX_storyPeople get "liaison") select 0, ["WEST", "gur"] call NF_fnc_radioFreqText]] call SX_fnc_gurDiaryAll;
                } else {
                    "Киев не отвечает: глушилки держат остров. Решения — за командиром группы «Оберег»." remoteExecCall ["systemChat", call SX_fnc_pmcTo];
                    sleep 10;
                    ["Оберег, говорит штаб коалиции. Вы здесь по договору о сотрудничестве, приказывать вам мы не можем — наши задачи для вас рекомендации. Обеспечение дадим полное."] call SX_fnc_gurHq;
                    sleep 10;
                    [objNull, "Оберег, я Кобзарь, группа «Warhammer». Работаем по тому же делу: кто стрелял по Порт-Линкольну. Первыми не стреляем. Будет что — выйду на связь."] call SX_fnc_gurSay;
                    ["Своё решение", "Связи с Киевом нет. ГУР МО действует само: выяснить, кто обстрелял Порт-Линкольн, вывезти граждан Украины, вести разведку. На острове две группы: ваша, «Оберег», и «Warhammer». Сюжетные задачи приходят вашей группе; штаб коалиции просит о помощи, но не приказывает."] call SX_fnc_gurDiaryAll;
                };
                ["Хроника ГУР: 5–12 апреля", call SX_fnc_gurChronicle] call SX_fnc_gurDiaryAll;
                sleep 15;
                ["INTRO"] call SX_fnc_gurBeat;
                SX_gurStoryT = time + 90;
            };
        };
        private _tick = 0;
        while { !(missionNamespace getVariable ["SX_defeat", false]) } do {
            _tick = _tick + 1;
            { [_x] call SX_fnc_gurTick } forEach (values SX_gurJobs);
            if (_tick mod 4 == 0) then { call SX_fnc_gurThink; call SX_fnc_gurGreet; call SX_fnc_gurLife };
            if (_tick mod 12 == 0) then {
                if (SX_story) then {
                    if ((missionNamespace getVariable ["SX_gurChan", 0]) > 0) then {
                        SX_gurChan radioChannelAdd ((call SX_fnc_pmcTo) + (units (missionNamespace getVariable ["SX_gurGrp", grpNull])));
                    };
                    if (time > SX_gurStoryT) then { SX_gurStoryT = time + 300; call SX_fnc_gurStoryOffer };
                    if (time > SX_gurReqT) then { SX_gurReqT = time + (SX_gur_cfg get "reqMin") + random ((SX_gur_cfg get "reqMax") - (SX_gur_cfg get "reqMin")); call SX_fnc_gurSideOffer };
                };
                // старые завершённые задачи не копятся
                { if !((_y get "state") in ["offer", "active"]) then { if (time - (_y getOrDefault ["t0", 0]) > 3600) then { SX_gurJobs deleteAt _x } } } forEach +SX_gurJobs;
                call SX_fnc_gurPub;
            };
            sleep 5;
        };
    };
};

// ---------------------------------------------------------------- все машины (вызываются remoteExec на 0, в том числе на выделенном сервере)
SX_fnc_gurDiary = {
    params [["_title", ""], ["_text", ""]];
    if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
    [_title, _text] spawn {
        params ["_title", "_text"];
        waitUntil { uiSleep 0.5; !isNull player };
        if !(player diarySubjectExists "sx_story") then { player createDiarySubject ["sx_story", format ["%1 · сюжет", missionNamespace getVariable ["SX_originName", "Хансман"]]] };
        player createDiaryRecord ["sx_story", [_title, _text]];
    };
};
// действие «Установить заряд» у узла глушения
SX_fnc_gurChargeAct = {
    params [["_o", objNull, [objNull]]];
    if (!hasInterface || {isNull _o}) exitWith {};
    _o addAction ["<t color='#ff7a5c'>Установить заряд</t>", { [player, _this select 0] remoteExecCall ["SX_fnc_gurCharge", 2] },
        nil, 6, true, true, "", "!(_target getVariable ['SX_charging', false]) && {alive _target}", 6];
};

// ---------------------------------------------------------------- клиент
if (hasInterface) then {
    SX_menuRows pushBack {
        if (!(missionNamespace getVariable ["SX_story", false])) exitWith { [] };
        private _v = missionNamespace getVariable ["SX_gurView", []];
        if (_v isEqualTo []) exitWith { [] };
        _v params ["_stage", "_end", "_trust", "_rep", "_pos", "_jobs", "_met"];
        private _rows = [];
        private _endTxt = switch (_end) do { case "good": { " · финал: открытый протокол" }; case "bad": { " · финал: силовой путь, пробелы в доказательствах" }; case "lost": { " · группа потеряна" }; default { "" } };
        _rows pushBack [format ["ГУР «Warhammer»: %1", _rep], "none", "",
            format ["Сюжет: «%1»%2. Доверие штаба коалиции: %3 из 100.<br/><br/>Канал «ГУР · Warhammer»: «где вы», «что дальше», «нужна помощь», «принял» / «отказ», остальное — разговор с Кобзарём.%4",
                SX_gurStageNames select (_stage min 11), _endTxt, _trust, ["<br/>Место группы появится на карте после встречи.", ""] select _met]];
        {
            _x params ["_id", "_kind", "_by", "_title", "_text", "_state", "_st"];
            private _who = ["Коалиция", "ГУР"] select (_by == "gur");
            private _tag = if (_st >= 0) then { "Сюжет" } else { _who };
            if (_state == "offer") then {
                _rows pushBack [format ["[%1] %2 — взять", _tag, _title], "sx_gur_yes", _id, _text + "<br/><br/>«Выполнить» — взять задачу."];
                _rows pushBack [format ["[%1] %2 — отказаться", _tag, _title], "sx_gur_no", _id, "Отказ. Задачи коалиции — рекомендации, но доверие штаба от отказов падает."];
            } else {
                _rows pushBack [format ["[%1] %2 — идёт", _tag, _title], "none", _id, _text];
            };
        } forEach _jobs;
        if (_end == "") then {
            if ((_jobs findIf { (_x select 6) >= 0 }) < 0 && {_stage < 11}) then {
                _rows pushBack ["Связаться с ГУР: следующая сюжетная задача", "sx_gur_next", "", "Попросить Warhammer о следующей сюжетной задаче, не дожидаясь их вызова."];
            };
            _rows pushBack ["Попросить Warhammer подойти к вам", "sx_gur_help", "", "Warhammer выдвинется к вам, если не занят своей задачей и ближе 6 км."];
        };
        _rows
    };
    SX_menuDo set ["sx_gur_yes", { params ["_k", "_d"]; [player, _d, true] remoteExecCall ["SX_fnc_gurAnswer", 2] }];
    SX_menuDo set ["sx_gur_no", { params ["_k", "_d"]; [player, _d, false] remoteExecCall ["SX_fnc_gurAnswer", 2] }];
    SX_menuDo set ["sx_gur_next", { [player] remoteExecCall ["SX_fnc_gurNext", 2] }];
    SX_menuDo set ["sx_gur_help", { [player, getPosATL player] remoteExecCall ["SX_fnc_gurHelpReq", 2] }];
};
