// Живой эфир и происшествия. Только сервер. Правило: в эфир идёт лишь то, что случилось в мире или лежит сейчас на земле.
//   [вид, текст, точка] call NF_fnc_liveAdd — событие для новостей. Виды: war, front, cell, civ, dip, supply, inc
// Выпуск пишет нейросеть службы разговоров из списка фактов; сервер сверяет названия городов и числа и при расхождении
// (или без службы) читает факты как есть. Происшествия — записи с местом: сцена появляется, когда подходят игроки.
if (!isServer) exitWith {};
if (!isNil "NF_liveLoaded") exitWith {};
NF_liveLoaded = true;

NF_live_cfg = createHashMapFromArray [
    ["bulletin", [75, 130]],     // с: между выпусками (все станции вместе)
    ["filler",   420],           // с: станция без новостей говорит об обстановке не чаще
    ["fresh",    1500],          // с: событие старше — не новость
    ["minor",    [80, 150]],     // с: между сообщениями служебных сетей
    ["inc",      [260, 480]],    // с: между происшествиями
    ["incMax",   3],             // происшествий одновременно
    ["incLife",  [1500, 2400]],  // с: сколько держится
    ["incOn",    1300], ["incOff", 1900],
    ["dip",      [420, 700]],    // с: между дипломатическими событиями
    ["reply",    40]             // с: ждать нейросеть
];
// [канал, частота, станция, ведущий, пол, манера, виды событий]
NF_liveStations = [
    ["civ",  "C_fm",   "Радио Аутбэк", "Джек Тёрнер", "m", "Местное радио. Тёплый усталый голос соседа: дороги, люди, происшествия, погода. Без политики.", ["inc", "civ", "war"]],
    ["civ2", "C_news", "Перт FM", "Сара Митчелл", "f", "Военные новости. Чётко, без пафоса, сначала факты. Сочувствие в одном слове, не больше.", ["war", "front", "cell", "civ"]],
    ["dip",  "C_dip",  "Дипломатический вестник", "Хелена Фосс", "f", "Дипломатические новости. Ровный язык пресс-релизов, иногда сухая ирония.", ["dip", "front", "supply"]],
    ["sth",  "C_sth",  "Голос Юга", "Рустам Гараев", "m", "Радио восточного блока. Факты не выдумываешь и не прячешь, но подаёшь с гордостью за свою сторону.", ["war", "front", "supply"]],
    ["mnt",  "C_mnt",  "Волна Налларбора", "Голос пустоши", "m", "Пиратское радио зелёных отрядов. Зло, рублено, ненавидишь обе армии. Без призывов к насилию.", ["cell", "war"]]
];
NF_liveEvents = [];                  // [номер, time, час, вид, текст, точка]
NF_liveSeq = 0;
NF_liveRead = createHashMap;         // канал → номер последнего прочитанного события
NF_liveFillT = createHashMap;
NF_liveDead = createHashMap;         // город → [t0, t последнего, коалиция, восток, зелёные, техника, точка]
NF_liveShare = -1;
NF_liveFlight = createHashMap;
NF_liveTowers = createHashMap;
NF_incs = [];
NF_incSeq = 0;

NF_fnc_liveAdd = {
    params [["_kind", "civ"], ["_text", ""], ["_pos", []]];
    if (_text == "") exitWith {};
    NF_liveSeq = NF_liveSeq + 1;
    NF_liveEvents pushBack [NF_liveSeq, time, dayTime, _kind, _text, _pos];
    if (count NF_liveEvents > 60) then { NF_liveEvents deleteAt 0 };
    ["LIVE", format ["%1 · %2", _kind, _text]] call NF_fnc_log;
};
NF_fnc_liveClock = { private _h = floor _this; private _m = floor ((_this - _h) * 60); format ["%1:%2%3", _h, ["", "0"] select (_m < 10), _m] };

