// «Южный крест» · слой SX — быстрые реплики старого «Южного креста» (таблица переноса, строка 16).
// Нейросеть Напфа (nf\talk.sqf) остаётся основным путём разговора. Это меню — запасной путь, когда служба разговоров молчит:
// на сервере NF_talk_fb = true или NF_talkAlive старше NF_talk_cfg "aliveMax" (сервер публикует это как SX_talkFb).
// Игрок смотрит на человека, выбирает «Быстрые реплики» и одну из четырёх реплик (цифры 1–4):
//   1 спросить о противнике, 2 спросить дорогу к своим, 3 попросить уйти в укрытие, 4 попросить помощи.
// Житель отвечает заготовленной фразой; тон и откровенность зависят от его настроения и репутации посёлка (sx\villages.sqf).
// Приказ «в укрытие» решается и исполняется тем же путём, что у Напфа: NF_fnc_obJudge → NF_fnc_obGive (+ NF_fnc_obAll — соседи);
// метки постов, лечение и выдача вещей — через NF_fnc_talkAct. Ответ — в ту же ленту и чат (NF_fnc_talkShow) и в журнал (NF_fnc_rpRecord).
// Грузится на КАЖДОЙ машине: ответы считает сервер, меню и действие — у клиента.
// Вкладка «Южный крест»: строка «Быстрые реплики» переключает «только без нейросети» / «всегда».

if (!isNil "SX_tmLoaded") exitWith {};
SX_tmLoaded = true;

// реплики игрока (нужны и серверу — для журнала разговоров)
SX_tmLines = createHashMapFromArray [
    ["enemy", "Солдат противника поблизости не видели?"],
    ["road",  "Как отсюда добраться до наших?"],
    ["hide",  "Уходите в укрытие, здесь может быть бой!"],
    ["help",  "Нам нужна помощь."]
];

