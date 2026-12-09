// «Южный крест · Фронт» — разговоры с гражданскими и союзниками (игровая часть). Грузится на сервере и на клиенте.
// Контракт — docs/SOUTHERN_CROSS_FRONT.md; собеседник-нейросеть с памятью — Arma3_MCP\tools\napf_talk.py.
//
// Игра → Python (строки RPT, пишет сервер):
//   NAPF|TALK|{json}                              — запрос целиком, если он короткий;
//   NAPF|TALK|P|<npcId>|<seq>|<k>/<n>|<кусок>     — тот же JSON по частям (движок режет строку журнала около 1022 байт);
//   NAPF|TALK|<русский текст>                     — обычный журнал модуля (Python его пропускает).
// Python → игра (мост, сервер, unscheduled):
//   [npcId, seq, "реплика", [["действие", аргумент], ...]] call NF_fnc_talkReply     (форма без seq тоже принимается)
//   NF_talkAlive = time                           — раз в 20 с: «служба жива».
// Текст реплик нигде не компилируется: это только данные для окна и чата.
//
// Чужим модулям: на NPC можно заранее поставить NF_npcRole ("ops", "pilot", "prisoner"…), NF_npcId, NF_mood (−1..1), NF_home (позиция дома).
// Пока NPC занят разговором или идёт проводником, на нём стоит NF_talkBusy = true (public) — свои приказы ему лучше не давать.

NF_talk_cfg = createHashMapFromArray [
    ["playerSide",   "WEST"],            // сторона игрока (со своими военными говорить можно, с чужими — только с пленными)
    ["dist",         25],                // м: с какого расстояния доступен разговор
    ["distClose",    32],                // м: игрок дальше — окно разговора закрывается
    ["distHand",     8],                 // м: вещь из рук в руки — не дальше
    ["distCar",      8],                 // м: машина, с пассажиром которой говорим
    ["allMax",       7],                 // бойцов отвечают на обращение ко всем
    ["allWords",     ["бойцы", "группа", "отделение", "парни", "ребята", "команда", "всем", "внимание"]],
    ["maxText",      300],               // знаков в реплике игрока
    ["maxReply",     400],               // знаков в ответе NPC
    ["feed",         12],                // реплик в ленте окна
    ["waitClient",   40],                // с: ответа нет — «(молчит и пожимает плечами)»
    ["waitFirst",    12],                // с: ответа нет и служба молчит — запасной режим без нейросети
    ["replyTimeout", 100],               // с: предел ожидания отдельной реплики при работающей службе
    ["aliveMax",     60],                // с: NF_talkAlive старше — служба Python считается выключенной
    ["chunk",        240],               // знаков JSON в одной строке RPT (240 знаков ≤ 960 байт даже для 4-байтных символов)
    ["armyRadius",   8000],              // м: о группах армий и вооружённых отрядах NPC может знать с такого расстояния
    ["knowRadius",   2500],              // м: блокпосты и патрули, о которых знает NPC
    ["knowMax",      8],                 // сколько постов/патрулей попадает в факты
    ["battleRadius", 600],               // м: «рядом был бой» — убитые в этом радиусе
    ["carRadius",    200],               // м: брошенные машины
    ["markLife",     1200],              // с: метки «со слов местного» живут на карте
    ["markError",    100],               // м: неточность таких меток
    ["alarmDelay",   [60, 120]],         // с: через сколько NPC донесёт (от и до)
    ["alarmCool",    600],               // с: один NPC доносит не чаще
    ["healCool",     300],               // с: один NPC лечит не чаще
    ["healRadius",   20],                // м: лечит бойцов группы игрока не дальше
    ["giveMax",      2],                 // вещей от одного NPC
    ["followMax",    1800],               // с: предел «идёт проводником»
    ["squadMax",     7],                 // группа игрока после вступления NPC — не больше стольких человек
    ["holdMax",      180],               // с: NPC стоит без новых реплик не дольше (страховка, если окно не сообщило о закрытии)
    ["quick",        ["Кто ты?", "Где солдаты?", "Как пройти к Леоноре?", "Нужна помощь"]],
    // вещи, которые NPC может отдать: ключ → классы (берётся первый существующий в CfgWeapons)
    ["items", createHashMapFromArray [
        ["medkit", ["FirstAidKit"]],
        ["water",  ["ACE_WaterBottle", "ACE_Canteen"]],
        ["food",   ["ACE_MRE_BeefStew", "ACE_MRE_LambCurry"]],
        ["map",    ["ItemMap"]]
    ]],
    ["medJobs",  ["врач", "медсестра", "фельдшер"]],  // гражданские занятия, с которыми NPC умеет лечить
    ["namesM",   ["Jack", "Liam", "Noah", "Oliver", "Ethan", "Lucas", "Mason", "Cooper", "Lachlan", "Callum", "Connor", "Ryan",
                  "Nathan", "Luke", "Ben", "Sam", "Josh", "Matt", "Dan", "Shane", "Craig", "Darren", "Bruce", "Wayne"]],
    ["namesF",   ["Charlotte", "Olivia", "Amelia", "Mia", "Ava", "Grace", "Chloe", "Emily", "Sophie", "Ruby", "Hannah", "Sarah"]],
    ["surnames", ["Smith", "Jones", "Williams", "Brown", "Wilson", "Taylor", "Johnson", "White", "Martin", "Anderson", "Thompson", "Nguyen",
                  "Thomas", "Walker", "Harris", "Lee", "Ryan", "Robinson", "Kelly", "King", "Wright", "Evans", "Green", "Murray"]],
    ["jobsM",    ["фермер", "водитель автопоезда", "учитель", "врач", "горняк", "пенсионер", "механик", "лавочник", "скотовод", "плотник",
                  "почтальон", "бурильщик", "дорожный рабочий", "железнодорожник", "электрик", "ветеринар"]],
    ["jobsF",    ["учительница", "врач", "медсестра", "хозяйка лавки", "фермерша", "пенсионерка", "почтальон", "библиотекарь", "фельдшер",
                  "диспетчер", "аптекарь", "хозяйка мотеля"]],
    ["ranks", createHashMapFromArray [["PRIVATE", "рядовой"], ["CORPORAL", "капрал"], ["SERGEANT", "сержант"], ["LIEUTENANT", "лейтенант"],
                                      ["CAPTAIN", "капитан"], ["MAJOR", "майор"], ["COLONEL", "полковник"]]]
];

// =====================================================================================================================
// Общие функции (сервер и клиент)
// =====================================================================================================================

// строка → содержимое строки JSON без внешних кавычек: \" и \\, управляющие символы и разделители строк — в пробел
NF_fnc_jsonEsc = {
    private _out = [];
    {
        if (_x == 34 || {_x == 92}) then {
            _out pushBack 92;
            _out pushBack _x;
        } else {
            if (_x < 32 || {_x == 127} || {_x == 133} || {_x == 8232} || {_x == 8233}) then { _out pushBack 32 } else { _out pushBack _x };
        };
    } forEach (toArray _this);
    toString _out
};

// значение → JSON: строка, число, bool, массив, hashmap (ключи — строки); прочее — строкой. Только двойные кавычки.
NF_fnc_json = {
    private _v = _this;
    if (isNil "_v") exitWith { "null" };
    if (_v isEqualType "") exitWith { '"' + (_v call NF_fnc_jsonEsc) + '"' };
    if (_v isEqualType 0) exitWith { if (finite _v) then { str _v } else { "0" } };
    if (_v isEqualType true) exitWith { ["false", "true"] select _v };
    if (_v isEqualType []) exitWith {
        "[" + ((_v apply { if (isNil "_x") then { "null" } else { _x call NF_fnc_json } }) joinString ",") + "]"
    };
    if (_v isEqualType createHashMap) exitWith {
        private _parts = [];
        {
            private _k = if (_x isEqualType "") then { _x } else { str _x };
            _parts pushBack ((_k call NF_fnc_json) + ":" + (if (isNil "_y") then { "null" } else { _y call NF_fnc_json }));
        } forEach _v;
        "{" + (_parts joinString ",") + "}"
    };
    (str _v) call NF_fnc_json
};

// [[ключ, значение], ...] → объект JSON с заданным порядком полей
NF_fnc_jsonPairs = {
    "{" + ((_this apply { ((_x select 0) call NF_fnc_json) + ":" + ((_x select 1) call NF_fnc_json) }) joinString ",") + "}"
};

// [текст, предел] → текст без управляющих символов, не длиннее предела (по знакам, а не по байтам)
NF_fnc_talkClean = {
    params [["_s", "", [""]], ["_max", 400, [0]]];
    private _a = (toArray _s) apply { if (_x < 32 || {_x == 127} || {_x == 133} || {_x == 8232} || {_x == 8233}) then { 32 } else { _x } };
    (toString (_a select [0, _max])) trim [" ", 0]
};

// текст → безопасный для структурированного текста окна (& < >)
NF_fnc_talkXml = {
    private _o = [];
    {
        switch (_x) do {
            case 38: { _o append [38, 97, 109, 112, 59] };
            case 60: { _o append [38, 108, 116, 59] };
            case 62: { _o append [38, 103, 116, 59] };
            default { _o pushBack _x };
        };
    } forEach (toArray _this);
    toString _o
};

// текст → строчные буквы (латиница и кириллица) — для поиска ключевых слов в запасном режиме
NF_fnc_talkLower = {
    toString ((toArray _this) apply {
        if ((_x >= 65 && {_x <= 90}) || {_x >= 1040 && {_x <= 1071}}) then { _x + 32 } else { if (_x == 1025) then { 1105 } else { _x } }
    })
};

// юнит → "CIV" | "WEST" | "EAST" | "GUER" по группе (пленный остаётся "EAST"; у агента без группы — по самому юниту)
NF_fnc_talkSide = {
    private _u = _this;
    private _g = group _u;
    if (isNull _g) exitWith { (side _u) call NF_fnc_sideStr };
    (side _g) call NF_fnc_sideStr
};

// текст → слова: каждое — массив кодов строчных букв (строковые команды SQF считают байты и рвут кириллицу; ё = е)
NF_fnc_talkWords = {
    private _out = [];
    private _cur = [];
    {
        private _c = if (_x == 1105) then { 1077 } else { _x };
        if ((_c >= 97 && {_c <= 122}) || {_c >= 48 && {_c <= 57}} || {_c >= 1072 && {_c <= 1103}} || {_c >= 192 && {_c <= 591}}) then {
            _cur pushBack _c;
        } else {
            if (_cur isNotEqualTo []) then { _out pushBack _cur; _cur = [] };
        };
    } forEach ((toArray (_this call NF_fnc_talkLower)) + [32]);
    _out
};
// текст → обращение ко всем бойцам? («Бойцы, слушай», «Всем внимание»): решает первое слово
NF_fnc_talkToAll = {
    private _w = _this call NF_fnc_talkWords;
    _w isNotEqualTo [] && {(toString (_w select 0)) in (NF_talk_cfg get "allWords")}
};
// [люди, текст] → названный по имени, фамилии или специальности, иначе objNull. Падежи: «Раду», «Уилсону»
NF_fnc_talkNamed = {
    params ["_people", "_text"];
    private _words = _text call NF_fnc_talkWords;
    private _res = objNull;
    {
        private _m = _x;
        private _names = ((_m getVariable ["NF_npcName", name _m]) call NF_fnc_talkWords) select { count _x > 2 };
        private _hit = _names findIf {
            private _n = _x;
            // конечная гласная, «й» и «ь» меняются по падежам
            private _stem = if (count _n > 3 && {(_n select (count _n - 1)) in [1072, 1077, 1080, 1081, 1086, 1100, 1103]}) then { _n select [0, count _n - 1] } else { _n };
            private _len = count _stem;
            private _tail = [2, 1] select (_len < 4);
            (_words findIf { count _x >= _len && {count _x <= _len + _tail} && {(_x select [0, _len]) isEqualTo _stem} }) >= 0
        };
        if (_hit >= 0) exitWith { _res = _m };
    } forEach _people;
    if (!isNull _res) exitWith { _res };
    // специальность — только среди бойцов группы игрока
    private _list = _words apply { toString _x };
    private _type = "";
    {
        _x params ["_roots", "_test"];
        if ((_list findIf { private _w = _x; (_roots findIf { (_w find _x) == 0 }) >= 0 }) >= 0) then {
            private _i = _people findIf { _type = toLower typeOf _x; [_x] call NF_fnc_isPlayerGroup && {_x call _test} };
            if (_i >= 0) then { _res = _people select _i };
        };
        if (!isNull _res) exitWith {};
    } forEach [
        [["медик", "санитар", "доктор"], { _this getUnitTrait "Medic" }],
        [["сапер", "инженер"], { _this getUnitTrait "Engineer" }],
        [["снайпер", "марксман"], { (_type find "soldier_m_") >= 0 || {(_type find "sniper") >= 0} || {(_type find "marksman") >= 0} }],
        [["пулеметчик"], { (_type find "_ar_") >= 0 || {(_type find "lmg") >= 0} || {(_type find "_mg") >= 0} }],
        [["гранатометчик"], { (_type find "_lat") >= 0 || {(_type find "_at_") >= 0} }]
    ];
    _res
};

// юнит → он пленный или сдаётся
NF_fnc_talkIsCaptive = {
    private _u = _this;
    captive _u || {_u getVariable ["ace_captives_isHandcuffed", false]} || {_u getVariable ["ace_captives_isSurrendering", false]}
};