// ================= наблюдение за войной =================
NF_liveLossQueue = [];
addMissionEventHandler ["EntityKilled", {
    params ["_u"];
    private _side = getNumber (configOf _u >> "side");
    if !(_side in [0, 1, 2]) exitWith {};
    private _man = _u isKindOf "CAManBase";
    private _veh = !_man && {_u isKindOf "Tank" || {_u isKindOf "Wheeled_APC_F"} || {_u isKindOf "Air"}} && {!(_u isKindOf "ParachuteBase")};
    if (!_man && !_veh) exitWith {};
    private _p = getPosATL _u;
    private _air = _veh && {_u isKindOf "Air"};
    NF_liveLossQueue pushBack [_side,_man,_air,_p,time,if (_air) then {getText (configOf _u >> "displayName")} else {""}];
}];
NF_fnc_liveLoss = {
    params ["_side","_man","_air","_p","_at","_label"];
    if (_air && {_side in [0, 1]}) exitWith {
        ["war", format ["Потерян борт %1: %2, %3.", ["восточного блока", "коалиции"] select _side, _label, [_p] call SX_fnc_placeText], _p] call NF_fnc_liveAdd;
    };
    private _town = (_p call NF_fnc_nearestTown) select 0;
    private _r = NF_liveDead getOrDefault [_town, [_at, _at, 0, 0, 0, 0, _p]];
    _r set [1, _at];
    if (_man) then { private _i = [3, 2, 4] select _side; _r set [_i, (_r select _i) + 1] } else { _r set [5, (_r select 5) + 1] };
    NF_liveDead set [_town, _r];
};
NF_fnc_liveWar = {
    private _losses = [];
    isNil { _losses = NF_liveLossQueue; NF_liveLossQueue = [] };
    { _x call NF_fnc_liveLoss; if (_forEachIndex mod 6 == 5) then { sleep 0.01 } } forEach _losses;
    {
        private _town = _x;
        (NF_liveDead get _town) params ["_t0", "_t1", "_w", "_e", "_g", "_v", "_p"];
        if (time - _t1 > 70 || {time - _t0 > 300}) then {
            NF_liveDead deleteAt _town;
            if (_w + _e + _g >= 3 || {_v > 0}) then {
                private _parts = [];
                if (_w > 0) then { _parts pushBack format ["у коалиции %1", _w] };
                if (_e > 0) then { _parts pushBack format ["у восточного блока %1", _e] };
                if (_g > 0) then { _parts pushBack format ["у зелёных %1", _g] };
                ["war", format ["Бой %1. Убитые: %2.%3", [_p] call SX_fnc_placeText, if (_parts isEqualTo []) then { "нет данных" } else { _parts joinString ", " }, if (_v > 0) then { format [" Подбита бронетехника: %1.", _v] } else { "" }], _p] call NF_fnc_liveAdd;
            };
        };
    } forEach keys NF_liveDead;
    // доля суши
    private _share = missionNamespace getVariable ["NF_frontShare", createHashMap];
    if (_share isEqualType createHashMap && {"WEST" in _share}) then {
        private _s = _share get "WEST";
        if (NF_liveShare < 0) then { NF_liveShare = _s };
        if (abs (_s - NF_liveShare) >= 0.015) then {
            ["front", format ["Линия фронта сдвинулась в пользу %1. Коалиция контролирует %2 процентов территории, было %3.", ["восточного блока", "коалиции"] select (_s > NF_liveShare), round (100 * _s), round (100 * NF_liveShare)]] call NF_fnc_liveAdd;
            NF_liveShare = _s;
        };
    };
    // рейсы снабжения
    if (!isNil "NF_fnc_supplyState") then {
        {
            private _st = _x call NF_fnc_supplyState;
            private _old = NF_liveFlight getOrDefault [_x, ""];
            if (_st != _old) then {
                NF_liveFlight set [_x, _st];
                private _who = ["коалиции", "восточного блока"] select (_x == "EAST");
                // наземное снабжение (nf\supply.sqf, AW_supplyMode) — грузовик, а не борт
                private _gnd = !isNil "NF_fnc_supplyGround" && {_x call NF_fnc_supplyGround};
                if (_st == "unloading") then { ["supply", format [["Транспортный борт %1 сел и разгружается на своей главной базе.", "Грузовик снабжения %1 добрался до своей главной базы и разгружается."] select _gnd, _who]] call NF_fnc_liveAdd };
                if (_old in ["inbound", "landing"] && {_st == ""}) then { ["supply", format [["Транспортный борт %1 не дошёл до базы.", "Грузовик снабжения %1 не доехал до базы."] select _gnd, _who]] call NF_fnc_liveAdd };
            };
        } forEach ["WEST", "EAST"];
    };
    // вышки
    {
        private _id = _x get "id";
        private _now = [_x get "side", "dead"] select !(_x get "alive");
        private _old = NF_liveTowers getOrDefault [_id, _now];
        if (_now != _old) then {
            ["front", if (_now == "dead") then { format ["Вышка связи №%1 уничтожена, %2.", _id, [_x get "pos"] call SX_fnc_placeText] } else { format ["Вышка связи №%1 теперь у %2, %3.", _id, switch (_now) do { case "WEST": { "коалиции" }; case "EAST": { "восточного блока" }; default { "никого" } }, [_x get "pos"] call SX_fnc_placeText] }, _x get "pos"] call NF_fnc_liveAdd;
        };
        NF_liveTowers set [_id, _now];
    } forEach (missionNamespace getVariable ["NF_towers", []]);
};
if (!isNil "NF_townHooks") then {
    NF_townHooks pushBack {
        params ["_town", "_new", "_old"];
        private _n = { ["коалиции", "восточного блока"] select (_this == "EAST") };
        ["front", format ["%1 перешёл под контроль %2.", _town, _new call _n]] call NF_fnc_liveAdd;
    };
};