// ================================================================== сервер
if (isServer) then {
    // [NPC, игрок, реплика, оружие поднято, памятка фактов, посты, разрешённые действия, вещи] → [ответ, действия Напфа [[имя, аргумент], …]]
    SX_fnc_tmAnswer = {
        params ["_u", "_pl", "_key", "_armed", "_fx", "_marks", "_can", "_items"];
        private _civ = (_u call NF_fnc_talkSide) == "CIV";
        private _cls = _u call NF_fnc_obClass;
        private _mood = _u getVariable ["NF_mood", 0];
        private _town = _u getVariable ["NF_npcTown", ""];
        private _rep = if (!isNil "SX_fnc_vRep") then { [_town] call SX_fnc_vRep } else { 50 };
        // откровенность 0..100: у жителя — его настроение и репутация посёлка поровну, у военного — только настроение
        private _v = if (_civ) then { round ((50 + 50 * _mood + _rep) / 2) } else { round (50 + 50 * _mood) };
        private _uPos = getPosATL _u;
        private _posts = _fx getOrDefault ["posts", []];
        private _say = "";
        private _acts = [];
        switch (_key) do {
            case "enemy": {
                if (_cls == "captive") exitWith {
                    ([_u, _pl, _armed] call NF_fnc_obJudge) params ["", "", "", "_f"];
                    if (_f > 0.6 && {_posts isNotEqualTo []}) then {
                        _say = format ["Ладно, ладно… %1.", (_posts select [0, 2]) joinString "; "];
                        if ("mark" in _can) then { _acts pushBack ["mark", 2 min (count _posts)] };
                    } else {
                        _say = selectRandom ["Ничего я тебе не скажу.", "Не знаю я ничего."];
                    };
                };
                if (_civ && {_v < 35}) exitWith {
                    _say = selectRandom ["Ничего не видел и видеть не хочу.", "Спросите кого-нибудь другого.", "За такие разговоры потом голову снимут."];
                };
                private _parts = [];
                if (_posts isEqualTo []) then {
                    _parts pushBack (_fx getOrDefault ["noPosts", "Солдат поблизости не видел."]);
                } else {
                    _parts pushBack format ["Видел. %1.", (_posts select [0, [1, 2] select (_v >= 50)]) joinString "; "];
                    if (_v >= 50 && {"mark" in _can}) then { _acts pushBack ["mark", 2 min (count _posts)] };
                };
                if (!isNil "SX_fnc_vilOccNear") then {
                    private _o = [_uPos, 6000] call SX_fnc_vilOccNear;
                    if (_o != "") then { _parts pushBack _o };
                };
                // тайник, снайпер, СВУ, командир — только тем, кому доверяют
                if (_v >= 60 && {!isNil "SX_fnc_sjRumor"}) then {
                    private _r = [_uPos, _pl] call SX_fnc_sjRumor;
                    if (_r != "") then { _parts pushBack _r };
                };
                _say = _parts joinString " ";
            };
            case "road": {
                if (_civ && {_v < 30}) exitWith { _say = selectRandom ["Сами найдёте дорогу.", "Не знаю я никаких дорог."] };
                private _best = [];
                private _bd = 1e9;
                {
                    private _tp = [(_x select 1) select 0, (_x select 1) select 1, 0];
                    private _d = _tp distance2D _uPos;
                    if (_d > 600 && {_d < _bd} && {(_tp call NF_fnc_ownerAt) == "WEST"}) then { _bd = _d; _best = [_x select 0, _tp] };
                } forEach NF_towns;
                private _base = "WEST" call NF_fnc_basePos;
                private _parts = [];
                if (_best isNotEqualTo []) then { _parts pushBack format ["Ваши ближе всего у %1 — %2.", _best select 0, [_uPos, _best select 1] call NF_fnc_talkWhere] };
                _parts pushBack format ["До вашей базы — %1.", [_uPos, _base] call NF_fnc_talkWhere];
                if (_v >= 50) then { _parts pushBack (_fx getOrDefault ["front", ""]) };
                if (_v >= 60 && {!isNil "SX_fnc_sjRumor"}) then {
                    private _r = [_uPos, _pl, ["sxied"]] call SX_fnc_sjRumor;
                    if (_r != "") then { _parts pushBack _r };
                };
                _say = (_parts select { _x != "" }) joinString " ";
            };
            case "hide": {
                private _ok = ([_u, _pl, _armed] call NF_fnc_obJudge) select 0;
                if ("hide" in _ok) then {
                    private _mode = _ok get "hide";
                    if ([_u, _pl, "hide", "", _mode] call NF_fnc_obGive) then {
                        _say = switch (_mode) do {
                            case "fear": { "Ухожу, ухожу, только не стреляйте!" };
                            case "squad": { "Есть в укрытие." };
                            case "duty": { "Понял, укрываюсь." };
                            default { selectRandom ["Спасибо, что предупредили. Ухожу в дом.", "Поняли. Прячемся."] };
                        };
                        // посёлок доверяет — человек зовёт соседей; каждый решает сам (та же проверка Напфа)
                        if (_civ && {_v >= 60}) then {
                            [_u, _pl, "hide", _armed] call NF_fnc_obAll;
                            _say = _say + " Соседей тоже позову.";
                        };
                    } else {
                        _say = "Да некуда тут прятаться.";
                    };
                } else {
                    _say = switch (_cls) do {
                        case "civ": { if (_v < 35) then { "Это мой дом, никуда я не пойду." } else { "Сначала скажите, что тут будет." } };
                        case "captive": { "Я тебе не подчиняюсь." };
                        default { "У меня свой приказ." };
                    };
                };
            };
            case "help": {
                if ("heal" in _can) exitWith { _say = "Сейчас осмотрю ваших раненых."; _acts pushBack ["heal", 0] };
                if (_civ && {_v < 35}) exitWith { _say = selectRandom ["Самим бы кто помог.", "Ничем не могу помочь."] };
                private _give = ["medkit", "water", "food"] select { _x in _items };
                if ("give" in _can && {_v >= 45} && {_give isNotEqualTo []}) exitWith {
                    _say = switch (_give select 0) do {
                        case "medkit": { "Возьмите аптечку. Больше при себе нет." };
                        case "water": { "Вот вода. Больше ничем не помогу." };
                        default { "Возьмите поесть. Немного, но всё же." };
                    };
                    _acts pushBack ["give", _give select 0];
                };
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
                    format ["Нечем помочь. Ближайший медпункт — %1, %2.", _hosp select 0, [_uPos, _hosp select 2] call NF_fnc_talkWhere]
                } else { "Нечем помочь, спросите у своих медиков." };
            };
        };
        if (_say == "") then { _say = "…" };
        [_say, _acts]
    };

    // клиент → сервер: [игрок, NPC, реплика, оружие поднято]
    SX_fnc_tmAsk = {
        params [["_pl", objNull, [objNull]], ["_u", objNull, [objNull]], ["_key", "", [""]], ["_armed", false, [false]]];
        if !([_pl] call NF_fnc_rpOwn && {[_u, _pl] call NF_fnc_talkEligible}) exitWith {};
        if ((_pl distance _u) > (NF_talk_cfg get "distClose") || {!(_key in SX_tmLines)}) exitWith {};
        if (time < (_pl getVariable ["SX_tmT", 0])) exitWith {};
        _pl setVariable ["SX_tmT", time + 2];
        private _held = _u getVariable ["NF_talkWith", objNull];
        if (_u getVariable ["NF_talkHeld", false] && {!isNull _held} && {alive _held} && {_held != _pl}) exitWith {
            ["Разговор", "Собеседник занят разговором."] remoteExecCall ["NF_fnc_clientNotify", _pl];
        };
        private _npc = [_u] call NF_fnc_talkIdentity;
        [_u, _pl] call NF_fnc_talkHold;
        ([_u, _pl] call NF_fnc_talkFacts) params ["", "_fx", "_marks"];
        ([_u, _pl, _marks] call NF_fnc_talkCan) params ["_can", "_items"];
        ([_u, _pl, _key, _armed, _fx, _marks, _can, _items] call SX_fnc_tmAnswer) params ["_say", "_acts"];
        { _x params ["_a", ["_arg", 0]]; if (_a in _can) then { [_u, _pl, _a, _arg, _marks, _items] call NF_fnc_talkAct } } forEach _acts;
        if (!isNil "NF_fnc_rpRecord") then {
            [_pl, "LOCAL", name _pl, SX_tmLines get _key, _npc, 0] call NF_fnc_rpRecord;
            [_pl, "LOCAL", _u getVariable ["NF_npcName", name _u], _say, _npc, 1] call NF_fnc_rpRecord;
        };
        [_u, _say, true, false] remoteExec ["NF_fnc_talkShow", _pl];
        ["TALK", format ["быстрая реплика %1 → %2: %3", _key, _npc, _say]] call SX_fnc_log;
        // отпустить, если 30 с с ним больше не говорили (окно Напфа или новая реплика продлевают остановку сами)
        [_u, _pl] spawn {
            params ["_u", "_pl"];
            sleep 30;
            if (!isNull _u && {(_u getVariable ["NF_talkWith", objNull]) isEqualTo _pl} && {(time - (_u getVariable ["NF_talkHeldT", 0])) >= 29}) then { [_u] call NF_fnc_talkRelease };
        };
    };

    // нейросеть молчит? — публикуем для клиентов (раз в 5 с, только при смене)
    [] spawn {
        while { true } do {
            private _fb = (missionNamespace getVariable ["NF_talk_fb", false])
                || {(time - (missionNamespace getVariable ["NF_talkAlive", -1e6])) >= (NF_talk_cfg getOrDefault ["aliveMax", 60])};
            if (_fb isNotEqualTo (missionNamespace getVariable ["SX_talkFb", -1])) then {
                SX_talkFb = _fb;
                publicVariable "SX_talkFb";
                ["TALK", format ["быстрые реплики ЮК: %1", ["выключены (нейросеть отвечает)", "включены (нейросеть не отвечает)"] select _fb]] call SX_fnc_log;
            };
            sleep 5;
        };
    };
};

