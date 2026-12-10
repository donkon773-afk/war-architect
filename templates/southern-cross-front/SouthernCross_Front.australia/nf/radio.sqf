// «Южный крест · Фронт» — связь: каналы эфира, вышки, перехват. Грузится на сервере и на клиенте.
// Контракт — docs/SOUTHERN_CROSS_FRONT.md. Окно рации игрока — radio_ui.sqf.
// Устройство файла: настройки → общие функции (сервер и клиент) → клиентская часть (hasInterface) → серверная часть (isServer).
// В одиночной игре это одна машина, поэтому повторная загрузка файла ничего не делает.
if (!isNil "NF_radioLoaded") exitWith {};
NF_radioLoaded = true;

// ---------------------------------------------------------------- настройки
NF_radio_cfg = createHashMapFromArray [
    // вышки (карта 40 км, секторы в 4–5 км, базы в 18 км)
    ["towers",          22],       // сколько вышек связи на карте
    ["towerSpacing",    3800],     // м: минимальное расстояние между вышками
    ["towerFrontWant",  6],        // столько вышек стараемся взять у линии фронта
    ["towerFrontNear",  4500],     // м: «у линии фронта» — ближе стольких метров до чужой клетки
    ["towerScanRadius", 1500],     // м: ищем вышки карты только вокруг NF_towns и SX_poi
    ["towerMinHeight",  12],       // м: объекты карты ниже — не вышки (антенны на крышах)
    ["towerClasses",    ["Land_TTowerBig_2_F", "Land_TTowerBig_1_F", "Land_Communication_F"]],   // чем достраиваем недостающие
    // куски имён моделей объектов карты, которые считаем вышками (нижний регистр), и исключения
    ["towerModels",     ["vysilac_fm", "vysilac_vez", "telek1", "a_tvtower_base", "com_tower", "ttowerbig", "communication_f", "transmitter", "radiotower", "radio_tower"]],
    ["towerModelsSkip", ["ruin", "budova", "chodba"]],
    // запасные точки на суше Австралии: вышка ставится на самой высокой суше в радиусе spareRadius
    ["spare",           [
        [6200, 18400], [4200, 15100], [9600, 21300], [8800, 26300], [12700, 27600], [13400, 21500], [9400, 13900], [15400, 16200],
        [19200, 16500], [18100, 21800], [19600, 24100], [22100, 25600], [22200, 19300], [20900, 12900], [24900, 13100], [27400, 17000]
    ]],
    ["spareExtra",      [
        [10300, 19900], [15400, 17300], [10500, 27300], [16100, 33300], [20400, 28700], [22100, 21800], [24800, 16000], [26200, 11200],
        [27600, 12200], [26700, 28000], [30900, 20000], [31200, 11300], [33600, 13100], [36400, 12900], [38000, 20200], [32100, 29800]
    ]],
    ["spareRadius",     900],
    // захват вышки
    ["captureTick",     20],       // с: шаг проверки
    ["captureRadius",   120],      // м: свои должны стоять в этом радиусе
    ["captureClear",    150],      // м: чужих не должно быть в этом радиусе
    ["captureMin",      2],        // бойцов нужно для захвата
    // перехват: шанс = icBase + icOwn × свои вышки − icEnemy × вышки противника, в пределах icMin..icMax
    ["icBase",          0.10],
    ["icOwn",           0.05],
    ["icEnemy",         0.02],
    ["icMin",           0.05],
    ["icMax",           0.75],
    ["icEventsPerMin",  4],        // не больше стольких перехватов в минуту уходит генералам стороны
    ["garbleLow",       0.30],     // шанс ниже — сильные искажения
    ["garbleLowFrac",   0.40],     // доля пропавших слов при сильных искажениях
    ["garbleHidePlace", 0.50],     // при сильных искажениях с этой вероятностью пропадает место и числа
    // зона своей связи (удвоена под масштаб 40 км)
    ["towerRange",      12000],    // м от живой вышки своей стороны
    ["baseRange",       5000],     // м от главной базы своей стороны
    ["armyRange",       3000],     // м от любой группы армий генералов своей стороны
    ["listenRange",     6000],     // м от любой вышки или точки противника: без связи слышен чужой эфир
    // эфир
    ["tapPerTurn",      6],        // радиограмм на генерала за ход (приказы сверх этого в эфир не попадают)
    ["tapWindow",       80],       // с: длина «хода» для этого счётчика
    ["logMax",          120],      // записей в журнале эфира
    ["msgMax",          200],      // символов в сообщении игрока и в say
    ["civMin",          240],      // с: гражданский эфир — не чаще
    ["civMax",          420]       // с: …и не реже
];

// каналы: [ключ, название]
NF_radioChannels = [
    ["cmd", "Командный"], ["inf", "Пехота"], ["arm", "Броня"], ["air", "Авиация"],
    ["art", "Артиллерия"], ["log", "Снабжение"], ["civ", "Гражданский"], ["int", "Перехват"],
    ["bcast", "Вещание"], ["ham", "Любительский"], ["svc", "Службы"],
    ["civ2", "Новости"], ["guard", "Аварийный"], ["atc", "Диспетчер"], ["mar", "Морской"], ["pol", "Полиция"],
    ["res", "Спасатели"], ["cb", "Си-Би"], ["rc", "Красный Крест"], ["pmr", "PMR"], ["sqd", "Группа"], ["gur", "ГУР"]
];
// гражданские каналы: слышны всем, не перехватываются
NF_radioCivil = ["civ", "bcast", "ham", "svc", "civ2", "guard", "atc", "mar", "pol", "res", "cb", "rc", "pmr"];
// сводка в групповые каналы для broadcast.sqf: алиас → базовый канал, если в net.sqf нет отдельной частоты
NF_radioChFallback = createHashMapFromArray [
    ["bcast", "civ"], ["broadcast", "bcast"],
    ["ham", "cb"], ["amateur", "ham"],
    ["svc", "pol"], ["services", "svc"]
];

// позывные: генералы и группы (выбор детерминирован: по номеру генерала и номеру группы)
NF_radioNames = createHashMapFromArray [
    ["genW", ["Заря", "Гранит", "Сокол", "Молот"]],
    ["genE", ["Волга", "Урал", "Беркут", "Гроза"]],
    ["grpW", ["Гром", "Кедр", "Вереск", "Ясень", "Барс", "Рубин", "Тополь", "Комета"]],
    ["grpE", ["Дон", "Таймыр", "Байкал", "Алтай", "Кама", "Орёл", "Памир", "Амур"]]
];

// ---------------------------------------------------------------- общие функции (сервер и клиент)

// ключ канала → название
NF_fnc_radioChName = {
    private _k = _this;
    private _i = NF_radioChannels findIf { (_x select 0) == _k };
    if (_i < 0) then { _k } else { (NF_radioChannels select _i) select 1 }
};