// ================= выпуски =================
NF_fnc_liveState = {                 // обстановка прямо сейчас: только проверяемое
    private _f = [];
    private _share = missionNamespace getVariable ["NF_frontShare", createHashMap];
    if (_share isEqualType createHashMap && {"WEST" in _share}) then { _f pushBack format ["Коалиция контролирует %1 процентов территории, восточный блок %2.", round (100 * (_share get "WEST")), round (100 * (_share getOrDefault ["EAST", 0]))] };
    _f pushBack format ["Погода: %1, ветер %2 метров в секунду.", if (rain > 0.3) then { "дождь" } else { if (fog > 0.3) then { "туман" } else { ["ясно", "переменная облачность", "пасмурно"] select (round (overcast * 2)) } }, round (vectorMagnitude wind)];
    if (!isNil "SX_fnc_eventsSince" && {!isNil "SX_fnc_eventLine"}) then {
        private _sxEv = [1800, 1] call SX_fnc_eventsSince;
        if (_sxEv isNotEqualTo []) then { _f pushBack ([selectRandom _sxEv] call SX_fnc_eventLine) };
    } else {
        private _live = NF_incs select { (_x get "state") == "open" && {(_x get "on")} };
        if (_live isNotEqualTo []) then { _f pushBack ((selectRandom _live) get "text") };
    };
    _f
};
NF_fnc_liveBulletin = {
    private _pick = []; private _facts = []; private _new = -1;
    {
        _x params ["_ch", "", "", "", "", "", "_kinds"];
        private _last = NF_liveRead getOrDefault [_ch, 0];
        private _ev = NF_liveEvents select { (_x select 0) > _last && {(_x select 3) in _kinds} && {time - (_x select 1) < (NF_live_cfg get "fresh")} };
        if (_ev isNotEqualTo []) exitWith {
            _pick = _x;
            _ev = _ev select [(count _ev - 4) max 0];
            _facts = _ev apply { format ["%1 — %2", (_x select 2) call NF_fnc_liveClock, _x select 4] };
            _new = (_ev select -1) select 0;
        };
    } forEach (NF_liveStations call BIS_fnc_arrayShuffle);
    if (_pick isEqualTo [] && {!isNil "SX_fnc_eventsSince"} && {!isNil "SX_fnc_eventLine"}) then {
        {
            _x params ["_ch"];
            private _sxEv = ([1800, 1] call SX_fnc_eventsSince) select { !(_ch in (_x getOrDefault ["aired", createHashMap])) };
            if (_sxEv isNotEqualTo []) exitWith {
                _pick = _x;
                _sxEv = _sxEv select [0, 3];
                { (_x get "aired") set [_ch, serverTime] } forEach _sxEv;
                _facts = _sxEv apply { [_x] call SX_fnc_eventLine };
            };
        } forEach (NF_liveStations call BIS_fnc_arrayShuffle);
    };
    if (_pick isEqualTo []) then {
        private _l = NF_liveStations select { (_x select 0) != "mnt" && {time > (NF_liveFillT getOrDefault [_x select 0, 0])} };
        if (_l isNotEqualTo []) then { _pick = selectRandom _l; _facts = call NF_fnc_liveState };
    };
    if (_pick isEqualTo []) exitWith {};
    _pick params ["_ch", "", "_station", "_host", "_sex", "_style"];
    if (_new >= 0) then { NF_liveRead set [_ch, _new] };
    NF_liveFillT set [_ch, time + (NF_live_cfg get "filler")];
    private _from = format ["%1 · %2", _host, _station];
    private _clock = dayTime call NF_fnc_liveClock;
    private _plain = [format ["%1, %2. %3", _station, _clock, (_facts apply { private _i = _x find " — "; if (_i >= 0 && {_i < 7}) then { _x select [_i + 3] } else { _x } }) joinString " "], 390] call NF_fnc_radioCut;
    // служба разговоров недоступна — факты как есть
    if (time - (missionNamespace getVariable ["NF_talkAlive", -1e6]) >= (NF_talk_cfg get "aliveMax")) exitWith { ["", _ch, _from, _plain] call NF_fnc_radioEmit };
    NF_talkSequence = NF_talkSequence + 1;
    private _seq = NF_talkSequence;
    private _id = format ["%1_air_%2", NF_talk_game, _ch];
    NF_talk_pending set [_id, createHashMapFromArray [["seq", _seq], ["unit", objNull], ["player", objNull], ["npc", "air"], ["link", "LOCAL"], ["t", time], ["text", ""], ["air", _ch], ["from", _from], ["plain", _plain], ["facts", (_facts joinString " ") + " " + _clock + " " + _station + " " + _host], ["done", false]]];
    private _json = [
        ["id", _id], ["seq", _seq], ["t", round time], ["game", NF_talk_game], ["player", "эфир"], ["text", format ["Прочитай выпуск в %1.", _clock]],
        ["npc", createHashMapFromArray [["name", _host], ["role", "radio host"], ["job", _station], ["town", ""], ["side", "CIV"], ["sex", _sex], ["age", 40], ["mood", 0], ["unit", ""]]],
        ["facts", [_style] + _facts], ["phase", 2], ["can", []], ["items", []], ["marks", 0]
    ] call NF_fnc_jsonPairs;
    [_id, _seq, _json] call NF_fnc_talkEmit;
    [_id, _seq] spawn {
        params ["_id", "_seq"];
        sleep (NF_live_cfg get "reply");
        private _p = NF_talk_pending getOrDefault [_id, createHashMap];
        private _go = false;
        isNil { if ((_p getOrDefault ["seq", -1]) == _seq && {!(_p getOrDefault ["done", true])}) then { _p set ["done", true]; _go = true } };
        if (_go) then { ["", _p get "air", _p get "from", _p get "plain"] call NF_fnc_radioEmit };
    };
};
// ответ нейросети: названия городов и числа — только из фактов, иначе читаем факты как есть
NF_fnc_liveAir = {
    params ["_p", "_text"];
    private _facts = _p get "facts";
    private _low = _text call NF_fnc_talkLower;
    private _flow = _facts call NF_fnc_talkLower;
    private _bad = NF_towns findIf { private _n = (_x select 0) call NF_fnc_talkLower; count _n > 2 && {_low find _n >= 0} && {_flow find _n < 0} } >= 0;
    if (!_bad) then { _bad = (_text regexFind ["[0-9]+"]) findIf { (_facts find ((_x select 0) select 0)) < 0 } >= 0 };
    if (_bad) then { ["LIVE", "выпуск отклонён: город или число не из фактов"] call NF_fnc_log };
    ["", _p get "air", _p get "from", [_text, _p get "plain"] select (_bad || {count _text < 12})] call NF_fnc_radioEmit;
    "ok"
};