// ================================================================== клиент
if (hasInterface) then {
    if (isNil "SX_tmAlways") then { SX_tmAlways = false };

    // короткое меню (как командное меню отряда): цифры 1–4
    SX_tmMenu = [
        ["Быстрые реплики", false],
        [SX_tmLines get "enemy", [2], "", -5, [["expression", "['enemy'] call SX_fnc_tmSend"]], "1", "1"],
        [SX_tmLines get "road",  [3], "", -5, [["expression", "['road'] call SX_fnc_tmSend"]], "1", "1"],
        [SX_tmLines get "hide",  [4], "", -5, [["expression", "['hide'] call SX_fnc_tmSend"]], "1", "1"],
        [SX_tmLines get "help",  [5], "", -5, [["expression", "['help'] call SX_fnc_tmSend"]], "1", "1"]
    ];

    SX_fnc_tmOn = { SX_tmAlways || {missionNamespace getVariable ["SX_talkFb", true]} };

    SX_fnc_tmOpen = {
        SX_tmNpc = call NF_fnc_talkPick;
        if (isNull SX_tmNpc) exitWith {};
        showCommandingMenu "#USER:SX_tmMenu";
    };

    SX_fnc_tmSend = {
        params [["_key", "", [""]]];
        private _u = missionNamespace getVariable ["SX_tmNpc", objNull];
        if (isNull _u || {!alive _u} || {(player distance _u) > (NF_talk_cfg get "distClose")}) exitWith { hint "Собеседник слишком далеко." };
        private _line = SX_tmLines getOrDefault [_key, ""];
        if (_line == "") exitWith {};
        systemChat format ["%1: %2", name player, _line];
        [_u, 0, _line] call NF_fnc_talkPush;
        [player, _u, _key, (currentWeapon player) != "" && {!(weaponLowered player)}] remoteExecCall ["SX_fnc_tmAsk", 2];
    };

    // одно действие на игроке; после смены бойца или возрождения ставится заново
    SX_fnc_tmEnsure = {
        if (isNull player || {!alive player}) exitWith {};
        private _old = missionNamespace getVariable ["SX_tmActUnit", objNull];
        private _id = missionNamespace getVariable ["SX_tmActId", -1];
        if (_old isEqualTo player && {_id in (actionIDs player)}) exitWith {};
        if (!isNull _old && {_id >= 0}) then { _old removeAction _id };
        SX_tmActId = player addAction ["<t color='#c8e6a0'>Быстрые реплики</t>", { call SX_fnc_tmOpen }, nil, 5.4, false, true, "",
            "(call SX_fnc_tmOn) && {isNull (uiNamespace getVariable ['NF_talk_disp', displayNull])} && {!isNull (call NF_fnc_talkPick)}", 3];
        SX_tmActUnit = player;
    };
    [] spawn {
        waitUntil { sleep 1; !isNull player };
        while { true } do { call SX_fnc_tmEnsure; sleep 5 };
    };

    // вкладка «Южный крест»
    SX_menuRows pushBack {
        private _fb = missionNamespace getVariable ["SX_talkFb", true];
        [[format ["Быстрые реплики: %1%2", ["только без нейросети", "всегда"] select SX_tmAlways, [" (нейросеть отвечает)", " (нейросеть молчит — меню включено)"] select _fb], "sx_tm_mode", "",
            "Нажмите «Выполнить», чтобы переключить.<br/>Посмотрите на человека и выберите «Быстрые реплики» в меню действий: 1 — о противнике, 2 — дорога к своим, 3 — в укрытие, 4 — помощь.<br/>Ответ зависит от настроения человека и репутации посёлка. Основной разговор — «Поговорить» (нейросеть)."]]
    };
    SX_menuDo set ["sx_tm_mode", {
        SX_tmAlways = !SX_tmAlways;
        [format ["Быстрые реплики: %1", ["только без нейросети", "всегда"] select SX_tmAlways], true] call NF_fnc_menuNote;
    }];
};
