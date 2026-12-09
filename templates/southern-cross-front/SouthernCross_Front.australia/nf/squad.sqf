// Живой чат группы: обычный групповой канал = разговор с бойцами и приказы им.
// Команды разбираются здесь (без нейросети, сразу); остальное — один запрос на всё отделение, чтобы бойцы слышали друг друга.
// Плюс доклады самих бойцов: ранения, медик, потери, контакт, патроны, разговоры в затишье.

if (isServer) then {
    NF_sq_log = [];
    NF_sq_pending = createHashMap;
    NF_sq_seq = 0;
    NF_sq_quiet = false;
    NF_sq_nextIdle = time + 120;
    NF_sq_contactT = -1e6;
};

// ---------- люди ----------
NF_fnc_sqMembers = {
    params ["_pl"];
    (units group _pl) select { alive _x && {!isPlayer _x} }
};
NF_fnc_sqDown = {
    params ["_u"];
    if (!local _u) exitWith {
        private _net = _u getVariable ["NF_sqMedical", []];
        (lifeState _u) == "INCAPACITATED" || {count _net >= 3 && {(_net select 0) == owner _u} && {_net select 2}}
    };
    (lifeState _u) == "INCAPACITATED" || {_u getVariable ["ACE_isUnconscious", false]}
};
NF_fnc_sqName = {
    params ["_u"];
    private _n = _u getVariable ["NF_npcName", ""];
    if (_n == "" && {isServer} && {!isPlayer _u}) then { [_u] call NF_fnc_talkIdentity; _n = _u getVariable ["NF_npcName", ""] };
    if (_n == "") then { _n = name _u };
    _n
};
NF_fnc_sqMedic = {
    params ["_u"];
    _u getUnitTrait "Medic" || {(_u getVariable ["ace_medical_medicClass", 0]) > 0}
};
// 0 — цел, 1 — ранен, 2 — тяжело или без сознания
NF_fnc_sqHurt = {
    params ["_u"];
    if (!local _u) exitWith {
        private _net = _u getVariable ["NF_sqMedical", []];
        if (count _net >= 3 && {(_net select 0) == owner _u}) then {_net select 1}
        else {[0, 2] select ((lifeState _u) == "INCAPACITATED")}
    };
    private _blood = _u getVariable ["ace_medical_bloodVolume", 6];
    if ([_u] call NF_fnc_sqDown || {_blood < 4.8}) exitWith { 2 };
    private _fr = _u getVariable ["ace_medical_fractures", []];
    if ((_u getVariable ["ace_medical_woundBleeding", 0]) > 0 || {damage _u > 0.15} || {_blood < 5.4}
        || {(_u getVariable ["ace_medical_pain", 0]) > 0.4} || {(_fr findIf { _x > 0 }) >= 0}) exitWith { 1 };
    0
};
NF_fnc_sqSorted = {
    params ["_list", "_from"];
    private _n = [];
    { _n pushBack [_from distance _x, _forEachIndex] } forEach _list;
    _n sort true;
    _n apply { _list select (_x select 1) }
};
NF_fnc_sqSide = {
    params ["_from", "_to"];
    ["севере", "северо-востоке", "востоке", "юго-востоке", "юге", "юго-западе", "западе", "северо-западе"] select ((round ((_from getDir _to) / 45)) mod 8)
};

// ---------- эфир ----------
NF_fnc_sqLog = {
    params ["_who", "_text"];
    NF_sq_log pushBack format ["%1: %2", _who, _text];
    while { count NF_sq_log > 24 } do { NF_sq_log deleteAt 0 };
};
// боец говорит в групповой канал (через _delay секунд); без сознания — молчит
NF_fnc_sqSay = {
    params ["_u", "_text", ["_delay", 0]];
    [_u, _text, _delay] spawn {
        params ["_u", "_text", "_delay"];
        sleep _delay;
        if (isNull _u || {!alive _u} || {[_u] call NF_fnc_sqDown}) exitWith {};
        [[_u] call NF_fnc_sqName, _text] call NF_fnc_sqLog;
        private _to = (units group _u) select { isPlayer _x };
        if (_to isNotEqualTo []) then { [_u, _text] remoteExec ["groupChat", _to] };
    };
};
NF_fnc_sqAck = {
    params ["_list", "_phrases"];
    if (_list isEqualTo []) exitWith {};
    [_list select 0, selectRandom _phrases, 0.8 + random 0.7] call NF_fnc_sqSay;
    if (count _list > 3 && {random 1 < 0.35}) then { [_list select 1, selectRandom ["Принял.", "Понял.", "Есть."], 2.2 + random 1] call NF_fnc_sqSay };
};

// ---------- медик ----------
NF_fnc_sqHealLocal = {
    params ["_u"];
    if (!local _u || {!alive _u}) exitWith {};
    if (!isNil "ace_medical_treatment_fnc_fullHealLocal") then {
        [_u, _u] call ace_medical_treatment_fnc_fullHealLocal;
    } else {
        _u setDamage 0;
    };
};

NF_fnc_sqFindMedic = {
    params ["_pl", "_patient"];
    private _l = (units group _pl) select {
        !isPlayer _x && {alive _x} && {_x != _patient} && {!([_x] call NF_fnc_sqDown)} && {[_x] call NF_fnc_sqMedic}
            && {_x distance _patient < 300} && {isNull (_x getVariable ["NF_sqTreating", objNull])}
    };
    if (_l isEqualTo []) exitWith { objNull };
    ([_l, _patient] call NF_fnc_sqSorted) select 0
};
NF_fnc_sqCover = {
    params ["_pl", "_patient", "_medic"];
    private _l = ([_pl] call NF_fnc_sqMembers) select {
        _x != _patient && {_x != _medic} && {!([_x] call NF_fnc_sqDown)} && {_x distance _patient < 80} && {isNull objectParent _x}
    };
    if (_l isEqualTo []) exitWith {};
    _l = [_l, _patient] call NF_fnc_sqSorted;
    {
        private _e = _x findNearestEnemy _x;
        if (!isNull _e && {alive _e} && {(_x knowsAbout _e) > 1}) then { [_x, "doWatch", _e] call NF_fnc_netCall; [_x, "doSuppressiveFire", _e] call NF_fnc_netCall }
        else { [_x, "doWatch", (_patient getPos [60, (_patient getDir _x) + (_forEachIndex * 40)])] call NF_fnc_netCall };
    } forEach (_l select [0, 2]);
    [_l select 0, selectRandom ["Прикрываю! Работай.", "Держу сектор, давай.", "Прикрою, пошёл!"], 2.5] call NF_fnc_sqSay;
};
NF_fnc_sqTreat = {
    params ["_pl", "_medic", "_patient"];
    _medic setVariable ["NF_sqTreating", _patient];
    _patient setVariable ["NF_sqMedBy", _medic];
    private _who = if (_patient == _pl) then { "командир" } else { [_patient] call NF_fnc_sqName };
    [_medic, format [selectRandom ["Вижу: %1 ранен. Иду, прикройте!", "%1, держись, иду к тебе! Прикройте меня!"], _who], 0.4] call NF_fnc_sqSay;
    [_pl, _patient, _medic] call NF_fnc_sqCover;
    [_pl, _medic, _patient] spawn {
        params ["_pl", "_medic", "_patient"];
        private _free = {
            _medic setVariable ["NF_sqTreating", objNull];
            _patient setVariable ["NF_sqMedBy", objNull];
        };
        if ((_medic getVariable ["NF_ob", ""]) != "") then { [_medic] call NF_fnc_obFree };
        if (!isNull objectParent _medic && {objectParent _medic != objectParent _patient}) then { [_medic, "unassignVehicle", []] call NF_fnc_netCall; [[_medic], "orderGetIn", false] call NF_fnc_netCall; [_medic, "moveOut", []] call NF_fnc_netCall; sleep 1 };
        [_medic, "enableAI", "MOVE"] call NF_fnc_netCall;
        [_medic, "enableAI", "PATH"] call NF_fnc_netCall;
        [_medic, "forceSpeed", -1] call NF_fnc_netCall;
        private _end = time + 60;
        private _next = 0;
        while { alive _medic && {alive _patient} && {!([_medic] call NF_fnc_sqDown)} && {_medic distance _patient > 3} && {time < _end} } do {
            if (time >= _next) then { [_medic, "doMove", (getPosATL _patient)] call NF_fnc_netCall; [_medic, "setSpeedMode", "FULL"] call NF_fnc_netCall; _next = time + 5 };
            sleep 0.5;
        };
        if (!alive _medic || {!alive _patient} || {[_medic] call NF_fnc_sqDown} || {_medic distance _patient > 6}) exitWith {
            if (alive _medic && {alive _patient}) then { [_medic, "Не могу подобраться к раненому!"] call NF_fnc_sqSay; [_medic, "doFollow", (leader _medic)] call NF_fnc_netCall };
            _patient setVariable ["NF_sqMedWait", time + 20];
            call _free;
        };
        [_medic, "doStop", []] call NF_fnc_netCall;
        [_medic, "setDir", (_medic getDir _patient)] call NF_fnc_netCall;
        if (isNull objectParent _medic) then { [_medic, "playMoveNow", "AinvPknlMstpSnonWnonDnon_medic1"] call NF_fnc_netCall };
        [_medic, selectRandom ["Я здесь. Не дёргайся, перевязываю.", "Тихо, тихо. Сейчас залатаю."]] call NF_fnc_sqSay;
        private _done = time + ([10, 18] select (([_patient] call NF_fnc_sqHurt) > 1));
        while { time < _done && {alive _medic} && {alive _patient} && {!([_medic] call NF_fnc_sqDown)} && {_medic distance _patient < 6} } do { sleep 0.5 };
        private _ok = time >= _done;
        if (alive _medic) then { [_medic, "switchMove", ""] call NF_fnc_netCall; [_medic, "doFollow", (leader _medic)] call NF_fnc_netCall };
        call _free;
        if (!_ok || {!alive _patient}) exitWith { _patient setVariable ["NF_sqMedWait", time + 15] };
        [_patient] remoteExecCall ["NF_fnc_sqHealLocal", _patient];
        _patient setVariable ["NF_sqHurtL", 0];
        private _who = if (_patient == _pl) then { "Командир" } else { [_patient] call NF_fnc_sqName };
        [_medic, format ["%1 в строю.", _who], 1] call NF_fnc_sqSay;
        if (!isPlayer _patient) then { [_patient, selectRandom ["Спасибо, живой.", "Отпустило. Должен буду.", "Нормально. Работаем дальше."], 3] call NF_fnc_sqSay };
    };
};