// [сторона, канал] → «Командный», 46,250 МГц — для текстов, которые отсылают игрока на другую сеть
NF_fnc_radioFreqText = {
    params [["_side", "WEST", [""]], ["_ch", "cmd", [""]]];
    private _name = _ch call NF_fnc_radioChName;
    if (isNil "NF_fnc_netKeyOf" || {isNil "NF_fnc_netMHz"}) exitWith { format ["«%1»", _name] };
    private _k = [_side, _ch] call NF_fnc_netKeyOf;
    if (_k == "") exitWith { format ["«%1»", _name] };
    format ["«%1», %2 МГц", _name, ((_k call NF_fnc_netFreq) select 1) call NF_fnc_netMHz]
};

// [текст, число символов] → текст не длиннее (режем по символам, а не по байтам: кириллица двухбайтовая)
NF_fnc_radioCut = {
    params [["_s", "", [""]], ["_n", 200, [0]]];
    private _a = toArray _s;
    if (count _a <= _n) exitWith { _s };
    (toString (_a select [0, _n])) + "…"
};

// [от кого, текст] → строка для показа: «Заря: текст»; если позывной уже есть в тексте — только текст
NF_fnc_radioLine = {
    params [["_from", "", [""]], ["_text", "", [""]]];
    if (_from == "" || {(_text find _from) >= 0}) exitWith { _text };
    format ["%1: %2", _from, _text]
};

// id генерала → позывной («W1» → «Заря»)
NF_fnc_radioGenName = {
    private _id = _this;
    private _list = NF_radioNames get (["genW", "genE"] select ((_id select [0, 1]) == "E"));
    private _n = (parseNumber (_id select [1])) max 1;
    _list select ((_n - 1) mod (count _list))
};

// [id генерала, номер группы] → позывной группы («Гром-12»)
NF_fnc_radioGrpName = {
    params [["_gen", "", [""]], ["_num", 0, [0]]];
    private _list = NF_radioNames get (["grpW", "grpE"] select ((_gen select [0, 1]) == "E"));
    private _k = abs (round _num);
    format ["%1-%2", _list select (_k mod (count _list)), _k]
};

// id генерала → канал его рода войск: роль из NF_genRoles (если её задал orders.sqf), иначе по последней цифре id
NF_fnc_radioGenChannel = {
    private _id = _this;
    private _role = "";
    private _roles = missionNamespace getVariable ["NF_genRoles", 0];
    if (_roles isEqualType createHashMap) then { _role = _roles getOrDefault [_id, ""] };
    if (_roles isEqualType []) then {
        private _i = _roles findIf { _x isEqualType [] && {count _x >= 2} && {(_x select 0) isEqualTo _id} };
        if (_i >= 0) then { _role = (_roles select _i) select 1 };
    };
    if !(_role isEqualType "") then { _role = "" };
    private _ch = switch (toLower _role) do {
        case "infantry"; case "inf"; case "ground": { "inf" };
        case "armor"; case "arm": { "arm" };
        case "air": { "air" };
        case "fires"; case "art"; case "artillery": { "art" };
        default { "" };
    };
    if (_ch == "") then { _ch = ["inf", "arm", "air", "art"] select ((((parseNumber (_id select [1])) max 1) - 1) mod 4) };
    _ch
};

// цель приказа (имя сектора или [x,y]) → «район Перт» / «район 1,2 км СВ от Леоноры»; координаты округляются до сотен метров
NF_fnc_radioPlace = {
    private _to = _this;
    if (isNil "_to") exitWith { "" };
    if (_to isEqualType "") exitWith { if (_to == "") then { "" } else { format ["район %1", _to] } };
    if (_to isEqualType [] && {count _to >= 2} && {(_to select 0) isEqualType 0} && {(_to select 1) isEqualType 0}) exitWith {
        private _p = [(round ((_to select 0) / 100)) * 100, (round ((_to select 1) / 100)) * 100];
        format ["район %1", _p call NF_fnc_placeName]
    };
    ""
};

// сторона → [свои живые вышки, вышки противника, ничьи и уничтоженные]
NF_fnc_towerCount = {
    private _s = _this;
    private _own = 0;
    private _en = 0;
    private _none = 0;
    {
        private _ts = _x getOrDefault ["side", ""];
        if (!(_x getOrDefault ["alive", false]) || {_ts == ""}) then {
            _none = _none + 1;
        } else {
            if (_ts == _s) then { _own = _own + 1 } else { _en = _en + 1 };
        };
    } forEach (missionNamespace getVariable ["NF_towers", []]);
    [_own, _en, _none]
};

// сторона → шанс перехватить радиограмму противника, 0..1
NF_fnc_interceptChance = {
    (_this call NF_fnc_towerCount) params ["_own", "_en"];
    private _c = NF_radio_cfg;
    private _p = (_c get "icBase") + (_c get "icOwn") * _own - (_c get "icEnemy") * _en;
    // передвижные станции и мачты в сети тоже слушают эфир противника
    private _s = _this;
    _p = _p + 0.03 * ({ (_x select 2) == _s && {_x select 5} && {(_x select 1) in ["mobile", "mast", "hq"]} } count (missionNamespace getVariable ["NF_netStations", []]));
    (_p max (_c get "icMin")) min (_c get "icMax")
};

// юнит → 2: есть связь со штабом (net.sqf: рация, станции, рельеф); 1: связи нет, но слышны сети противника; 0: только гражданский эфир
NF_fnc_commState = {
    private _u = _this;
    if (isNull _u || {isNil "NF_fnc_netComm"}) exitWith { 0 };
    if ((_u call NF_fnc_netComm) >= (NF_net_cfg get "qMin")) exitWith { 2 };
    private _foe = (_u call NF_fnc_sideStr) call NF_fnc_enemyOf;
    if (_foe == "") exitWith { 0 };
    private _q = ([_u, _foe, 36.4, "VL", false, true] call NF_fnc_netBest) select 0;
    [0, 1] select (_q >= (NF_net_cfg get "qMin"))
};

// юнит → bool: он в зоне связи со штабом
NF_fnc_commOk = { (_this call NF_fnc_commState) == 2 };