// [NPC, игрок] → с ним можно говорить: живой человек на ногах, не в машине; гражданский, свой военный или пленный
NF_fnc_talkEligible = {
    params [["_u", objNull, [objNull]], ["_pl", objNull, [objNull]]];
    if (isNull _u || {isNull _pl} || {_u isEqualTo _pl}) exitWith { false };
    if (!(_u isKindOf "CAManBase") || {!alive _u} || {isPlayer _u}) exitWith { false };
    private _ob = _u getVariable ["NF_ob", ""];      // по приказу игрока лежит или сидит в машине — говорить можно
    private _own = (group _u) isEqualTo (group _pl); // бойцу своей группы слышно лёжа и из машины
    if (!_own && {!isNull objectParent _u} && {!(_ob in ["getin", "follow"])}) exitWith { false };
    if ((lifeState _u) == "INCAPACITATED" || {_u getVariable ["ACE_isUnconscious", false]}) exitWith { false };
    if (!_own && {(stance _u) == "PRONE"} && {!(_ob in ["lie", "hide"])}) exitWith { false };
    private _s = _u call NF_fnc_talkSide;
    if (_s == "CIV" || {_s == ((group _pl) call NF_fnc_sideStr)}) exitWith { true };
    _u call NF_fnc_talkIsCaptive
};

// =====================================================================================================================
// Сервер: слова для мест и расстояний
// =====================================================================================================================

// азимут → «к северу»
NF_fnc_talkDirWord = {
    ["к северу", "к северо-востоку", "к востоку", "к юго-востоку", "к югу", "к юго-западу", "к западу", "к северо-западу"]
        select ((round (_this / 45)) mod 8)
};

// метры → «метров 400» / «километрах в трёх»
NF_fnc_talkDistWord = {
    private _d = _this;
    if (_d < 75) exitWith { "метров 50" };
    if (_d < 250) exitWith { format ["метров %1", (round (_d / 50)) * 50] };
    if (_d < 950) exitWith { format ["метров %1", (round (_d / 100)) * 100] };
    private _km = (round (_d / 500)) / 2;
    if (_km <= 1) exitWith { "в километре" };
    if (_km == 1.5) exitWith { "километрах в полутора" };
    if (_km < 5) exitWith {
        format ["километрах в %1", ["двух", "двух с половиной", "трёх", "трёх с половиной", "четырёх", "четырёх с половиной"] select ((_km - 2) * 2)]
    };
    format ["километрах в %1", round _km]
};

// [откуда, куда] → «метров 400 к северу»
NF_fnc_talkWhere = {
    params ["_from", "_to"];
    format ["%1 %2", (_from distance2D _to) call NF_fnc_talkDistWord, (_from getDir _to) call NF_fnc_talkDirWord]
};

// [откуда, азимут, имя своего города] → город, лежащий в той стороне (ориентир «в сторону Леоноры»), или ""
NF_fnc_talkToward = {
    params ["_from", "_dir", "_hereName"];
    private _best = "";
    private _bestScore = 1e9;
    {
        _x params ["_n", "_p"];
        private _d = _from distance2D _p;
        if (_n != _hereName && {_d > 600} && {_d < 14000}) then {
            private _diff = abs ((((_from getDir _p) - _dir + 540) mod 360) - 180);
            if (_diff < 40) then {
                private _score = _diff * 60 + _d;
                if (_score < _bestScore) then { _bestScore = _score; _best = _n };
            };
        };
    } forEach NF_towns;
    _best
};

// [место разговора, место объекта, [имя, расстояние, позиция] ближайшего города] → «на выезде в сторону Леоноры, метров 400 к северу»
NF_fnc_talkSpot = {
    params ["_from", "_to", "_here"];
    _here params ["_hn", "_hd"];
    private _where = [_from, _to] call NF_fnc_talkWhere;
    (_to call NF_fnc_nearestTown) params ["_tn", "_td"];
    if (_tn != _hn && {_td < 500}) exitWith { format ["у %1, %2", _tn, _where] };
    private _toward = [_from, _from getDir _to, _hn] call NF_fnc_talkToward;
    if (_toward == "") exitWith { _where };
    if (_hd < 900 && {(_from distance2D _to) < 1200} && {isOnRoad _to}) exitWith { format ["на выезде в сторону %1, %2", _toward, _where] };
    format ["в сторону %1, %2", _toward, _where]
};

// тип из NF_fnc_ambNear → слово
NF_fnc_talkTypeWord = {
    private _raw = _this;
    private _t = toLower _raw;
    private _has = { (_this findIf { (_t find _x) >= 0 }) >= 0 };
    if (["check", "block", "road", "cp"] call _has) exitWith { "блокпост" };
    if (["patrol"] call _has) exitWith { "патруль" };
    if (["armor", "armour", "tank", "apc", "ifv"] call _has) exitWith { "бронетехника" };
    if (["post", "watch", "guard", "sentry", "dozor"] call _has) exitWith { "дозор" };
    if (["veh", "car", "truck"] call _has) exitWith { "военная машина" };
    if (["camp", "base"] call _has) exitWith { "лагерь" };
    if (((toArray _raw) findIf { _x > 1000 }) >= 0) exitWith { _raw };      // тип уже по-русски
    "пост"
};

// строка → только латиница, цифры и «_» (для id NPC)
NF_fnc_talkIdPart = {
    private _a = (toArray _this) apply {
        if ((_x >= 48 && {_x <= 57}) || {_x >= 65 && {_x <= 90}} || {_x >= 97 && {_x <= 122}}) then { _x } else { 95 }
    };
    toString (_a select [0, 48])
};

// [строка, соль] → целое 0..99990, одно и то же для одной строки (личность гражданского зависит только от его id)
NF_fnc_talkHash = {
    params ["_s", ["_salt", 0]];
    private _h = 7 + _salt * 101;
    { _h = (_h * 31 + _x) mod 99991 } forEach (toArray _s);
    for "_i" from 1 to 2 do {
        private _a = _h mod 4093;
        _h = (_a * _a + _h * 3 + _salt) mod 99991;
    };
    _h
};

// =====================================================================================================================
// Сервер: личность NPC (создаётся при первом разговоре и хранится на юните)
// =====================================================================================================================
NF_fnc_talkIdentity = {
    params [["_u", objNull, [objNull]]];
    private _id = _u getVariable ["NF_npcId", ""];
    if (_id != "" && {(_u getVariable ["NF_npcName", ""]) != ""}) exitWith { _id };

    private _cfg = NF_talk_cfg;
    private _pos = getPosATL _u;
    private _side = _u call NF_fnc_talkSide;
    private _town = (_pos call NF_fnc_nearestTown) select 0;
    private _squad = [_u] call NF_fnc_isPlayerGroup;
    private _role = _u getVariable ["NF_npcRole", ""];

    // id: civ_<город>_<номер> / mil_<сторона>_<номер> (бойцы игрока — mil_<сторона>_s_<номер>); заданный заранее — только чистим
    if (_id == "") then {
        private _key = if (_side == "CIV") then { "civ_" + (_town call NF_fnc_talkIdPart) } else { "mil_" + _side + (["", "_s"] select _squad) };
        private _n = (NF_talk_counters getOrDefault [_key, 0]) + 1;
        _id = format ["%1_%2", _key, _n];
        while {_id in NF_talk_npcs} do {
            _n = _n + 1;
            _id = format ["%1_%2", _key, _n];
        };
        NF_talk_counters set [_key, _n];
    } else {
        _id = _id call NF_fnc_talkIdPart;
    };

    if (_role == "") then {
        _role = switch (true) do {
            case (_side == "CIV"): { "civilian" };
            case (_squad): { "squad" };
            case (_side != (_cfg get "playerSide")): { "prisoner" };
            case (_u getUnitTrait "Medic"): { "medic" };
            default { "soldier" };
        };
    };

    private _cls = toLower (typeOf _u);
    private _female = (_u getVariable ["NF_npcSex", ""]) == "f" || {(["woman", "female", "girl"] findIf { (_cls find _x) >= 0 }) >= 0};
    private _name = _u getVariable ["NF_npcName", ""];
    private _job = _u getVariable ["NF_npcJob", ""];
    private _age = 0;
    private _unitName = "";

    if (_side == "CIV") then {
        // гражданский: имя, занятие и возраст — от id (один и тот же id — один и тот же человек в любой игре)
        if (_name == "") then {
            private _firsts = _cfg get (["namesM", "namesF"] select _female);
            private _lasts = _cfg get "surnames";
            private _first = _firsts select (([_id, 1] call NF_fnc_talkHash) mod (count _firsts));
            private _last = _lasts select (([_id, 2] call NF_fnc_talkHash) mod (count _lasts));
            _name = format ["%1 %2", _first, _last];
            _u setName [_name, _first, _last];
        };
        if (_job == "") then {
            private _jobs = _cfg get (["jobsM", "jobsF"] select _female);
            _job = _jobs select (([_id, 3] call NF_fnc_talkHash) mod (count _jobs));
        };
        _age = 22 + (([_id, 4] call NF_fnc_talkHash) mod 43);
        if (_job in ["пенсионер", "пенсионерка"]) then { _age = 64 + (([_id, 4] call NF_fnc_talkHash) mod 15) };
    } else {
        if (_name == "") then { _name = name _u };
        _unitName = getText (configFile >> "CfgFactionClasses" >> (faction _u) >> "displayName");
        private _rank = (_cfg get "ranks") getOrDefault [rank _u, "рядовой"];
        if (_job == "") then {
            _job = switch (_role) do {
                case "ops": { format ["%1, офицер оперативного отдела штаба", _rank] };
                case "pilot": { format ["%1, лётчик", _rank] };
                case "prisoner": { format ["пленный %1 противника (%2)", ["солдат", "офицер"] select ((rankId _u) >= 3), _rank] };
                case "medic": { format ["%1, военный медик", _rank] };
                default { format ["%1, %2", _rank, getText (configOf _u >> "displayName")] };
            };
        };
        _age = 20 + (([_id, 4] call NF_fnc_talkHash) mod 18) + ([0, 8] select ((rankId _u) >= 3));
    };

    _u setVariable ["NF_npcId", _id, true];
    _u setVariable ["NF_npcRole", _role, true];
    _u setVariable ["NF_npcName", _name, true];
    _u setVariable ["NF_npcJob", _job, true];
    _u setVariable ["NF_npcTown", _town, true];
    _u setVariable ["NF_npcSex", ["m", "f"] select _female, true];
    _u setVariable ["NF_npcAge", _age, true];
    _u setVariable ["NF_npcUnit", _unitName, true];
    // отношение к коалиции: гражданским его ставит модуль жителей; нет — нейтральное, у своих военных доброе, у пленного плохое
    if (isNil { _u getVariable "NF_mood" }) then {
        private _defMood = switch (_role) do {
            case "civilian": { 0 };
            case "prisoner": { -0.4 };
            default { [0.4, 0] select (_side == "CIV") };
        };
        _u setVariable ["NF_mood", _defMood, true];
    };
    _u setVariable ["NF_talkHome", _pos];
    NF_talk_npcs set [_id, _u];
    ["TALK", format ["личность: %1 — %2, %3, %4 лет, %5, роль %6", _id, _name, _job, _age, _town, _role]] call NF_fnc_log;
    _id
};