// ---------- наблюдение за отделением ----------
NF_fnc_sqWatch = {
    params ["_pl"];
    private _all = [_pl] call NF_fnc_sqMembers;
    private _able = _all select { !([_x] call NF_fnc_sqDown) };
    // ранения
    {
        private _u = _x;
        private _lvl = [_u] call NF_fnc_sqHurt;
        private _was = _u getVariable ["NF_sqHurtL", 0];
        if (_lvl > _was && {time > (_u getVariable ["NF_sqHurtT", 0])}) then {
            _u setVariable ["NF_sqHurtT", time + 45];
            NF_sq_nextIdle = time + 180;
            if (_lvl == 1) then {
                [_u, selectRandom ["Я ранен! Нужна помощь!", "Зацепило! Помогите!", "Ранен, кровь идёт! Медика!", "Чёрт, меня достали! Нужен медик!"], 0.3] call NF_fnc_sqSay;
            } else {
                private _n = [_able - [_u], _u] call NF_fnc_sqSorted;
                if (_n isNotEqualTo []) then { [_n select 0, format ["%1 без сознания! Медика, быстро!", [_u] call NF_fnc_sqName], 0.5] call NF_fnc_sqSay };
            };
        };
        _u setVariable ["NF_sqHurtL", _lvl];
    } forEach _all;
    // медик идёт сам: сначала тяжёлые
    private _hurt = [];
    {
        private _lvl = [_x] call NF_fnc_sqHurt;
        if (_lvl > 0 && {isNull (_x getVariable ["NF_sqMedBy", objNull])} && {time > (_x getVariable ["NF_sqMedWait", 0])}) then {
            _hurt pushBack [3 - _lvl, _forEachIndex, _x];
        };
    } forEach (_all + [_pl]);
    _hurt sort true;
    {
        private _p = _x select 2;
        private _m = [_pl, _p] call NF_fnc_sqFindMedic;
        if (!isNull _m) then {
            [_pl, _m, _p] call NF_fnc_sqTreat;
        } else {
            // сам себе медик
            if (!isPlayer _p && {[_p] call NF_fnc_sqMedic} && {!([_p] call NF_fnc_sqDown)}) then {
                _p setVariable ["NF_sqMedWait", time + 30];
                [_p, "Сам перевяжусь, прикройте!"] call NF_fnc_sqSay;
                [_pl, _p, _p] call NF_fnc_sqCover;
            };
        };
    } forEach (_hurt select [0, 2]);
    // контакт
    if (time > NF_sq_contactT + 45) then {
        private _i = _able findIf {
            private _e = _x findNearestEnemy _x;
            !isNull _e && {alive _e} && {(_x knowsAbout _e) > 1.5} && {_x distance _e < 600} && {time > (group _e getVariable ["NF_sqSeen", 0])}
        };
        if (_i >= 0) then {
            private _u = _able select _i;
            private _e = _u findNearestEnemy _u;
            NF_sq_contactT = time;
            NF_sq_nextIdle = time + 150;
            group _e setVariable ["NF_sqSeen", time + 240];
            private _kind = if (_e isKindOf "CAManBase" && {isNull objectParent _e}) then { "пехота" } else { if (vehicle _e isKindOf "Air") then { "воздушная цель" } else { "техника" } };
            [_u, format ["Контакт! %1 на %2, метров %3.", _kind, [_u, _e] call NF_fnc_sqSide, (round ((_u distance _e) / 50)) * 50]] call NF_fnc_sqSay;
        };
    };
    // патроны
    {
        private _u = _x;
        private _w = primaryWeapon _u;
        if (_w != "" && {time > (_u getVariable ["NF_sqAmmoT", 0])}) then {
            private _mags = compatibleMagazines _w apply { toLower _x };
            private _n = { (toLower _x) in _mags } count (magazines _u);
            if (_n <= 1) then {
                _u setVariable ["NF_sqAmmoT", time + 420];
                [_u, ["Остался последний магазин!", "Я пустой почти, дайте патронов!"] select (_n == 0)] call NF_fnc_sqSay;
            };
        };
    } forEach _able;
};

