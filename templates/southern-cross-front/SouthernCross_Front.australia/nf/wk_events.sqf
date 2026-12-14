// WarKit — случайные ситуации и задания из разговоров с мирными. Грузится на сервере и на клиенте после talk.sqf.
// Включается параметром лобби WK_events.
//  • Иногда у мирного жителя есть просьба: пропал родственник, сломалась машина, у дома вооружённые люди, нужна
//    аптечка. Просьба уходит в факты разговора, и житель сам говорит о ней своими словами. Иногда житель сам подходит
//    к игроку и машет рукой.
//  • Игрок отвечает как угодно: «помогу», «ладно, где?», «сделаем», «не могу», «некогда» — сервер понимает согласие
//    и отказ по основам слов, без точных фраз. Согласие — задание с меткой на карте; выполнение проверяет сервер.
//  • На вопросы «видел солдат?», «где враги?», «кто тут стреляет?» житель называет место ближайшего отряда чужой
//    стороны (если он к вам расположен), и на карте появляется метка «слух».
//  • Просьбы «уходи», «спрячься», «иди домой» житель выполняет.
if (!isNil "WK_eventsLoaded") exitWith {};
WK_eventsLoaded = true;

WK_ev_cfg = createHashMapFromArray [
    ["offerP",    0.25],     // шанс, что у собеседника-мирного есть просьба
    ["approach",  [600, 1100]], // с: между жителями, которые сами подходят к игроку
    ["taskLife",  1800],     // с: на выполнение
    ["taskMax",   3],        // заданий одновременно на всех
    ["rumor",     1500],     // м: житель знает об отрядах в этом радиусе
    ["rumorLife", 300],      // с: метка слуха на карте
    ["rep",       3],        // репутация за выполненную просьбу
    ["mood",      0.1]       // настроение города за выполненную просьбу
];
WK_evOn = (if (isNil "SX_fnc_param") then { 1 } else { ["WK_events", 1] call SX_fnc_param }) == 1;
if (!WK_evOn) exitWith { diag_log text "WK|EV|ситуации выключены параметром WK_events" };

// текст → строка из слов через пробел: строчные буквы, ё = е, знаки препинания убраны
WK_fnc_evNorm = {
    private _s = if (isNil "NF_fnc_talkLower") then { toLower _this } else { _this call NF_fnc_talkLower };
    " " + (toString ((toArray _s) apply { if (_x == 1105) then { 1077 } else { if ((_x >= 1072 && {_x <= 1103}) || {_x >= 97 && {_x <= 122}} || {_x >= 48 && {_x <= 57}}) then { _x } else { 32 } } })) + " "
};
// [норм. текст, основы] → есть слово с такой основой, перед которым нет «не»
WK_fnc_evHas = {
    params ["_n", "_stems"];
    _stems findIf { (_n find (" " + _x)) >= 0 && {(_n find (" не " + _x)) < 0} } >= 0
};
WK_evWords = createHashMapFromArray [
    ["yes",    ["помог", "помож", "ладно", "хорошо", "да ", "давай", "сделаем", "сделаю", "соглас", "берем", "берёмся", "возьм", "ок ", "окей", "конечно", "разберем", "разберус", "найдем", "найду", "посмотр", "почин", "выручу", "без проблем"]],
    ["no",     ["нет ", "не могу", "не буду", "некогда", "не до ", "отказ", "занят"]],
    ["intel",  ["солдат", "враг", "противник", "военн", "вооруж", "автомат", "стрел", "отряд", "патрул", "техник", "танк", "видел", "видели", "заметил", "где они", "кто тут", "чужи", "бандит"]],
    ["leave",  ["уход", "уйди", "уезжай", "домой", "спрячь", "укрой", "беги", "прячь", "вали", "проваливай"]]
];
WK_fnc_evIs = { params ["_n", "_kind"]; [_n, WK_evWords get _kind] call WK_fnc_evHas };

// ================= клиент: метки =================
if (hasInterface) then {
    WK_fnc_evMark = {
        params ["_id", "_pos", "_text", ["_color", "ColorYellow"], ["_type", "mil_warning"]];
        private _m = "wk_ev_" + _id;
        deleteMarkerLocal _m;
        createMarkerLocal [_m, _pos];
        _m setMarkerTypeLocal _type;
        _m setMarkerColorLocal _color;
        _m setMarkerTextLocal _text;
    };
    WK_fnc_evUnmark = { deleteMarkerLocal ("wk_ev_" + _this) };
};