// =====================================================================================================================
// Сервер: что NPC знает (собирается в момент реплики)
// → [факты (строки), памятка для запасного режима (hashmap), посты для меток [[слово, позиция, число], ...]]
// =====================================================================================================================
NF_fnc_talkFacts = {
    params ["_u", "_pl"];
    private _cfg = NF_talk_cfg;
    private _pos = getPosATL _u;
    private _side = _u call NF_fnc_talkSide;
    private _role = _u getVariable ["NF_npcRole", "civilian"];
    private _mine = _cfg get "playerSide";
    private _plPos = if (isNull _pl) then { _pos } else { getPosATL _pl };
    private _facts = [];
    private _fx = createHashMap;
    private _marks = [];
    private _here = _pos call NF_fnc_nearestTown;

    // 1. время суток и погода
    private _h = dayTime;
    private _part = switch (true) do {
        case (_h < 5): { "ночь" };
        case (_h < 8): { "раннее утро" };
        case (_h < 12): { "утро" };
        case (_h < 17): { "день" };
        case (_h < 21): { "вечер" };
        default { "ночь" };
    };
    private _min = floor ((_h - floor _h) * 60);
    private _wx = [];
    if (rain > 0.3) then { _wx pushBack "идёт дождь" };
    if (fog > 0.3) then { _wx pushBack "туман" };
    if (_wx isEqualTo []) then { _wx pushBack (["ясно", "облачно", "пасмурно"] select (round (overcast * 2))) };
    private _wxStr = _wx joinString ", ";
    if (!isNil "SX_wx") then {
        private _curWx = if (SX_wx isEqualType "") then { SX_wx } else { if (SX_wx isEqualType createHashMap) then { SX_wx getOrDefault ["text", SX_wx getOrDefault ["name", ""]] } else { "" } };
        if (_curWx isEqualType "" && {_curWx != ""}) then { _wxStr = _curWx };
    };
    private _wxNextStr = "";
    if (!isNil "SX_wxNext") then {
        private _nxtWx = if (SX_wxNext isEqualType "") then { SX_wxNext } else { if (SX_wxNext isEqualType createHashMap) then { SX_wxNext getOrDefault ["text", SX_wxNext getOrDefault ["name", ""]] } else { "" } };
        if (_nxtWx isEqualType "" && {_nxtWx != ""}) then { _wxNextStr = format [", прогноз — %1", _nxtWx] };
    };
    private _wxFact = format ["Сейчас %1 (%2:%3%4), погода: %5%6.", _part, floor _h, ["", "0"] select (_min < 10), _min, _wxStr, _wxNextStr];
    _facts pushBack _wxFact;
    _fx set ["wx", _wxFact];

    // 2. место и чья это земля
    private _own = if (isNil "NF_fnc_ownerAt") then { "" } else { _pos call NF_fnc_ownerAt };
    private _dead = !isNil "NF_fnc_isDead" && { _pos call NF_fnc_isDead };
    private _ownTxt = switch (true) do {
        case (_dead): { "это ничейная полоса между войсками, здесь идут бои" };
        case (_own == _mine): { "район под контролем коалиции" };
        case (_own == (_mine call NF_fnc_enemyOf)): { "район занят войсками Восточного блока" };
        default { format ["ближайший пункт — %1 (%2)", _here select 0, [_pos, _here select 2] call NF_fnc_talkWhere] };
    };
    private _f = format ["Место разговора: %1; %2.", _pos call NF_fnc_placeName, _ownTxt];
    _facts pushBack _f;
    _fx set ["owner", _f];

    // 3. далеко ли фронт (всегда вычисляется: либо по сетке фронта, либо по рубежу между своими и чужими секторами)
    private _f = "";
    if (_own != "" && {!isNil "NF_fnc_frontDist"}) then {
        private _fd = [_pos, _own] call NF_fnc_frontDist;
        private _fp = [];
        if (!isNil "NF_fnc_frontPoints") then {
            private _pts = ([] call NF_fnc_frontPoints) select { _x isEqualType [] && {count _x >= 2} };
            private _bestD = 1e9;
            {
                private _d = _pos distance2D _x;
                if (_d < _bestD) then { _bestD = _d; _fp = _x };
            } forEach _pts;
        };
        _f = if (_fd < 300) then {
            "Линия фронта проходит прямо здесь."
        } else {
            if (_fp isEqualTo []) then {
                format ["До линии фронта отсюда %1.", _fd call NF_fnc_talkDistWord]
            } else {
                format ["Линия фронта — %1 %2 (ближайший участок — %3).", _fd call NF_fnc_talkDistWord,
                    (_pos getDir _fp) call NF_fnc_talkDirWord, _fp call NF_fnc_placeName]
            };
        };
    } else {
        private _eb = (_mine call NF_fnc_enemyOf) call NF_fnc_basePos;
        private _wb = _mine call NF_fnc_basePos;
        private _mid = [((_wb select 0) + (_eb select 0)) * 0.5, ((_wb select 1) + (_eb select 1)) * 0.5, 0];
        _f = format ["Рубеж столкновений — ориентировочно %1 (%2).", [_pos, _mid] call NF_fnc_talkWhere, _mid call NF_fnc_placeName];
    };
    _facts pushBack _f;
    _fx set ["front", _f];

    // 4. блокпосты, дозоры и патрули противника рядом
    private _amb = [];
    private _r = _cfg get "knowRadius";
    if (!isNil "NF_fnc_ambNear") then {
        _amb = [_pos, _r] call NF_fnc_ambNear;
        if (isNil "_amb" || {!(_amb isEqualType [])}) then { _amb = [] };
    } else {
        // модуля окружения нет — простая оценка: группы противника в километре
        {
            private _l = leader _x;
            if ((side _x) == SX_sideE && {alive _l} && {!captive _l} && {(_l distance2D _pos) < (_r min 1000)}) then {
                private _veh = objectParent _l;
                private _type = if (isNull _veh) then { "patrol" } else { ["vehicle", "armor"] select (_veh isKindOf "Tank" || {_veh isKindOf "Wheeled_APC_F"}) };
                _amb pushBack [_type, getPosATL _l, { alive _x } count (units _x)];
            };
        } forEach allGroups;
    };
    // войска генералов и отряды зелёных, которые стоят там на самом деле: рядом знают все, дальше — кто-то знает, кто-то нет
    private _npcId = _u getVariable ["NF_npcId", ""];
    private _share = switch (true) do { case (_side == "CIV"): { 45 }; case (_role == "prisoner"): { 80 }; default { 60 } };
    {
        private _l = leader _x;
        private _s = side _x;
        if (alive _l && {_s in [SX_sideE, SX_sideG]} && {!captive _l} && {isNil { _x getVariable "NF_amb" }}) then {
            private _d = _l distance2D _pos;
            if (_d < (_cfg get "armyRadius") && {_d < 1500 || {([_npcId + groupId _x, 31] call NF_fnc_talkHash) mod 100 < _share}}) then {
                private _veh = vehicle _l;
                private _type = switch (true) do {
                    case (_s == SX_sideG): { "вооружённая группа местных" };
                    case (_veh == _l): { "пехота" };
                    case (_veh isKindOf "Air"): { "" };
                    case ((_x getVariable ["A3W_cat", ""]) in ["artillery", "missile"]): { "артиллерия" };
                    case ((_x getVariable ["A3W_cat", ""]) in ["air_defense", "radar"]): { "зенитка" };
                    case (_veh isKindOf "Tank" || {_veh isKindOf "Wheeled_APC_F"}): { "бронетехника" };
                    default { "военные машины" };
                };
                if (_type != "") then { _amb pushBack [_type, getPosATL _l, { alive _x } count (units _x)] };
            };
        };
    } forEach allGroups;
    _amb = _amb select {
        _x isEqualType [] && {count _x >= 2} && {(_x select 0) isEqualType ""} && {(_x select 1) isEqualType []} && {count (_x select 1) >= 2}
    };
    // ближайшие — первыми (сортируем пары [расстояние, номер]: в них только числа)
    private _order = [];
    { _order pushBack [_pos distance2D (_x select 1), _forEachIndex] } forEach _amb;
    _order sort true;
    _amb = _order apply { _amb select (_x select 1) };
    private _postTxt = [];
    {
        if (_forEachIndex >= (_cfg get "knowMax")) exitWith {};
        _x params ["_type", "_p", ["_n", 0]];
        if !(_n isEqualType 0) then { _n = 0 };
        private _word = _type call NF_fnc_talkTypeWord;
        private _spot = [_pos, _p, _here] call NF_fnc_talkSpot;
        private _line = format ["%1: %2%3", _word, _spot, if (_n > 0) then { format [", человек %1", round _n] } else { "" }];
        _marks pushBack [_word, [_p select 0, _p select 1, 0], _n];
        _postTxt pushBack _line;
        _facts pushBack format ["Военные поблизости [%1] — %2.", _forEachIndex + 1, _line];
    } forEach _amb;
    private _noPostsTxt = "";
    if (_postTxt isEqualTo []) then {
        private _nearE = ["", 1e9, [0, 0]];
        private _enemySide = _mine call NF_fnc_enemyOf;
        {
            _x params ["_tn", "_tp", "_tOwn"];
            private _curOwn = if (isNil "NF_fnc_ownerAt") then { _tOwn } else { _tp call NF_fnc_ownerAt };
            if (_curOwn == _enemySide) then {
                private _td = _pos distance2D _tp;
                if (_td < (_nearE select 1)) then { _nearE = [_tn, _td, _tp] };
            };
        } forEach NF_towns;
        _noPostsTxt = if ((_nearE select 0) != "") then {
            format ["В радиусе %1 км постов и патрулей противника не замечено; ближайший занятый противником пункт — %2 (%3).",
                (round ((_cfg get "knowRadius") / 100)) / 10, _nearE select 0, [_pos, _nearE select 2] call NF_fnc_talkWhere]
        } else {
            format ["В радиусе %1 км постов и патрулей противника не замечено.", (round ((_cfg get "knowRadius") / 100)) / 10]
        };
        _facts pushBack _noPostsTxt;
    };
    _fx set ["posts", _postTxt];
    _fx set ["noPosts", _noPostsTxt];

    // 5. были ли рядом бои
    private _br = _cfg get "battleRadius";
    private _deadN = { (_x distance2D _pos) < _br } count allDeadMen;
    _f = if (_deadN > 0) then { format ["Недавно рядом был бой: неподалёку лежат убитые (%1).", _deadN] } else { "Убитых и следов боя рядом ты не видел." };
    _facts pushBack _f;
    _fx set ["battle", _f];

    // 6. брошенные машины
    private _cars = (nearestObjects [_pos, ["Car"], _cfg get "carRadius"]) select {
        alive _x && {(crew _x) isEqualTo []} && {isNil { _x getVariable "A3W_gen" }}
    };
    if (_cars isNotEqualTo []) then {
        private _car = _cars select 0;
        _f = format ["Неподалёку стоит свободная машина: %1, %2.", getText (configOf _car >> "displayName"), [_pos, getPosATL _car] call NF_fnc_talkWhere];
        _facts pushBack _f;
        _fx set ["car", _f];
    } else {
        private _bpCar = _mine call NF_fnc_basePos;
        _fx set ["car", format ["В радиусе %1 м свободных машин нет; ближайший автопарк коалиции — у базы (%2, %3).",
            _cfg get "carRadius", (_bpCar call NF_fnc_nearestTown) select 0, [_pos, _bpCar] call NF_fnc_talkWhere]];
    };

    // 6б. свежие события мира рядом (из шины SX)
    if (!isNil "SX_fnc_eventsNear" && {!isNil "SX_fnc_eventLine"}) then {
        private _evs = [_plPos, 6000, 1800] call SX_fnc_eventsNear;
        private _evMax = if (_role == "ops") then { 5 } else { 2 };
        {
            if (_forEachIndex >= _evMax) exitWith {};
            private _el = [_x] call SX_fnc_eventLine;
            if (_el isEqualType "" && {_el != ""}) then { _facts pushBack format ["Событие рядом: %1.", _el] };
        } forEach _evs;
    };

    // 7. то, что знает военный
    if (_side != "CIV") then {
        private _g = group _u;
        private _bp = _mine call NF_fnc_basePos;
        private _bn = (_bp call NF_fnc_nearestTown) select 0;
        if (_role == "prisoner") then {
            private _ebp = (_mine call NF_fnc_enemyOf) call NF_fnc_basePos;
            private _ebn = (_ebp call NF_fnc_nearestTown) select 0;
            _facts pushBack "Ты в плену у коалиции, оружия у тебя нет. Посты выше — это посты твоих.";
            _facts pushBack format ["Главная база ваших войск — аэродром у %1 (%2 отсюда).", _ebn, [_pos, _ebp] call NF_fnc_talkWhere];
        } else {
            _f = if ((_pos distance2D _bp) < (NF_mcfg get "baseRadius")) then {
                format ["Ты на главной базе коалиции — аэродром у %1.", _bn]
            } else {
                format ["Главная база коалиции — аэродром у %1, %2 отсюда.", _bn, [_pos, _bp] call NF_fnc_talkWhere]
            };
            _facts pushBack _f;
            _fx set ["base", _f];
        };
        if (_role == "squad") then {
            private _alive = { alive _x } count (units (group _pl));
            _facts pushBack format ["Ты из группы собеседника, он твой командир. Вы действуете на фронте от коалиции. В группе сейчас %1 живых.", _alive];
            if ((damage _u) > 0.3) then { _facts pushBack "Ты ранен." };
            _facts pushBack "Ты подчинённый. Приказ командира выполняешь сразу и докладываешь коротко и утвердительно. Не переспрашивай и не задавай встречных вопросов; не хватает данных — выбери сам и скажи, что выбрал.";
        };
        if (_role in ["soldier", "medic", "ops", "pilot"]) then {
            private _task = _g getVariable ["A3W_task", ""];
            private _cat = _g getVariable ["A3W_cat", ""];
            _f = format ["Твоё подразделение: %1 «%2»%3.", _u getVariable ["NF_npcUnit", ""], groupId _g,
                if (_task isEqualType "" && {_task != ""}) then { format ["; задача группы — %1", _task] } else { "" }];
            if (_cat isEqualType "" && {_cat != ""}) then { _f = _f + format [" Род войск: %1.", _cat] };
            _facts pushBack _f;
            _fx set ["task", _f];
        };
        if (_role == "pilot") then { _facts pushBack "Ты лётчик транспортной и ударной авиации коалиции." };
        if (_role == "ops") then {
            // штаб и офицер оперативного отдела: измеренные цифры по обстановке, заявкам, войскам и погоде
            ([_plPos, _mine] call NF_fnc_talkHqFacts) params ["_hqFacts"];
            _facts append _hqFacts;
        };
    };

    private _limit = if (_role in ["ops", "squad"]) then { 28 } else { 20 };
    [_facts select [0, _limit], _fx, _marks]
};