// [текст, шанс перехвата 0..1, место в тексте ""] → искажённый текст: чем меньше шанс, тем больше слов пропало
NF_fnc_radioGarble = {
    params [["_text", "", [""]], ["_p", 0.5, [0]], ["_place", "", [""]]];
    private _c = NF_radio_cfg;
    private _low = _p < (_c get "garbleLow");
    // доля пропавших слов: 40 % при слабом приёме, дальше от 30 % до 5 % при шансе 0.30..0.75
    private _frac = if (_low) then { _c get "garbleLowFrac" } else { (0.30 - (_p - 0.30) * 0.55) max 0.05 };
    private _hide = _low && {(random 1) < (_c get "garbleHidePlace")};
    if (_hide && {_place != ""}) then {
        private _i = _text find _place;
        if (_i >= 0) then { _text = (_text select [0, _i]) + "(неразборчиво)" + (_text select [_i + (count _place)]) };
    };
    private _out = [];
    private _gap = false;
    {
        private _w = _x;
        private _drop = ((random 1) < _frac) || {_hide && {_w regexMatch ".*[0-9]{3,}.*"}};
        if (_drop) then {
            if (!_gap) then { _out pushBack "…"; _gap = true };
        } else {
            _out pushBack _w;
            _gap = false;
        };
    } forEach (_text splitString " ");
    _out joinString " "
};

// [сторона, канал] → ключ частоты из net.sqf с учётом новых гражданских каналов («bcast», «ham», «svc» или прямой ключ частоты «C_…»)
NF_fnc_radioNetKey = {
    params [["_side", "", [""]], ["_ch", "cmd", [""]]];
    if (!isNil "NF_fnc_netFreq" && {(_ch call NF_fnc_netFreq) isNotEqualTo []}) exitWith { _ch };
    private _c = toLower _ch;
    if (_c in ["broadcast", "fm", "radio"]) then { _c = "bcast" };
    if (_c in ["amateur"]) then { _c = "ham" };
    if (_c in ["services", "service", "emergency"]) then { _c = "svc" };
    private _k = if (isNil "NF_fnc_netKeyOf") then { "" } else { [_side, _c] call NF_fnc_netKeyOf };
    if (!isNil "NF_fnc_netFreq" && {_k != ""} && {(_k call NF_fnc_netFreq) isNotEqualTo []}) exitWith { _k };
    private _fb = NF_radioChFallback getOrDefault [_c, ""];
    if (_fb != "" && {!isNil "NF_fnc_netKeyOf"}) then { _k = [_side, _fb] call NF_fnc_netKeyOf };
    if (!isNil "NF_fnc_netFreq" && {_k != ""} && {(_k call NF_fnc_netFreq) isNotEqualTo []}) exitWith { _k };
    // запасные ключи гражданских частот net.sqf
    switch (_c) do {
        case "bcast": { "C_fm" };
        case "ham":   { if (!isNil "NF_fnc_netFreq" && {("C_cb" call NF_fnc_netFreq) isNotEqualTo []}) then { "C_cb" } else { "C_fm" } };
        case "svc":   { if (!isNil "NF_fnc_netFreq" && {("C_pol" call NF_fnc_netFreq) isNotEqualTo []}) then { "C_pol" } else { "C_guard" } };
        default       { _k };
    }
};

// [канал, от кого, текст, сторона] — сообщение в эфир от имени миссии и broadcast.sqf. Гражданский канал слышен всем.
NF_fnc_radioSay = {
    params [["_ch", "cmd", [""]], ["_from", "Штаб", [""]], ["_text", "", [""]], ["_side", "", [""]]];
    if (!isServer) exitWith { _this remoteExec ["NF_fnc_radioSay", 2] };
    if (isNil "NF_fnc_radioEmit") exitWith {};
    private _c = toLower _ch;
    if (_c in ["broadcast", "amateur", "services"]) then { _ch = NF_radioChFallback getOrDefault [_c, _c] };
    private _exact = "";
    if (!isNil "NF_fnc_netFreq" && {(_ch call NF_fnc_netFreq) isNotEqualTo []}) then {
        _exact = _ch;
        if (_side == "") then { _ch = "bcast" };
    };
    [_side, _ch, _from, _text, "", _exact] call NF_fnc_radioEmit;
};

// клиент: приём записи эфира [время суток, сторона, канал, от кого, текст]. Что слышно, решают рация, частота и качество приёма (net.sqf).
NF_fnc_radioRecv = {
    params [["_e", [], [[]]]];
    if (!hasInterface || {count _e < 5} || {isNull player}) exitWith {};
    _e params ["_t", "_side", "_ch", "_from", "_text", ["_exact",""],["_ticket",[]]];
    private _mine = player call NF_fnc_sideStr;
    private _key = "";
    private _out = _text;
    private _hear = true;
    if (_ch == "int") then {
        // сводка радиоразведки штаба: приходит по командной сети, нужна связь
        _key = "INT";
        _hear = _side == _mine && {(missionNamespace getVariable ["NF_commState", 0]) == 2};
    } else {
        _key = if (_exact != "") then {_exact} else {[_side, _ch] call NF_fnc_radioNetKey};
        // командная сеть коалиции дублируется на КВ: слушаем её, когда УКВ не берёт или рация настроена на КВ
        if (_exact == "" && {_key == "W_cmd"} && {NF_rTuned == "W_hf" || {"W_hf" in NF_rMon}}) then {
            private _rx = missionNamespace getVariable ["NF_netRx", createHashMap];
            private _vhf = (_rx getOrDefault ["W_cmd", 0]) >= (NF_net_cfg get "qMin") && {NF_rTuned == "W_cmd" || {"W_cmd" in NF_rMon}};
            if (!_vhf) then { _key = "W_hf" };
        };
        private _rec = _key call NF_fnc_netFreq;
        if (_rec isEqualTo []) exitWith { _hear = false };
        private _q = (missionNamespace getVariable ["NF_netRx", createHashMap]) getOrDefault [_key, 0];
        if (_ch == "sqd") then { _q = 1 };
        if (_q < (NF_net_cfg get "qMin")) exitWith { _hear = false };
        // активность в эфире запоминается для сканера, даже если частота не выбрана
        if (!isNil "NF_rActive") then { NF_rActive set [_key, time] };
        private _on = _key in (missionNamespace getVariable ["NF_rMon", []]) || {_key == (missionNamespace getVariable ["NF_rTuned", "W_cmd"])};
        if (!_on) exitWith { _hear = false };
        if ((_rec select 2) == (_mine call NF_fnc_enemyOf) && {(_rec select 5) == "enc"}) then {
            _from = "";
            _out = format ["‹шифрованная передача, %1 с›", 3 + floor ((count (toArray _text)) / 14)];
        } else {
            // чем хуже приём, тем больше пропусков
            if (_q < 0.75) then { _out = [_text, 0.12 + _q * 0.75] call NF_fnc_radioGarble };
        };
    };
    if (!_hear || {_out == ""}) exitWith {};
    if (count _ticket == 2 && {(_ticket select 0) == clientOwner}) then {[player,_ticket select 1,_out] remoteExecCall ["NF_fnc_personalHeard",2]};
    private _msg = [_t, _key, _from, _out];
    if (isNil "NF_fnc_radioUiAdd") then {
        if (isNil "NF_radioPending") then { NF_radioPending = [] };
        NF_radioPending pushBack _msg;
        if (count NF_radioPending > 80) then { NF_radioPending deleteAt 0 };
    } else {
        _msg call NF_fnc_radioUiAdd;
    };
};