// ---------- нейросеть: один ответ на всё отделение ----------
NF_fnc_sqState = {
    params ["_u"];
    ["цел", "ранен", "тяжело ранен, без сознания"] select ([_u] call NF_fnc_sqHurt)
};
NF_fnc_sqFacts = {
    params ["_pl"];
    private _f = ["Идёт полномасштабный вооружённый конфликт в Австралии: коалиция против Восточного блока."];
    private _town = ((getPosATL _pl) call NF_fnc_nearestTown) select 0;
    _f pushBack format ["Отделение сейчас у города %1. Игровое время %2.", _town, [dayTime, "HH:MM"] call BIS_fnc_timeToString];
    private _tasks = [];
    {
        if !((_x call BIS_fnc_taskState) in ["SUCCEEDED", "FAILED", "CANCELED"]) then {
            private _d = _x call BIS_fnc_taskDescription;
            private _t = _d param [1, ""];
            if (_t isEqualType []) then { _t = _t param [0, ""] };
            if (_t isEqualType "" && {_t != ""}) then { _tasks pushBackUnique _t };
        };
    } forEach (_pl call BIS_fnc_tasksUnit);
    if (_tasks isNotEqualTo []) then { _f pushBack format ["Открытые задания отделения: %1.", (_tasks select [0, 4]) joinString "; "] };
    private _veh = ((nearestObjects [_pl, ["LandVehicle", "Air"], 60]) select { alive _x }) select [0, 3];
    if (_veh isNotEqualTo []) then {
        _f pushBack format ["Техника рядом: %1.", (_veh apply { format ["%1%2", getText (configOf _x >> "displayName"), ["", " (повреждена)"] select (damage _x > 0.1 || {!canMove _x})] }) joinString ", "];
    };
    private _e = _pl findNearestEnemy _pl;
    _f pushBack (if (!isNull _e && {alive _e} && {(_pl knowsAbout _e) > 1} && {_pl distance _e < 600}) then { "Рядом противник, идёт бой или вот-вот начнётся." } else { "Сейчас затишье." });
    if (!isNil "NF_rpEvents") then {
        _f append ((NF_rpEvents select [(count NF_rpEvents - 4) max 0]) apply { format ["Событие: %1", _x select 2] });
    };
    _f
};
NF_fnc_squadAsk = {
    params ["_pl", "_trigger", ["_text", ""], ["_aim", []]];
    private _key = _pl call NF_fnc_rpPlayerKey;
    private _id = format ["%1_%2_sqchat", NF_talk_game, _key];
    private _members = ([_pl] call NF_fnc_sqMembers) select { !([_x] call NF_fnc_sqDown) };
    if (_members isEqualTo []) exitWith {};
    private _old = NF_sq_pending getOrDefault [_id, createHashMap];
    if (_trigger == "idle" && {count _old > 0} && {!(_old get "done")}) exitWith {};
    _members = [_members, _pl] call NF_fnc_sqSorted;
    private _named = if (_text == "") then { objNull } else { [_members, _text] call NF_fnc_talkNamed };
    if (!isNull _named) then { _members = [_named] + (_members - [_named]) };
    _members = _members select [0, 10];
    NF_sq_seq = NF_sq_seq + 1;
    private _seq = NF_sq_seq;
    // обычным бойцам отряда выдаём личность (имя, позывной, нрав, деталь): sx\personas.sqf; ЧВК и ГУР уже со своими
    if (!isNil "SX_fnc_personaGive") then { { [_x] call SX_fnc_personaGive } forEach _members };
    private _roster = _members apply {
        private _n = [_x] call NF_fnc_sqName;
        private _skills = [];
        if ([_x] call NF_fnc_sqMedic) then { _skills pushBack "медик" };
        if (!isNil "NF_fnc_repairCan" && {[_x] call NF_fnc_repairCan}) then { _skills pushBack "может чинить технику" };
        createHashMapFromArray [
            ["name", _n], ["key", format ["%1_%2_%3", NF_talk_game, _key, _x getVariable ["NF_npcId", ""]]],
            ["role", _x getVariable ["NF_npcRole", getText (configOf _x >> "displayName")]], ["state", [_x] call NF_fnc_sqState], ["dist", round (_pl distance _x)],
            ["skills", _skills], ["sex", _x getVariable ["NF_npcSex", "m"]], ["age", _x getVariable ["NF_npcAge", 0]],
            ["named", _x == _named], ["temperament", _x getVariable ["SX_temper", ""]], ["detail", _x getVariable ["SX_detail", ""]]
        ]
    };
    NF_sq_pending set [_id, createHashMapFromArray [["seq", _seq], ["player", _pl], ["trigger", _trigger], ["aim", _aim], ["done", false]]];
    private _json = [
        ["id", _id], ["seq", _seq], ["t", round time], ["game", NF_talk_game], ["player", name _pl], ["text", _text], ["unit", (group _pl) getVariable ["SX_unit", ""]],
        ["trigger", _trigger], ["roster", _roster], ["chat", NF_sq_log select [(count NF_sq_log - 14) max 0]],
        ["facts", [_pl] call NF_fnc_sqFacts],
        ["can", ["come", "go", "stay", "hide", "lie", "follow", "getin", "getout", "guard", "stop", "repair", "heal"]],
        ["npc", createHashMapFromArray [["name", "отделение"], ["town", ""]]]
    ] call NF_fnc_jsonPairs;
    private _live = !(missionNamespace getVariable ["NF_talk_fb", false]);
    if (_live) then { [_id, _seq, _json] call NF_fnc_talkEmit };
    [_id, _seq, _members, _trigger, _live] spawn {
        params ["_id", "_seq", "_members", "_trigger", "_live"];
        sleep ([1, 55] select _live);
        private _p = NF_sq_pending getOrDefault [_id, createHashMap];
        if ((_p getOrDefault ["seq", -1]) != _seq || {_p getOrDefault ["done", true]}) exitWith {};
        _p set ["done", true];
        if (_trigger == "say") then { [_members select 0, "Принял, командир."] call NF_fnc_sqSay };
    };
};
// ответ службы разговоров: [id, номер, [[имя, реплика, действия], …]]
NF_fnc_squadReply = {
    if (!isServer || {isRemoteExecuted && {remoteExecutedOwner > 2}}) exitWith { "server only" };
    params [["_id", "", [""]], ["_seq", -1, [0]], ["_lines", [], [[]]]];
    private _p = NF_sq_pending getOrDefault [_id, createHashMap];
    if (count _p == 0 || {(_p get "seq") != _seq}) exitWith { "stale" };
    if (_p get "done") exitWith { "duplicate" };
    _p set ["done", true];
    NF_talkAlive = time;
    NF_talk_fb = false;
    private _pl = _p get "player";
    if (isNull _pl) exitWith { "gone" };
    private _members = [_pl] call NF_fnc_sqMembers;
    private _delay = 0.2;
    private _moved = [];
    {
        if (_forEachIndex >= 4) exitWith {};
        _x params [["_who", "", [""]], ["_say", "", [""]], ["_acts", [], [[]]]];
        private _i = _members findIf { ([_x] call NF_fnc_sqName) == _who };
        if (_i >= 0) then {
            private _u = _members select _i;
            _say = [_say, 300] call NF_fnc_talkClean;
            if (_say != "") then { [_u, _say, _delay] call NF_fnc_sqSay };
            _delay = _delay + 2.2 + ((count toArray _say) / 45);
            if (_acts isNotEqualTo [] && {(_p get "trigger") == "say"} && {!(_u in _moved)}) then {
                (_acts select 0) params [["_a", "", [""]], ["_arg", ""]];
                _moved pushBack _u;
                [_pl, _u, _a, _arg, _p get "aim"] call NF_fnc_sqAct;
            };
        };
    } forEach _lines;
    "ok"
};
NF_fnc_sqAct = {
    params ["_pl", "_u", "_a", "_arg", "_aim"];
    if ([_u] call NF_fnc_sqDown) exitWith {};
    switch (_a) do {
        case "repair": { if (!isNil "NF_fnc_repairOrder") then { [_pl, _u] call NF_fnc_repairOrder } };
        case "heal": {
            private _t = (([_pl] call NF_fnc_sqMembers) + [_pl]) select { ([_x] call NF_fnc_sqHurt) > 0 && {_x != _u} && {isNull (_x getVariable ["NF_sqMedBy", objNull])} };
            if (_t isNotEqualTo []) then { [_pl, _u, ([_t, _u] call NF_fnc_sqSorted) select 0] call NF_fnc_sqTreat };
        };
        case "stop": { [_u] call NF_fnc_obFree; [_u, "enableAI", "PATH"] call NF_fnc_netCall; [_u, "doFollow", (leader _u)] call NF_fnc_netCall };
        default {
            if (_a in ["come", "go", "stay", "hide", "lie", "follow", "getin", "getout", "guard"]) then {
                if (_a == "follow") then { _arg = 600 };
                [_u, _pl, _a, _arg, "squad", _aim] call NF_fnc_obGive;
            };
        };
    };
};

// [боец] → [магазин, дуло] первой дымовой гранаты или []; химсветы тоже наследники дыма — пропускаются
NF_fnc_sqSmoke = {
    params ["_u"];
    private _res = [];
    {
        private _m = _x;
        private _ammo = getText (configFile >> "CfgMagazines" >> _m >> "ammo");
        if (_ammo isKindOf ["SmokeShell", configFile >> "CfgAmmo"] && {((toLower _m) find "chem") < 0}) then {
            private _mz = getArray (configFile >> "CfgWeapons" >> "Throw" >> "muzzles");
            private _i = _mz findIf { private _c = compatibleMagazines ["Throw", _x]; (_c findIf { _x == _m }) >= 0 };
            if (_i >= 0) then { _res = [_m, _mz select _i] };
        };
        if (_res isNotEqualTo []) exitWith {};
    } forEach (magazines _u);
    _res
};

// ---------- вспомогательные для команд без вопросов ----------
NF_fnc_sqDefPos = {
    params ["_pl", "_aim"];
    if (_aim isNotEqualTo []) exitWith { _aim };
    private _p = _pl getPos [150, getDir _pl];
    if (surfaceIsWater _p && {!isNil "SX_fnc_landPos"}) then {
        private _l = [_p, 200, 4, 0.35] call SX_fnc_landPos;
        if (_l isNotEqualTo []) then { _p = _l };
    };
    [_p select 0, _p select 1, 0]
};

NF_fnc_sqFindVeh = {
    params ["_pl", "_cursor"];
    if (!isNull _cursor && {alive _cursor} && {canMove _cursor} && {_cursor isKindOf "LandVehicle" || {_cursor isKindOf "Air"} || {_cursor isKindOf "Ship"}}) exitWith { _cursor };
    if (!isNull objectParent _pl && {alive objectParent _pl} && {canMove objectParent _pl}) exitWith { objectParent _pl };
    private _side = side group _pl;
    private _list = (_pl nearEntities [["Car", "Tank", "Helicopter", "Ship"], 300]) select {
        alive _x && {canMove _x} && {locked _x < 2} && {isNil {_x getVariable "A3W_gen"}}
            && {(crew _x) findIf { alive _x && {side group _x != _side} && {!captive _x} } < 0}
    };
    if (_list isEqualTo []) exitWith { objNull };
    ([_list, _pl] call NF_fnc_sqSorted) select 0
};