// [позиция игрока, сторона] → [массив строк-фактов штаба с цифрами] (для офицера штаба и радиоканала штаба)
NF_fnc_talkHqFacts = {
    params [["_plPos", [0, 0, 0], [[]]], ["_mine", "WEST", [""]]];
    private _out = [];
    private _enemy = _mine call NF_fnc_enemyOf;

    // 1. положение фронта у игрока и ближайший сектор
    private _ownHere = if (isNil "NF_fnc_ownerAt") then { "" } else { _plPos call NF_fnc_ownerAt };
    private _fDist = if (!isNil "NF_fnc_frontDist") then { [_plPos, _mine] call NF_fnc_frontDist } else { -1 };
    (_plPos call NF_fnc_nearestTown) params ["_nearName", "_nearDist", "_nearPos"];
    private _nearOwn = if (isNil "NF_fnc_ownerAt") then { "" } else { _nearPos call NF_fnc_ownerAt };
    private _ownWord = {
        switch (_this) do {
            case _mine: { "под коалицией" };
            case _enemy: { "занят Восточным блоком" };
            default { "ничейный" };
        }
    };
    _out pushBack format ["Положение у командира: %1 (%2); ближайший пункт — %3 в %4 км (%5)%6.",
        _plPos call NF_fnc_placeName, _ownHere call _ownWord, _nearName, (round (_nearDist / 100)) / 10, _nearOwn call _ownWord,
        if (_fDist >= 0) then { format [", до линии фронта %1 км", (round (_fDist / 100)) / 10] } else { "" }];

    // ближайший сектор ядра (первые 16 записей NF_towns)
    private _bestSec = ["", 1e9, [0, 0], ""];
    {
        if (_forEachIndex >= 16) exitWith {};
        _x params ["_sn", "_sp", "_sDef"];
        private _sd = _plPos distance2D _sp;
        if (_sd < (_bestSec select 1)) then {
            private _so = if (isNil "NF_fnc_ownerAt") then { _sDef } else { _sp call NF_fnc_ownerAt };
            _bestSec = [_sn, _sd, _sp, _so];
        };
    } forEach NF_towns;
    if ((_bestSec select 0) != "") then {
        _out pushBack format ["Ближайший ключевой сектор: %1 — %2 км %3, %4.",
            _bestSec select 0, (round ((_bestSec select 1) / 100)) / 10, (_plPos getDir (_bestSec select 2)) call NF_fnc_talkDirWord, (_bestSec select 3) call _ownWord];
    };

    if (!isNil "NF_frontShare") then {
        _out pushBack format ["Доля территории суши: коалиция — %1%3, Восточный блок — %2%3.",
            round (100 * (NF_frontShare getOrDefault [_mine, 0])), round (100 * (NF_frontShare getOrDefault [_enemy, 0])), "%"];
    };

    // 2. активные заявки авиации (вертолётный десант / борта)
    if (!isNil "SX_fnc_airStatus") then {
        private _helis = [];
        {
            private _v = missionNamespace getVariable [_x, []];
            if (_v isEqualType objNull && {!isNull _v}) then { _helis pushBackUnique _v };
            if (_v isEqualType []) then {
                {
                    if (_x isEqualType objNull && {!isNull _x}) then { _helis pushBackUnique _x };
                    if (_x isEqualType createHashMap) then {
                        private _hv = _x getOrDefault ["veh", _x getOrDefault ["heli", objNull]];
                        if (_hv isEqualType objNull && {!isNull _hv}) then { _helis pushBackUnique _hv };
                    };
                } forEach _v;
            };
            if (_v isEqualType createHashMap) then {
                {
                    if (_y isEqualType objNull && {!isNull _y}) then { _helis pushBackUnique _y };
                    if (_y isEqualType createHashMap) then {
                        private _hv = _y getOrDefault ["veh", _y getOrDefault ["heli", objNull]];
                        if (_hv isEqualType objNull && {!isNull _hv}) then { _helis pushBackUnique _hv };
                    };
                } forEach _v;
            };
        } forEach ["SX_airHelis", "SX_airActive", "SX_airList", "SX_airTasks"];
        if (_helis isEqualTo []) then {
            {
                if (_x isKindOf "Helicopter" && {alive _x} && {(_x call NF_fnc_sideStr) == _mine} && {(_x getVariable ["SX_airActive", false]) || {(_x getVariable ["SX_airState", ""]) != ""}}) then {
                    _helis pushBackUnique _x;
                };
            } forEach vehicles;
        };
        if (_helis isNotEqualTo []) then {
            {
                if (_forEachIndex >= 3) exitWith {};
                private _st = [_x, _plPos] call SX_fnc_airStatus;
                if (!isNil "_st") then {
                    private _sTxt = if (_st isEqualType "") then { _st } else { str _st };
                    if (_sTxt != "") then { _out pushBack format ["Борт по заявке [%1]: %2.", _forEachIndex + 1, _sTxt] };
                };
            } forEach _helis;
        } else {
            private _st0 = [objNull, _plPos] call SX_fnc_airStatus;
            if (!isNil "_st0" && {_st0 isEqualType ""} && {_st0 != ""}) then {
                _out pushBack format ["Транспортная авиация: %1.", _st0];
            };
        };
    };

    // 3. состояние и заявки флота
    if (!isNil "SX_fnc_navalStatus") then {
        private _nst = [_mine, _plPos] call SX_fnc_navalStatus;
        if (!isNil "_nst") then {
            private _nTxt = if (_nst isEqualType "") then { _nst } else { str _nst };
            if (_nTxt != "") then { _out pushBack format ["Флот коалиции: %1.", _nTxt] };
        };
    };

    // 4. ближайшие свои группы (до 5: род, расстояние в км, направление, чем заняты)
    private _mineSide = _mine call NF_fnc_sideObj;
    private _ownGrps = [];
    private _catRus = createHashMapFromArray [
        ["infantry", "пехота"], ["motorized", "мотострелки"], ["mechanized", "мехпехота"], ["armor", "танки"],
        ["artillery", "артиллерия"], ["missile", "ракетный расчёт"], ["air_defense", "ПВО"], ["radar", "РЛС"],
        ["heli", "вертолёт"], ["plane", "самолёт"], ["recon", "разведка"], ["logistics", "снабжение"], ["engineer", "инженеры"]
    ];
    {
        private _l = leader _x;
        if ((side _x) == _mineSide && {alive _l} && {!([_l] call NF_fnc_isPlayerGroup)}) then {
            private _d = _plPos distance2D _l;
            private _veh = vehicle _l;
            private _cat = _x getVariable ["A3W_cat", ""];
            private _kind = _catRus getOrDefault [_cat, switch (true) do {
                case (_veh isKindOf "Plane"): { "самолёт" };
                case (_veh isKindOf "Helicopter"): { "вертолёт" };
                case (_veh isKindOf "Tank"): { "бронетехника" };
                case (_veh isKindOf "Wheeled_APC_F"): { "БТР" };
                case (_veh != _l): { "мотогруппа" };
                default { "пехота" };
            }];
            private _task = _x getVariable ["A3W_task", ""];
            if (!(_task isEqualType "") || {_task == ""}) then {
                _task = if ((speed _veh) > 5) then { "в движении" } else { "держит позицию" };
            };
            _ownGrps pushBack [_d, _kind, (_plPos getDir _l) call NF_fnc_talkDirWord, _task, groupId _x];
        };
    } forEach allGroups;
    _ownGrps sort true;
    {
        if (_forEachIndex >= 5) exitWith {};
        _x params ["_gd", "_gKind", "_gDir", "_gTask", "_gId"];
        _out pushBack format ["Своя группа «%1» (%2): %3 км %4, %5.", _gId, _gKind, (round (_gd / 100)) / 10, _gDir, _gTask];
    } forEach _ownGrps;

    // 5. снабжение пулов стороны
    if (!isNil "NF_pools" && {!isNil "NF_econ"}) then {
        private _pool = NF_pools getOrDefault [_mine, createHashMap];
        private _max = NF_econ get "max";
        private _pn = NF_econ get "names";
        private _low = [];
        private _ok = [];
        {
            private _v = _pool getOrDefault [_x, -1];
            if (_v >= 0) then {
                private _share = _v / ((_max getOrDefault [_x, 1]) max 1);
                if (_share < 0.25) then { _low pushBack format ["%1 (%2)", _pn getOrDefault [_x, _x], round _v] };
                if (_share > 0.6) then { _ok pushBack (_pn getOrDefault [_x, _x]) };
            };
        } forEach ((NF_econ get "limitPools") + (NF_econ get "ammoPools"));
        if (_low isNotEqualTo [] || {_ok isNotEqualTo []}) then {
            _out pushBack format ["Резервы стороны: мало — %1; в достатке — %2.",
                if (_low isEqualTo []) then { "нет дефицита" } else { _low joinString ", " },
                if (_ok isEqualTo []) then { "умеренно" } else { _ok joinString ", " }];
        };
    };

    // 6. погода и прогноз (если ещё не были добавлены или для сводки штаба)
    if (!isNil "SX_wx" || {!isNil "SX_wxNext"}) then {
        private _w1 = if (!isNil "SX_wx") then { if (SX_wx isEqualType "") then { SX_wx } else { if (SX_wx isEqualType createHashMap) then { SX_wx getOrDefault ["text", SX_wx getOrDefault ["name", ""]] } else { str SX_wx } } } else { "" };
        private _w2 = if (!isNil "SX_wxNext") then { if (SX_wxNext isEqualType "") then { SX_wxNext } else { if (SX_wxNext isEqualType createHashMap) then { SX_wxNext getOrDefault ["text", SX_wxNext getOrDefault ["name", ""]] } else { str SX_wxNext } } } else { "" };
        if (_w1 != "" || {_w2 != ""}) then {
            _out pushBack format ["Метеосводка штаба: сейчас — %1%2.",
                if (_w1 == "") then { "без осадков" } else { _w1 },
                if (_w2 == "") then { "" } else { format [", ожидается — %1", _w2] }];
        };
    };

    // 7. обязательное правило ответа штаба
    _out pushBack "Отвечай по существу и цифрами из фактов: расстояние, место, время прибытия. Не говори ""не знаю"" и ""неизвестно"": если точного факта нет, назови последнее известное и когда уточнишь. Не переспрашивай.";

    [_out]
};

// [NPC, игрок, посты] → [что NPC может сделать (имена действий), какие вещи может отдать (ключи)]
NF_fnc_talkCan = {
    params ["_u", "_pl", "_marks"];
    private _cfg = NF_talk_cfg;
    private _side = _u call NF_fnc_talkSide;
    private _role = _u getVariable ["NF_npcRole", "civilian"];
    private _squad = [_u] call NF_fnc_isPlayerGroup;
    private _genGrp = !isNil { (group _u) getVariable "A3W_gen" };
    private _prisoner = _role == "prisoner" || {_side != "CIV" && {_side != (_cfg get "playerSide")}};
    private _can = ["mood"];
    if (!_squad) then { _can pushBack "leave" };
    if (_marks isNotEqualTo []) then { _can pushBack "mark" };
    if (_side == "CIV" && {(time - (_u getVariable ["NF_talkAlarmT", -1e6])) > (_cfg get "alarmCool")}) then { _can pushBack "alarm" };
    private _medic = if (_side == "CIV") then { (_u getVariable ["NF_npcJob", ""]) in (_cfg get "medJobs") } else { !_prisoner && {_u getUnitTrait "Medic"} };
    if (_medic && {(time - (_u getVariable ["NF_talkHealT", -1e6])) > (_cfg get "healCool")}) then { _can pushBack "heal" };
    // проводник: гражданский, спецроль или свой военный вне армий генералов (их группы миссия не двигает)
    if (!_squad && {!_prisoner} && {_role != "ops"} && {!_genGrp || {_role == "pilot"}}) then { _can append ["follow", "stop"] };
    private _items = [];
    if (!_prisoner && {(_u getVariable ["NF_talkGiven", 0]) < (_cfg get "giveMax")}) then {
        {
            if ((_y findIf { isClass (configFile >> "CfgWeapons" >> _x) }) >= 0) then { _items pushBack _x };
        } forEach (_cfg get "items");
        if (_items isNotEqualTo []) then { _can pushBack "give" };
    };
    // вступить в группу: рядовой или капрал вне армий генералов либо лётчик/спецроль
    if (_side == (_cfg get "playerSide") && {!_squad} && {_role != "ops"}
        && {(!_genGrp && {(rankId _u) <= 1}) || {_role in ["pilot", "special"]}}
        && {(count (units (group _pl))) < (_cfg get "squadMax")}) then { _can pushBack "join" };
    [_can, _items]
};

// =====================================================================================================================
// Сервер: остановить NPC на время разговора и отпустить
// =====================================================================================================================

// там, где NPC локален: стоять и смотреть на игрока / вернуть как было
NF_fnc_talkHoldLocal = {
    params [["_u", objNull, [objNull]], ["_pl", objNull, [objNull]], ["_on", false, [false]]];
    if (isNull _u || {!local _u} || {!isServer && {isRemoteExecuted && {remoteExecutedOwner != 2}}}) exitWith {};
    if (_on) then {
        _u setVariable ["NF_talkHadMove", _u checkAIFeature "MOVE", true];
        [_u, "disableAI", "MOVE"] call NF_fnc_netCall;
        _u doWatch _pl;
    } else {
        if (_u getVariable ["NF_talkHadMove", true]) then { [_u, "enableAI", "MOVE"] call NF_fnc_netCall };
        _u doWatch objNull;
    };
};

NF_fnc_talkHold = {
    params ["_u", "_pl"];
    if ([_u] call NF_fnc_isPlayerGroup) exitWith {};        // бойцы группы слушают на ходу: иначе обращение ко всем остановило бы отряд
    _u setVariable ["NF_talkHeldT", time];
    _u setVariable ["NF_talkWith", _pl];
    if (_u getVariable ["NF_talkHeld", false]) exitWith {};
    _u setVariable ["NF_talkHeld", true];
    _u setVariable ["NF_talkBusy", true, true];
    NF_talk_held pushBackUnique _u;
    [_u, _pl, true] remoteExec ["NF_fnc_talkHoldLocal", _u];
};

// NPC: идти в точку (агенту — setDestination, юниту — doMove); _fast — бегом
NF_fnc_talkMoveTo = {
    params ["_u", "_to", ["_fast", false]];
    if (isAgent (teamMember _u)) then {
        [_u, "setDestination", [_to, "LEADER PLANNED", true]] call NF_fnc_netCall;
    } else {
        [_u, "doMove", _to] call NF_fnc_netCall;
    };
    if (_fast) then {
        [_u, "forceSpeed", (_u getSpeed "FAST")] call NF_fnc_netCall;
        [_u] spawn {
            params ["_u"];
            sleep 45;
            if (alive _u) then { [_u, "forceSpeed", -1] call NF_fnc_netCall };
        };
    };
};

// [NPC] — конец разговора: отпустить (зовёт клиент при закрытии окна и страховочный цикл)
NF_fnc_talkRelease = {
    if (!isServer) exitWith {};
    params [["_u", objNull, [objNull]]];
    if (isNull _u || {!(_u getVariable ["NF_talkHeld", false])}) exitWith {};
    private _speaker = _u getVariable ["NF_talkWith", objNull];
    if (isRemoteExecuted && {!isNull _speaker} && {!(remoteExecutedOwner in [0,owner _speaker])}) exitWith {};
    _u setVariable ["NF_talkHeld", false];
    NF_talk_held = NF_talk_held - [_u];
    [_u, objNull, false] remoteExec ["NF_fnc_talkHoldLocal", _u];
    // отложенный уход (действие leave пришло, пока NPC стоял)
    private _to = _u getVariable ["NF_talkLeaveTo", []];
    if (_to isNotEqualTo [] && {alive _u}) then {
        [_u, _to, _u getVariable ["NF_talkLeaveFast", false]] call NF_fnc_talkMoveTo;
        _u setVariable ["NF_talkLeaveTo", []];
    };
    if ((_u getVariable ["NF_ob", ""]) == "") then { _u setVariable ["NF_talkBusy", false, true] };
};

