// WarKit — гражданский эфир по карте. Грузится на сервере и на клиенте сразу после net.sqf (до wk_radio.sqf и wk_comms.sqf,
// чтобы копия частот WK_baseFreqs уже была с новыми названиями). Включается параметром лобби WK_civ.
//  • Названия гражданских и служебных каналов (C_*) берутся из карты: название карты из её конфига, «столица» —
//    город стартовой стороны WEST, город восточного блока. Частоты FM сдвигаются по имени карты. Всё детерминировано:
//    сервер и все клиенты получают одно и то же без пересылки.
//  • На «Южном кресте» (карта australia без сценария конструктора) названия остаются как были.
//  • Сервер: станции живого эфира (live.sqf) получают названия по карте, а на «Вестнике» (C_dip) идут политические
//    ток-шоу — ведущий и гости сторон спорят о настоящих фактах (доля фронта, города, потери, свежие события).
//    Текст пишет нейросеть службы разговоров; без неё — заготовка из тех же фактов.
if (!isNil "WK_civLoaded") exitWith {};
WK_civLoaded = true;

WK_civ_cfg = createHashMapFromArray [
    ["show",     [540, 900]],   // с: между выпусками ток-шоу
    ["showFirst", 300],         // с: первый выпуск не раньше
    ["fmShift",  true],         // сдвигать частоты FM по имени карты (только не на «Южном кресте»)
    ["reply",    40]            // с: ждать нейросеть
];

WK_civOn = (if (isNil "SX_fnc_param") then { 1 } else { ["WK_civ", 1] call SX_fnc_param }) == 1;

// число из строки (одинаково на всех машинах)
WK_fnc_civHash = {
    private _h = 7;
    { _h = (_h * 31 + _x) mod 65521 } forEach (toArray _this);   // числа до 2 млн: точно и в float
    _h
};

// карта «своя» (Южный крест) — ничего не переименовываем
WK_civGeneric = !isNil "AW_scenarioTitle" || {toLower worldName != "australia"};

// названия по карте
WK_civRegion = getText (configFile >> "CfgWorlds" >> worldName >> "description");
if (WK_civRegion == "") then { WK_civRegion = worldName };
WK_fnc_civTownOf = {
    private _l = NF_towns select { (_x select 2) == _this };
    if (_l isEqualTo []) exitWith { "" };
    // самый «главный»: сектор ядра раньше, иначе первый в списке
    private _core = _l select { count _x > 3 && {(_x select 3) isEqualType true} && {_x select 3} };
    ((([_l, _core] select (_core isNotEqualTo [])) select 0) select 0)
};
WK_civCapital = if (isNil "NF_towns") then { "" } else { "WEST" call WK_fnc_civTownOf };
if (WK_civCapital == "") then { WK_civCapital = WK_civRegion };
WK_civEastTown = if (isNil "NF_towns") then { "" } else { "EAST" call WK_fnc_civTownOf };
if (WK_civEastTown == "") then { WK_civEastTown = WK_civRegion };

// эти два имени читают radio.sqf (сводки) и live.sqf (служебные сети)
WK_civBcastName = "Радио Южного креста";
WK_civTower = "Перт-вышка";

if (WK_civOn && {WK_civGeneric} && {!isNil "NF_netFreqs"}) then {
    private _names = createHashMapFromArray [
        ["C_fm",    format ["Радио «%1»", WK_civRegion]],
        ["C_news",  format ["%1 FM: сводки и новости", WK_civCapital]],
        ["C_dip",   format ["Вестник «%1»: политика и дипломатия", WK_civRegion]],
        ["C_sth",   format ["Голос «%1» (восточное вещание)", WK_civEastTown]],
        ["C_mnt",   format ["Свободная волна «%1»", WK_civRegion]],
        ["C_atc",   format ["%1-вышка (диспетчер)", WK_civCapital]],
        ["C_pol",   format ["Полиция (%1)", WK_civRegion]],
        ["C_res",   format ["Спасатели и пожарная служба (%1)", WK_civRegion]],
        ["C_cb",    format ["Си-Би: дальнобой (%1)", WK_civRegion]],
        ["C_rc",    format ["Санитарная авиация (%1)", WK_civRegion]]
    ];
    private _h = worldName call WK_fnc_civHash;
    private _fm = ["C_fm", "C_news", "C_dip", "C_sth", "C_mnt"];
    {
        private _k = _x select 0;
        if (_k in _names) then { _x set [4, _names get _k] };
        if ((WK_civ_cfg get "fmShift") && {_k in _fm}) then {
            // ±0,8 МГц шагом 0,2: станции FM стоят на 3+ МГц друг от друга, пересечений нет
            private _d = (((_h + 37 * (_fm find _k)) mod 9) - 4) * 0.2;
            _x set [1, ((round (((_x select 1) + _d) * 10)) / 10) max 87.6 min 107.9];
        };
    } forEach NF_netFreqs;
    WK_civBcastName = format ["Радио «%1»", WK_civRegion];
    WK_civTower = format ["%1-вышка", WK_civCapital];
    if (!isNil "NF_fnc_log") then { ["WKCIV", format ["эфир по карте: %1, столица %2, восток %3", WK_civRegion, WK_civCapital, WK_civEastTown]] call NF_fnc_log };
};