if (!isServer) exitWith {};

// ================= сервер =================
WK_evTasks = [];
WK_evSeq = 0;
WK_evTypes = createHashMapFromArray [
    // тип → [просьба для фактов разговора, текст метки, новость при выполнении]
    ["relative", ["Твой родственник ушёл и не вернулся, ты боишься, что он ранен где-то за городом. Попроси найти его и помочь.", "Пропавший житель", "Бойцы нашли раненого жителя и помогли ему"]],
    ["car",      ["Твоя машина сломалась на дороге за городом, а там вещи и документы. Попроси починить её.", "Сломанная машина жителя", "Бойцы починили машину жителю"]],
    ["armed",    ["У дома за городом засели вооружённые люди, грабят и пугают соседей. Попроси прогнать их.", "Вооружённые у дома", "Бойцы прогнали вооружённых людей от домов"]],
    ["medkit",   ["У тебя дома больной, нужна аптечка. Попроси отдать тебе аптечку.", "", "Бойцы отдали жителю аптечку"]]
];
WK_fnc_evTown = {
    private _t = _this getVariable ["NF_npcTown", ""];
    if (_t == "") then { _t = ((getPosATL _this) call NF_fnc_nearestTown) select 0 };
    _t
};
WK_fnc_evPlace = { if (!isNil "SX_fnc_placeText") then { [_this] call SX_fnc_placeText } else { _this call NF_fnc_placeName } };
// точка задания: дорога или дом в кольце от жителя
WK_fnc_evSpot = {
    params ["_from", "_min", "_max", ["_road", true]];
    private _best = [];
    for "_i" from 0 to 9 do {
        private _p = _from getPos [_min + random (_max - _min), random 360];
        if (!surfaceIsWater _p) then {
            private _r = if (_road) then { _p nearRoads 120 } else { nearestObjects [_p, ["House"], 120] };
            if (_r isNotEqualTo []) exitWith { _best = getPosATL (_r select 0) };
            if (_best isEqualTo []) then { _best = _p };
        };
        if (_best isNotEqualTo [] && {_i > 2}) exitWith {};
    };
    _best
};
WK_fnc_evClientsOf = { (units group _this) select { isPlayer _x } };