// [игрок, NPC] — окно открыто: создать личность и остановить NPC
NF_fnc_talkBegin = {
    if (!isServer) exitWith {};
    params [["_pl", objNull, [objNull]], ["_u", objNull, [objNull]]];
    if !([_pl] call NF_fnc_rpOwn && {[_u, _pl] call NF_fnc_talkEligible}) exitWith {};
    if ((_pl distance _u) > (NF_talk_cfg get "distClose")) exitWith {};
    private _id = [_u] call NF_fnc_talkIdentity;
    private _rows = (NF_rpJournal getOrDefault [_pl call NF_fnc_rpPlayerKey,[]])
        select {(_x select 1) == "LOCAL" && {(_x select 4) == _id}};
    [_u,(_rows select [(count _rows - 18) max 0]) apply {[_x select 5,_x select 3]}]
        remoteExecCall ["NF_fnc_rpActorFeed",_pl];
    private _held = _u getVariable ["NF_talkWith",objNull];
    if (_u getVariable ["NF_talkHeld",false] && {!isNull _held} && {alive _held} && {_held != _pl}) exitWith {};
    [_u, _pl] call NF_fnc_talkHold;
};

// =====================================================================================================================
// Сервер: реплика игрока → запрос в RPT
// =====================================================================================================================

// [id, seq, json] → строки RPT (целиком или частями по NF_talk_cfg "chunk" знаков)
NF_fnc_talkEmit = {
    params ["_id", "_seq", "_json"];
    private _size = NF_talk_cfg get "chunk";
    private _arr = toArray _json;
    private _n = count _arr;
    if (_n <= _size) exitWith { diag_log text ("NAPF|TALK|" + _json) };
    private _parts = ceil (_n / _size);
    for "_i" from 0 to (_parts - 1) do {
        diag_log text format ["NAPF|TALK|P|%1|%2|%3/%4|%5", _id, _seq, _i + 1, _parts, toString (_arr select [_i * _size, _size])];
    };
};

// [игрок, бойцы, текст, оружие в руках, точка взгляда] — одна реплика всем бойцам группы рядом, отвечают по очереди
NF_fnc_talkAskAll = {
    if (!isServer) exitWith {};
    params [["_pl", objNull, [objNull]], ["_list", [], [[]]], ["_text", "", [""]], ["_armed", false, [false]], ["_aim", [], [[]]]];
    if !([_pl] call NF_fnc_rpOwn) exitWith {};
    if (time < (_pl getVariable ["NF_talkAllT", -1])) exitWith { ["Разговор", "Бойцы ещё отвечают."] remoteExecCall ["NF_fnc_clientNotify", _pl] };
    _list = (_list select { _x isEqualType objNull && {!isNull _x} && {(group _x) isEqualTo (group _pl)} && {[_x, _pl] call NF_fnc_talkEligible} && {(_x distance _pl) <= (NF_talk_cfg get "distClose")} })
        select [0, NF_talk_cfg get "allMax"];
    if (_list isEqualTo []) exitWith {};
    _pl setVariable ["NF_talkAllT", time + 2.3 * count _list];
    [_pl, _list, _text, _armed, _aim] spawn {
        params ["_pl", "_list", "_text", "_armed", "_aim"];
        {
            if (isNull _pl || {!alive _pl}) exitWith {};
            [_pl, _x, _text, _armed, _aim] call NF_fnc_talkAsk;
            sleep 2.3;
        } forEach _list;
    };
};

// [игрок, NPC, текст, оружие в руках, точка взгляда (для «иди туда»)]
NF_fnc_talkAsk = {
    if (!isServer) exitWith {};
    params [["_pl", objNull, [objNull]], ["_u", objNull, [objNull]], ["_text", "", [""]], ["_armed", false, [false]], ["_aim", [], [[]]]];
    if (count _aim != 3 || {_aim findIf { !(_x isEqualType 0) || {!finite _x} } >= 0} || {_aim distance _pl > 400}) then { _aim = [] };
    private _cfg = NF_talk_cfg;
    if !([_pl] call NF_fnc_rpOwn && {[_u, _pl] call NF_fnc_talkEligible}) exitWith {};
    if ((_pl distance _u) > (_cfg get "distClose")) exitWith {};
    private _held = _u getVariable ["NF_talkWith",objNull];
    if (_u getVariable ["NF_talkHeld",false] && {!isNull _held} && {alive _held} && {_held != _pl}) exitWith {
        ["Разговор","Собеседник занят разговором."] remoteExecCall ["NF_fnc_clientNotify",_pl];
    };
    _text = [_text, _cfg get "maxText"] call NF_fnc_talkClean;
    if (_text == "") exitWith {};

    private _npc = [_u] call NF_fnc_talkIdentity;
    private _id = [_pl,_npc] call NF_fnc_rpTalkSlot;
    if (_id == "") exitWith {};
    [_u, _pl] call NF_fnc_talkHold;
    NF_talkSequence = NF_talkSequence + 1;
    private _seq = NF_talkSequence;
    [_pl,"LOCAL",name _pl,_text,_npc,0] call NF_fnc_rpRecord;
    private _first = !(_u getVariable ["NF_talkMet", false]);
    _u setVariable ["NF_talkMet", true];

    ([_u, _pl] call NF_fnc_talkFacts) params ["_facts", "_fx", "_marks"];
    ([_u, _pl, _marks] call NF_fnc_talkCan) params ["_can", "_items"];
    private _town = _u getVariable ["NF_npcTown", ""];
    if (_u getVariable ["SX_caster", false]) then { _can = _can - ["join", "follow", "leave"] };
    // память физического радиоведущего/корреспондента об эфире
    if (!isNil "SX_fnc_casterMemory") then {
        private _cm = [_u] call SX_fnc_casterMemory;
        if (_cm isEqualType []) then { _facts append (_cm select { _x isEqualType "" && {_x != ""} }) };
        if (_cm isEqualType "" && {_cm != ""}) then { _facts pushBack _cm };
    };
    ([_u, _pl, _can, _armed] call NF_fnc_obMerge) params ["_canNow", "", "_obFacts"];
    _can = _canNow;
    _facts append _obFacts;
    if (!isNil "NF_fnc_rpContext") then { _facts append ([_pl, _npc, _town, "LOCAL"] call NF_fnc_rpContext) };

    NF_talk_pending set [_id, createHashMapFromArray [
        ["seq", _seq], ["unit", _u], ["player", _pl], ["npc", _npc], ["link", "LOCAL"], ["t", time], ["text", _text], ["fx", _fx], ["marks", _marks], ["armed", _armed], ["aim", _aim], ["done", false]
    ]];
    // служба жива? (она сама ставит NF_talkAlive = time раз в 20 с)
    private _aliveAge = time - (missionNamespace getVariable ["NF_talkAlive", -1e6]);
    if (_aliveAge < (_cfg get "aliveMax")) then { NF_talk_fb = false };
    if (NF_talk_fb) exitWith {
        // запасной режим уже включён: отвечаем заготовкой, в RPT запрос не пишем
        [_id, _seq] spawn {
            params ["_id", "_seq"];
            sleep (1 + random 1.5);
            [_id, _seq] call NF_fnc_talkFallback;
        };
    };

    // Текущий район и события передаются через facts. Пустой town отключает старые межпартийные слухи моста.
    private _json = [
        ["id", _id], ["seq", _seq], ["t", round time], ["game", NF_talk_game],
        ["player", name _pl], ["text", _text],
        ["npc", createHashMapFromArray [
            ["name", _u getVariable ["NF_npcName", ""]], ["role", _u getVariable ["NF_npcRole", ""]], ["job", _u getVariable ["NF_npcJob", ""]],
            ["town", ""], ["side", _u call NF_fnc_talkSide], ["mood", (round ((_u getVariable ["NF_mood", 0]) * 100)) / 100],
            ["sex", _u getVariable ["NF_npcSex", "m"]], ["age", _u getVariable ["NF_npcAge", 0]], ["unit", _u getVariable ["NF_npcUnit", ""]]
        ]],
        ["facts", _facts],
        ["phase", 2],
        ["squad", { alive _x } count (units (group _pl))],
        ["armed", _armed],
        ["first", _first],
        ["can", _can], ["items", _items], ["marks", count _marks],
        ["kills", NF_talk_killsAll], ["killsHere", NF_talk_kills getOrDefault [_town, 0]]
    ] call NF_fnc_jsonPairs;
    [_id, _seq, _json] call NF_fnc_talkEmit;

    // ответа нет за waitFirst секунд и служба молчит — запасной режим
    [_id, _seq] spawn {
        params ["_id", "_seq"];
        sleep (NF_talk_cfg get "waitFirst");
        private _p = NF_talk_pending getOrDefault [_id, createHashMap];
        if ((_p getOrDefault ["seq", -1]) != _seq || {_p getOrDefault ["done", true]}) exitWith {};
        if ((time - (missionNamespace getVariable ["NF_talkAlive", -1e6])) < (NF_talk_cfg get "aliveMax")) then {
            sleep ((NF_talk_cfg get "replyTimeout") - (NF_talk_cfg get "waitFirst"));
        };
        _p = NF_talk_pending getOrDefault [_id, createHashMap];
        if ((_p getOrDefault ["seq", -1]) != _seq || {_p getOrDefault ["done", true]}) exitWith {};
        if (!NF_talk_fb && {(time - (missionNamespace getVariable ["NF_talkAlive", -1e6])) >= (NF_talk_cfg get "aliveMax")}) then {
            NF_talk_fb = true;
            ["TALK", "запасной режим: служба разговоров (napf_talk.py) не отвечает — короткие ответы без нейросети"] call NF_fnc_log;
        };
        [_id, _seq] call NF_fnc_talkFallback;
    };
};

// внутригрупповая частота: [игрок, текст, бойцы с рацией] — отвечает названный по имени или специальности, иначе ближайший
NF_fnc_sqdAsk = {
    params ["_pl", "_text", "_ai"];
    _ai = _ai select { (lifeState _x) != "INCAPACITATED" && {!(_x getVariable ["ACE_isUnconscious", false])} };
    if (_ai isEqualTo []) exitWith { [false, "группа не отвечает"] remoteExecCall ["NF_fnc_radioReply", _pl] };
    _text = [_text, NF_talk_cfg get "maxText"] call NF_fnc_talkClean;
    if (count _ai > 1 && {_text call NF_fnc_talkToAll}) exitWith {
        [_pl, _text, _ai select [0, NF_talk_cfg get "allMax"]] spawn {
            params ["_pl", "_text", "_ai"];
            { if (!isNull _pl && {alive _pl} && {alive _x}) then { [_pl, _text, [_x]] call NF_fnc_sqdAsk; sleep 2.3 } } forEach _ai;
        };
    };
    private _near = _ai apply { [_pl distance _x, _x] };
    _near sort true;
    private _u = [_ai, _text] call NF_fnc_talkNamed;
    if (isNull _u) then { _u = (_near select 0) select 1 };
    private _npc = [_u] call NF_fnc_talkIdentity;
    private _id = [_pl, _npc] call NF_fnc_rpTalkSlot;
    if (_id == "") exitWith { [false, "подождите окончания предыдущей передачи"] remoteExecCall ["NF_fnc_radioReply", _pl] };
    NF_talkSequence = NF_talkSequence + 1;
    private _seq = NF_talkSequence;
    ([_u, _pl] call NF_fnc_talkFacts) params ["_facts", "_fx", "_marks"];
    ([_u, _pl, ["mood"], false] call NF_fnc_obMerge) params ["_can", "", "_obFacts"];
    _facts append _obFacts;
    _facts pushBack "Это внутригрупповая радиосвязь: командир вызывает тебя по рации, рядом его может не быть. Отвечай коротко, как в эфире.";
    _facts pushBack "Ты подчинённый. Приказ командира выполняешь сразу и докладываешь коротко и утвердительно. Не переспрашивай и не задавай встречных вопросов; не хватает данных — выбери сам и скажи, что выбрал.";
    private _town = _u getVariable ["NF_npcTown", ""];
    if (!isNil "NF_fnc_rpContext") then { _facts append ([_pl, _npc, _town, "W_sqd"] call NF_fnc_rpContext) };
    NF_talk_pending set [_id, createHashMapFromArray [
        ["seq", _seq], ["unit", _u], ["player", _pl], ["npc", _npc], ["link", "W_sqd"], ["t", time], ["text", _text], ["fx", _fx], ["marks", _marks], ["armed", false], ["aim", []], ["done", false]
    ]];
    private _who = _u getVariable ["NF_npcName", name _u];
    [true, format ["%1, приём…", _who]] remoteExecCall ["NF_fnc_radioReply", _pl];
    private _json = [
        ["id", _id], ["seq", _seq], ["t", round time], ["game", NF_talk_game], ["player", name _pl], ["text", _text],
        ["npc", createHashMapFromArray [
            ["name", _who], ["role", _u getVariable ["NF_npcRole", ""]], ["job", _u getVariable ["NF_npcJob", ""]],
            ["town", ""], ["side", _u call NF_fnc_talkSide], ["mood", (round ((_u getVariable ["NF_mood", 0]) * 100)) / 100],
            ["sex", _u getVariable ["NF_npcSex", "m"]], ["age", _u getVariable ["NF_npcAge", 0]], ["unit", _u getVariable ["NF_npcUnit", ""]]
        ]],
        ["facts", _facts], ["phase", 2],
        ["squad", { alive _x } count (units (group _pl))], ["armed", false], ["first", false],
        ["can", _can], ["items", []], ["marks", count _marks]
    ] call NF_fnc_jsonPairs;
    private _live = (time - (missionNamespace getVariable ["NF_talkAlive", -1e6])) < (NF_talk_cfg get "aliveMax");
    if (_live) then { [_id, _seq, _json] call NF_fnc_talkEmit };
    [_id, _seq, _live] spawn {
        params ["_id", "_seq", "_live"];
        sleep ([2, 35] select _live);
        [_id, _seq, "Принял, командир.", [], true] call NF_fnc_talkReply;
    };
};