// ================= служебные сети: полиция, спасатели, диспетчер… =================
NF_fnc_liveMinor = {
    private _l = [];
    {
        private _i = _x;
        if ((_i get "state") == "open" && {_i get "on"}) then {
            (NF_incTypes get (_i get "type")) params ["", "", "", "_net"];
            _net params [["_ch", ""], ["_who", ""], ["_t", ""]];
            if (_ch != "") then { _l pushBack [_ch, _who, format [_t, [_i get "pos"] call SX_fnc_placeText]] };
        };
    } forEach NF_incs;
    if (!isNil "SX_fnc_eventsSince") then {
        {
            private _k = _x getOrDefault ["kind", ""];
            private _txt = _x getOrDefault ["text", ""];
            private _pl = _x getOrDefault ["place", ""];
            if (_txt != "") then {
                switch (_k) do {
                    case "accident"; case "crash"; case "fire"; case "medevac": { _l pushBack ["res", "Спасатели", format ["%1 (%2)", _txt, _pl]] };
                    case "arrest"; case "protest"; case "shooting"; case "smuggle"; case "missing": { _l pushBack ["pol", "Дежурный", format ["%1 (%2)", _txt, _pl]] };
                    case "naval": { _l pushBack ["mar", "Береговая станция", format ["%1 (%2)", _txt, _pl]] };
                };
            };
        } forEach ([900, 1] call SX_fnc_eventsSince);
    };
    {
        private _st = _x call NF_fnc_supplyState;
        private _bp = _x call NF_fnc_basePos;
        private _tw = missionNamespace getVariable ["WK_civTower", "Перт-вышка"];
        if (!isNil "SX_airports") then {
            private _best = 1e9;
            { if ((_x select 2) distance2D _bp < _best) then { _best = (_x select 2) distance2D _bp; _tw = format ["%1-вышка", _x select 3] } } forEach SX_airports;
        };
        if (_x == "WEST" && {_st in ["inbound", "landing"]}) then { _l pushBack ["atc", _tw, format ["Транспортному: ветер %1 градусов, %2 метров в секунду, полоса свободна.", round ((windDir + 180) mod 360), round (vectorMagnitude wind)]] };
        if (_x == "WEST" && {_st == "unloading"}) then { _l pushBack ["atc", _tw, "На перроне транспортный борт под разгрузкой, рулёжку не занимать."] };
    } forEach (if (isNil "NF_fnc_supplyState" || {!isNil "NF_fnc_supplyGround" && {"WEST" call NF_fnc_supplyGround}}) then { [] } else { ["WEST"] });   // у грузовика нет вышки
    {
        if ((_x get "type") in ["motor", "armor"]) then {
            private _g = (_x get "grps") select { !isNull _x && {units _x findIf { alive _x } >= 0} };
            if (_g isNotEqualTo []) then { _l pushBack ["cb", "Дальнобойщик", format ["Мужики, %1 идёт военная %2. Лучше переждать.", [leader (_g select 0)] call SX_fnc_placeText, ["колонна", "броня"] select ((_x get "type") == "armor")]] };
        };
    } forEach (missionNamespace getVariable ["NF_amb_live", []]);
    if (!isNil "NF_fnc_ambSites") then {
        { if ((_x select 1) == "alive") then { _l pushBack ["pol", "Дежурный", format ["Экипажам: на дороге %1 стоит военный пост.", [_x select 0] call SX_fnc_placeText]] } } forEach ((call NF_fnc_ambSites) select [0, 6]);
    };
    private _war = NF_liveEvents select { (_x select 3) == "war" && {time - (_x select 1) < 500} && {(_x select 5) isNotEqualTo []} };
    if (_war isNotEqualTo []) then {
        private _e = selectRandom _war;
        private _t = ((_e select 5) call NF_fnc_nearestTown) select 0;
        _l pushBack (selectRandom [["pmr", "Голос", format ["Мы в укрытии в %1, слышно стрельбу, не приезжай.", _t]], ["rc", "Красный Крест", format ["Просим стороны дать забрать раненых после боя у %1.", _t]]]);
    };
    if (_l isEqualTo []) exitWith {};
    (selectRandom _l) params ["_ch", "_who", "_t"];
    ["", _ch, _who, _t] call NF_fnc_radioEmit;
};

// ================= дипломатия: каждое заявление что-то меняет =================
NF_fnc_liveDip = {
    private _w = round (100 * ((missionNamespace getVariable ["NF_frontShare", createHashMap]) getOrDefault ["WEST", 0.5]));
    private _opt = [
        [3, { { ["WEST", _x, 150, "пакет помощи"] call NF_fnc_poolAdd } forEach ["man", "light", "eng"]; "Страны коалиции согласовали пакет помощи контингенту: люди, машины, инженерное имущество." }],
        [3, { { ["EAST", _x, 150, "пакет помощи"] call NF_fnc_poolAdd } forEach ["man", "light", "eng"]; "Восточный блок объявил о дополнительной поставке своим силам на континенте." }],
        [2, { ["EAST", "mlrs", -150, "санкции"] call NF_fnc_poolAdd; "Введены ограничения на поставку ракетных комплектующих восточному блоку." }],
        [2, { ["WEST", "air", -150, "ограничения парламента"] call NF_fnc_poolAdd; "Парламенты стран коалиции урезали бюджет на авиацию в регионе." }],
        [2, { if (!isNil "NF_civ_moodAdj") then { { private _t = _x select 0; NF_civ_moodAdj set [_t, ((NF_civ_moodAdj getOrDefault [_t, 0]) + 0.03) min 1] } forEach NF_towns }; "Красный Крест довёл гуманитарную помощь до дальних городов. Жители вздохнули чуть свободнее." }]
    ];
    if (_w < 35) then { _opt pushBack [4, { ["WEST", "heavy", 300, "экстренная помощь"] call NF_fnc_poolAdd; "Из-за отступления коалиция срочно перебрасывает тяжёлую технику." }] };
    if (_w > 65) then { _opt pushBack [4, { ["EAST", "heavy", 300, "экстренная помощь"] call NF_fnc_poolAdd; "Из-за отступления восточный блок срочно перебрасывает тяжёлую технику." }] };
    _opt = _opt select { (str (_x select 1)) != (missionNamespace getVariable ["NF_liveDipLast", ""]) };
    private _c = (_opt apply { _x select 1 }) selectRandomWeighted (_opt apply { _x select 0 });
    NF_liveDipLast = str _c;
    private _txt = call _c;
    ["dip", _txt] call NF_fnc_liveAdd;
    if (!isNil "SX_fnc_event") then {
        ["dip", "WEST" call SX_fnc_basePos, _txt, [["scale", 2]]] call SX_fnc_event;
    };
};