// просьба житель → задание игроку (по согласию)
WK_fnc_evStart = {
    params ["_pl", "_civ"];
    private _offer = _civ getVariable ["WK_evOffer", ""];
    if (_offer == "") exitWith {};
    if (count WK_evTasks >= (WK_ev_cfg get "taskMax")) exitWith { ["Просьба", "Сейчас у бойцов и так много дел — житель подождёт."] remoteExecCall ["NF_fnc_clientNotify", _pl] };
    _civ setVariable ["WK_evOffer", "done", true];
    WK_evSeq = WK_evSeq + 1;
    private _id = format ["%1", WK_evSeq];
    private _cp = getPosATL _civ;
    private _h = createHashMapFromArray [["id", _id], ["type", _offer], ["grp", group _pl], ["civ", _civ], ["town", _civ call WK_fnc_evTown], ["t0", time], ["objs", []], ["grps", []], ["state", "open"]];
    private _pos = _cp;
    switch (_offer) do {
        case "relative": {
            _pos = [_cp, 300, 900, false] call WK_fnc_evSpot;
            if (_pos isEqualTo []) exitWith {};
            private _g = createGroup [civilian, true];
            private _cls = if (!isNil "NF_fnc_civBody") then { [random 1 < 0.5, floor random 1000] call NF_fnc_civBody } else { "C_man_1" };
            private _u = _g createUnit [_cls, _pos, [], 3, "NONE"];
            _u setDamage 0.6; _u disableAI "PATH"; _u setCaptive true;
            [_u, "AinjPpneMstpSnonWnonDnon"] remoteExec ["switchMove", 0];
            (_h get "objs") pushBack _u; (_h get "grps") pushBack _g;
            [_u, ["Помочь пропавшему жителю", { params ["_t", "_c"]; [_c, _t] remoteExec ["WK_fnc_evAct", 2] }, nil, 6, true, true, "", "alive _target && {_this distance _target < 4}"]] remoteExec ["addAction", 0, _u];
        };
        case "car": {
            _pos = [_cp, 200, 700, true] call WK_fnc_evSpot;
            if (_pos isEqualTo []) exitWith {};
            private _cls = [["C_Offroad_01_F", "C_Hatchback_01_F", "C_SUV_01_F", "C_Van_01_transport_F"]] call NF_fnc_firstClass;
            if (_cls == "") exitWith { _pos = [] };
            private _v = createVehicle [_cls, _pos, [], 3, "NONE"];
            _v setHitPointDamage ["hitEngine", 0.9]; _v setFuel 0.3; _v lock 2;
            (_h get "objs") pushBack _v;
            [_v, ["Починить машину жителя", { params ["_t", "_c"]; [_c, _t] remoteExec ["WK_fnc_evAct", 2] }, nil, 6, true, true, "", "alive _target && {_this distance _target < 6}"]] remoteExec ["addAction", 0, _v];
        };
        case "armed": {
            _pos = [_cp, 300, 800, false] call WK_fnc_evSpot;
            if (_pos isEqualTo [] || {isNil "NF_fnc_cellGroup"}) exitWith { _pos = [] };
            private _g = [["rifle", "rifle", "mg"], _pos] call NF_fnc_cellGroup;
            if (isNull _g) exitWith { _pos = [] };
            [[_g, _pos, 50], "taskPatrol"] call NF_fnc_utilTaskCall;
            (_h get "grps") pushBack _g;
        };
        case "medkit": {
            [_civ, ["Отдать аптечку", { params ["_t", "_c"]; [_c, _t] remoteExec ["WK_fnc_evAct", 2] }, nil, 6, true, true, "", "alive _target && {_this distance _target < 4} && {({_x in ['FirstAidKit', 'Medikit']} count (items _this)) > 0}"]] remoteExec ["addAction", 0, _civ];
            (_h get "objs") pushBack _civ;
        };
    };
    if (_pos isEqualTo []) exitWith {
        _civ setVariable ["WK_evOffer", "", true];
        ["Просьба", "Житель передумал: говорит, что справится сам."] remoteExecCall ["NF_fnc_clientNotify", _pl];
    };
    _h set ["pos", _pos];
    WK_evTasks pushBack _h;
    private _label = (WK_evTypes get _offer) select 1;
    if (_label != "") then { [_id, _pos, _label] remoteExecCall ["WK_fnc_evMark", _pl call WK_fnc_evClientsOf] };
    ["Просьба жителя", format ["%1. %2", ["Отдайте жителю аптечку", _label + ": " + (_pos call WK_fnc_evPlace)] select (_label != ""), "Задание действует 30 минут."]] remoteExecCall ["NF_fnc_clientNotify", _pl call WK_fnc_evClientsOf];
    ["EV", format ["задание %1 (%2) для %3", _id, _offer, name _pl]] call NF_fnc_log;
};

WK_fnc_evFinish = {
    params ["_h", "_ok"];
    if ((_h get "state") != "open") exitWith {};
    _h set ["state", ["fail", "done"] select _ok];
    private _id = _h get "id";
    private _pls = (units (_h get "grp")) select { isPlayer _x };
    _id remoteExecCall ["WK_fnc_evUnmark", _pls];
    if (_ok) then {
        private _news = (WK_evTypes get (_h get "type")) select 2;
        [WK_ev_cfg get "rep", _news] call NF_fnc_repAdd;
        if (!isNil "NF_civ_moodAdj") then { private _t = _h get "town"; NF_civ_moodAdj set [_t, ((NF_civ_moodAdj getOrDefault [_t, 0]) + (WK_ev_cfg get "mood")) min 1] };
        if (!isNil "NF_fnc_liveAdd") then { ["civ", format ["%1, %2.", _news, (_h get "pos") call WK_fnc_evPlace], _h get "pos"] call NF_fnc_liveAdd };
        ["Просьба жителя", "Выполнено. Житель благодарит."] remoteExecCall ["NF_fnc_clientNotify", _pls];
    } else {
        ["Просьба жителя", "Не успели: просьба жителя снята."] remoteExecCall ["NF_fnc_clientNotify", _pls];
    };
    // через минуту уборка всего, что ставилось для задания (кроме самого жителя)
    [_h] spawn {
        params ["_h"];
        sleep 60;
        { if (!isNull _x && {_x != (_h get "civ")} && {(crew _x) findIf { isPlayer _x } < 0}) then { deleteVehicle _x } } forEach (_h get "objs");
        { if (!isNull _x) then { { if !(isPlayer _x) then { deleteVehicle _x } } forEach units _x; deleteGroup _x } } forEach (_h get "grps");
    };
};