// =====================================================================================================================
// Сервер: ответ (от Python по мосту или из запасного режима)
// =====================================================================================================================

// [npcId, seq, "реплика", [["действие", аргумент], ...]] → "ok" | причина отказа. Зовётся мостом в unscheduled: без sleep.
// Принимается и короткая форма [npcId, "реплика", [...]] — тогда ответ относится к последней реплике игрока.
NF_fnc_talkReply = {
    if (!isServer || {isRemoteExecuted && {remoteExecutedOwner > 2}}) exitWith {"server only"};
    params [["_id", "", [""]], ["_a", -1, [0, ""]], ["_b", "", ["", []]], ["_c", [], [[]]], ["_canned", false, [false]]];
    private _seq = -1;
    private _text = "";
    private _acts = [];
    if (_a isEqualType "") then {
        _text = _a;
        if (_b isEqualType []) then { _acts = _b };
    } else {
        _seq = _a;
        if (_b isEqualType "") then { _text = _b };
        if (_c isEqualType []) then { _acts = _c };
    };
    private _p = NF_talk_pending getOrDefault [_id, createHashMap];
    if (count _p == 0) exitWith { "unknown id" };
    if (_seq >= 0 && {(_p get "seq") != _seq}) exitWith { "stale" };
    // «ответ уже был?» и отметка — одним неделимым шагом: запасной режим зовёт эту функцию из планировщика, мост — вне его
    private _dup = false;
    isNil { if (_p get "done") then { _dup = true } else { _p set ["done", true] } };
    if (_dup) exitWith { "duplicate" };
    _seq = _p get "seq";
    _text = [_text, NF_talk_cfg get "maxReply"] call NF_fnc_talkClean;
    if (_text == "") then { _text = "…" };
    if ((_p getOrDefault ["air",""]) != "") exitWith {[_p,_text] call NF_fnc_liveAir};
    if ((_p getOrDefault ["hq",""]) != "") exitWith {[_p,_text,_canned] call NF_fnc_hqDecision};
    private _sqd = (_p getOrDefault ["link","LOCAL"]) == "W_sqd";
    if (!_sqd && {(_p getOrDefault ["link","LOCAL"]) != "LOCAL"}) exitWith {[_p,_text] call NF_fnc_rpRadioReply};
    private _u = _p get "unit";
    private _pl = _p get "player";
    if (isNull _u || {!alive _u} || {isNull _pl}) exitWith { "gone" };
    if (!_canned) then {
        NF_talkAlive = time;
        NF_talk_fb = false;
    };

    // действия: только из списка и только те, что этому NPC сейчас разрешены
    ([_u, _pl, _p get "marks"] call NF_fnc_talkCan) params ["_can", "_items"];
    if (_u getVariable ["SX_caster", false]) then { _can = _can - ["join", "follow", "leave"] };
    private _armed = _p getOrDefault ["armed", false];
    ([_u, _pl, _can, _armed] call NF_fnc_obMerge) params ["_canNow", "_obOk"];
    _can = _canNow;
    private _moved = false;
    if (_sqd) then { _can = _can select { _x in NF_obKeys || {_x in ["stop", "mood"]} } };     // по рации — только приказы
    if (_pl distance _u > (NF_talk_cfg get "distHand")) then { _can = _can - ["give"] };
    if (!alive _pl || {!_sqd && {_pl distance _u > (NF_talk_cfg get "distClose")}}) then {_can = []};
    private _done = [];
    {
        if (_forEachIndex >= 5) exitWith {};
        if (_x isEqualType [] && {count _x >= 1} && {(_x select 0) isEqualType ""}) then {
            private _name = _x select 0;
            private _arg = if (count _x > 1) then { _x select 1 } else { 0 };
            if (_name in _can && {!(_name in _done)}) then {
                _done pushBack _name;
                if (_name in NF_obKeys) then {
                    // приказ: один за реплику (второй сбил бы первый), «молчи» — сверх того
                    if (_name == "quiet" || {!_moved}) then {
                        if ([_u, _pl, _name, _arg, _obOk get _name, _p getOrDefault ["aim", []]] call NF_fnc_obGive) then {
                            if (_name != "quiet") then { _moved = true };
                            if (_arg isEqualTo "all" && {_name in ["stay", "hide", "lie", "hands"]}) then { [_u, _pl, _name, _armed] call NF_fnc_obAll };
                        };
                    };
                } else {
                    [_u, _pl, _name, _arg, _p get "marks", _items] call NF_fnc_talkAct;
                };
            } else {
                ["TALK", format ["действие отклонено: %1 у %2 (нет в списке, не разрешено сейчас или повтор)", [_name, 24] call NF_fnc_talkClean, _id]] call NF_fnc_log;
            };
        };
    } forEach _acts;

    if (_sqd) exitWith {
        private _who = _u getVariable ["NF_npcName", name _u];
        [_pl, "W_sqd", _who, _text, _p getOrDefault ["npc", ""], 1] call NF_fnc_rpRecord;
        [[dayTime, (group _pl) call NF_fnc_sideStr, "sqd", _who, _text, "W_sqd"]] remoteExec ["NF_fnc_radioRecv", _pl];
        [true, "Передача завершена."] remoteExecCall ["NF_fnc_radioReply", _pl];
        "ok"
    };
    [_pl,"LOCAL",_u getVariable ["NF_npcName",name _u],_text,_p getOrDefault ["npc",""],1] call NF_fnc_rpRecord;
    [_u, _text, _canned, "leave" in _done] remoteExec ["NF_fnc_talkShow", _pl];
    "ok"
};

// [NPC, игрок, действие, аргумент, посты, вещи] — исполнение одного действия (unscheduled; долгое — через spawn)
NF_fnc_talkAct = {
    params ["_u", "_pl", "_name", "_arg", "_marks", "_items"];
    private _cfg = NF_talk_cfg;
    private _id = _u getVariable ["NF_npcId", ""];
    private _num = if (_arg isEqualType 0 && {finite _arg}) then { _arg } else { 0 };
    switch (_name) do {
        case "mark": {
            // отметить на карте игрока N ближайших известных постов (0 — все), неточно
            private _n = round _num;
            if (_n <= 0 || {_n > count _marks}) then { _n = count _marks };
            private _list = (_marks select [0, _n]) apply {
                [_x select 0, (_x select 1) getPos [random (_cfg get "markError"), random 360]]
            };
            private _who = if ((_u call NF_fnc_talkSide) == "CIV") then { "со слов местного" } else { "со слов военного" };
            [_list, _who] remoteExec ["NF_fnc_talkMarks", _pl];
        };
        case "alarm": {
            // донос: через минуту-две патрули узнают, где видели группу игрока (если NPC к тому времени жив и на свободе)
            _u setVariable ["NF_talkAlarmT", time];
            [_u, getPosATL _pl] spawn {
                params ["_u", "_pos"];
                (NF_talk_cfg get "alarmDelay") params ["_min", "_max"];
                sleep (_min + random (_max - _min));
                if (!alive _u || {_u call NF_fnc_talkIsCaptive} || {(_u getVariable ["NF_talkFollowUntil", 0]) > time}) exitWith {
                    ["TALK", format ["донос не состоялся: %1 убит, связан или идёт с игроком", _u getVariable ["NF_npcId", ""]]] call NF_fnc_log;
                };
                if (!isNil "NF_fnc_ambAlert") then { [_pos] call NF_fnc_ambAlert };
                ["TALK", format ["донос: %1 сообщил о группе игрока (%2)", _u getVariable ["NF_npcId", ""], _pos call NF_fnc_placeName]] call NF_fnc_log;
            };
        };
        case "heal": {
            _u setVariable ["NF_talkHealT", time];
            private _r = _cfg get "healRadius";
            {
                if (alive _x && {(_x distance _u) < _r}) then {
                    [_x, "NF_fnc_talkHealLocal", [_u, _x]] call SX_fnc_ownerDo;
                };
            } forEach (units (group _pl));
        };
        case "stop": { [_u] call NF_fnc_obFree };
        case "give": {
            private _key = if (_arg isEqualType "") then { _arg } else { "" };
            if !(_key in _items) exitWith {
                ["TALK", format ["вещь не выдана: %1 у %2 (нет в списке)", [_key, 24] call NF_fnc_talkClean, _id]] call NF_fnc_log;
            };
            private _classes = ((_cfg get "items") get _key) select { isClass (configFile >> "CfgWeapons" >> _x) };
            if (_classes isEqualTo []) exitWith {};
            _u setVariable ["NF_talkGiven", (_u getVariable ["NF_talkGiven", 0]) + 1];
            [_pl, _classes select 0] remoteExec ["NF_fnc_talkGiveLocal", _pl];
        };
        case "join": {
            [_u] call NF_fnc_obFree;
            _u setVariable ["NF_talkFollowUntil", 0];
            _u setVariable ["NF_talkLeaveTo", []];
            [[_u], "joinSilent", (group _pl)] call NF_fnc_netCall;
            _u setVariable ["NF_talkJoined", true, true];
        };
        case "leave": {
            // гражданский уходит в сторону дома (напуганный — бегом); военный просто возвращается к своим делам
            [_u] call NF_fnc_obFree;
            _u setVariable ["NF_talkFollowUntil", 0];
            if ((_u call NF_fnc_talkSide) == "CIV" || {isNil { (group _u) getVariable "A3W_gen" } && {!([_u] call NF_fnc_isPlayerGroup)}}) then {
                private _home = _u getVariable ["NF_home", _u getVariable ["NF_talkHome", getPosATL _u]];
                if ((_u distance2D _home) < 30) then { _home = _u getPos [80 + random 40, (_pl getDir _u) - 30 + random 60] };
                _u setVariable ["NF_talkLeaveTo", _home];
                _u setVariable ["NF_talkLeaveFast", (_u getVariable ["NF_mood", 0]) < -0.3];
            };
        };
        case "mood": {
            private _d = ((_num max -0.3) min 0.3);
            private _m = (((_u getVariable ["NF_mood", 0]) + _d) max -1) min 1;
            _u setVariable ["NF_mood", (round (_m * 100)) / 100, true];
        };
        default {
            ["TALK", format ["неизвестное действие у %1", _id]] call NF_fnc_log;
        };
    };
    ["TALK", format ["действие: %1 %2 у %3", _name, if (_arg isEqualType 0) then { _num } else { "" }, _id]] call NF_fnc_log;
};

// [медик, раненый] — полное лечение там, где раненый локален (ACE Medical или ванильный урон)
NF_fnc_talkHealLocal = {
    params [["_med", objNull, [objNull]], ["_t", objNull, [objNull]]];
    if (isNull _t || {!local _t}) exitWith {};
    if (!isNil "ace_medical_treatment_fnc_fullHealLocal") then {
        [_med, _t] call ace_medical_treatment_fnc_fullHealLocal;
    };
    _t setDamage 0;
};

// [игрок, класс] — там, где игрок локален: положить вещь (карту — сразу в слот, если он пуст; не влезло — на землю)
NF_fnc_talkGiveLocal = {
    params [["_pl", objNull, [objNull]], ["_cls", "", [""]]];
    if (isNull _pl || {!local _pl} || {!isClass (configFile >> "CfgWeapons" >> _cls)}) exitWith {};
    if (_cls == "ItemMap" && {!("ItemMap" in (assignedItems _pl))}) exitWith { _pl linkItem _cls };
    if (_pl canAdd _cls) exitWith { _pl addItem _cls };
    private _holder = createVehicle ["GroundWeaponHolder", getPosATL _pl, [], 0.5, "CAN_COLLIDE"];
    _holder addItemCargoGlobal [_cls, 1];
};

// =====================================================================================================================
// Сервер: запасной режим — заготовленные ответы по ключевым словам, настроению и тем же фактам
// =====================================================================================================================
NF_fnc_talkFallback = {
    params ["_id", "_seq"];
    private _p = NF_talk_pending getOrDefault [_id, createHashMap];
    if ((_p getOrDefault ["seq", -1]) != _seq || {_p getOrDefault ["done", true]}) exitWith {};
    private _u = _p get "unit";
    private _pl = _p get "player";
    if (isNull _u || {!alive _u} || {isNull _pl}) exitWith {};
    ([_u, _pl, _p get "text", _p get "fx", _p get "marks", _p getOrDefault ["armed", false]] call NF_fnc_talkCanned) params ["_say", "_acts"];
    [_id, _seq, _say, _acts, true] call NF_fnc_talkReply;
};