// ================= происшествия =================
// тип → [вес, где, новость, [служебная сеть, кто, фраза], [[команда, подпись], ...]]
NF_incTypes = createHashMapFromArray [
    ["crash",   [20, "road", "Авария на дороге: разбита машина, есть пострадавшие, %1.", ["res", "Спасатели", "Бригаде: авария %1, есть пострадавшие."], [["help", "Оказать помощь пострадавшим"]]]],
    ["trucks",  [16, "road", "Гуманитарный конвой встал с поломкой %1.", ["rc", "Красный Крест", "Наш конвой встал %1, нужен механик."], [["help", "Починить грузовик конвоя"]]]],
    ["refugee", [16, "road", "Группа беженцев идёт пешком %1.", ["pol", "Патруль", "Беженцы на дороге %1, проезд осторожно."], [["help", "Указать безопасную дорогу и дать воды"]]]],
    ["heli",    [12, "field", "Борт коалиции совершил вынужденную посадку %1. Экипаж ищут.", ["guard", "Аварийная", "Сигнал бедствия, вынужденная посадка %1."], [["help", "Перевязать лётчика"]]]],
    ["bandits", [16, "town", "Вооружённые мародёры в посёлке, %1.", ["pol", "Дежурный", "Вооружённые люди грабят дома %1. Не приближаться."], []]],
    ["cache",   [8, "field", "Местные жители нашли тайник с оружием %1.", ["pol", "Патруль", "Сообщают о тайнике %1, проверить некому."], [["help", "Осмотреть тайник"]]]],
    ["desert",  [10, "efield", "Дезертир восточного блока прячется %1.", ["cb", "Дальнобойщик", "Солдатик без оружия прячется %1, жалко парня."], [["help", "Расспросить дезертира"]]]],
    ["protest", [10, "town", "Жители вышли на площадь с требованием открыть дороги, %1.", ["pol", "Дежурный", "На площади собрание %1, следим."], []]],
    ["trace",   [0, "road", "", ["pol", "Патруль", "Осматриваем место %1, следы боя."], [["help", "Осмотреть место"]]]],
    ["fire",    [12, "town", "Пожар во дворе, %1.", ["res", "Спасатели", "Пожар %1, машин не хватает."], [["help", "Помочь потушить пожар"]]]]
];
NF_liveRoads = createHashMap; // дороги в кольце вокруг города, по первому запросу
NF_fnc_incProp = {
    params ["_cls", "_base", "_dist", "_dir"];
    private _pos = _base getPos [_dist, _dir];
    private _o = createVehicle [_cls, [_pos select 0, _pos select 1, 0], [], 0, "CAN_COLLIDE"];
    _o setDir (random 360);
    _o
};
NF_fnc_incAction = {
    params ["_key", "_obj", "_acts"];
    if (isNull _obj || {_acts isEqualTo []}) exitWith {};
    {
        _x params ["_cmd", "_label"];
        [_obj, [_label, {
            params ["_target", "_caller", "_actionId", "_arguments"];
            _arguments params ["_key", "_cmd"];
            [_caller, _key, _cmd, _target] remoteExecCall ["NF_fnc_liveAct", 2];
        }, [_key, _cmd], 6, true, true, "", "_this distance _target < 6"]] remoteExec ["addAction", 0, format ["NF_incAct_%1_%2", _key, _forEachIndex]];
    } forEach _acts;
    _obj setVariable ["NF_incActCnt", count _acts, true];
    _obj setVariable ["NF_incKey", _key, true];
};
NF_fnc_incActionClear = {
    params ["_key", ["_objs", []]];
    for "_idx" from 0 to 3 do {
        remoteExec ["", format ["NF_incAct_%1_%2", _key, _idx]];
    };
    {
        if (!isNull _x && {(_x getVariable ["NF_incKey", ""]) == _key}) then {
            [_x] remoteExec ["removeAllActions", 0];
            _x setVariable ["NF_incKey", nil, true];
        };
    } forEach _objs;
};
NF_fnc_incSpot = {
    params ["_where"];
    private _pls = (call NF_fnc_utilPlayers) select { alive _x };
    private _c = if (_pls isNotEqualTo []) then { getPosATL (selectRandom _pls) } else {
        if (!isNil "NF_fnc_opFrom") then { call NF_fnc_opFrom } else { "WEST" call SX_fnc_basePos }
    };
    private _res = [];
    private _towns = (NF_towns select { private _d = (_x select 1) distance2D _c; _d > 1200 && {_d < 14000} }) call BIS_fnc_arrayShuffle;
    if (_where == "efield") then { _towns = _towns select { ((_x select 1) call NF_fnc_ownerAt) == "EAST" } };
    {
        _x params ["_name", "_tp"];
        private _tp3 = [_tp select 0, _tp select 1, 0];
        private _p = switch (_where) do {
            case "town": { [_tp3, 180, 5, 0.35] call SX_fnc_landPos };
            case "road": {
                if !(_name in NF_liveRoads) then {
                    NF_liveRoads set [_name, (_tp nearRoads 1600) select { _x distance2D _tp > 350 }];
                };
                private _r = NF_liveRoads get _name;
                if (_r isEqualTo []) then { [] } else { private _q = getPosATL (selectRandom _r); [_q select 0, _q select 1, 0] }
            };
            default { [_tp3 getPos [600 + random 600, random 360], 400, 8, 0.3] call SX_fnc_landPos };
        };
        if (_p isNotEqualTo [] && {!surfaceIsWater _p} && {_pls findIf { _x distance2D _p < 600 } < 0} && {NF_incs findIf { (_x get "pos") distance2D _p < 1200 } < 0}) exitWith { _res = [_name, _p] };
    } forEach (_towns select [0, 10]);
    _res
};
NF_fnc_incStart = {
    private _types = (keys NF_incTypes) select { private _t = _x; _t != "trace" && {NF_incs findIf { (_x get "type") == _t } < 0} && {_t != (missionNamespace getVariable ["NF_incLast", ""])} };
    private _type = _types selectRandomWeighted (_types apply { (NF_incTypes get _x) select 0 });
    if (isNil "_type") exitWith {};
    (NF_incTypes get _type) params ["", "_where", "_news"];
    private _at = [_where] call NF_fnc_incSpot;
    if (_at isEqualTo []) exitWith {};
    NF_incLast = _type;
    NF_incSeq = NF_incSeq + 1;
    (NF_live_cfg get "incLife") params ["_a", "_b"];
    private _text = format [_news, [_at select 1] call SX_fnc_placeText];
    NF_incs pushBack createHashMapFromArray [["id", format ["inc_%1", NF_incSeq]], ["type", _type], ["town", _at select 0], ["pos", _at select 1], ["until", time + _a + random (_b - _a)], ["state", "open"], ["on", false], ["aired", false], ["objs", []], ["grps", []], ["text", _text]];
};
// [точка, город, новость, вид] → следы события, которое прошло без свидетелей
NF_fnc_incTrace = {
    params ["_p", "_town", "_text", "_kind"];
    [_kind, _text, _p] call NF_fnc_liveAdd;
    if (count _p < 2 || {surfaceIsWater _p} || {({ (_x get "type") == "trace" } count NF_incs) >= 4}) exitWith {};
    NF_incSeq = NF_incSeq + 1;
    NF_incs pushBack createHashMapFromArray [["id", format ["inc_%1", NF_incSeq]], ["type", "trace"], ["town", _town], ["pos", [_p select 0, _p select 1, 0]], ["until", time + 1800], ["state", "open"], ["on", false], ["aired", true], ["objs", []], ["grps", []], ["text", _text]];
};
NF_fnc_incCiv = {                    // [точка, лежит] → житель на месте
    params ["_p", ["_down", false]];
    private _g = createGroup [civilian, true];
    if (canSuspend) then { sleep 0.01 };
    private _u = [_g, [[random 1 < 0.5, floor random 1000] call NF_fnc_civBody, _p, [], 2, "NONE"]] call NF_fnc_utilCreateMan;
    if (isNull _u) exitWith { deleteGroup _g; objNull };
    [[_u], "joinSilent", _g] call NF_fnc_netCall;
    [_u, "setBehaviour", "CARELESS"] call NF_fnc_netCall;
    [_u, "disableAI", "PATH"] call NF_fnc_netCall;
    if (_down) then { [_u, "setDamage", 0.5] call NF_fnc_netCall; [_u, "AinjPpneMstpSnonWnonDnon"] remoteExec ["switchMove", 0] };
    _u
};
NF_fnc_incShow = {
    params ["_i"];
    private _p = _i get "pos";
    private _objs = _i get "objs"; private _grps = _i get "grps";
    private _open = (_i get "state") == "open";
    private _act = objNull;
    switch (_i get "type") do {
        case "crash": {
            _objs append [["Land_Wreck_Car2_F", _p, 1, 0] call NF_fnc_incProp, ["MetalBarrel_burning_F", _p, 4, 120] call NF_fnc_incProp];
            if (_open) then { { private _u = [_p getPos [4 + _x, 70 * _x], true] call NF_fnc_incCiv; _objs pushBack _u; if (isNull _act) then { _act = _u } } forEach [0, 2]; _objs pushBack ([_p getPos [7, 250]] call NF_fnc_incCiv) };
        };
        case "trucks": {
            private _cls = [["C_IDAP_Truck_02_transport_F", "C_Truck_02_transport_F", "C_Van_01_transport_F"]] call NF_fnc_firstClass;
            { sleep 0.01; private _v = createVehicle [_cls, _p getPos [12 * _x, 40], [], 2, "NONE"]; if (_open && {_x == 0}) then { [_v, "setHitPointDamage", ["hitEngine", 0.7]] call NF_fnc_netCall; _act = _v }; _objs pushBack _v } forEach [0, 1];
            _objs append [[_p getPos [5, 130]] call NF_fnc_incCiv, [_p getPos [6, 160]] call NF_fnc_incCiv];
        };
        case "refugee": {
            private _g = createGroup [civilian, true];
            for "_n" from 1 to 6 do { sleep 0.01; private _u = [_g, [[random 1 < 0.5, floor random 1000] call NF_fnc_civBody, _p, [], 6, "FORM"]] call NF_fnc_utilCreateMan; if (!isNull _u) then { [[_u], "joinSilent", _g] call NF_fnc_netCall; [_u, "forceWalk", true] call NF_fnc_netCall } };
            _grps pushBack _g;
            private _l = (NF_towns select { ((_x select 1) call NF_fnc_ownerAt) == "WEST" }) apply { [(_x select 1) distance2D _p, _x select 1] };
            _l sort true;
            if (_l isNotEqualTo []) then {
                [_g, "setBehaviour", "CARELESS"] call NF_fnc_netCall;
                [_g, "setSpeedMode", "LIMITED"] call NF_fnc_netCall;
                [leader _g, "doMove", [((_l select 0) select 1) select 0, ((_l select 0) select 1) select 1, 0]] call NF_fnc_netCall;
            };
            if (_open) then { _act = leader _g };
        };
        case "heli": {
            _objs pushBack (["Land_Wreck_Heli_Attack_01_F", _p, 0, 0] call NF_fnc_incProp);
            _objs pushBack (["MetalBarrel_burning_F", _p, 8, 200] call NF_fnc_incProp);
            if (_open) then {
                private _g = createGroup [SX_sideW, true];
                private _pCls = [["B_Helipilot_F", "B_Soldier_F"]] call NF_fnc_firstClass;
                private _u = [_g, [_pCls, _p getPos [9, 40], [], 2, "NONE"]] call NF_fnc_utilCreateMan;
                if (!isNull _u) then {
                    [[_u], "joinSilent", _g] call NF_fnc_netCall;
                    [_u, "setDamage", 0.5] call NF_fnc_netCall;
                    [_u, "disableAI", "PATH"] call NF_fnc_netCall;
                    [_u, "setCaptive", true] call NF_fnc_netCall;
                    _u setVariable ["NF_npcRole", "pilot", true];
                    _u setVariable ["NF_rpName", "Лётчик коалиции", true];
                    _grps pushBack _g;
                    _objs pushBack _u;
                    _act = _u;
                } else {
                    deleteGroup _g;
                };
            };
        };
        case "bandits": {
            if (_open) then {
                private _g = [["rifle", "mg", "rifle"], _p] call NF_fnc_cellGroup;
                if (!isNull _g) then { _grps pushBack _g; [[_g, _p, 60], "taskPatrol"] call NF_fnc_utilTaskCall; _g enableDynamicSimulation true };
            };
            { _objs pushBack ([_p getPos [18 + _x, 90 * _x]] call NF_fnc_incCiv) } forEach [1, 2];
        };
        case "trace": {
            _objs append [["Land_Wreck_Offroad_F", _p, 3, 20] call NF_fnc_incProp, ["MetalBarrel_burning_F", _p, 6, 140] call NF_fnc_incProp, ["Land_Bodybag_01_black_F", _p, 5, 220] call NF_fnc_incProp, ["Land_Bodybag_01_black_F", _p, 6, 235] call NF_fnc_incProp];
            if (_open) then { _act = _objs select 2 };
        };
        case "cache": {
            private _o = createVehicle ["Box_IND_Wps_F", _p, [], 0, "CAN_COLLIDE"];
            _objs pushBack _o;
            if (_open) then { _act = _o };
        };
        case "desert": {
            if (_open) then {
                private _g = createGroup [SX_sideE, true];
                private _eCls = if (!isNil "NF_amb_cls" && {"RU" in NF_amb_cls}) then { (NF_amb_cls get "RU") get "rifle" } else { [["O_Soldier_F"]] call NF_fnc_firstClass };
                private _u = [_g, [_eCls, _p, [], 2, "NONE"]] call NF_fnc_utilCreateMan;
                if (!isNull _u) then {
                    [[_u], "joinSilent", _g] call NF_fnc_netCall;
                    [_u, "removeAllWeapons", []] call NF_fnc_netCall; [_u, "setCaptive", true] call NF_fnc_netCall; [_u, "disableAI", "PATH"] call NF_fnc_netCall;
                    _u setVariable ["NF_npcRole", "prisoner", true];
                    _u setVariable ["NF_mood", 0.3, true];
                    _grps pushBack _g;
                    _act = _u;
                } else {
                    deleteGroup _g;
                };
            };
        };
        case "protest": { for "_n" from 1 to 8 do { _objs pushBack ([_p getPos [2 + random 8, random 360]] call NF_fnc_incCiv) } };
        case "fire": {
            { _objs pushBack (["MetalBarrel_burning_F", _p, 2 * _x, 100 * _x] call NF_fnc_incProp) } forEach ([[], [0, 1, 2]] select _open);
            { _objs pushBack ([_p getPos [7, 110 * _x]] call NF_fnc_incCiv) } forEach [1, 2];
            if (_open) then { _act = _objs select 0 };
        };
    };
    if (!isNull _act && {_open}) then { [_i get "id", _act, (NF_incTypes get (_i get "type")) select 4] call NF_fnc_incAction };
    _i set ["on", true];
    _i set ["n", { !isNull _x } count _grps];
    if (!(_i getOrDefault ["aired", false]) && {_open}) then {
        _i set ["aired", true];
        private _txt = _i get "text";
        if (_txt != "") then {
            ["inc", _txt, _p] call NF_fnc_liveAdd;
            if (!isNil "NF_fnc_rpEvent") then { [_i get "town", _txt] call NF_fnc_rpEvent };
            if (!isNil "SX_fnc_event") then {
                [_i get "type", _p, _txt, [["objs", _objs select { !isNull _x }], ["witnesses", { !isNull _x && {_x isKindOf "CAManBase"} } count _objs], ["scale", 1], ["open", true]]] call SX_fnc_event;
            };
        };
    };
};
NF_fnc_incHide = {
    params ["_i"];
    [_i get "id", _i get "objs"] call NF_fnc_incActionClear;
    {
        private _g = _x;
        if (!isNull _g) then {
            { if !([_x] call NF_fnc_isPlayerGroup) then { deleteVehicle _x; if (canSuspend) then { sleep 0.01 } } } forEach units _g;
            if (units _g isEqualTo []) then { deleteGroup _g };
        };
    } forEach (_i get "grps");
    {
        if (!isNull _x && {!([_x] call NF_fnc_isPlayerGroup)} && {(crew _x) findIf {isPlayer _x} < 0}) then {
            private _ug = group _x;
            deleteVehicle _x;
            if (!isNull _ug && {units _ug isEqualTo []}) then { deleteGroup _ug };
            if (canSuspend) then { sleep 0.01 };
        };
    } forEach (_i get "objs");
    _i set ["objs", []]; _i set ["grps", []]; _i set ["on", false];
};
NF_fnc_incDone = {                   // [запись, репутация, настроение города, новость]
    params ["_i", "_rep", "_mood", "_news"];
    if ((_i get "state") != "open") exitWith {};
    _i set ["state", "done"];
    _i set ["until", (_i get "until") min (time + 600)];
    private _t = _i get "town";
    if (!isNil "NF_civ_moodAdj") then { NF_civ_moodAdj set [_t, ((NF_civ_moodAdj getOrDefault [_t, 0]) + _mood) min 1] };
    [_rep, _news] call NF_fnc_repAdd;
    private _text = format ["%1, %2.", _news, [_i get "pos"] call SX_fnc_placeText];
    ["inc", _text, _i get "pos"] call NF_fnc_liveAdd;
    if (!isNil "NF_fnc_rpEvent") then { [_t, _text] call NF_fnc_rpEvent };
    if (!isNil "SX_fnc_event") then {
        [_i get "type", _i get "pos", _text, [["objs", (_i get "objs") select { !isNull _x }], ["scale", 1], ["open", false]]] call SX_fnc_event;
    };
};
NF_fnc_liveAct = {
    params ["_pl", "_key", "_cmd", "_obj"];
    if (!isServer) exitWith {};
    private _n = NF_incs findIf { (_x get "id") == _key };
    if (_n < 0) exitWith { [_key, [_obj]] call NF_fnc_incActionClear };
    private _i = NF_incs select _n;
    [_key, _i get "objs"] call NF_fnc_incActionClear;
    switch (_i get "type") do {
        case "crash": {
            { if (!isNull _x && {_x isKindOf "CAManBase"} && {alive _x}) then { [_x, "setDamage", 0] call NF_fnc_netCall; [_x, ""] remoteExec ["switchMove", 0] } } forEach (_i get "objs");
            [_i, 1, 0.06, "Пострадавшим в аварии помогли военные медики коалиции"] call NF_fnc_incDone;
        };
        case "trucks": { [_obj, "setDamage", 0] call NF_fnc_netCall; [_i, 1, 0.06, "Гуманитарный конвой снова на ходу"] call NF_fnc_incDone };
        case "refugee": { [_i, 1, 0.05, "Беженцам показали безопасную дорогу"] call NF_fnc_incDone };
        case "heli": { [_obj, "setDamage", 0] call NF_fnc_netCall; [_obj, "enableAI", "PATH"] call NF_fnc_netCall; [_i, 2, 0, "Лётчик с вынужденной посадки спасён"] call NF_fnc_incDone };
        case "cache": { ["WEST", "man", 60, "тайник"] call NF_fnc_poolAdd; [_i, 1, 0.02, "Тайник с оружием вскрыт"] call NF_fnc_incDone };
        case "desert": { ["WEST", "man", 40, "разведданные"] call NF_fnc_poolAdd; [_i, 1, 0, "Дезертир передан военной полиции"] call NF_fnc_incDone };
        case "trace": { [_i, 1, 0.01, "Место осмотрено, имена погибших переданы Красному Кресту"] call NF_fnc_incDone };
        case "fire": { { if (!isNull _x && {!(_x isKindOf "CAManBase")}) then { deleteVehicle _x } } forEach (_i get "objs"); [_i, 1, 0.06, "Пожар потушен"] call NF_fnc_incDone };
    };
};
NF_fnc_incTick = {
    private _pl = (call NF_fnc_utilPlayers) select { alive _x };
    {
        private _i = _x;
        private _p = _i get "pos";
        if ((_i get "type") == "refugee" && {_i get "on"}) then { private _g = (_i get "grps") param [0, grpNull]; if (!isNull _g && {alive leader _g}) then { _p = getPosATL leader _g; _i set ["pos", _p] } };
        private _near = _pl findIf { _x distance2D _p < (NF_live_cfg get "incOn") } >= 0;
        private _far = _pl findIf { _x distance2D _p < (NF_live_cfg get "incOff") } < 0;
        if (!(_i get "on") && _near) then { [_i] call NF_fnc_incShow };
        if (_i get "on") then {
            if ((_i get "type") == "bandits" && {(_i get "state") == "open"} && {(_i get "grps") isNotEqualTo []} && {({ alive _x } count units ((_i get "grps") param [0, grpNull])) == 0}) then { [_i, 2, 0.1, "Мародёры в посёлке обезврежены"] call NF_fnc_incDone };
            if (_far) then { [_i] call NF_fnc_incHide };
        };
    } forEach NF_incs;
    NF_incs = NF_incs select {
        if (time > (_x get "until") && {private _p = _x get "pos"; _pl findIf { _x distance2D _p < 900 } < 0}) then { [_x] call NF_fnc_incHide; false } else { true }
    };
};