// действие на месте: помочь, починить, отдать аптечку
WK_fnc_evAct = {
    params [["_pl", objNull, [objNull]], ["_obj", objNull, [objNull]]];
    if (isNull _pl || {isNull _obj} || {_pl distance _obj > 8} || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}}) exitWith {};
    private _i = WK_evTasks findIf { (_x get "state") == "open" && {_obj in (_x get "objs")} };
    if (_i < 0) exitWith {};
    private _h = WK_evTasks select _i;
    private _ok = true;
    switch (_h get "type") do {
        case "relative": {
            _obj setDamage 0; _obj enableAI "PATH"; _obj setCaptive false;
            [_obj, ""] remoteExec ["switchMove", 0];
            _obj doMove (getPosATL (_h get "civ"));
        };
        case "car": {
            _obj setHitPointDamage ["hitEngine", 0]; _obj setFuel 1; _obj lock 0;
        };
        case "medkit": {
            private _it = ["FirstAidKit", "Medikit"] select { _x in (items _pl) };
            if (_it isEqualTo []) exitWith { _ok = false };
            [_pl, _it select 0] remoteExec ["removeItem", _pl];
        };
    };
    if (!_ok) exitWith {};
    [_h, true] call WK_fnc_evFinish;
    removeAllActions _obj;
    [_obj] remoteExec ["removeAllActions", 0];
};

// слух: ближайший отряд чужой стороны
WK_fnc_evRumor = {
    params ["_pl", "_civ"];
    private _mine = _pl call NF_fnc_sideStr;
    private _mood = _civ getVariable ["NF_mood", 0];
    private _own = if (!isNil "NF_frontTowns") then { NF_frontTowns getOrDefault [_civ call WK_fnc_evTown, ""] } else { "" };
    if (_mood < -0.2 && {_own != _mine}) exitWith { "Житель не станет рассказывать тебе, где чужие отряды: он тебе не доверяет. Отвечай уклончиво." };
    private _l = (allGroups select { private _s = _x call NF_fnc_sideStr; _s in ["WEST", "EAST", "GUER"] && {_s != _mine} && {alive leader _x} && {(leader _x) distance2D _civ < (WK_ev_cfg get "rumor")} })
        apply { [(leader _x) distance2D _civ, _x] };
    if (_l isEqualTo []) exitWith { "Чужих вооружённых отрядов рядом ты не видел. Так и скажи." };
    _l sort true;
    private _g = (_l select 0) select 1;
    private _p = getPosATL leader _g;
    private _n = { alive _x } count units _g;
    private _veh = (units _g) findIf { vehicle _x != _x } >= 0;
    private _txt = format ["Ты видел вооружённых людей: %1, примерно %2 человек%3. Скажи об этом.", _p call WK_fnc_evPlace, _n, ["", ", с техникой"] select _veh];
    WK_evSeq = WK_evSeq + 1;
    private _id = format ["r%1", WK_evSeq];
    [_id, _p getPos [random 120, random 360], "Слух: вооружённые", "ColorOrange", "mil_unknown"] remoteExecCall ["WK_fnc_evMark", _pl call WK_fnc_evClientsOf];
    [_id, _pl call WK_fnc_evClientsOf] spawn { params ["_id", "_to"]; sleep (WK_ev_cfg get "rumorLife"); _id remoteExecCall ["WK_fnc_evUnmark", _to] };
    _txt
};