// клиент: ответ сервера на отправку сообщения [удалось, текст]
NF_fnc_radioReply = {
    params [["_ok", false, [false]], ["_text", "", [""]]];
    if (!hasInterface) exitWith {};
    if (isNil "NF_fnc_radioUiNote") then {
        systemChat format ["Рация: %1", _text];
    } else {
        [_text, _ok] call NF_fnc_radioUiNote;
    };
};

// ---------------------------------------------------------------- клиент: состояние связи игрока
if (hasInterface) then {
    NF_rActive = createHashMap;                // частота → когда последний раз слышали передачу
    NF_rTuned = "W_cmd";                       // на что настроена рация
    NF_rMon = ["W_cmd", "C_fm", "C_news"];      // дежурный приём
    [] spawn {
        waitUntil { !isNull player && {time > 1} };
        waitUntil { !isNil "NF_mcfg" && {!isNil "NF_fnc_sideStr"} && {!isNil "NF_fnc_basePos"} };
        private _old = -1;
        while {NF_winner == ""} do {
            private _qm = NF_net_cfg get "qMin";
            private _st = if ((missionNamespace getVariable ["NF_netLinkQ", 0]) >= _qm) then { 2 } else {
                [0, 1] select (((missionNamespace getVariable ["NF_netRx", createHashMap]) getOrDefault ["E_inf", 0]) >= _qm)
            };
            NF_commState = _st;
            if (_old >= 0 && {(_old == 2) != (_st == 2)}) then {
                systemChat (["Рация: связь со штабом потеряна.", "Рация: есть связь со штабом."] select (_st == 2));
            };
            _old = _st;
            sleep 5;
        };
    };
};