NF_fnc_sqPlaceFromText = {
    params ["_tLower"];
    private _bestPos = [];
    private _bestLen = 0;
    {
        private _nm = (_x select 0) call NF_fnc_talkLower;
        private _len = count toArray _nm;
        if (_nm != "" && {_len > _bestLen} && {(_tLower find _nm) >= 0}) then {
            _bestLen = _len;
            _bestPos = (_x select 1) + [0];
        };
    } forEach NF_towns;
    if (!isNil "SX_poi") then {
        {
            private _nm = (_x select 1) call NF_fnc_talkLower;
            private _len = count toArray _nm;
            if (_nm != "" && {_len > _bestLen} && {(_tLower find _nm) >= 0}) then {
                _bestLen = _len;
                _bestPos = (_x select 2) + [0];
            };
        } forEach SX_poi;
    };
    if (!isNil "SX_airports") then {
        {
            private _nm = (_x select 1) call NF_fnc_talkLower;
            private _len = count toArray _nm;
            if (_nm != "" && {_len > _bestLen} && {(_tLower find _nm) >= 0}) then {
                _bestLen = _len;
                _bestPos = (_x select 2) + [0];
            };
        } forEach SX_airports;
    };
    _bestPos
};

// ---------- команды из чата ----------
// true — это был приказ или запрос доклада: нейросеть не нужна
NF_fnc_sqCommand = {
    params ["_pl", "_text", "_aim", "_cursor"];
    private _t = " " + (_text call NF_fnc_talkLower) + " ";
    private _has = { (_this findIf { (_t find _x) >= 0 }) >= 0 };
    private _arr = toArray _text;
    private _question = (_arr param [count _arr - 1, 0]) == 63;
    private _all = ([_pl] call NF_fnc_sqMembers) select { !([_x] call NF_fnc_sqDown) };
    if (_all isEqualTo []) exitWith { false };
    _all = [_all, _pl] call NF_fnc_sqSorted;
    private _named = [_all, _text] call NF_fnc_talkNamed;
    private _who = if (isNull _named) then { _all } else { [_named] };
    private _first = _who select 0;

    // доклады — можно и вопросом
    if ([" доклад", " доложи", " статус", " все целы", " кто ранен", " как вы там"] call _has) exitWith {
        {
            private _m = (compatibleMagazines primaryWeapon _x) apply { toLower _x };
            private _n = { (toLower _x) in _m } count (magazines _x);
            [_x, format ["%1, магазинов %2, от вас %3 м.", ["Цел", "Ранен", "Плохо мне"] select ([_x] call NF_fnc_sqHurt), _n, round (_pl distance _x)], 0.6 + 1.3 * _forEachIndex] call NF_fnc_sqSay;
        } forEach (_who select [0, 8]);
        true
    };
    if ([" боезапас", " боекомплект", " по патронам", " сколько патрон", " патроны есть"] call _has) exitWith {
        {
            private _m = (compatibleMagazines primaryWeapon _x) apply { toLower _x };
            private _n = { (toLower _x) in _m } count (magazines _x);
            [_x, format ["Магазинов: %1.", _n], 0.5 + 1.1 * _forEachIndex] call NF_fnc_sqSay;
        } forEach (_who select [0, 8]);
        true
    };
    if ([" где ты", " где вы", " твоя позиция", " ваша позиция", " обозначь себя"] call _has) exitWith {
        { [_x, format ["Я на %1 от вас, метров %2.", [_pl, _x] call NF_fnc_sqSide, round (_pl distance _x)], 0.5 + 1.1 * _forEachIndex] call NF_fnc_sqSay } forEach (_who select [0, 5]);
        true
    };
    if (_question) exitWith { false };

    // вертолётный десант (слой SX)
    if ([" взлетаем", " не ждём", " не ждем", " взлёт без", " взлет без", " улетаем"] call _has) exitWith {
        private _h = objectParent _pl;
        if (isNull _h || {!(_h isKindOf "Helicopter")}) then {
            private _hs = (_pl nearEntities ["Helicopter", 200]) select { alive _x && {(_x getVariable ["SX_airJob", ""]) != ""} };
            _h = _hs param [0, objNull];
        };
        if (!isNull _h && {!isNil "SX_fnc_airGo"}) then {
            [_h] call SX_fnc_airGo;
            [_who, ["Принял, передал пилоту — взлетаем сразу.", "Есть, даю команду на взлёт без задержки.", "Понял, борт уходит немедленно."]] call NF_fnc_sqAck;
        } else {
            [group _pl, "setSpeedMode", "FULL"] call NF_fnc_netCall;
            { [_x, "forceWalk", false] call NF_fnc_netCall; [_x, "forceSpeed", -1] call NF_fnc_netCall; [_x, "doFollow", _pl] call NF_fnc_netCall } forEach _who;
            [_who, ["Борта на взлёте рядом нет, выдвигаемся полным ходом за вами.", "Вертолёта нет, переходим на ускоренный марш.", "Принял, не ждём никого, идём с вами бегом."]] call NF_fnc_sqAck;
        };
        true
    };
    if (([" на борт"] call _has) || {([" грузимся", " грузитесь", " погрузка", " садимся", " садитесь"] call _has) && {[" вертол", " борт"] call _has}}) exitWith {
        private _side = side group _pl;
        private _helis = (_pl nearEntities ["Helicopter", 200]) select {
            alive _x && {canMove _x} && {locked _x < 2} && {(crew _x) findIf { alive _x && {side group _x != _side} && {!captive _x} } < 0}
        };
        if (_helis isNotEqualTo []) then {
            private _h = ([_helis, _pl] call NF_fnc_sqSorted) select 0;
            {
                [_x] call NF_fnc_obFree;
                [_x, "enableAI", "PATH"] call NF_fnc_netCall;
                [_x, "setUnitPos", "AUTO"] call NF_fnc_netCall;
                [_x, "assignAsCargo", _h] call NF_fnc_netCall;
            } forEach _who;
            [_who, "orderGetIn", true] call NF_fnc_netCall;
            private _nm = getText (configOf _h >> "displayName");
            [_who, [
                format ["Принял, грузимся в %1.", _nm],
                format ["Есть, занимаем места в %1.", _nm],
                format ["Понял, отделение идёт на посадку в %1.", _nm]
            ]] call NF_fnc_sqAck;
        } else {
            private _v = [_pl, _cursor] call NF_fnc_sqFindVeh;
            if (!isNull _v) then {
                { [_x] call NF_fnc_obFree; [_x, "assignAsCargo", _v] call NF_fnc_netCall } forEach _who;
                [_who, "orderGetIn", true] call NF_fnc_netCall;
                [_who, ["Вертолёта вблизи нет, садимся в ближайшую машину.", "Борта рядом нет, грузимся в наземный транспорт.", "Принял, борта нет, занимаем ближайшую технику."]] call NF_fnc_sqAck;
            } else {
                { [_x] call NF_fnc_obFree; [_x, "doFollow", _pl] call NF_fnc_netCall } forEach _who;
                [_who, ["Борта в радиусе двухсот метров нет, держимся за вами пешком.", "Транспорта рядом нет, идём в пешем строю за командиром.", "Принял, вертолёта рядом нет, продолжаем движение пешком."]] call NF_fnc_sqAck;
            };
        };
        true
    };
    if ([" вызови вертол", " запроси вертол", " запроси борт", " вызови борт", " пусть заберут", " нужна эвакуац", " эвакуацию запроси"] call _has) exitWith {
        if (!isNil "SX_fnc_airRequest" && {!isNil "SX_fnc_on" && {"airlift" call SX_fnc_on}}) then {
            private _sideStr = (side group _pl) call NF_fnc_sideStr;
            if !(_sideStr in ["WEST", "EAST", "GUER"]) then { _sideStr = "WEST" };
            private _res = [_sideStr, group _pl, getPosATL _pl, "extract", name _pl] call SX_fnc_airRequest;
            [_first, _res param [1, "Запрос на эвакуацию передан в штаб."], 0.9] call NF_fnc_sqSay;
        } else {
            private _base = "WEST" call NF_fnc_basePos;
            { [_pl, _x, "go", "base", []] call NF_fnc_sqAct } forEach _who;
            [_who, [
                format ["Авиация недоступна, отходим к базе своим ходом, до неё %1 км.", round ((_pl distance2D _base) / 100) / 10],
                "Свободных бортов нет, начинаем пеший отход в сторону базы.",
                "Принял, воздух закрыт, выдвигаемся к базе своим ходом."
            ]] call NF_fnc_sqAck;
        };
        true
    };
    if ([" высадка у ", " высадка в ", " высадку у ", " высадку в ", " десант в ", " десант у ", " перебрось нас", " переброска в ", " переброска у "] call _has) exitWith {
        private _dest = [_t] call NF_fnc_sqPlaceFromText;
        if (_dest isEqualTo []) then { _dest = [_pl, _aim] call NF_fnc_sqDefPos };
        if (!isNil "SX_fnc_airRequest" && {!isNil "SX_fnc_on" && {"airlift" call SX_fnc_on}}) then {
            private _sideStr = (side group _pl) call NF_fnc_sideStr;
            if !(_sideStr in ["WEST", "EAST", "GUER"]) then { _sideStr = "WEST" };
            private _res = [_sideStr, group _pl, _dest, "insert", name _pl] call SX_fnc_airRequest;
            [_first, _res param [1, "Запрос на переброску передан в штаб."], 0.9] call NF_fnc_sqSay;
        } else {
            { [_x] call NF_fnc_obFree; [_x, "doMove", _dest] call NF_fnc_netCall } forEach _who;
            private _plTxt = if (!isNil "SX_fnc_placeText") then { [_dest] call SX_fnc_placeText } else { _dest call NF_fnc_placeName };
            [_who, [
                format ["Бортов нет, выдвигаемся к точке (%1) своим ходом.", _plTxt],
                format ["Авиация недоступна, идём на %1 пешком.", _plTxt],
                format ["Принял, без вертолёта двигаемся к рубежу %1.", _plTxt]
            ]] call NF_fnc_sqAck;
        };
        true
    };

    // медицина и ремонт
    if ([" медик", " лечи", " перевяж", " подлечи", " я ранен", " меня ранили", " мне нужна помощь", " помогите мне", " помоги раненому"] call _has) exitWith {
        private _patient = if (!isNull _named && {([_named] call NF_fnc_sqHurt) > 0}) then { _named } else {
            private _l = _all select { ([_x] call NF_fnc_sqHurt) > 0 };
            if ([" я ранен", " меня ранили", " мне нужна", " помогите мне", " ко мне"] call _has || {_l isEqualTo []}) then { _pl } else { _l select 0 }
        };
        private _m = [_pl, _patient] call NF_fnc_sqFindMedic;
        if (isNull _m) then {
            private _helpers = ([_all - [_patient], _patient] call NF_fnc_sqSorted) select { isNull (_x getVariable ["NF_sqTreating", objNull]) };
            if (_helpers isNotEqualTo []) then {
                private _h = _helpers select 0;
                [_h, selectRandom [
                    "Штатного медика рядом нет, перевяжу своей аптечкой.",
                    "Медик занят, иду сам оказывать первую помощь.",
                    "Беру аптечку, сейчас перевяжу сам."
                ], 0.5] call NF_fnc_sqSay;
                [_pl, _h, _patient] call NF_fnc_sqTreat;
            } else {
                [_first, selectRandom [
                    "Все на перевязке, закончу и сразу подойду.",
                    "Принял, доделаю перевязку и переключусь на раненого.",
                    "Свободных рук нет, подойду через несколько секунд."
                ], 0.6] call NF_fnc_sqSay;
            };
        } else {
            [_pl, _m, _patient] call NF_fnc_sqTreat;
        };
        true
    };
    if (!isNil "NF_fnc_repairAsked" && {_text call NF_fnc_repairAsked}) exitWith {
        private _l = _who select { [_x] call NF_fnc_repairCan };
        if (_l isNotEqualTo [] && {[_pl, _l select 0] call NF_fnc_repairOrder}) then {
            [[_l select 0], ["Понял, займусь машиной.", "Есть, начинаю ремонт техники.", "Принял, беру инструмент и чиню."]] call NF_fnc_sqAck;
        } else {
            private _v = [_pl, _cursor] call NF_fnc_sqFindVeh;
            if (isNull _v) then { _v = ((nearestObjects [_pl, ["LandVehicle", "Air", "Ship"], 80]) select { alive _x }) param [0, objNull] };
            private _u = _first;
            if (!isNull _v) then {
                [_u, _v] spawn {
                    params ["_u", "_v"];
                    [_u] call NF_fnc_obFree;
                    [_u, "doMove", (getPosATL _v)] call NF_fnc_netCall;
                    sleep 2;
                    private _nm = getText (configOf _v >> "displayName");
                    private _dmg = round ((damage _v) * 100);
                    private _moveTxt = ["на ходу", "ход потерян"] select (!canMove _v);
                    private _fuelTxt = round ((fuel _v) * 100);
                    [_u, format [selectRandom [
                        "Инструмента нет, осмотрел %1: износ %2%%, %3, топлива %4%%.",
                        "Ремкомплекта при себе нет, проверил %1: повреждения %2%%, %3, бак %4%%.",
                        "Чинить нечем, докладываю по %1: урон %2%%, %3, горючего %4%%."
                    ], _nm, _dmg, _moveTxt, _fuelTxt], 0.5] call NF_fnc_sqSay;
                };
            } else {
                [_who, [
                    "Техники рядом не обнаружено, осматриваю сектор вокруг нас.",
                    "Машин поблизости нет, продолжаю движение в строю.",
                    "Принял, повреждённой техники рядом нет, держу строй."
                ]] call NF_fnc_sqAck;
            };
        };
        true
    };

    // болтовня
    if ([" тишина в эфире", " радиомолчание", " не болтать", " хватит болтать", " заткнитесь", " разговорчики"] call _has) exitWith { NF_sq_quiet = true; [_who, ["Есть, молчим.", "Принял, тишина."]] call NF_fnc_sqAck; true };
    if ([" можно говорить", " болтайте", " отмена молчания", " можете говорить"] call _has) exitWith { NF_sq_quiet = false; NF_sq_nextIdle = time + 30; [_who, ["Наконец-то.", "Принял."]] call NF_fnc_sqAck; true };

    // огонь
    if ([" не стрел", " не стреля", " прекратить огонь", " прекрати огонь", " прекратите огонь", " отставить огонь"] call _has) exitWith {
        { [_x, "setCombatMode", "BLUE"] call NF_fnc_netCall; [_x, "setUnitCombatMode", "BLUE"] call NF_fnc_netCall; [_x, "doWatch", objNull] call NF_fnc_netCall; [_x, "doTarget", objNull] call NF_fnc_netCall } forEach _who;
        [_who, ["Есть, не стреляю.", "Принял, огонь прекратил."]] call NF_fnc_sqAck; true
    };
    if ([" по цели", " по той цели", " огонь туда", " стреляй туда", " стреляйте туда", " по нему огонь", " цель вон"] call _has) exitWith {
        private _tgt = if (!isNull _cursor && {alive _cursor} && {_cursor isKindOf "AllVehicles"}) then { _cursor } else { objNull };
        private _pt = [_pl, _aim] call NF_fnc_sqDefPos;
        {
            [_x, "setUnitCombatMode", "RED"] call NF_fnc_netCall;
            if (isNull _tgt) then { [_x, "doSuppressiveFire", (AGLToASL _pt)] call NF_fnc_netCall } else { [_x, "reveal", [_tgt, 4]] call NF_fnc_netCall; [_x, "doTarget", _tgt] call NF_fnc_netCall; [_x, "doFire", _tgt] call NF_fnc_netCall };
        } forEach (_who select [0, 8]);
        if (isNull _tgt && {_aim isEqualTo []}) then {
            [_who, ["Работаю на подавление по вашему направлению на сто пятьдесят метров.", "Принял, веду огонь прямо по курсу командира.", "Есть, простреливаю сектор прямо впереди."]] call NF_fnc_sqAck;
        } else {
            [_who, ["Есть цель, работаю.", "Принял, огонь по цели.", "Веду огонь по указанному рубежу."]] call NF_fnc_sqAck;
        };
        true
    };
    if ([" подави", " подавление", " прижми", " прижать огнём", " прижать огнем"] call _has) exitWith {
        private _pt = [_pl, _aim] call NF_fnc_sqDefPos;
        { [_x, "setUnitCombatMode", "RED"] call NF_fnc_netCall; [_x, "doSuppressiveFire", (AGLToASL _pt)] call NF_fnc_netCall } forEach (_who select [0, 5]);
        if (_aim isEqualTo []) then {
            [_who, ["Подавляю сектор по вашему направлению на сто пятьдесят метров.", "Принял, прижимаю огнём рубеж прямо по курсу.", "Давлю огнём вперёд по направлению командира."]] call NF_fnc_sqAck;
        } else {
            [_who, ["Подавляю указанный рубеж.", "Давлю огнём по точке.", "Принял, веду огонь на подавление."]] call NF_fnc_sqAck;
        };
        true
    };
    if ([" открыть огонь", " открывай огонь", " открывайте огонь", " огонь по готовности", " огонь по желанию", " свободный огонь", " огонь!"] call _has) exitWith {
        { [_x, "setUnitCombatMode", "RED"] call NF_fnc_netCall } forEach _who; [group _pl, "setCombatMode", "RED"] call NF_fnc_netCall;
        [_who, ["Есть, открываю огонь!", "Принял, работаем!"]] call NF_fnc_sqAck; true
    };

    // дым, приборы
    if (([" дым"] call _has) && {[" кинь", " бросай", " брось", " поставь", " дай ", " давай", " завес"] call _has}) exitWith {
        private _i = _who findIf { ([_x] call NF_fnc_sqSmoke) isNotEqualTo [] };
        if (_i < 0) then {
            private _backDir = (getDir _pl) + 180;
            [group _pl, "setSpeedMode", "FULL"] call NF_fnc_netCall;
            {
                private _step = _x getPos [20 + random 15, _backDir - 35 + random 70];
                [_x, "setUnitPos", "MIDDLE"] call NF_fnc_netCall;
                [_x, "doMove", _step] call NF_fnc_netCall;
            } forEach _who;
            [_who, [
                "Дымов не осталось, отходим перебежками за укрытия.",
                "Дымовые вышли, смещаемся короткими перебежками назад.",
                "Гранат нет, меняем позицию перебежками пригнувшись."
            ]] call NF_fnc_sqAck;
        } else {
            private _u = _who select _i;
            private _pt = [_pl, _aim] call NF_fnc_sqDefPos;
            [_u, _pt, ([_u] call NF_fnc_sqSmoke) select 1] spawn {
                params ["_u", "_pt", "_muzzle"];
                [_u, "doWatch", (AGLToASL _pt)] call NF_fnc_netCall;
                sleep 2;
                [_u, "forceWeaponFire", [_muzzle, _muzzle]] call NF_fnc_netCall;
                sleep 2;
                [_u, "doWatch", objNull] call NF_fnc_netCall;
            };
            [[_u], ["Дым пошёл.", "Ставлю дымовую завесу.", "Принял, бросаю дым по направлению."]] call NF_fnc_sqAck;
        };
        true
    };
    if ([" пнв", " ночник", " прибор ночного", " приборы ночного"] call _has) exitWith {
        private _off = [" сним", " выключ", " убери", " убрать"] call _has;
        { [_x, "action", [["nvGoggles", "nvGogglesOff"] select _off, _x]] call NF_fnc_netCall } forEach _who;
        [_who, [["Ночники надел.", "Ночники снял."] select _off]] call NF_fnc_sqAck; true
    };
    if ([" фонар"] call _has) exitWith {
        private _off = [" выключ", " убери", " погаси", " потуши"] call _has;
        { [_x, "enableGunLights", (["forceOn", "forceOff"] select _off)] call NF_fnc_netCall } forEach _who;
        [_who, [["Фонари включены.", "Фонари погасил."] select _off]] call NF_fnc_sqAck; true
    };
    if ([" лазер", " целеуказат"] call _has) exitWith {
        private _on = !([" выключ", " убери", " отключ"] call _has);
        { [_x, "enableIRLasers", _on] call NF_fnc_netCall } forEach _who;
        [_who, [["Лазеры выключил.", "Лазеры включил."] select _on]] call NF_fnc_sqAck; true
    };
    if ([" перезаряд"] call _has) exitWith { { [_x, "reload", []] call NF_fnc_netCall } forEach _who; [_who, ["Перезаряжаюсь!", "Меняю магазин."]] call NF_fnc_sqAck; true };

    // режим движения
    if ([" скрытно", " крадись", " крадитесь", " тихо идём", " тихо идем", " без шума", " стелс"] call _has) exitWith {
        [group _pl, "setBehaviourStrong", "STEALTH"] call NF_fnc_netCall; [_who, ["Принял, идём тихо."]] call NF_fnc_sqAck; true
    };
    if ([" к бою", " боевой режим", " приготовиться", " настороже", " в боевую"] call _has) exitWith {
        [group _pl, "setBehaviourStrong", "COMBAT"] call NF_fnc_netCall; [_who, ["К бою готов!", "Есть, настороже."]] call NF_fnc_sqAck; true
    };
    if ([" расслаб", " отбой тревоги", " спокойный режим"] call _has) exitWith {
        [group _pl, "setBehaviourStrong", "SAFE"] call NF_fnc_netCall; [_who, ["Выдохнули.", "Принял, спокойно."]] call NF_fnc_sqAck; true
    };
    private _form = "";
    { _x params ["_p", "_f"]; if (_p call _has) exitWith { _form = _f } } forEach [
        [[" колонн"], "COLUMN"], [[" цепью", " в цепь", " в линию", " шеренг"], "LINE"], [[" клин"], "WEDGE"], [[" ромб"], "DIAMOND"],
        [[" уступом вправо", " уступ вправо"], "ECH RIGHT"], [[" уступом влево", " уступ влево"], "ECH LEFT"], [[" гуськом"], "FILE"]
    ];
    if (_form != "") exitWith {
        [group _pl, "setFormation", _form] call NF_fnc_netCall;
        { [_x, "doFollow", (leader _x)] call NF_fnc_netCall } forEach _all;
        [_who, ["Перестраиваемся.", "Есть, строимся."]] call NF_fnc_sqAck; true
    };
    if ([" рассредоточ", " разойтись", " разбежаться", " не кучкуйтесь"] call _has) exitWith {
        { [_x, "doMove", (_pl getPos [15 + random 15, (360 / (count _who max 1)) * _forEachIndex])] call NF_fnc_netCall } forEach _who;
        [_who, ["Расходимся.", "Принял, не кучкуемся."]] call NF_fnc_sqAck; true
    };
    if ([" бегом", " быстрее", " живее", " шевелись", " шевелитесь", " поторопись"] call _has) exitWith {
        [group _pl, "setSpeedMode", "FULL"] call NF_fnc_netCall; { [_x, "forceWalk", false] call NF_fnc_netCall; [_x, "forceSpeed", -1] call NF_fnc_netCall } forEach _who;
        [_who, ["Бегу!", "Есть, быстрее."]] call NF_fnc_sqAck; true
    };
    if ([" шагом", " медленнее", " не спеши", " не спешите", " потише ход"] call _has) exitWith {
        [group _pl, "setSpeedMode", "LIMITED"] call NF_fnc_netCall; [_who, ["Идём спокойно."]] call NF_fnc_sqAck; true
    };
    if (([" встать", " встали", " поднимайся", " поднимайтесь", " подъём", " подъем", " поднялись"] call _has) || {([" встань", " вставай"] call _has) && {!([" там", " туда"] call _has)}}) exitWith {
        { [_x] call NF_fnc_obFree; [_x, "enableAI", "PATH"] call NF_fnc_netCall; [_x, "setUnitPos", "UP"] call NF_fnc_netCall } forEach _who;
        [_who, ["Встаю.", "На ногах."]] call NF_fnc_sqAck; true
    };
    if ([" присесть", " присядь", " присядьте", " на колено", " пригнуться"] call _has) exitWith {
        { [_x, "setUnitPos", "MIDDLE"] call NF_fnc_netCall } forEach _who; [_who, ["Присел."]] call NF_fnc_sqAck; true
    };

    // техника
    private _veh = [_pl, _cursor] call NF_fnc_sqFindVeh;
    private _driver = [" за руль", " садись водител", " будешь водител", " на место водител"] call _has;
    private _gunner = [" за пулем", " за пулём", " в башню", " наводчиком", " за орудие", " стрелком в "] call _has;
    if (_driver || _gunner) exitWith {
        private _u = _first;
        [_u] call NF_fnc_obFree;
        if (isNull _veh) exitWith {
            [_u, "doFollow", _pl] call NF_fnc_netCall;
            [[_u], [
                "Исправных машин в трёхстах метрах нет, иду пешком в строю.",
                "Свободной техники рядом не нашёл, двигаюсь за вами пешком.",
                "Принял, машин поблизости нет, держусь в пешем порядке."
            ]] call NF_fnc_sqAck;
            true
        };
        if (objectParent _u == _veh) then { [_u, "unassignVehicle", []] call NF_fnc_netCall; [_u, "moveOut", []] call NF_fnc_netCall };
        if (_driver) then { [_u, "assignAsDriver", _veh] call NF_fnc_netCall } else { [_u, "assignAsGunner", _veh] call NF_fnc_netCall };
        [[_u], "orderGetIn", true] call NF_fnc_netCall;
        private _nm = getText (configOf _veh >> "displayName");
        if (_driver) then {
            [[_u], [format ["Занимаю место водителя в %1.", _nm], format ["Принял, сажусь за руль %1.", _nm], format ["Есть, иду за руль %1.", _nm]]] call NF_fnc_sqAck;
        } else {
            [[_u], [format ["Занимаю место стрелка в %1.", _nm], format ["Принял, сажусь за оружие в %1.", _nm], format ["Есть, иду в башню %1.", _nm]]] call NF_fnc_sqAck;
        };
        true
    };
    private _crew = objectParent _pl;
    if ([" заведи", " заводи", " заглуши", " глуши мотор", " глуши двиг"] call _has) exitWith {
        private _v = if (isNull _crew) then { _veh } else { _crew };
        private _on = !([" заглуш", " глуши"] call _has);
        if (!isNull _v) then {
            private _drv = driver _v;
            if (!isNull _drv && {!isPlayer _drv}) then {
                [_v, "engineOn", _on] call NF_fnc_netCall;
                [[_drv], [["Двигатель заглушил.", "Мотор выключил.", "Заглушил машину."] select (floor random 3), ["Двигатель завёл.", "Мотор запущен, готов.", "Завёл машину."] select (floor random 3)] select _on] call NF_fnc_sqAck;
            } else {
                private _u = _first;
                [_u] call NF_fnc_obFree;
                [_u, "assignAsDriver", _v] call NF_fnc_netCall;
                [[_u], "orderGetIn", true] call NF_fnc_netCall;
                [_v, "engineOn", _on] call NF_fnc_netCall;
                [[_u], [
                    ["Сажусь на место водителя и глушу двигатель.", "Занимаю руль и выключаю мотор.", "Принял, сажусь за руль, двигатель заглушен."],
                    ["Сажусь за руль и завожу двигатель.", "Водителя не было, занимаю место и запускаю мотор.", "Принял, иду за руль и завожу машину."]
                ] select _on] call NF_fnc_sqAck;
            };
        } else {
            [_who, ["Машин в радиусе трёхсот метров нет, продолжаем движение пешком.", "Техники рядом нет, идём в пешем строю.", "Принял, машин поблизости нет, работаем пешком."]] call NF_fnc_sqAck;
        };
        true
    };
    if ([" поехали", " езжай", " поезжай", " рули туда", " рули вперёд", " рули вперед", " вези туда", " трогай"] call _has) exitWith {
        private _v = if (isNull _crew) then { _veh } else { _crew };
        private _pt = [_t] call NF_fnc_sqPlaceFromText;
        if (_pt isEqualTo []) then { _pt = [_pl, _aim] call NF_fnc_sqDefPos };
        private _autoPt = (_aim isEqualTo []);
        if (!isNull _v) then {
            private _drv = driver _v;
            if (!isNull _drv && {!isPlayer _drv} && {group _drv == group _pl}) then {
                [_v, "engineOn", true] call NF_fnc_netCall;
                [_drv, "doMove", _pt] call NF_fnc_netCall;
                if (_autoPt) then {
                    [[_drv], ["Трогаюсь вперёд по вашему направлению на сто пятьдесят метров.", "Поехали прямо по курсу командира.", "Есть, выдвигаюсь вперёд по вашему азимуту."]] call NF_fnc_sqAck;
                } else {
                    [[_drv], ["Поехали к указанной точке.", "Есть, трогаюсь по маршруту.", "Принял, веду машину в точку."]] call NF_fnc_sqAck;
                };
            } else {
                private _u = _first;
                [_u, _v, _pt] spawn {
                    params ["_u", "_v", "_pt"];
                    [_u] call NF_fnc_obFree;
                    [_u, "assignAsDriver", _v] call NF_fnc_netCall;
                    [[_u], "orderGetIn", true] call NF_fnc_netCall;
                    private _t0 = time + 25;
                    waitUntil { sleep 1; !alive _u || {!alive _v} || {driver _v == _u} || {time > _t0} };
                    if (alive _u && {alive _v}) then {
                        if (driver _v != _u && {isNull driver _v} && {_u distance _v < 15}) then { [_u, "moveInDriver", _v] call NF_fnc_netCall };
                        [_v, "engineOn", true] call NF_fnc_netCall;
                        [_u, "doMove", _pt] call NF_fnc_netCall;
                    };
                };
                [[_u], [
                    "Сажусь за руль ближайшей машины и выдвигаюсь по направлению.",
                    "Занимаю место водителя и трогаюсь к точке.",
                    "Принял, беру управление машиной и веду вперёд."
                ]] call NF_fnc_sqAck;
            };
        } else {
            { [_x] call NF_fnc_obFree; [_x, "doMove", _pt] call NF_fnc_netCall } forEach _who;
            [_who, [
                "Машин в трёхстах метрах нет, выдвигаемся к рубежу пешком.",
                "Свободной техники рядом нет, идём в указанном направлении пешим порядком.",
                "Принял, транспорта нет, двигаемся вперёд пешком."
            ]] call NF_fnc_sqAck;
        };
        true
    };
    if ([" наблюдай", " смотри на ", " смотрите на ", " смотри туда", " смотрите туда", " контролируй", " держи сектор", " сектор "] call _has) exitWith {
        private _dir = -1;
        { _x params ["_p", "_d"]; if (_p call _has) exitWith { _dir = _d } } forEach [
            [[" северо-восток"], 45], [[" юго-восток"], 135], [[" юго-запад"], 225], [[" северо-запад"], 315],
            [[" север"], 0], [[" восток"], 90], [[" юг"], 180], [[" запад"], 270]
        ];
        if (_dir < 0 && {_aim isEqualTo []}) then {
            private _baseDir = getDir _pl;
            { [_x, "doWatch", (AGLToASL (_x getPos [200, _baseDir + ((_forEachIndex mod 3) - 1) * 20]))] call NF_fnc_netCall } forEach _who;
            [_who, [
                "Держу сектор прямо по вашему направлению.",
                "Принял, наблюдаю вперёд по курсу командира.",
                "Контролирую передний сектор по вашему взгляду."
            ]] call NF_fnc_sqAck;
        } else {
            { [_x, "doWatch", (if (_dir < 0) then { AGLToASL _aim } else { AGLToASL (_x getPos [200, _dir]) })] call NF_fnc_netCall } forEach _who;
            [_who, ["Держу указанный сектор.", "Принял, веду наблюдение.", "Контролирую направление."]] call NF_fnc_sqAck;
        };
        true
    };

    // приказы движения и укрытия
    if ([" вольно", " отбой", " свободны", " свободен", " в строй", " все ко мне в строй", " стройся"] call _has) exitWith {
        { [_x] call NF_fnc_obFree; [_x, "enableAI", "PATH"] call NF_fnc_netCall; [_x, "setUnitPos", "AUTO"] call NF_fnc_netCall; [_x, "setUnitCombatMode", "YELLOW"] call NF_fnc_netCall; [_x, "doWatch", objNull] call NF_fnc_netCall; [_x, "doFollow", (leader _x)] call NF_fnc_netCall } forEach _who;
        [group _pl, "setBehaviourStrong", "AWARE"] call NF_fnc_netCall; [group _pl, "setSpeedMode", "NORMAL"] call NF_fnc_netCall; [group _pl, "setCombatMode", "YELLOW"] call NF_fnc_netCall;
        [_who, ["Есть, в строю.", "Принял."]] call NF_fnc_sqAck; true
    };
    private _order = _text call NF_fnc_obParse;
    if ([" на базу", " возвращайтесь на базу", " на аэродром"] call _has) then { _order = ["go", "base"] };
    if (_order isEqualTo []) exitWith { false };
    _order params ["_a", "_arg"];
    if (_a in ["quiet", "hands"]) exitWith { false };
    private _useAim = _aim;
    private _autoAim = false;
    if (_a == "go" && {_arg == "aim"} && {_useAim isEqualTo []}) then {
        _useAim = [_pl, []] call NF_fnc_sqDefPos;
        _autoAim = true;
    };
    if (_a == "getin") then {
        private _vCheck = [_pl, _cursor] call NF_fnc_sqFindVeh;
        if (isNull _vCheck) exitWith {
            { [_x] call NF_fnc_obFree; [_x, "doFollow", _pl] call NF_fnc_netCall } forEach _who;
            [_who, [
                "Исправных машин в трёхстах метрах нет, двигаемся за вами пешком.",
                "Свободной техники рядом не нашли, идём в пешем строю.",
                "Принял, транспорта поблизости нет, продолжаем движение пешком."
            ]] call NF_fnc_sqAck;
            true
        };
    };
    {
        if (_a == "stop") then { [_x] call NF_fnc_obFree; [_x, "enableAI", "PATH"] call NF_fnc_netCall; [_x, "doFollow", (leader _x)] call NF_fnc_netCall }
        else { [_pl, _x, _a, [_arg, ""] select (_a in ["stay", "hide", "lie"]), _useAim] call NF_fnc_sqAct };
    } forEach _who;
    if (_autoAim) then {
        [_who, [
            "Выдвигаюсь вперёд по вашему направлению на сто пятьдесят метров.",
            "Принял, иду прямо по курсу командира.",
            "Есть, занимаю рубеж в ста пятидесяти метрах впереди."
        ]] call NF_fnc_sqAck;
    } else {
        [_who, ["Есть, выполняю.", "Принял, выполняю приказ.", "Понял, командир, приступаю."]] call NF_fnc_sqAck;
    };
    true
};