if (!isServer || {!WK_civOn}) exitWith {};

// ================= сервер: станции живого эфира и ток-шоу =================
// ведущие и гости: детерминированно из пулов (на «Южном кресте» ведущие станций остаются прежними)
WK_civPeople = ["Алекс Вернер", "Мира Лоран", "Даниэль Корт", "Ирина Вольская", "Томас Хейл", "Лея Марен", "Виктор Саль", "Нора Ланге", "Павел Остров", "Карина Брандт"];
WK_fnc_civPerson = { WK_civPeople select (((worldName + _this) call WK_fnc_civHash) mod (count WK_civPeople)) };
WK_fnc_civSideName = { ((missionNamespace getVariable ["AW_sideNames", createHashMapFromArray [["WEST", "Коалиция"], ["EAST", "Восточный блок"], ["GUER", "Третья сила"]]]) getOrDefault [_this, _this]) };

// факты для ток-шоу: только то, что есть в мире сейчас
WK_fnc_civShowFacts = {
    private _f = [];
    private _sides = missionNamespace getVariable ["AW_frontSides", ["WEST", "EAST"]];
    private _share = missionNamespace getVariable ["NF_frontShare", createHashMap];
    if (_share isEqualType createHashMap && {count _share > 0}) then {
        _f pushBack ((_sides apply { format ["%1 контролирует %2 процентов территории", _x call WK_fnc_civSideName, round (100 * (_share getOrDefault [_x, 0]))] }) joinString "; ") + ".";
    };
    if (!isNil "NF_frontTowns" && {NF_frontTowns isEqualType createHashMap}) then {
        private _own = values NF_frontTowns;
        private _cnt = _sides apply { private _s = _x; [_s, { _x == _s } count _own] };
        _f pushBack ((_cnt apply { format ["у стороны «%1» городов: %2", (_x select 0) call WK_fnc_civSideName, _x select 1] }) joinString ", ") + ".";
    };
    if (!isNil "NF_liveDead" && {NF_liveDead isEqualType createHashMap}) then {
        private _w = 0; private _e = 0; private _g = 0;
        { _y params ["", "", ["_a", 0], ["_b", 0], ["_c", 0]]; _w = _w + _a; _e = _e + _b; _g = _g + _c } forEach NF_liveDead;
        if (_w + _e + _g > 0) then { _f pushBack format ["Потери в последних боях: %1 — %2, %3 — %4, %5 — %6.", "WEST" call WK_fnc_civSideName, _w, "EAST" call WK_fnc_civSideName, _e, "GUER" call WK_fnc_civSideName, _g] };
    };
    if (!isNil "NF_liveEvents") then {
        private _ev = NF_liveEvents select { (_x select 3) in ["front", "war", "dip", "supply", "cell"] && {time - (_x select 1) < 2400} };
        { _f pushBack (_x select 4) } forEach (_ev select [(count _ev - 3) max 0]);
    };
    _f
};

// одна реплика гостя без нейросети: позиция стороны по доле фронта и её изменению
WK_fnc_civOpinion = {
    params ["_side", "_now", "_was"];
    private _nm = _side call WK_fnc_civSideName;
    private _pc = round (100 * _now);
    switch (true) do {
        case (_was >= 0 && {_now > _was + 0.01}): { format ["%1 идёт вперёд, у неё уже %2 процентов. Это не случайность, а результат.", _nm, _pc] };
        case (_was >= 0 && {_now < _was - 0.01}): { format ["Да, у стороны «%1» сейчас %2 процентов, но отступление ещё не поражение.", _nm, _pc] };
        case (_pc >= 50): { format ["Большая часть территории за стороной «%1», %2 процентов. Спорить с картой трудно.", _nm, _pc] };
        default { format ["У стороны «%1» %2 процентов, и она держится. Цена этой обороны — вопрос, который мы обязаны задавать.", _nm, _pc] };
    }
};

WK_civShowWas = createHashMap;     // сторона → доля в прошлом выпуске
WK_civShowN = 0;