// ---------------------------------------------------------------- сервер
if (isServer) then {
    NF_towers = [];
    NF_radioLog = [];                    // последние записи эфира: [время суток (ч), сторона, канал, от кого, текст]
    NF_radioTapState = createHashMap;    // генерал → [начало хода, радиограмм за ход, последний текст]
    NF_radioIcState = createHashMap;     // сторона → [начало минуты, перехватов генералам за минуту]

    // запись в журнал эфира и рассылка игрокам
    NF_fnc_radioLogAdd = {
        private _e = _this;
        NF_radioLog pushBack _e;
        private _max = NF_radio_cfg get "logMax";
        if (count NF_radioLog > _max) then { NF_radioLog deleteRange [0, (count NF_radioLog) - _max] };
        [_e] remoteExec ["NF_fnc_radioRecv", 0];
    };

    // [сторона, канал, от кого, текст, место в тексте] — радиограмма: журнал, игроки стороны, попытка перехвата противником
    NF_fnc_radioEmit = {
        params [["_side", "", [""]], ["_ch", "cmd", [""]], ["_from", "", [""]], ["_text", "", [""]], ["_place", "", [""]], ["_exact","",[""]],["_ticket",[],[[]]]];
        if (_text == "") exitWith {};
        [dayTime, _side, _ch, _from, _text, _exact,_ticket] call NF_fnc_radioLogAdd;
        // гражданский канал слышен всем и не «перехватывается»; запись перехвата не перехватывается повторно
        // канал ГУР шифрованный: его не перехватывают (иначе сюжетные реплики уходили бы генералам противника)
        if (_ch in ["int", "gur"] || {_ch in NF_radioCivil} || {!(_side in ["WEST", "EAST"])}) exitWith {};
        private _b = _side call NF_fnc_enemyOf;
        private _p = _b call NF_fnc_interceptChance;
        if ((random 1) >= _p) exitWith {};
        private _chName = _ch call NF_fnc_radioChName;
        private _g = [[_from, _text] call NF_fnc_radioLine, _p, _place] call NF_fnc_radioGarble;
        // игрокам стороны-перехватчика — канал «Перехват»
        [dayTime, _b, "int", format ["Перехват (%1)", _chName], _g] call NF_fnc_radioLogAdd;
        // генералам стороны-перехватчика — событие, но не чаще icEventsPerMin в минуту
        (NF_radioIcState getOrDefault [_b, [-1e6, 0]]) params ["_t0", "_n"];
        if (time - _t0 > 60) then { _t0 = time; _n = 0 };
        if (_n < (NF_radio_cfg get "icEventsPerMin")) then {
            [_b, format ["ПЕРЕХВАТ (%1): %2", _chName, [_g, 170] call NF_fnc_radioCut]] call NF_fnc_eventSide;
            _n = _n + 1;
        };
        NF_radioIcState set [_b, [_t0, _n]];
    };

    // [генерал, глагол, аргументы (hashmap)] — зовётся на КАЖДЫЙ приказ генерала (unscheduled, без sleep): радиограмма в эфир
    NF_fnc_radioTap = {
        params [["_gen", "", [""]], ["_verb", "", [""]], ["_h", createHashMap]];
        _verb = toLower _verb;
        if (_gen == "" || {_verb in ["", "buy"]}) exitWith {};
        if !(_h isEqualType createHashMap) then { _h = createHashMap };
        private _c = NF_radio_cfg;
        private _side = "";
        if ((call NF_fnc_warOn) && {_gen in A3W_gens}) then { _side = (A3W_gens get _gen) getOrDefault ["sideStr", ""] };
        if (_side == "") then { _side = ["WEST", "EAST"] select ((_gen select [0, 1]) == "E") };
        private _me = _gen call NF_fnc_radioGenName;

        // say — текст генерала как есть, в командный канал (в счёт лимита радиограмм не идёт)
        if (_verb == "say") exitWith {
            private _t = _h getOrDefault ["text", ""];
            if !(_t isEqualType "") then { _t = "" };
            _t = [trim _t, _c get "msgMax"] call NF_fnc_radioCut;
            if (_t == "") exitWith {};
            (NF_radioTapState getOrDefault [_gen, [-1e6, 0, ""]]) params ["_t0", "_n", "_last"];
            if (_t == _last) exitWith {};
            NF_radioTapState set [_gen, [_t0, _n, _t]];
            private _ticket = [_gen,_t,_me] call NF_fnc_personalGenReply;
            if (_ticket isNotEqualTo []) then {
                private _chars = toArray _t;
                _t = trim (toString (_chars select [(_chars find 93) + 1]));
            };
            [_side, "cmd", _me, _t, "", "",_ticket] call NF_fnc_radioEmit;
        };

        (NF_radioTapState getOrDefault [_gen, [-1e6, 0, ""]]) params ["_t0", "_n", "_last"];
        if (time - _t0 > (_c get "tapWindow")) then { _t0 = time; _n = 0 };
        if (_n >= (_c get "tapPerTurn")) exitWith {};
        // кому адресован приказ
        private _g = _h getOrDefault ["g", -1];
        private _grp = if (_g isEqualType 0 && {_g >= 0}) then { [_gen, _g] call NF_fnc_radioGrpName } else { "Всем" };
        // где
        private _place = (_h getOrDefault ["to", _h getOrDefault ["at", ""]]) call NF_fnc_radioPlace;
        private _pl = if (_place == "") then { "указанный район" } else { _place };

        private _ch = _gen call NF_fnc_radioGenChannel;
        private _text = "";
        switch (_verb) do {
            case "move":    { _text = format ["%1, я %2: выдвинуться в %3, приём", _grp, _me, _pl] };
            case "attack":  { _text = format ["%1, я %2: атаковать %3, приём", _grp, _me, _pl] };
            case "defend":  { _text = format ["%1, я %2: занять оборону, %3, приём", _grp, _me, _pl] };
            case "patrol":  { _text = format ["%1, я %2: патрулировать %3, приём", _grp, _me, _pl] };
            case "strike":  { _text = format ["%1, я %2: удар по целям, %3, приём", _grp, _me, _pl] };
            case "fire": {
                private _r = _h getOrDefault ["rounds", 0];
                private _add = if (_r isEqualType 0 && {_r > 0}) then { format [", расход %1", round _r] } else { "" };
                _text = format ["%1, я %2: огонь, %3%4, приём", _grp, _me, _pl, _add];
            };
            case "missile": { _text = format ["%1, я %2: пуск, цель — %3, приём", _grp, _me, _pl] };
            case "recon":   { _text = format ["%1, я %2: разведать %3, приём", _grp, _me, _pl] };
            case "lift":    { _text = format ["%1, я %2: переброска в %3, приём", _grp, _me, _pl] };
            case "rtb":     { _text = format ["%1, я %2: возвращаться на базу, приём", _grp, _me]; _place = "" };
            case "hold":    { _text = format ["%1, я %2: стоять на месте, держать позицию, приём", _grp, _me]; _place = "" };
            // снабжение — отдельный канал
            case "supply": {
                _ch = "log";
                private _k = _h getOrDefault ["class", ""];
                if !(_k isEqualType "") then { _k = "" };
                private _nm = if (isNil "NF_econ") then { _k } else { (NF_econ get "names") getOrDefault [_k, _k] };
                _text = format ["Тыл, я %1: заявка на рейс снабжения — %2, приём", _me, _nm];
                _place = "";
            };
            case "depot":   { _ch = "log"; _text = format ["Тыл, я %1: развернуть склад боекомплекта, %2, приём", _me, _pl] };
            case "ammo":    { _ch = "log"; _text = format ["Тыл, я %1: машину снабжения к %2, приём", _me, _grp]; _place = "" };
            case "rearm":   { _ch = "log"; _text = format ["%1, я %2: пополнить боекомплект, приём", _grp, _me]; _place = "" };
            default {};
        };
        if (_text == "") exitWith {};

        if (_text == _last) exitWith { NF_radioTapState set [_gen, [_t0, _n, _last]] };
        NF_radioTapState set [_gen, [_t0, _n + 1, _text]];
        [_side, _ch, _me, _text, _place] call NF_fnc_radioEmit;
    };

    // сторона → текст для сводки генерала (не длиннее 300 символов)
    NF_fnc_radioText = {
        private _s = _this;
        if (NF_towers isEqualTo []) exitWith { "Вышки связи: данные уточняются." };
        private _en = _s call NF_fnc_enemyOf;
        private _own = [];
        private _foe = [];
        private _none = 0;
        {
            private _ts = _x get "side";
            private _p = _x get "pos";
            if (!(_x get "alive") || {_ts == ""}) then {
                _none = _none + 1;
            } else {
                if (_ts == _s) then {
                    _own pushBack format ["№%1 у %2", _x get "id", (_p call NF_fnc_nearestTown) select 0];
                } else {
                    _foe pushBack format ["№%1 [%2,%3]", _x get "id", (round ((_p select 0) / 100)) * 100, (round ((_p select 1) / 100)) * 100];
                };
            };
        } forEach NF_towers;
        private _tail = format [
            "Перехват: наш шанс %1 %3, у противника %2 %3. Захват вышки даёт +%4 %3 к перехвату и расширяет зону связи.",
            round ((_s call NF_fnc_interceptChance) * 100), round ((_en call NF_fnc_interceptChance) * 100), "%",
            round ((NF_radio_cfg get "icOwn") * 100)
        ];
        private _fnc_part = {
            params ["_list", "_names"];
            if (_names && {_list isNotEqualTo []}) then { format ["%1 (%2)", count _list, _list joinString ", "] } else { str (count _list) }
        };
        private _txt = "";
        // сначала полный текст; не влез — без названий своих вышек (координаты чужих важнее: это цели); затем только числа
        {
            _txt = format ["Вышки: наши %1, противника %2, ничьи %3. %4",
                [_own, _x select 0] call _fnc_part, [_foe, _x select 1] call _fnc_part, _none, _tail];
            if (count (toArray _txt) <= 300) exitWith {};
        } forEach [[true, true], [false, true], [false, false]];
        [_txt, 299] call NF_fnc_radioCut
    };

    // [юнит игрока, адресат ("W1".."W4" или "ALL"), текст] — донесение игрока генералам; зовётся с клиента через remoteExec
    NF_fnc_playerMsg = {
        params [["_unit", objNull, [objNull]], ["_to", "ALL", [""]], ["_text", "", [""]], ["_checked", false, [false]],["_link","W_cmd",[""]]];
        if (isNull _unit || {isRemoteExecuted && {remoteExecutedOwner != owner _unit} && {remoteExecutedOwner != 2}}) exitWith {};
        private _receipt = {
            params ["_ok","_why"];
            [_unit,_link,"Рация",_why,"receipt",1] call NF_fnc_rpRecord;
            [_ok,_why] remoteExecCall ["NF_fnc_radioReply",_unit];
        };
        _text = [trim _text, NF_radio_cfg get "msgMax"] call NF_fnc_radioCut;
        if (_text == "") exitWith { [false, "пустое сообщение не отправлено"] call _receipt };
        if (!_checked) then {[_unit,_link,name _unit,_text,"radio",0] call NF_fnc_rpRecord};
        if (!_checked && {!(_unit call NF_fnc_commOk)}) exitWith { [false, "нет связи со штабом"] call _receipt };
        private _side = _unit call NF_fnc_sideStr;
        private _gens = _side call NF_fnc_gensOf;
        if (_gens isEqualTo [] || {isNil "A3W_fnc_event"}) exitWith {
            [false, "штаб не отвечает: командование ещё не развёрнуто"] call _receipt;
        };
        private _dst = if ((toUpper _to) == "ALL") then { _gens } else { _gens select { _x == _to } };
        if (_dst isEqualTo []) exitWith { [false, format ["адресат %1 не на связи", _to]] call _receipt };
        private _call = groupId (group _unit);
        private _where = (getPosATL _unit) call NF_fnc_placeName;
        private _tag = [_unit,_dst,_link] call NF_fnc_personalTag;
        [_dst, format ["ДОНЕСЕНИЕ группы %1 (%2): %3. Если отвечаешь этой группе, начни текст команды say с %4.", _call, _where, _text,_tag]] call A3W_fnc_event;
        private _toName = if (count _dst > 1) then { "Всем" } else { (_dst select 0) call NF_fnc_radioGenName };
        [_side, "cmd", _call, format ["%1, я %2: %3", _toName, _call, _text], _where] call NF_fnc_radioEmit;
        [true, format ["передано (%1). Ответ придёт в командный канал (%2), обычно в течение пары минут.", _toName, [_side, "cmd"] call NF_fnc_radioFreqText]] call _receipt;
        ["RADIO", format ["донесение игрока %1 → %2: %3", _call, _dst joinString ",", _text]] call NF_fnc_log;
    };

    // ---------------- вышки

    // позиция → "WEST" | "EAST" | "": владелец по сетке фронта; если сетки ещё нет — по ближайшему городу
    NF_fnc_radioOwnerAt = {
        private _p = _this;
        private _o = "";
        if (!isNil "NF_fnc_ownerAt") then {
            private _r = _p call NF_fnc_ownerAt;
            if (!isNil "_r" && {_r isEqualType ""}) then { _o = _r };
        };
        if (_o == "" && {!surfaceIsWater _p}) then {
            private _best = 1e9;
            {
                private _d = (_x select 1) distance2D _p;
                if (_d < _best) then { _best = _d; _o = _x select 2 };
            } forEach NF_towns;
        };
        _o
    };

    // [позиция, сторона] → метров до чужой территории (запасной расчёт — по городам противника)
    NF_fnc_radioFrontDist = {
        params ["_p", "_s"];
        private _d = -1;
        if (!isNil "NF_fnc_frontDist") then {
            private _r = [_p, _s] call NF_fnc_frontDist;
            if (!isNil "_r" && {_r isEqualType 0}) then { _d = _r };
        };
        if (_d < 0) then {
            private _best = 1e9;
            { if ((_x select 2) != _s) then { _best = _best min ((_x select 1) distance2D _p) } } forEach NF_towns;
            _d = (_best - 1500) max 0;
        };
        _d
    };

    // [центр [x,y], радиус] → [x,y,0] самой высокой суши в радиусе (сетка 100 м; крутые склоны и дороги — в последнюю очередь) или []
    NF_fnc_radioHilltop = {
        params ["_c0", "_r"];
        private _best = [];
        private _bestH = -1e9;
        for "_dx" from (-_r) to _r step 100 do {
            for "_dy" from (-_r) to _r step 100 do {
                private _p = [(_c0 select 0) + _dx, (_c0 select 1) + _dy];
                if ((_dx * _dx + _dy * _dy) <= (_r * _r) && {!surfaceIsWater _p}) then {
                    private _h = getTerrainHeightASL _p;
                    if (((surfaceNormal _p) select 2) < 0.93 || {isOnRoad _p}) then { _h = _h - 40 };
                    if (_h > _bestH) then { _bestH = _h; _best = [_p select 0, _p select 1, 0] };
                };
            };
        };
        _best
    };

    // вышка (hashmap) → обновить маркер: цвет стороны, подпись
    NF_fnc_radioTowerMark = {
        private _t = _this;
        private _mk = _t get "marker";
        private _alive = _t get "alive";
        private _color = "ColorBlack";
        if (_alive) then {
            _color = switch (_t get "side") do {
                case "WEST": { "ColorWEST" };
                case "EAST": { "ColorEAST" };
                default { "ColorGrey" };
            };
        };
        _mk setMarkerColor _color;
        _mk setMarkerText (if (_alive) then { _t get "name" } else { format ["%1 (уничтожена)", _t get "name"] });
    };

    // выбор и расстановка вышек (scheduled, один раз при старте)
    NF_fnc_radioTowersInit = {
        private _c = NF_radio_cfg;
        private _want = _c get "towers";
        private _space = _c get "towerSpacing";
        private _scanR = _c get "towerScanRadius";

        // 1) якоря поиска (1500 м вокруг NF_towns и SX_poi — не сканируем всю карту 40 км)
        private _anchors = [];
        {
            private _p = _x select 1;
            if (!surfaceIsWater [_p select 0, _p select 1] && {(_anchors findIf { (_x distance2D _p) < 900 }) < 0}) then {
                _anchors pushBack [_p select 0, _p select 1];
            };
        } forEach (missionNamespace getVariable ["NF_towns", []]);
        {
            private _p = _x select 2;
            if (!surfaceIsWater [_p select 0, _p select 1] && {(_anchors findIf { (_x distance2D _p) < 900 }) < 0}) then {
                _anchors pushBack [_p select 0, _p select 1];
            };
        } forEach (missionNamespace getVariable ["SX_poi", []]);

        private _objs = [];
        private _minH = _c get "towerMinHeight";
        private _pat = _c get "towerModels";
        private _skip = _c get "towerModelsSkip";
        {
            private _anc = _x;
            {
                private _bb = boundingBoxReal _x;
                if ((((_bb select 1) select 2) - ((_bb select 0) select 2)) >= _minH) then { _objs pushBackUnique _x };
            } forEach (nearestTerrainObjects [_anc, ["TRANSMITTER"], _scanR, false, true]);
            {
                private _m = toLower ((getModelInfo _x) select 0);
                if ((_pat findIf { _x in _m }) >= 0) then { _objs pushBackUnique _x };
            } forEach (nearestTerrainObjects [_anc, ["HOUSE", "BUILDING"], _scanR, false, true]);
        } forEach _anchors;
        _objs = _objs select {
            private _m = toLower ((getModelInfo _x) select 0);
            alive _x && {(_skip findIf { _x in _m }) < 0}
        };

        // кандидаты: [позиция, объект, владелец клетки, метров до чужой территории]
        private _cands = [];
        {
            private _p = getPosATL _x;
            _p set [2, 0];
            private _o = _p call NF_fnc_radioOwnerAt;
            if (_o in ["WEST", "EAST"]) then { _cands pushBack [_p, _x, _o, [_p, _o] call NF_fnc_radioFrontDist] };
        } forEach _objs;

        private _chosen = [];   // [позиция, объект, владелец]
        private _fnc_free = { params ["_p", "_min"]; (_chosen findIf { ((_x select 0) distance2D _p) < _min }) < 0 };
        private _fnc_count = { private _s = _this; { (_x select 2) == _s } count _chosen };

        // 2) сначала — у линии фронта (не больше двух одной стороны)
        private _frontWant = _c get "towerFrontWant";
        private _idx = [];
        { if ((_x select 3) <= (_c get "towerFrontNear")) then { _idx pushBack [_x select 3, _forEachIndex] } } forEach _cands;
        _idx sort true;
        {
            private _cd = _cands select (_x select 1);
            if (count _chosen < _frontWant && {[_cd select 0, _space] call _fnc_free} && {((_cd select 2) call _fnc_count) < ceil (_frontWant / 2)}) then {
                _chosen pushBack [_cd select 0, _cd select 1, _cd select 2];
            };
        } forEach _idx;

        // 3) затем поровну на территории сторон: каждый раз берём самую удалённую от уже выбранных
        private _quota = ceil (_want / 2);
        {
            private _s = _x;
            private _go = true;
            while { _go && {(_s call _fnc_count) < _quota} && {count _chosen < _want} } do {
                private _best = -1;
                private _bestD = -1;
                {
                    if ((_x select 2) == _s && {[_x select 0, _space] call _fnc_free}) then {
                        private _p = _x select 0;
                        private _d = 1e6;
                        { _d = _d min ((_x select 0) distance2D _p) } forEach _chosen;
                        if (_d > _bestD) then { _bestD = _d; _best = _forEachIndex };
                    };
                } forEach _cands;
                if (_best < 0) then {
                    _go = false;
                } else {
                    private _cd = _cands select _best;
                    _chosen pushBack [_cd select 0, _cd select 1, _cd select 2];
                };
            };
        } forEach ["WEST", "EAST"];
        private _fromMap = count _chosen;

        // 4) не набралось — ставим свои вышки на высотах у запасных точек; сначала стороне, у которой вышек меньше
        private _cls = [_c get "towerClasses"] call NF_fnc_firstClass;
        if (_cls != "" && {count _chosen < _want}) then {
            private _spare = [];   // [вершина, владелец]
            {
                private _top = [_x, _c get "spareRadius"] call NF_fnc_radioHilltop;
                if (_top isNotEqualTo []) then {
                    private _o = _top call NF_fnc_radioOwnerAt;
                    if (_o in ["WEST", "EAST"]) then { _spare pushBack [_top, _o] };
                };
            } forEach ((_c get "spare") + (_c get "spareExtra"));
            {
                private _min = _x;
                private _go = true;
                while { _go && {count _chosen < _want} } do {
                    private _pref = if (("WEST" call _fnc_count) <= ("EAST" call _fnc_count)) then { "WEST" } else { "EAST" };
                    private _i = _spare findIf { (_x select 1) == _pref && {[_x select 0, _min] call _fnc_free} };
                    if (_i < 0) then { _i = _spare findIf { [_x select 0, _min] call _fnc_free } };
                    if (_i < 0) then {
                        _go = false;
                    } else {
                        (_spare deleteAt _i) params ["_p", "_o"];
                        if (!isNil "SX_fnc_landPos") then {
                            private _flat = [_p, 250, 6, 0.3] call SX_fnc_landPos;
                            if (_flat isNotEqualTo []) then { _p = _flat };
                        };
                        private _obj = createVehicle [_cls, _p, [], 0, "CAN_COLLIDE"];
                        [_obj, "setPosATL", [_p select 0, _p select 1, 0]] call NF_fnc_netCall;
                        [_obj, "setVectorUp", [0, 0, 1]] call NF_fnc_netCall;
                        _chosen pushBack [_p, _obj, _o];
                    };
                };
            } forEach [_space, _space / 2, 1200];   // если с полным шагом не набралось — допускаем ближе
        };

        // 5) номера с севера на юг, маркеры, владельцы
        private _mkType = if (isClass (configFile >> "CfgMarkers" >> "loc_Transmitter")) then { "loc_Transmitter" } else { "mil_triangle" };
        private _ord = [];
        { _ord pushBack [-((_x select 0) select 1), _forEachIndex] } forEach _chosen;
        _ord sort true;
        private _towers = [];
        {
            (_chosen select (_x select 1)) params ["_p", "_obj", "_o"];
            private _id = _forEachIndex + 1;
            private _mk = format ["nf_tower_%1", _id];
            deleteMarker _mk;
            createMarker [_mk, _p];
            _mk setMarkerShape "ICON";
            _mk setMarkerType _mkType;
            private _t = createHashMapFromArray [
                ["id", _id], ["pos", _p], ["obj", _obj], ["side", _o], ["marker", _mk],
                ["name", format ["Вышка №%1", _id]], ["alive", true]
            ];
            _t call NF_fnc_radioTowerMark;
            _towers pushBack _t;
            ["RADIO", format ["вышка №%1: %2, %3, владелец %4, %5", _id, _p, _p call NF_fnc_placeName, _o, typeOf _obj]] call NF_fnc_log;
        } forEach _ord;
        NF_towers = _towers;
        publicVariable "NF_towers";
        ["RADIO", format ["вышек %1 (с карты %2, поставлено %3); перехват WEST %4, EAST %5",
            count NF_towers, _fromMap, (count NF_towers) - _fromMap,
            "WEST" call NF_fnc_interceptChance, "EAST" call NF_fnc_interceptChance]] call NF_fnc_log;
    };

    // шаг захвата и проверки вышек (раз в captureTick секунд)
    NF_fnc_radioTowersTick = {
        private _c = NF_radio_cfg;
        private _rIn = _c get "captureRadius";
        private _rOut = _c get "captureClear";
        private _min = _c get "captureMin";
        private _changed = false;
        private _sideName = createHashMapFromArray [["WEST", "коалиции"], ["EAST", "восточного альянса"]];
        {
            private _t = _x;
            if (_t get "alive") then {
                private _obj = _t get "obj";
                private _p = _t get "pos";
                private _name = _t get "name";
                if (isNull _obj || {!alive _obj}) then {
                    private _where = _p call NF_fnc_placeName;
                    // уничтожена: ничья и не работает
                    private _old = _t get "side";
                    _t set ["alive", false];
                    _t set ["side", ""];
                    _t call NF_fnc_radioTowerMark;
                    _changed = true;
                    {
                        [_x, format ["%1 (%2) уничтожена и больше не работает%3. Наш шанс перехвата — %4 %5.",
                            _name, _where, ["", " — это была наша вышка"] select (_x == _old),
                            round ((_x call NF_fnc_interceptChance) * 100), "%"]] call NF_fnc_eventSide;
                    } forEach ["WEST", "EAST"];
                    ["Связь", format ["%1 (%2) уничтожена.", _name, _where]] call NF_fnc_notify;
                    ["RADIO", format ["%1 уничтожена (была %2)", _name, _old]] call NF_fnc_log;
                } else {
                    // кто стоит у вышки: наземные живые бойцы (и экипажи наземной техники)
                    private _w = [0, 0];   // WEST: [в радиусе захвата, в радиусе «чисто»]
                    private _e = [0, 0];
                    {
                        private _men = if (_x isKindOf "CAManBase") then { [_x] } else { crew _x };
                        {
                            if (alive _x) then {
                                private _acc = switch (side (group _x)) do {
                                    case SX_sideW: { _w };
                                    case SX_sideE: { _e };
                                    default { [] };
                                };
                                if (_acc isNotEqualTo []) then {
                                    _acc set [1, (_acc select 1) + 1];
                                    if ((_x distance2D _p) <= _rIn) then { _acc set [0, (_acc select 0) + 1] };
                                };
                            };
                        } forEach _men;
                    } forEach (_p nearEntities [["CAManBase", "LandVehicle"], _rOut]);
                    private _new = "";
                    if ((_w select 0) >= _min && {(_e select 1) == 0}) then { _new = "WEST" };
                    if ((_e select 0) >= _min && {(_w select 1) == 0}) then { _new = "EAST" };
                    private _old = _t get "side";
                    if (_new != "" && {_new != _old}) then {
                        private _where = _p call NF_fnc_placeName;
                        _t set ["side", _new];
                        _t call NF_fnc_radioTowerMark;
                        _changed = true;
                        private _los = _new call NF_fnc_enemyOf;
                        [_new, format ["%1 (%2) захвачена нами: связь надёжнее, наш шанс перехвата — %3 %4.",
                            _name, _where, round ((_new call NF_fnc_interceptChance) * 100), "%"]] call NF_fnc_eventSide;
                        [_los, format ["%1 (%2) захвачена противником: он лучше слышит нашу связь (его шанс перехвата — %3 %4, наш — %5 %4). Вышку стоит вернуть.",
                            _name, _where, round ((_new call NF_fnc_interceptChance) * 100), "%",
                            round ((_los call NF_fnc_interceptChance) * 100)]] call NF_fnc_eventSide;
                        ["Связь", format ["%1 (%2) перешла под контроль %3.", _name, _where, _sideName getOrDefault [_new, _new]]] call NF_fnc_notify;
                        ["RADIO", format ["%1: %2 → %3; перехват WEST %4, EAST %5", _name, _old, _new,
                            "WEST" call NF_fnc_interceptChance, "EAST" call NF_fnc_interceptChance]] call NF_fnc_log;
                    };
                };
            };
        } forEach NF_towers;
        if (_changed) then { publicVariable "NF_towers" };
    };

    // ---------------- гражданский эфир: сводки погоды и реальной обстановки (только если broadcast.sqf и live.sqf выключены)
    NF_fnc_radioCivSay = {
        if (!isNil "SX_fnc_on" && {"broadcast" call SX_fnc_on}) exitWith {};
        if (isNil "NF_towns" || {NF_towns isEqualTo []}) exitWith {};
        (selectRandom NF_towns) params ["_name", "_pos", "_start"];
        private _own = _pos call NF_fnc_radioOwnerAt;
        if !(_own in ["WEST", "EAST"]) then { _own = _start };
        private _who = ["войск коалиции", "войск Восточного блока"] select (_own == "EAST");
        private _wx = "ясно";
        if (overcast > 0.6) then { _wx = "облачно" };
        if (fog > 0.3) then { _wx = "дымка, видимость снижена" };
        if (rain > 0.3) then { _wx = "дождь" };
        private _share = missionNamespace getVariable ["NF_frontShare", createHashMap];
        private _text = switch (floor (random 3)) do {
            case 0: { format ["Сводка погоды: в районе %1 сейчас %2, ветер %3 м/с.", _name, _wx, round (vectorMagnitude wind)] };
            case 1: { format ["Справка по региону: район %1 контролируется силами %2.", _name, _who] };
            default { format ["Обзор обстановки: коалиция удерживает %1 %2 территории материка.", round (100 * (_share getOrDefault ["WEST", 0.5])), "%"] };
        };
        ["", "bcast", "Радио Южного креста", _text, ""] call NF_fnc_radioEmit;
    };

    // запасные служебные сводки (погода на аэродромах из SX_airports; без выдуманных происшествий — закон шины SX)
    NF_fnc_radioCivMisc = {
        if (!isNil "SX_fnc_on" && {"broadcast" call SX_fnc_on}) exitWith {};
        private _aps = missionNamespace getVariable ["SX_airports", []];
        if (_aps isEqualTo []) exitWith {};
        (selectRandom _aps) params ["", "_apName"];
        private _text = format ["Метеосводка аэродрома %1: ветер %2 градусов, %3 м/с, облачность %4 %5.",
            _apName, round windDir, round (vectorMagnitude wind), round (overcast * 100), "%"];
        ["", "svc", format ["%1-вышка", _apName], _text, ""] call NF_fnc_radioEmit;
    };

    // ---------------- запуск
    [] spawn {
        waitUntil { time > 0 && {!isNil "NF_mcfg"} && {!isNil "NF_towns"} && {!isNil "NF_fnc_log"} };
        // ждём сетку фронта (front.sqf публикует NF_frontShare), но не дольше 15 с — иначе владельцы берутся по городам
        private _t0 = time;
        waitUntil { sleep 1; !isNil "NF_frontShare" || {(time - _t0) > 15} };
        [] call NF_fnc_radioTowersInit;
        private _c = NF_radio_cfg;
        private _civNext = time + 60 + (random 60);
        while {NF_winner == ""} do {
            sleep (_c get "captureTick");
            [] call NF_fnc_radioTowersTick;
            // эфир ведут sx\broadcast.sqf и live.sqf: только настоящие события. Запасные сводки погоды — если оба выключены
            private _ext = (!isNil "NF_fnc_liveTick") || {!isNil "SX_fnc_on" && {"broadcast" call SX_fnc_on}};
            if (!_ext && {random 1 < 0.35}) then { [] call NF_fnc_radioCivMisc };
            if (!_ext && {time >= _civNext}) then {
                _civNext = time + (_c get "civMin") + (random ((_c get "civMax") - (_c get "civMin")));
                [] call NF_fnc_radioCivSay;
            };
        };
    };
};