// ================= сохранение =================
NF_fnc_liveSave = {
    [NF_liveSeq, (NF_liveEvents select [(count NF_liveEvents - 15) max 0]) apply { [_x select 0, time - (_x select 1), _x select 2, _x select 3, _x select 4, +(_x select 5)] },
        NF_incSeq, NF_incs apply { [_x get "id", _x get "type", _x get "town", +(_x get "pos"), ((_x get "until") - time) max 60, _x get "state", _x get "text"] }, NF_liveRead toArray false]
};
NF_fnc_liveRestore = {
    if (_this isEqualTo []) exitWith {};
    params ["_seq", "_ev", "_is", "_incs", "_read"];
    NF_liveSeq = _seq;
    NF_liveEvents = _ev apply { [_x select 0, time - (_x select 1), _x select 2, _x select 3, _x select 4, _x select 5] };
    NF_incSeq = _is;
    { [_x] call NF_fnc_incHide } forEach NF_incs;
    NF_incs = (_incs select { (_x select 1) in NF_incTypes }) apply { createHashMapFromArray [["id", _x select 0], ["type", _x select 1], ["town", _x select 2], ["pos", _x select 3], ["until", time + (_x select 4)], ["state", _x select 5], ["on", false], ["aired", (_x select 5) != "open"], ["objs", []], ["grps", []], ["text", _x select 6]] };
    NF_liveRead = createHashMapFromArray _read;
};