// [NPC, игрок, текст игрока, памятка фактов, посты] → [реплика, действия]
NF_fnc_talkCanned = {
    params ["_u", "_pl", "_text", "_fx", "_marks", ["_armed", false]];
    private _t = _text call NF_fnc_talkLower;
    private _has = { (_this findIf { (_t find _x) >= 0 }) >= 0 };
    private _mood = _u getVariable ["NF_mood", 0];
    private _civ = (_u call NF_fnc_talkSide) == "CIV";
    private _role = _u getVariable ["NF_npcRole", "civilian"];
    private _name = _u getVariable ["NF_npcName", name _u];
    private _job = _u getVariable ["NF_npcJob", ""];
    private _town = _u getVariable ["NF_npcTown", ""];
    ([_u, _pl, _marks] call NF_fnc_talkCan) params ["_can"];
    private _posts = _fx getOrDefault ["posts", []];
    private _say = "";
    private _acts = [];

    // приказ: решает та же проверка, что и для нейросети
    private _order = _text call NF_fnc_obParse;
    if (_order isNotEqualTo []) exitWith {
        _order params ["_key", "_arg"];
        if (_key == "stop") exitWith { ["Понял.", [["stop", 0]]] };
        private _ok = ([_u, _pl, _armed] call NF_fnc_obJudge) select 0;
        if !(_key in _ok) exitWith {
            private _no = switch (_u call NF_fnc_obClass) do {
                case "civ": { ["Никуда я не пойду и слушать вас не обязан никто.", "Нет. Делайте что хотите."] };
                case "captive": { ["Я тебе не солдат.", "Обойдёшься."] };
                case "squad": { ["Сейчас не могу, командир."] };
                default { ["У меня свой командир.", "Не твой приказ — не мне выполнять."] };
            };
            [selectRandom _no, []]
        };
        private _yes = switch (_ok get _key) do {
            case "fear": { ["Хорошо, хорошо… только уберите ствол.", "Делаю, делаю, не стреляйте."] };
            case "squad": { ["Есть, командир.", "Понял."] };
            case "duty": { ["Ладно, недолго.", "Сделаю."] };
            default { ["Хорошо.", "Ладно, как скажете."] };
        };
        [selectRandom _yes, [[_key, _arg]]]
    };

    private _uPos = getPosATL _u;
    private _frontLine = _fx getOrDefault ["front", ""];
    if (_frontLine == "") then {
        private _nearT = _uPos call NF_fnc_nearestTown;
        _frontLine = format ["Мы у %1 (%2).", _nearT select 0, [_uPos, _nearT select 2] call NF_fnc_talkWhere];
    };
    private _noPostsLine = _fx getOrDefault ["noPosts", "В ближайшей округе постов противника не видно."];

    switch (true) do {
        case (_role == "squad"): {
            _say = switch (true) do {
                case (["кто ты", "как зовут", "имя"] call _has): { format ["%1, командир. %2.", _name, _job] };
                case (["солдат", "патрул", "пост", "враг", "противник"] call _has): {
                    if (_posts isNotEqualTo []) then { format ["Докладываю: %1.", _posts select 0] } else { _noPostsLine }
                };
                case (["фронт", "лини", "передов", "обстановк"] call _has): { _frontLine };
                case (["погод", "ветер", "дожд", "туман"] call _has && {"wx" in _fx}): { _fx get "wx" };
                default { selectRandom ["Есть, командир. Готов выполнять.", "Принял, командир. Держусь в строю.", "На связи, командир. В строю, замечаний нет."] };
            };
        };
        case (_role == "ops"): {
            ([getPosATL _pl, NF_talk_cfg get "playerSide"] call NF_fnc_talkHqFacts) params ["_hqList"];
            _say = switch (true) do {
                case (["вертол", "борт", "эвакуац", "десант", "воздух", "вылет"] call _has): {
                    private _i = _hqList findIf { (_x find "Борт") == 0 || {(_x find "Транспортная") == 0} };
                    if (_i >= 0) then { _hqList select _i } else { format ["Свободных бортов в воздухе у вашего квадрата нет; аэродром базы — %1.", _fx getOrDefault ["base", _frontLine]] }
                };
                case (["флот", "корабл", "катер", "мор", "берег"] call _has): {
                    private _i = _hqList findIf { (_x find "Флот") == 0 };
                    if (_i >= 0) then { _hqList select _i } else { "Корабли на дежурстве у базы ВМБ Кейп-Перон; уточнение координат — через минуту." }
                };
                case (["групп", "войск", "подкреп", "сосед", "свои"] call _has): {
                    private _gs = _hqList select { (_x find "Своя группа") == 0 };
                    if (_gs isNotEqualTo []) then { (_gs select [0, 2]) joinString " " } else { _hqList param [0, _frontLine] }
                };
                case (["погод", "прогноз", "метео", "туман", "дожд"] call _has): {
                    private _i = _hqList findIf { (_x find "Метеосводка") == 0 };
                    if (_i >= 0) then { _hqList select _i } else { _fx getOrDefault ["wx", _frontLine] }
                };
                default {
                    ((_hqList select { (_x find "Отвечай по существу") != 0 }) select [0, 2]) joinString " "
                };
            };
        };
        case (["кто ты", "ты кто", "как зовут", "как тебя", "имя", "представ"] call _has): {
            _say = if (_civ) then {
                if (_mood < -0.3) then { "А тебе зачем? Живу я тут, и всё." } else { format ["%1. %2, здешний, район %3.", _name, _job, _town] }
            } else {
                format ["%1, %2.", _name, _job]
            };
        };
        case (["солдат", "патрул", "блокпост", "пост", "враг", "противник", "восточ", "военн", "войск"] call _has): {
            if (_posts isEqualTo []) then {
                _say = _noPostsLine;
            } else {
                if (_mood < -0.2 && {_civ}) then {
                    _say = "Лишнего говорить не буду — сами смотрите по сторонам.";
                } else {
                    _say = format ["Видел. %1.", (_posts select [0, 2]) joinString "; "];
                    if ("mark" in _can) then { _acts pushBack ["mark", 2 min (count _posts)] };
                };
            };
        };
        case (["дорог", "пройти", "добрат", "как попасть", "в какой сторон", "где находит", "далеко ли"] call _has): {
            // город из текста (по умолчанию Леонора — NF_towns select 2)
            private _dest = NF_towns select (2 min ((count NF_towns) - 1));
            { if ((_t find ((_x select 0) call NF_fnc_talkLower)) >= 0) exitWith { _dest = _x } } forEach NF_towns;
            _say = format ["%1 — %2.", _dest select 0, [_uPos, _dest select 1] call NF_fnc_talkWhere];
            if (_mood > -0.3) then { _say = _say + " " + _frontLine };
        };
        case (["фронт", "лини", "передов", "обстановк"] call _has): {
            _say = _frontLine;
        };
        case (["погод", "прогноз", "дожд", "ветер", "туман"] call _has && {"wx" in _fx}): {
            _say = _fx get "wx";
        };
        case (["машин", "транспорт", "колёс", "колес", "подвез"] call _has): {
            _say = _fx getOrDefault ["car", format ["Ближайшие машины — у %1.", (_uPos call NF_fnc_nearestTown) select 0]];
        };
        case (["баз", "штаб", "аэродром", "свои"] call _has && {"base" in _fx}): {
            _say = _fx get "base";
        };
        case (["помощ", "помог", "ранен", "врач", "лечи", "перевяж", "аптеч", "бинт", "вод", "еда", "поесть", "голод"] call _has): {
            if ("heal" in _can) then {
                _say = "Сейчас осмотрю и перевяжу. Не дёргайтесь.";
                _acts pushBack ["heal", 0];
            } else {
                if ("give" in _can && {_mood > -0.2}) then {
                    _say = "Возьми аптечку. Больше при себе нет.";
                    _acts pushBack ["give", "medkit"];
                } else {
                    private _hosp = ["", 1e9, [0, 0]];
                    if (!isNil "SX_poi") then {
                        {
                            if ((_x select 0) == "hospital") then {
                                private _hd = _uPos distance2D (_x select 2);
                                if (_hd < (_hosp select 1)) then { _hosp = [_x select 1, _hd, _x select 2] };
                            };
                        } forEach SX_poi;
                    };
                    _say = if ((_hosp select 0) != "") then {
                        format ["Медикаментов при себе нет. Ближайший медпункт — %1 (%2).", _hosp select 0, [_uPos, _hosp select 2] call NF_fnc_talkWhere]
                    } else {
                        if (_civ) then { "Перевязать нечем — спросите у военных медиков." } else { format ["Аптечек нет; везите раненого к базе (%1).", _fx getOrDefault ["base", _frontLine]] }
                    };
                };
            };
        };
        case (["привет", "здравств", "добрый", "доброе", "здоров"] call _has): {
            _say = if (_mood < -0.3) then { "Чего надо?" } else { selectRandom ["Здравствуй.", "Доброго дня.", "Здравствуй. Неспокойно сейчас на дорогах."] };
        };
        case (["пока", "прощай", "до свидан", "бывай", "удачи", "иди", "ступай"] call _has): {
            _say = selectRandom ["Бывай.", "Береги себя.", "Удачи на дороге."];
            if ("leave" in _can) then { _acts pushBack ["leave", 0] };
        };
        default {
            _say = if (_civ) then {
                if (_mood < -0.3) then { selectRandom ["Шёл бы ты своей дорогой.", "Не о чем нам говорить."] } else {
                    format ["Мы сейчас %1. %2", _uPos call NF_fnc_placeName, _frontLine]
                }
            } else {
                format ["%1 %2", _fx getOrDefault ["task", format ["%1, %2.", _name, _job]], _frontLine]
            };
        };
    };
    [_say, _acts]
};

// =====================================================================================================================
// Клиент: действие «Поговорить» и окно разговора
// =====================================================================================================================

// на кого смотрит игрок: подходящий собеседник или objNull (условие действия считается каждый кадр — поэтому коротко)
NF_fnc_talkPick = {
    // тот, кто сел в машину по приказу: спутник рядом или пассажир машины, на которую смотрим
    private _veh = objectParent player;
    private _t = cursorObject;
    if (isNull _veh && {_t isKindOf "AllVehicles"} && {!(_t isKindOf "CAManBase")} && {(player distance _t) < (NF_talk_cfg get "distCar")}) then { _veh = _t };
    if (!isNull _veh) exitWith {
        private _crew = crew _veh;
        private _i = _crew findIf { (_x getVariable ["NF_ob", ""]) in ["getin", "follow"] && {[_x, player] call NF_fnc_talkEligible} };
        if (_i < 0 || {(player distance (_crew select _i)) > (NF_talk_cfg get "distClose")}) then { objNull } else { _crew select _i }
    };
    if (isNull _t || {!(_t isKindOf "CAManBase")}) then { _t = cursorTarget };
    if (isNull _t || {(player distance _t) > (NF_talk_cfg get "dist")}) exitWith { objNull };
    if ([_t, player] call NF_fnc_talkEligible) then { _t } else { objNull }
};

// одно действие на игроке; после смены бойца (Team Switch) или возрождения ставится заново
NF_fnc_talkEnsureAction = {
    if (isNull player || {!alive player}) exitWith {};
    private _old = missionNamespace getVariable ["NF_talk_actUnit", objNull];
    private _id = missionNamespace getVariable ["NF_talk_actId", -1];
    if (_old isEqualTo player && {_id in (actionIDs player)}) exitWith {};
    if (!isNull _old && {_id >= 0}) then { _old removeAction _id };
    NF_talk_actId = player addAction ["<t color='#ffe08a'>Поговорить</t>", { [call NF_fnc_talkPick] call NF_fnc_talkOpen }, nil, 5.5, true, true, "",
        "isNull (uiNamespace getVariable ['NF_talk_disp', displayNull]) && {!isNull (call NF_fnc_talkPick)}", 3];
    NF_talk_actUnit = player;
};

// [NPC, вид (0 — игрок, 1 — NPC, 2 — пояснение), текст] → в ленту этого NPC (хранится на юните у клиента)
NF_fnc_talkPush = {
    params ["_npc", "_kind", "_text"];
    if (isNull _npc) exitWith {};
    private _feed = _npc getVariable ["NF_talkFeed", []];
    _feed pushBack [_kind, _text];
    if (count _feed > 40) then { _feed deleteAt 0 };
    _npc setVariable ["NF_talkFeed", _feed];
    private _d = uiNamespace getVariable ["NF_talk_disp", displayNull];
    if (!isNull _d && {(_d getVariable ["nf_npc", objNull]) isEqualTo _npc}) then { call NF_fnc_talkRedraw };
};

// перерисовать ленту: последние реплики, сколько помещается по высоте
NF_fnc_talkRedraw = {
    private _d = uiNamespace getVariable ["NF_talk_disp", displayNull];
    if (isNull _d) exitWith {};
    private _ctrl = _d getVariable ["nf_feed", controlNull];
    private _npc = _d getVariable ["nf_npc", objNull];
    private _lines = +(_npc getVariable ["NF_talkFeed", []]);
    private _max = NF_talk_cfg get "feed";
    if (count _lines > _max) then { _lines = _lines select [(count _lines) - _max, _max] };
    private _who = (_npc getVariable ["NF_npcName", name _npc]) call NF_fnc_talkXml;
    private _maxH = _d getVariable ["nf_feedH", 0.3];
    private _build = {
        (_lines apply {
            _x params ["_k", "_t"];
            switch (_k) do {
                case 0: { format ["<t color='#9fd0ff'>Вы:</t> %1", _t call NF_fnc_talkXml] };
                case 1: { format ["<t color='#ffe08a'>%1:</t> %2", _who, _t call NF_fnc_talkXml] };
                default { format ["<t color='#9a9a9a'>%1</t>", _t call NF_fnc_talkXml] };
            }
        }) joinString "<br/>"
    };
    _ctrl ctrlSetStructuredText parseText (call _build);
    while {(ctrlTextHeight _ctrl) > _maxH && {count _lines > 1}} do {
        _lines deleteAt 0;
        _ctrl ctrlSetStructuredText parseText (call _build);
    };
};

// заголовок (имя, занятие, город) и строка состояния
NF_fnc_talkStatus = {
    private _d = uiNamespace getVariable ["NF_talk_disp", displayNull];
    if (isNull _d) exitWith {};
    private _npc = _d getVariable ["nf_npc", objNull];
    private _title = _d getVariable ["nf_title", controlNull];
    private _status = _d getVariable ["nf_status", controlNull];
    if (!isNull _npc) then {
        private _job = _npc getVariable ["NF_npcJob", ""];
        private _town = _npc getVariable ["NF_npcTown", ""];
        _title ctrlSetText format ["%1%2%3", _npc getVariable ["NF_npcName", name _npc],
            if (_job == "") then { "" } else { " — " + _job }, if (_town == "") then { "" } else { ", " + _town }];
    };
    private _wait = (missionNamespace getVariable ["NF_talk_waitTok", -1]) >= 0;
    _status ctrlSetText (switch (true) do {
        case (_wait): { "… думает" };
        case (missionNamespace getVariable ["NF_talk_canned", false]): { "Служба разговоров не отвечает — короткие ответы без нейросети · Esc — уйти" };
        default { "Enter — сказать · Esc — уйти" };
    });
    _status ctrlSetTextColor ([[0.6, 0.6, 0.6, 1], [1, 0.85, 0.4, 1]] select _wait);
};