// сказано командиром в групповом канале (или всем бойцам разом)
NF_fnc_sqHandle = {
    if (!isServer) exitWith {};
    params [["_pl", objNull, [objNull]], ["_text", "", [""]], ["_aim", [], [[]]], ["_cursor", objNull, [objNull]]];
    if !([_pl] call NF_fnc_rpOwn) exitWith {};
    if (count _aim != 3 || {(_aim findIf { !(_x isEqualType 0) || {!finite _x} }) >= 0} || {_aim distance _pl > 600}) then { _aim = [] };
    _text = [_text, NF_talk_cfg get "maxText"] call NF_fnc_talkClean;
    if (_text == "" || {([_pl] call NF_fnc_sqMembers) isEqualTo []}) exitWith {};
    ["Командир", _text] call NF_fnc_sqLog;
    NF_sq_nextIdle = time + 150 + random 120;
    if !([_pl, _text, _aim, _cursor] call NF_fnc_sqCommand) then { [_pl, "say", _text, _aim] call NF_fnc_squadAsk };
};

// ---------- подключение к прежним разговорам ----------
if (isServer) then {
    // «всем бойцам» из окна разговора — тем же путём, чтобы отвечали, слыша друг друга
    if (isNil "NF_sqOrigAll") then { NF_sqOrigAll = NF_fnc_talkAskAll };
    NF_fnc_talkAskAll = {
        params [["_pl", objNull, [objNull]], ["_list", [], [[]]], ["_text", "", [""]], ["_armed", false, [false]], ["_aim", [], [[]]]];
        if (!isNull _pl && {_list findIf { !(_x isEqualType objNull) || {group _x != group _pl} } < 0}) exitWith { [_pl, _text, _aim, objNull] call NF_fnc_sqHandle };
        _this call NF_sqOrigAll
    };
    // разговор с одним бойцом остаётся в общей памяти отделения
    if (isNil "NF_sqOrigReply") then { NF_sqOrigReply = NF_fnc_talkReply };
    NF_fnc_talkReply = {
        private _p = NF_talk_pending getOrDefault [_this param [0, ""], createHashMap];
        private _a = _this param [1, ""];
        private _say = if (_a isEqualType "") then { _a } else { _this param [2, ""] };
        private _res = _this call NF_sqOrigReply;
        if (!isNil "_res" && {_res isEqualTo "ok"} && {count _p > 0}) then {
            private _u = _p getOrDefault ["unit", objNull];
            private _pl = _p getOrDefault ["player", objNull];
            if (!isNull _u && {!isNull _pl} && {group _u == group _pl} && {_say isEqualType ""}) then {
                ["Командир", format ["(%1) %2", [_u] call NF_fnc_sqName, _p getOrDefault ["text", ""]]] call NF_fnc_sqLog;
                [[_u] call NF_fnc_sqName, _say] call NF_fnc_sqLog;
            };
        };
        if (isNil "_res") exitWith {};
        _res
    };
    if (isNil "NF_sqOrigFacts") then { NF_sqOrigFacts = NF_fnc_talkFacts };
    NF_fnc_talkFacts = {
        private _res = _this call NF_sqOrigFacts;
        params ["_u", "_pl"];
        if (group _u == group _pl && {NF_sq_log isNotEqualTo []}) then {
            (_res select 0) pushBack ("Недавно в отделении (ты это слышал): " + ((NF_sq_log select [(count NF_sq_log - 8) max 0]) joinString " / "));
        };
        _res
    };

    if (!isNil "NF_sqKillEH") then { removeMissionEventHandler ["EntityKilled", NF_sqKillEH] };
    NF_sqKillEH = addMissionEventHandler ["EntityKilled", {
        params ["_dead"];
        if (!(_dead isKindOf "CAManBase") || {isPlayer _dead}) exitWith {};
        private _g = group _dead;
        if (isNull _g || {(units _g) findIf { isPlayer _x } < 0}) exitWith {};
        private _l = (units _g) select { alive _x && {_x != _dead} && {!isPlayer _x} && {!([_x] call NF_fnc_sqDown)} };
        if (_l isEqualTo []) exitWith {};
        private _n = [_dead] call NF_fnc_sqName;
        [([_l, _dead] call NF_fnc_sqSorted) select 0, format [selectRandom ["%1 убит! %1 убит!", "Потеряли %1…", "%1 больше нет, командир."], _n], 1.5] call NF_fnc_sqSay;
        NF_sq_nextIdle = time + 240;
    }];

    if (!isNil "NF_sqLoop") then { terminate NF_sqLoop };
    NF_sqLoop = [] spawn {
        sleep 20;
        while {NF_winner == ""} do {
            private _seen = [];
            {
                private _pl = _x;
                if (alive _pl && {!(group _pl in _seen)} && {([_pl] call NF_fnc_sqMembers) isNotEqualTo []}) then {
                    _seen pushBack (group _pl);
                    [_pl] call NF_fnc_sqWatch;
                    // разговоры в затишье: только пока служба разговоров отвечает
                    private _e = _pl findNearestEnemy _pl;
                    private _calm = isNull _e || {!alive _e} || {_pl distance _e > 500} || {(_pl knowsAbout _e) < 1};
                    if (!NF_sq_quiet && {time > NF_sq_nextIdle} && {_calm} && {time > NF_sq_contactT + 60}
                        && {(time - (missionNamespace getVariable ["NF_talkAlive", -1e6])) < 90}) then {
                        NF_sq_nextIdle = time + 180 + random 240;
                        [_pl, "idle"] call NF_fnc_squadAsk;
                    };
                };
            } forEach ((call NF_fnc_utilPlayers));
            sleep 5;
        };
    };
};