// ================= ход =================
NF_fnc_liveTick = {
    call NF_fnc_liveWar;
    call NF_fnc_incTick;
    if (time > (NF_liveT get "bulletin")) then { (NF_live_cfg get "bulletin") params ["_a", "_b"]; NF_liveT set ["bulletin", time + _a + random (_b - _a)]; call NF_fnc_liveBulletin };
    if (time > (NF_liveT get "minor")) then { (NF_live_cfg get "minor") params ["_a", "_b"]; NF_liveT set ["minor", time + _a + random (_b - _a)]; call NF_fnc_liveMinor };
    if (time > (NF_liveT get "dip")) then { (NF_live_cfg get "dip") params ["_a", "_b"]; NF_liveT set ["dip", time + _a + random (_b - _a)]; call NF_fnc_liveDip };
    if (time > (NF_liveT get "inc")) then {
        (NF_live_cfg get "inc") params ["_a", "_b"];
        NF_liveT set ["inc", time + _a + random (_b - _a)];
        private _max = [NF_live_cfg get "incMax", 2] select (missionNamespace getVariable ["NF_perfLow", false]);
        if (({ (_x get "state") == "open" && {(_x get "type") != "trace"} } count NF_incs) < _max) then { call NF_fnc_incStart };
    };
};
NF_liveT = createHashMapFromArray [["bulletin", 60], ["minor", 90], ["dip", 300], ["inc", 150]];
[] spawn {
    waitUntil { sleep 2; time > 5 };
    { NF_liveT set [_x, time + _y] } forEach +NF_liveT;
    while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
        sleep 10;
        call NF_fnc_liveTick;
    };
};
["LIVE", format ["эфир готов: станций %1, видов происшествий %2", count NF_liveStations, count NF_incTypes]] call NF_fnc_log;