// [окно, текст] — отправить реплику (текст пуст — берётся из поля ввода)
NF_fnc_talkSend = {
    params [["_d", displayNull, [displayNull]], ["_txt", "", [""]]];
    if (isNull _d) exitWith {};
    private _edit = _d getVariable ["nf_edit", controlNull];
    private _npc = _d getVariable ["nf_npc", objNull];
    private _fromEdit = _txt == "";
    if (_fromEdit) then { _txt = ctrlText _edit };
    _txt = [_txt, NF_talk_cfg get "maxText"] call NF_fnc_talkClean;
    if (_txt == "" || {isNull _npc}) exitWith {};
    if ((missionNamespace getVariable ["NF_talk_waitTok", -1]) >= 0) exitWith {};      // ещё ждём ответа на прошлую реплику
    if (_fromEdit) then { _edit ctrlSetText "" };
    NF_talk_tok = (missionNamespace getVariable ["NF_talk_tok", 0]) + 1;
    NF_talk_waitTok = NF_talk_tok;
    [_npc, 0, _txt] call NF_fnc_talkPush;
    call NF_fnc_talkStatus;
    [player, _npc, _txt, (currentWeapon player) != "" && {!(weaponLowered player)}, [_npc] call NF_fnc_obAim] remoteExec ["NF_fnc_talkAsk", 2];
    // ответа нет — NPC «молчит»; поздний ответ всё равно будет показан
    [NF_talk_waitTok, _npc] spawn {
        params ["_tok", "_npc"];
        uiSleep (NF_talk_cfg get "waitClient");
        if ((missionNamespace getVariable ["NF_talk_waitTok", -1]) isEqualTo _tok) then {
            NF_talk_waitTok = -1;
            [_npc, 2, "(молчит и пожимает плечами)"] call NF_fnc_talkPush;
            call NF_fnc_talkStatus;
        };
    };
    ctrlSetFocus _edit;
};

// [NPC, реплика, запасной режим, NPC уходит] — ответ с сервера: в ленту и в чат
NF_fnc_talkShow = {
    if (!hasInterface) exitWith {};
    params [["_npc", objNull, [objNull]], ["_text", "", [""]], ["_canned", false, [false]], ["_end", false, [false]]];
    if (isNull _npc) exitWith {};
    _text = [_text, NF_talk_cfg get "maxReply"] call NF_fnc_talkClean;
    systemChat format ["%1: %2", _npc getVariable ["NF_npcName", name _npc], _text];
    private _d = uiNamespace getVariable ["NF_talk_disp", displayNull];
    if (!isNull _d && {(_d getVariable ["nf_npc", objNull]) isEqualTo _npc}) then {
        NF_talk_waitTok = -1;
        NF_talk_canned = _canned;
    };
    [_npc, 1, _text] call NF_fnc_talkPush;
    call NF_fnc_talkStatus;
    if (_end && {!isNull _d} && {(_d getVariable ["nf_npc", objNull]) isEqualTo _npc}) then {
        [_d] spawn {
            params ["_d"];
            uiSleep 3;
            if (!isNull _d) then { _d closeDisplay 2 };
        };
    };
};

// [[слово, позиция], ...], «со слов местного» — метки на карте игрока, живут NF_talk_cfg "markLife" секунд
NF_fnc_talkMarks = {
    if (!hasInterface) exitWith {};
    params [["_list", [], [[]]], ["_who", "", [""]]];
    private _names = [];
    {
        _x params [["_word", "пост", [""]], ["_pos", [0, 0, 0], [[]]]];
        NF_talk_mkN = (missionNamespace getVariable ["NF_talk_mkN", 0]) + 1;
        private _mk = createMarkerLocal [format ["NF_talk_mk_%1", NF_talk_mkN], _pos];
        _mk setMarkerTypeLocal "mil_warning";
        _mk setMarkerColorLocal "ColorEAST";
        _mk setMarkerSizeLocal [0.7, 0.7];
        _mk setMarkerTextLocal format ["%1 (%2)", [_word, 40] call NF_fnc_talkClean, [_who, 40] call NF_fnc_talkClean];
        _names pushBack _mk;
    } forEach _list;
    if (_names isEqualTo []) exitWith {};
    systemChat format ["На карте отмечено: %1 (%2, неточно)", count _names, _who];
    [_names] spawn {
        params ["_names"];
        sleep (NF_talk_cfg get "markLife");
        { deleteMarkerLocal _x } forEach _names;
    };
};

// окно закрыто: отпустить NPC
NF_fnc_talkClosed = {
    params [["_closed", displayNull, [displayNull]]];
    private _d = uiNamespace getVariable ["NF_talk_disp", displayNull];
    if (!isNull _closed && {_closed isNotEqualTo _d}) exitWith {      // закрылось прежнее окно, новое уже открыто
        private _old = _closed getVariable ["nf_npc", objNull];
        if (!isNull _old) then { [_old] remoteExec ["NF_fnc_talkRelease", 2] };
    };
    private _npc = if (isNull _d) then { objNull } else { _d getVariable ["nf_npc", objNull] };
    uiNamespace setVariable ["NF_talk_disp", displayNull];
    NF_talk_waitTok = -1;
    if (!isNull _npc) then { [_npc] remoteExec ["NF_fnc_talkRelease", 2] };
};

// [NPC] — открыть окно разговора
NF_fnc_talkOpen = {
    params [["_npc", objNull, [objNull]]];
    if (!hasInterface || {isNull _npc}) exitWith {};
    if (!isNull (uiNamespace getVariable ["NF_talk_disp", displayNull])) exitWith {};
    private _d = (findDisplay 46) createDisplay "RscDisplayEmpty";
    if (isNull _d) exitWith { systemChat "Разговор: окно не открылось" };
    uiNamespace setVariable ["NF_talk_disp", _d];
    [_d] call NF_fnc_uiWheel;
    NF_talk_waitTok = -1;
    NF_talk_canned = false;

    // окно — в правой половине экрана, чтобы собеседника было видно
    private _w = 0.45 * safezoneW;
    private _h = 0.62 * safezoneH;
    private _x0 = safezoneX + 0.53 * safezoneW;
    private _y0 = safezoneY + 0.2 * safezoneH;
    private _px = 0.008 * safezoneW;
    private _py = 0.01 * safezoneH;
    private _row = 0.04 * safezoneH;
    private _feedH = _h - 4.8 * _row - 7 * _py;

    private _bg = _d ctrlCreate ["RscText", -1];
    _bg ctrlSetPosition [_x0, _y0, _w, _h];
    _bg ctrlSetBackgroundColor [0.05, 0.07, 0.1, 0.9];
    _bg ctrlCommit 0;

    private _title = _d ctrlCreate ["RscText", -1];
    _title ctrlSetPosition [_x0 + _px, _y0 + _py, _w - 2 * _px, _row];
    _title ctrlSetTextColor [1, 0.88, 0.54, 1];
    _title ctrlCommit 0;

    private _y = _y0 + _row + 2 * _py;
    private _feedBg = _d ctrlCreate ["RscText", -1];
    _feedBg ctrlSetPosition [_x0 + _px, _y, _w - 2 * _px, _feedH];
    _feedBg ctrlSetBackgroundColor [0, 0, 0, 0.45];
    _feedBg ctrlCommit 0;

    private _feed = _d ctrlCreate ["RscStructuredText", -1];
    _feed ctrlSetPosition [_x0 + 1.5 * _px, _y + 0.3 * _py, _w - 3 * _px, _feedH - 0.6 * _py];
    _feed ctrlCommit 0;

    _y = _y + _feedH + 0.5 * _py;
    private _status = _d ctrlCreate ["RscText", -1];
    _status ctrlSetPosition [_x0 + _px, _y, _w - 2 * _px, 0.8 * _row];
    _status ctrlSetFontHeight (0.028 * safezoneH);
    _status ctrlCommit 0;

    // быстрые фразы: две строки по две кнопки
    _y = _y + 0.8 * _row + 0.5 * _py;
    private _bw = (_w - 3 * _px) / 2;
    {
        private _b = _d ctrlCreate ["RscButtonMenu", -1];
        _b ctrlSetPosition [_x0 + _px + (_forEachIndex mod 2) * (_bw + _px), _y + (floor (_forEachIndex / 2)) * (_row + 0.5 * _py), _bw, _row];
        _b ctrlSetText _x;
        _b ctrlCommit 0;
        _b setVariable ["nf_text", _x];
        _b ctrlAddEventHandler ["ButtonClick", {
            params ["_c"];
            [ctrlParent _c, _c getVariable ["nf_text", ""]] call NF_fnc_talkSend;
        }];
    } forEach ((NF_talk_cfg get "quick") select [0, 4]);

    _y = _y + 2 * (_row + 0.5 * _py) + 0.5 * _py;
    private _sendW = 0.1 * safezoneW;
    private _edit = _d ctrlCreate ["RscEdit", -1];
    _edit ctrlSetPosition [_x0 + _px, _y, _w - 3 * _px - _sendW, _row];
    _edit ctrlSetBackgroundColor [0, 0, 0, 0.7];
    _edit ctrlCommit 0;

    private _ok = _d ctrlCreate ["RscButtonMenu", -1];
    _ok ctrlSetPosition [_x0 + _w - _px - _sendW, _y, _sendW, _row];
    _ok ctrlSetText "Сказать";
    _ok ctrlCommit 0;

    _d setVariable ["nf_npc", _npc];
    _d setVariable ["nf_title", _title];
    _d setVariable ["nf_feed", _feed];
    _d setVariable ["nf_feedH", _feedH - 0.6 * _py];
    _d setVariable ["nf_status", _status];
    _d setVariable ["nf_edit", _edit];
    _ok ctrlAddEventHandler ["ButtonClick", { [ctrlParent (_this select 0)] call NF_fnc_talkSend }];
    _edit ctrlAddEventHandler ["KeyDown", {
        params ["_c", "_key"];
        if (_key in [28, 156]) then { [ctrlParent _c] call NF_fnc_talkSend; true } else { false }
    }];
    _d displayAddEventHandler ["Unload", { [_this select 0] call NF_fnc_talkClosed }];

    [player, _npc] remoteExec ["NF_fnc_talkBegin", 2];
    call NF_fnc_talkStatus;
    call NF_fnc_talkRedraw;
    ctrlSetFocus _edit;

    // слежение: собеседник погиб, ушёл или игрок отошёл — окно закрывается; заголовок обновляется, когда сервер создал личность
    [_d, _npc] spawn {
        params ["_d", "_npc"];
        while {!isNull _d} do {
            if (isNull _npc || {!alive _npc} || {!alive player} || {(player distance _npc) > (NF_talk_cfg get "distClose")}) exitWith {
                _d closeDisplay 2;
            };
            call NF_fnc_talkStatus;
            uiSleep 0.5;
        };
    };
};

// =====================================================================================================================
// Запуск
// =====================================================================================================================
if (isServer) then {
    NF_talk_npcs = createHashMap;          // id → юнит
    NF_talk_counters = createHashMap;      // «civ_Leonora» → последний выданный номер
    NF_talk_pending = createHashMap;       // id → последняя реплика игрока, ждущая ответа
    NF_talk_held = [];                     // NPC, которые стоят и слушают
    NF_talk_fb = false;                    // запасной режим (служба Python молчит)
    NF_talk_kills = createHashMap;         // город → сколько гражданских убила группа игрока рядом с ним
    NF_talk_killsAll = 0;
    // метка этой игры: по ней Python отличает новый запуск миссии от продолжения
    NF_talk_game = format ["g%1_%2", (systemTime select [0, 6]) joinString "", floor (random 100000)];

    // слухи: гражданских, убитых группой игрока, считаем по городам
    addMissionEventHandler ["EntityKilled", {
        params ["_killed", "_killer", "_instigator"];
        if (!(_killed isKindOf "CAManBase") || {(getNumber (configOf _killed >> "side")) != 3}) exitWith {};
        if (isNull _instigator) then { _instigator = _killer };
        if (isNull _instigator || {!([_instigator] call NF_fnc_isPlayerGroup)}) exitWith {};
        private _town = ((getPosATL _killed) call NF_fnc_nearestTown) select 0;
        NF_talk_kills set [_town, (NF_talk_kills getOrDefault [_town, 0]) + 1];
        NF_talk_killsAll = NF_talk_killsAll + 1;
        ["TALK", format ["группа игрока убила гражданского у %1 (всего %2)", _town, NF_talk_killsAll]] call NF_fnc_log;
    }];

    // страховка: отпустить NPC, если окно не сообщило о закрытии (игрок погиб, ушёл, долго молчит)
    [] spawn {
        while {true} do {
            NF_talk_held = NF_talk_held select { !isNull _x };
            {
                private _u = _x;
                if (isNull _u || {!alive _u}) then {
                    NF_talk_held = NF_talk_held - [_u];
                } else {
                    private _pl = _u getVariable ["NF_talkWith", objNull];
                    if (isNull _pl || {!alive _pl} || {(_pl distance _u) > ((NF_talk_cfg get "distClose") + 4)}
                        || {(time - (_u getVariable ["NF_talkHeldT", 0])) > (NF_talk_cfg get "holdMax")}) then { [_u] call NF_fnc_talkRelease };
                };
            } forEach (+NF_talk_held);
            sleep 5;
        };
    };
    ["TALK", format ["модуль разговоров готов (игра %1)", NF_talk_game]] call NF_fnc_log;
};

if (hasInterface) then {
    [] spawn {
        waitUntil { sleep 1; !isNull player };
        while {true} do {
            call NF_fnc_talkEnsureAction;
            sleep 5;
        };
    };
};