WK_fnc_civShow = {
    private _facts = call WK_fnc_civShowFacts;
    if (_facts isEqualTo []) exitWith {};
    private _sides = missionNamespace getVariable ["AW_frontSides", ["WEST", "EAST"]];
    private _share = missionNamespace getVariable ["NF_frontShare", createHashMap];
    if !(_share isEqualType createHashMap) then { _share = createHashMap };
    WK_civShowN = WK_civShowN + 1;
    private _show = ["Прямой эфир", "Вопрос недели", "Линия разлома", "Час дебатов"] select (WK_civShowN mod 4);
    private _station = if (WK_civGeneric) then { format ["Вестник «%1»", WK_civRegion] } else { "Дипломатический вестник" };
    private _host = "host" call WK_fnc_civPerson;
    private _guests = _sides apply { [_x, ("guest" + _x) call WK_fnc_civPerson] };
    private _clock = if (!isNil "NF_fnc_liveClock") then { dayTime call NF_fnc_liveClock } else { "" };
    // заготовка: ведущий читает факт, гости — позиции сторон
    private _lines = [format ["%1, «%2». Ведущий %3: %4", _station, _show, _host, _facts select 0]];
    {
        _x params ["_s", "_nm"];
        _lines pushBack format ["%1: %2", _nm, [_s, _share getOrDefault [_s, 0], WK_civShowWas getOrDefault [_s, -1]] call WK_fnc_civOpinion];
    } forEach _guests;
    { WK_civShowWas set [_x, _share getOrDefault [_x, 0]] } forEach _sides;
    private _plain = [_lines joinString " ", 390] call NF_fnc_radioCut;
    private _from = format ["%1 · %2", _host, _station];
    if (isNil "NF_talk_cfg" || {time - (missionNamespace getVariable ["NF_talkAlive", -1e6]) >= (NF_talk_cfg get "aliveMax")}) exitWith {
        ["", "dip", _from, _plain] call NF_fnc_radioEmit;
    };
    // нейросеть: NF_fnc_liveAir сверит города и числа с фактами и при расхождении прочитает заготовку
    NF_talkSequence = NF_talkSequence + 1;
    private _seq = NF_talkSequence;
    private _id = format ["%1_air_show", NF_talk_game];
    private _guestTxt = (_guests apply { format ["%1 (выступает за сторону «%2»)", _x select 1, (_x select 0) call WK_fnc_civSideName] }) joinString ", ";
    private _style = format ["Политическое ток-шоу «%1» на станции %2. Ведущий %3 задаёт вопрос, гости %4 отвечают по одной реплике и спорят. Каждый защищает свою сторону, но факты не выдумывает и не меняет. Без призывов к насилию. До 4 реплик, до 380 знаков.", _show, _station, _host, _guestTxt];
    NF_talk_pending set [_id, createHashMapFromArray [["seq", _seq], ["unit", objNull], ["player", objNull], ["npc", "air"], ["link", "LOCAL"], ["t", time], ["text", ""], ["air", "dip"], ["from", _from], ["plain", _plain], ["facts", (_facts joinString " ") + " " + _clock + " " + _station + " " + _host + " " + _plain], ["done", false]]];
    private _json = [
        ["id", _id], ["seq", _seq], ["t", round time], ["game", NF_talk_game], ["player", "эфир"], ["text", format ["Проведи выпуск ток-шоу в %1.", _clock]],
        ["npc", createHashMapFromArray [["name", _host], ["role", "talk show host"], ["job", _station], ["town", ""], ["side", "CIV"], ["sex", "m"], ["age", 45], ["mood", 0], ["unit", ""]]],
        ["facts", [_style] + _facts], ["phase", 2], ["can", []], ["items", []], ["marks", 0]
    ] call NF_fnc_jsonPairs;
    [_id, _seq, _json] call NF_fnc_talkEmit;
    [_id, _seq] spawn {
        params ["_id", "_seq"];
        sleep (WK_civ_cfg get "reply");
        private _p = NF_talk_pending getOrDefault [_id, createHashMap];
        private _go = false;
        isNil { if ((_p getOrDefault ["seq", -1]) == _seq && {!(_p getOrDefault ["done", true])}) then { _p set ["done", true]; _go = true } };
        if (_go) then { ["", _p get "air", _p get "from", _p get "plain"] call NF_fnc_radioEmit };
    };
};

[] spawn {
    waitUntil { sleep 2; !isNil "NF_liveLoaded" || {time > 120} };
    // станции живого эфира: названия и ведущие по карте
    if (WK_civGeneric && {!isNil "NF_liveStations"}) then {
        private _east = "EAST" call WK_fnc_civSideName;
        {
            switch (_x select 0) do {
                case "civ":  { _x set [2, format ["Радио «%1»", WK_civRegion]]; _x set [3, "civ" call WK_fnc_civPerson] };
                case "civ2": { _x set [2, format ["%1 FM", WK_civCapital]]; _x set [3, "news" call WK_fnc_civPerson] };
                case "dip":  { _x set [2, format ["Вестник «%1»", WK_civRegion]]; _x set [3, "dip" call WK_fnc_civPerson] };
                case "sth":  { _x set [2, format ["Голос «%1»", WK_civEastTown]]; _x set [3, "sth" call WK_fnc_civPerson];
                               _x set [5, format ["Радио стороны «%1». Факты не выдумываешь и не прячешь, но подаёшь с гордостью за свою сторону.", _east]] };
                case "mnt":  { _x set [2, format ["Свободная волна «%1»", WK_civRegion]] };
            };
        } forEach NF_liveStations;
    };
    if (isNil "NF_fnc_radioEmit" || {isNil "NF_fnc_radioCut"}) exitWith { diag_log text "WK|CIV|нет radio.sqf — ток-шоу выключено" };
    sleep (WK_civ_cfg get "showFirst");
    while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
        call WK_fnc_civShow;
        (WK_civ_cfg get "show") params ["_a", "_b"];
        sleep (_a + random (_b - _a));
    };
};