// разговор: факты (просьба, слух) и понимание ответа игрока
// житель → его просьба ("" — нет; решается один раз при первом разговоре)
WK_fnc_evRoll = {
    private _o = _this getVariable ["WK_evOffer", nil];
    if (isNil "_o") then {
        _o = if (random 1 < (WK_ev_cfg get "offerP")) then { selectRandom (keys WK_evTypes) } else { "" };
        _this setVariable ["WK_evOffer", _o, true];
    };
    _o
};
if (!isNil "NF_fnc_talkFacts" && {isNil "WK_evOrigFacts"}) then {
    WK_evOrigFacts = NF_fnc_talkFacts;
    NF_fnc_talkFacts = {
        private _res = _this call WK_evOrigFacts;
        params ["_u", "_pl"];
        if (isNull _u || {isNull _pl} || {side group _u != civilian} || {(group _u) isEqualTo (group _pl)}) exitWith { _res };
        private _o = _u call WK_fnc_evRoll;
        if (_o in WK_evTypes) then { (_res select 0) pushBack ((WK_evTypes get _o) select 0) };
        private _r = _u getVariable ["WK_evRumorTxt", ""];
        if (_r != "") then { (_res select 0) pushBack _r; _u setVariable ["WK_evRumorTxt", ""] };
        _res
    };
};
if (!isNil "NF_fnc_talkAsk" && {isNil "WK_evOrigAsk"}) then {
    WK_evOrigAsk = NF_fnc_talkAsk;
    NF_fnc_talkAsk = {
        params [["_pl", objNull, [objNull]], ["_u", objNull, [objNull]], ["_text", "", [""]]];
        if (!isNull _pl && {!isNull _u} && {alive _u} && {side group _u == civilian} && {!((group _u) isEqualTo (group _pl))} && {_pl distance _u < 15}
            && {!isRemoteExecuted || {remoteExecutedOwner in [0, 2, owner _pl]}}) then {
            private _n = _text call WK_fnc_evNorm;
            private _o = _u call WK_fnc_evRoll;
            if (_o in WK_evTypes && {_u getVariable ["WK_evAsked", false]}) then {
                if ([_n, "yes"] call WK_fnc_evIs && {!([_n, "no"] call WK_fnc_evIs)}) then { [_pl, _u] call WK_fnc_evStart } else {
                    if ([_n, "no"] call WK_fnc_evIs) then { _u setVariable ["WK_evOffer", "done", true] };
                };
            };
            if (_o in WK_evTypes) then { _u setVariable ["WK_evAsked", true] };   // просьба прозвучит в этом ответе — согласие ждём следующей репликой
            if ([_n, "intel"] call WK_fnc_evIs) then { _u setVariable ["WK_evRumorTxt", [_pl, _u] call WK_fnc_evRumor] };
            if ([_n, "leave"] call WK_fnc_evIs) then {
                private _b = nearestObjects [_u, ["House"], 120];
                private _to = if (_b isNotEqualTo []) then { getPosATL (_b select 0) } else { (getPosATL _u) getPos [150, _pl getDir _u] };
                [_u, _to] spawn { params ["_u", "_to"]; sleep 3; if (alive _u) then { _u forceSpeed -1; _u doMove _to } };
            };
        };
        _this call WK_evOrigAsk
    };
};

// время вышло, цели нет — задание снято; «armed» выполнено, когда все вооружённые мертвы
[] spawn {
    waitUntil { sleep 5; time > 60 };
    private _next = time + 300;
    while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
        sleep 10;
        {
            private _h = _x;
            if ((_h get "state") == "open") then {
                if ((_h get "type") == "armed" && {(_h get "grps") findIf { !isNull _x && {({ alive _x } count units _x) > 0} } < 0}) then { [_h, true] call WK_fnc_evFinish };
                if ((_h get "type") == "relative" && {(_h get "objs") findIf { alive _x } < 0}) then { [_h, false] call WK_fnc_evFinish };
                if (time - (_h get "t0") > (WK_ev_cfg get "taskLife")) then { [_h, false] call WK_fnc_evFinish };
            };
        } forEach WK_evTasks;
        WK_evTasks = WK_evTasks select { (_x get "state") == "open" };
        // житель сам подходит к игроку с просьбой
        if (time > _next) then {
            (WK_ev_cfg get "approach") params ["_a", "_b"];
            _next = time + _a + random (_b - _a);
            private _pls = allPlayers select { alive _x && {vehicle _x == _x} && {!(_x isKindOf "HeadlessClient_F")} };
            if (_pls isNotEqualTo [] && {count WK_evTasks < (WK_ev_cfg get "taskMax")}) then {
                private _pl = selectRandom _pls;
                private _c = (_pl nearEntities ["CAManBase", 150]) select { side group _x == civilian && {alive _x} && {!isPlayer _x} && {isNil { _x getVariable "WK_evOffer" }} && {vehicle _x == _x} };
                if (_c isNotEqualTo []) then {
                    private _u = selectRandom _c;
                    _u setVariable ["WK_evOffer", selectRandom (keys WK_evTypes), true];
                    _u forceSpeed -1;
                    _u doMove (getPosATL _pl);
                    [_u, "gestureHi"] remoteExec ["playActionNow", 0];
                    ["Житель", "К вам идёт местный житель и машет рукой — похоже, хочет о чём-то попросить."] remoteExecCall ["NF_fnc_clientNotify", _pl];
                };
            };
        };
    };
};
diag_log text "WK|EV|ситуации из разговоров включены";