if (hasInterface) then {
    if (!isNil "NF_sqChatEH") then { removeMissionEventHandler ["HandleChatMessage", NF_sqChatEH] };
    // 3 — канал группы, 4 — канал машины
    NF_sqChatEH = addMissionEventHandler ["HandleChatMessage", {
        params ["_channel", "_owner", "_from", "_text", "_person", "_name", "_strId", "_forced", "_playerMessage"];
        if (_channel in [3, 4] && {_playerMessage} && {_person isEqualTo player} && {alive player} && {(_text find "/") != 0}) then {
            private _t = _text;
            if (((_t call NF_fnc_talkLower) find "нпс:") == 0) then { _t = trim (toString ((toArray _t) select [count toArray "нпс:"])) };
            [player, _t, [objNull] call NF_fnc_obAim, cursorObject] remoteExec ["NF_fnc_sqHandle", 2];
        };
        nil
    }];
};

// На сервере, клиенте и HC: только текущий владелец читает локальные переменные ACE.
// NF_sqHurtL остаётся серверным предыдущим уровнем для докладов; его не затираем.
if (!isNil "NF_sqStateLoop") then {terminate NF_sqStateLoop};
NF_sqStateLoop = [] spawn {
    while {(missionNamespace getVariable ["NF_winner", ""]) == ""} do {
        private _grps = [];
        { if (!isNull group _x) then { _grps pushBackUnique (group _x) } } forEach (call NF_fnc_utilPlayers);
        {
            {
                private _u = _x;
                if (local _u && {alive _u}) then {
                    private _state = [clientOwner, [_u] call NF_fnc_sqHurt, [_u] call NF_fnc_sqDown];
                    if (_state isNotEqualTo (_u getVariable ["NF_sqMedical", []])) then {
                        _u setVariable ["NF_sqMedical", _state, true];
                    };
                };
            } forEach units _x;
        } forEach _grps;
        sleep 5;
    };
};
