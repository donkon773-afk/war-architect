// «Южный крест · Фронт» — эфир с настоящими людьми на карте.
if !("broadcast" call SX_fnc_on) exitWith {};
if (isNil "SX_broadcastLoaded") then { SX_broadcastLoaded = true } else { if (SX_broadcastLoaded) exitWith {} };

SX_casters = [];
SX_casterList = [];
SX_casterHistory = createHashMap;
SX_broadcastQueue = [];
SX_broadcastLast = createHashMap;

SX_fnc_casterFind = {
    params [["_query", "", [""]]];
    private _q = toLower _query;
    private _i = SX_casters findIf {
        toLower (_x getOrDefault ["id", ""]) == _q ||
        {toLower (_x getOrDefault ["name", ""]) == _q}
    };
    if (_i < 0) then {
        _i = SX_casters findIf {
            private _name = toLower (_x getOrDefault ["name", ""]);
            private _station = toLower (_x getOrDefault ["station", ""]);
            _q != "" && {(_name find _q) >= 0 || {(_station find _q) >= 0}}
        };
    };
    if (_i < 0) then {createHashMap} else {SX_casters select _i}
};

SX_fnc_casterNear = {
    params [["_pos", [0, 0, 0], [[], objNull]]];
    if (_pos isEqualType objNull) then {_pos = getPosATL _pos};
    private _best = createHashMap;
    private _dist = 1e9;
    {
        private _u = _x getOrDefault ["unit", objNull];
        if ((_x getOrDefault ["alive", false]) && {!isNull _u} && {alive _u}) then {
            private _d = _pos distance2D _u;
            if (_d < _dist) then {_dist = _d; _best = _x};
        };
    } forEach SX_casters;
    _best
};

SX_fnc_casterMemory = {
    params [["_caster", "", ["", createHashMap]]];
    private _id = if (_caster isEqualType createHashMap) then {
        _caster getOrDefault ["id", ""]
    } else {
        _caster
    };
    private _rows = SX_casterHistory getOrDefault [_id, []];
    private _out = [];
    {
        _x params ["_day", "_clock", "_channel", "_text"];
        _out pushBack format ["день %1, %2, %3: %4", _day, _clock, _channel, _text];
    } forEach (_rows select [(count _rows - 8) max 0, (count _rows) min 8]);
    _out
};

// [ведущий или id, канал, текст, id события или список id] — единственный путь в эфир.
SX_fnc_casterSay = {
    params [
        ["_caster", "", ["", createHashMap]],
        ["_channel", "", [""]],
        ["_text", "", [""]],
        ["_eventIds", [], [[], 0]]
    ];
    if (!isServer || {_text == ""}) exitWith {};
    private _c = if (_caster isEqualType createHashMap) then {
        _caster
    } else {
        _caster call SX_fnc_casterFind
    };
    if (count _c == 0) exitWith {};
    private _unit = _c getOrDefault ["unit", objNull];
    if (isNull _unit || {!alive _unit} || {!(_c getOrDefault ["alive", false])}) exitWith {};
    if (_channel == "") then {_channel = _c getOrDefault ["channel", "civ2"]};
    private _speaker = _c getOrDefault ["name", "Эфир"];
    private _side = _c getOrDefault ["side", ""];
    [_channel, _speaker, _text, _side] call NF_fnc_radioSay;

    private _ids = if (_eventIds isEqualType 0) then {[_eventIds]} else {_eventIds};
    private _firstId = _ids param [0, 0];
    private _lines = _c getOrDefault ["lines", []];
    _lines pushBack [serverTime, _text, _firstId];
    if (count _lines > 12) then {_lines deleteAt 0};
    _c set ["lines", _lines];

    private _history = SX_casterHistory getOrDefault [_c get "id", []];
    _history pushBack [missionNamespace getVariable ["SX_dayNo", 1], [dayTime, "HH:MM"] call BIS_fnc_timeToString, _channel, _text];
    if (count _history > 12) then {_history deleteAt 0};
    SX_casterHistory set [_c get "id", _history];

    {
        private _evId = _x;    // внутри findIf _x — уже запись события, номер берём заранее
        private _i = SX_events findIf {(_x getOrDefault ["id", -1]) isEqualTo _evId};
        if (_i >= 0) then {
            private _event = SX_events select _i;
            private _aired = _event getOrDefault ["aired", createHashMap];
            _aired set [_channel, serverTime];
            _event set ["aired", _aired];
        };
    } forEach _ids;

    if (!isNil "NF_fnc_rpEvent") then {
        [_c getOrDefault ["station", ""], format ["%1 в эфире: %2", _speaker, _text]] call NF_fnc_rpEvent;
    };
};

SX_fnc_casterPublish = {
    SX_casterList = SX_casters apply {
        [
            _x getOrDefault ["id", ""],
            _x getOrDefault ["name", ""],
            _x getOrDefault ["role", ""],
            _x getOrDefault ["station", ""],
            _x getOrDefault ["channel", ""]
        ]
    };
    publicVariable "SX_casterList";
};

if (!isServer) exitWith {};

private _townPos = {
    params ["_name"];
    private _i = NF_towns findIf {(_x select 0) == _name};
    if (_i < 0) then {[0, 0, 0]} else {+((NF_towns select _i) select 1)}
};
private _poiPos = {
    params ["_name"];
    private _i = SX_poi findIf {(_x select 1) == _name};
    if (_i < 0) then {[0, 0, 0]} else {+((SX_poi select _i) select 2)}
};

private _defs = [
    ["radio_perth", "Радио Перт", "ведущий станции", "WEST", "civ2", "Радио Перт", ["town", "Перт"], "Спокойный голос, который не повышает тон даже в трудный день."],
    ["voice_adelaide", "Голос Аделаиды", "ведущий станции", "EAST", "civ2", "Голос Аделаиды", ["town", "Аделаида"], "Говорит прямо и не любит лишних слов."],
    ["melbourne_one", "Мельбурн-1", "ведущий станции", "EAST", "civ2", "Мельбурн-1", ["town", "Мельбурн"], "Любит музыку и короткие добрые истории."],
    ["radio_sydney", "Радио Сидней", "ведущий станции", "EAST", "civ2", "Радио Сидней", ["town", "Сидней"], "Держится бодро и бережёт слушателям хорошее настроение."],
    ["radio_darwin", "Радио Дарвин", "ведущий станции", "EAST", "civ2", "Радио Дарвин", ["town", "Дарвин"], "Говорит размеренно и напоминает слушателям пить воду."],
    ["free_wave", "Свободная волна", "ведущий станции", "GUER", "sth", "Свободная волна", ["town", "Алис-Спрингс"], "Говорит тихо, но с упрямой надеждой."],
    ["police_perth", "Павел Крылов", "диспетчер полиции", "WEST", "pol", "Полиция Перта", ["poi", "участок Перта"], "Точный и собранный диспетчер."],
    ["police_adelaide", "Мария Соколова", "диспетчер полиции", "EAST", "pol", "Полиция Аделаиды", ["poi", "участок Аделаиды"], "Внимательная диспетчер, которая говорит коротко."],
    ["hospital_perth", "Анна Белова", "диспетчер госпиталя", "WEST", "res", "Госпиталь Перта", ["poi", "госпиталь Перта"], "Тёплый голос, даже когда очень устала."],
    ["hospital_adelaide", "Игорь Назаров", "диспетчер госпиталя", "EAST", "res", "Госпиталь Аделаиды", ["poi", "госпиталь Аделаиды"], "Спокойный врач, который не обещает лишнего."],
    ["atc_perth", "Елена Волкова", "диспетчер аэродрома", "WEST", "atc", "Аэродром Перта", ["airport", "Перт"], "Любит ясные сообщения и порядок в эфире."],
    ["truck_driver", "Денис Ковалёв", "дальнобойщик", "GUER", "cb", "Любительский канал", ["town", "Перт"], "Шутит о дороге и всегда благодарит за подсказки."],
    ["farmer_leonora", "Олег Миронов", "фермер", "GUER", "cb", "Любительский канал", ["town", "Леонора"], "Немногословный фермер, который заботится о соседях."],
    ["fisher_cape", "Сергей Лапин", "рыбак", "GUER", "cb", "Любительский канал", ["town", "Кейп-Перон"], "Терпеливый рыбак с сухим чувством юмора."],
    ["doctor_rover", "Вера Андреева", "врач", "GUER", "cb", "Любительский канал", ["poi", "госпиталь Перта"], "Говорит мягко и просит людей беречь себя."],
    ["mechanic_roadhouse", "Максим Ершов", "механик", "GUER", "cb", "Любительский канал", ["poi", "Спадс-Роудхаус"], "Механик, который верит, что любую машину можно починить."]
];

private _limit = "actors" call SX_fnc_budget;
private _selected = _defs select [0, _limit min (count _defs)];
{
    _x params ["_id", "_station", "_role", "_side", "_channel", "_stationName", "_where", "_character"];
    private _home = switch (_where select 0) do {
        case "town": {[_where select 1] call _townPos};
        case "poi": {[_where select 1] call _poiPos};
        case "airport": {
            private _i = SX_airports findIf {(_x select 1) find (_where select 1) >= 0};
            if (_i < 0) then {[6896, 18165, 0]} else {+((SX_airports select _i) select 2)}
        };
        default {[0, 0, 0]};
    };
    _home = [_home, 120, 3, 0.4] call SX_fnc_landPos;
    if (_home isEqualTo []) then {_home = [_where select 1] call _townPos};
    private _cls = if (_role == "диспетчер полиции") then {
        [["B_GEN_Soldier_F", "C_man_1", "C_man_polo_1_F"]] call NF_fnc_firstClass
    } else {
        [["C_man_1", "C_man_polo_1_F", "C_man_polo_2_F"]] call NF_fnc_firstClass
    };
    if (_cls != "") then {
        private _building = nearestBuilding _home;
        if (!isNull _building) then {
            private _positions = _building buildingPos -1;
            if (_positions isNotEqualTo []) then {_home = _positions select 0};
        };
        private _unitSide = if (_role == "диспетчер полиции") then {SX_sideW} else {civilian};
        private _group = createGroup [_unitSide, true];
        private _unit = _group createUnit [_cls, _home, [], 0, "NONE"];
        if (!isNull _unit) then {
            _unit setVariable ["SX_caster", _id, true];
            _unit setName (selectRandom [
                ["Алексей", "Ирина", "Михаил", "Ольга", "Николай", "Татьяна", "Андрей", "Светлана"] select (_forEachIndex mod 8)
            ]);
            _unit setVariable ["SX_casterCharacter", _character, true];
            _unit disableAI "PATH";
            _unit setPosATL _home;
            _unit enableSimulationGlobal false;
            SX_casters pushBack (createHashMapFromArray [
                ["id", _id], ["name", _station], ["role", _role], ["side", _side], ["channel", _channel],
                ["station", _stationName], ["home", _home], ["unit", _unit], ["lines", []], ["alive", true],
                ["character", _character], ["lastChatter", -1], ["nextLine", time + 40 + random 50],
                ["nextBulletin", time + 360 + random 120], ["respawnAt", -1]
            ]);
        };
    };
} forEach _selected;

SX_fnc_casterKilled = {
    params ["_unit"];
    if (!isServer || {isNull _unit}) exitWith {};
    private _id = _unit getVariable ["SX_caster", ""];
    private _i = SX_casters findIf {(_x getOrDefault ["id", ""]) == _id};
    if (_i < 0) exitWith {};
    private _c = SX_casters select _i;
    if !(_c getOrDefault ["alive", false]) exitWith {};
    _c set ["alive", false];
    _c set ["respawnAt", time + 300];
    private _event = [
        "broadcast", getPosATL _unit, format ["Погиб человек, который вёл эфир станции «%1».", _c get "station"],
        ["side", _c get "side"], ["witnesses", 0], ["objs", [_unit]], ["scale", 1]
    ] call SX_fnc_event;
    private _lines = _c getOrDefault ["lines", []];
    _lines pushBack [serverTime, "Ведущий погиб.", _event getOrDefault ["id", 0]];
    if (count _lines > 12) then {_lines deleteAt 0};
    _c set ["lines", _lines];
    call SX_fnc_casterPublish;
};

{
    private _unit = _x getOrDefault ["unit", objNull];
    if (!isNull _unit) then {
        _unit addEventHandler ["Killed", {
            params ["_unit"];
            [_unit] call SX_fnc_casterKilled;
        }];
    };
} forEach SX_casters;

if (isNil "SX_broadcastEventHook") then {
    SX_broadcastEventHook = true;
    SX_eventHooks pushBack {
        params ["_event"];
        private _witnesses = _event getOrDefault ["witnesses", 0];
        private _scale = _event getOrDefault ["scale", 1];
        private _kind = _event getOrDefault ["kind", ""];
        private _pos = _event getOrDefault ["pos", [0, 0, 0]];
        private _targets = [];
        private _channel = "civ2";
        private _delay = 60 + random 120;
        if (_kind == "service") then {
            _channel = "res";
            private _dispatchers = SX_casters select {_x getOrDefault ["alive", false] && {(_x getOrDefault ["role", ""]) find "диспетчер" >= 0}};
            if (_dispatchers isNotEqualTo []) then {
                private _best = _dispatchers select 0;
                private _dist = 1e9;
                {
                    private _d = (_x get "home") distance2D _pos;
                    if (_d < _dist) then {_best = _x; _dist = _d};
                } forEach _dispatchers;
                _targets = [_best];
                _channel = _best getOrDefault ["channel", "res"];
            };
        } else {
            if (_witnesses >= 6 || {_scale >= 2}) then {
                private _stations = SX_casters select {_x getOrDefault ["alive", false] && {(_x getOrDefault ["role", ""]) == "ведущий станции"}};
                if (_scale >= 3) then {
                    _targets = _stations;
                } else {
                    if (_stations isNotEqualTo []) then {
                        private _best = _stations select 0;
                        private _dist = 1e9;
                        {
                            private _d = (_x get "home") distance2D _pos;
                            if (_d < _dist) then {_best = _x; _dist = _d};
                        } forEach _stations;
                        _targets = [_best];
                    };
                };
                {
                    if ((_event getOrDefault ["side", ""]) == (_x getOrDefault ["side", ""]) && {(_event getOrDefault ["side", ""]) in ["WEST", "EAST"]}) then {
                        _delay = _delay + 180;
                    };
                } forEach _targets;
            } else {
                if (_witnesses > 0) then {
                    _targets = SX_casters select {_x getOrDefault ["alive", false] && {(_x getOrDefault ["role", ""]) == "дальнобойщик"}};
                    _channel = "cb";
                };
            };
        };
        {
            SX_broadcastQueue pushBack [
                _event getOrDefault ["id", 0],
                _x getOrDefault ["id", ""],
                _channel,
                time + _delay + random 120
            ];
        } forEach _targets;
    };
};

call SX_fnc_casterPublish;

[] spawn {
    private _chatter = [
        ["Добрый день всем, кто сейчас слушает нас.", "Спасибо, что остаетесь на связи.", "Пусть сегодня у каждого найдётся время передохнуть.", "Берегите себя и тех, кто рядом.", "Если можете, помогите соседям.", "Оставайтесь с нами, скоро продолжим."],
        ["Сейчас для вас звучит музыка. Устраивайтесь поудобнее.", "Передаём привет всем, кто сегодня в дороге.", "Пусть в доме будет светло и спокойно.", "Не забывайте пить воду.", "Спасибо всем, кто помогает другим.", "Хорошего дня и спокойного вечера."],
        ["Водители, не торопитесь и держите дистанцию.", "Пожалуйста, не оставляйте машины на проезде.", "Проверяйте запас воды перед дорогой.", "Если вы стоите в очереди, пропускайте тех, кому труднее ждать.", "Не забывайте закрывать двери и окна.", "Пусть сегодняшняя смена пройдёт спокойно."]
    ];
    while {true} do {
        sleep 15;
        private _players = call NF_fnc_utilPlayers;
        {
            private _c = _x;
            private _unit = _c getOrDefault ["unit", objNull];
            if (!isNull _unit && {_c getOrDefault ["alive", false]}) then {
                private _near = _players findIf {_x distance2D _unit < 1500} >= 0;
                _unit enableSimulationGlobal _near;
            };
            if (!(_c getOrDefault ["alive", false]) && {time >= (_c getOrDefault ["respawnAt", 1e9])}) then {
                private _home = _c getOrDefault ["home", [0, 0, 0]];
                private _cls = [["C_man_1", "C_man_polo_1_F", "C_man_polo_2_F"]] call NF_fnc_firstClass;
                if (_cls != "") then {
                    private _group = createGroup [civilian, true];
                    private _newUnit = _group createUnit [_cls, _home, [], 0, "NONE"];
                    if (!isNull _newUnit) then {
                        private _name = selectRandom ["Алексей", "Ирина", "Михаил", "Ольга", "Николай", "Татьяна", "Андрей", "Светлана"];
                        _newUnit setName _name;
                        _newUnit setVariable ["SX_caster", _c get "id", true];
                        _newUnit setVariable ["SX_casterCharacter", _c getOrDefault ["character", ""], true];
                        _newUnit disableAI "PATH";
                        _newUnit addEventHandler ["Killed", {
                            params ["_unit"];
                            [_unit] call SX_fnc_casterKilled;
                        }];
                        _newUnit enableSimulationGlobal false;
                        _c set ["unit", _newUnit];
                        _c set ["name", _name];
                        _c set ["alive", true];
                        _c set ["respawnAt", -1];
                        _c set ["nextLine", time + 45];
                        private _event = ["broadcast", _home, format ["На станции «%1» появился новый ведущий после гибели прежнего.", _c get "station"],
                            ["side", _c get "side"], ["witnesses", 0], ["objs", [_newUnit]], ["scale", 1]] call SX_fnc_event;
                        [_c, _c get "channel", format ["Здравствуйте. Я %1, теперь буду вести эту передачу.", _name], _event getOrDefault ["id", 0]] call SX_fnc_casterSay;
                        call SX_fnc_casterPublish;
                    };
                };
            };
            if (_c getOrDefault ["alive", false] && {time >= (_c getOrDefault ["nextBulletin", 1e9])}) then {
                _c set ["nextBulletin", time + 360 + random 120];
                private _pos = _c getOrDefault ["home", [0, 0, 0]];
                private _events = [1800, 1] call SX_fnc_eventsSince;
                _events = _events select {((_x getOrDefault ["pos", [0, 0, 0]]) distance2D _pos) < 12000};
                _events = _events select [(count _events - 3) max 0, (count _events) min 3];
                private _parts = _events apply {format ["%1: %2", _x getOrDefault ["place", ""], _x getOrDefault ["text", ""]]};
                private _weather = missionNamespace getVariable ["SX_wx", []];
                private _next = missionNamespace getVariable ["SX_wxNext", []];
                private _nowText = if (count _weather > 1) then {str (_weather select 1)} else {"данные о погоде уточняются"};
                private _nextText = if (count _next > 1) then {str (_next select 1)} else {"прогноз пока не поступил"};
                private _minutes = 0;
                if (count _weather > 0 && {count _next > 0} && {(_weather select 0) isEqualType 0} && {(_next select 0) isEqualType 0}) then {
                    _minutes = round ((((_next select 0) - (_weather select 0) + 24) mod 24) * 60);
                };
                private _report = if (_parts isEqualTo []) then {
                    format ["Сводка погоды: сейчас %1. Прогноз через %2 минут игрового времени: %3.", _nowText, _minutes, _nextText]
                } else {
                    format ["События рядом: %1. Погода: сейчас %2; прогноз через %3 минут игрового времени — %4.", _parts joinString " ", _nowText, _minutes, _nextText]
                };
                [_c, _c get "channel", _report, []] call SX_fnc_casterSay;
            };
            if (_c getOrDefault ["alive", false] && {time >= (_c getOrDefault ["nextLine", 1e9])}) then {
                _c set ["nextLine", time + 40 + random 50];
                private _last = _c getOrDefault ["lastChatter", -1];
                private _pool = _chatter select (floor random count _chatter);
                private _pick = floor random count _pool;
                if (count _pool > 1 && {_pick == _last}) then {_pick = (_pick + 1) mod count _pool};
                _c set ["lastChatter", _pick];
                [_c, _c get "channel", _pool select _pick, []] call SX_fnc_casterSay;
            };
        } forEach SX_casters;

        private _keep = [];
        {
            _x params ["_eventId", "_casterId", "_channel", "_due"];
            if (time >= _due) then {
                private _ci = SX_casters findIf {(_x getOrDefault ["id", ""]) == _casterId && {_x getOrDefault ["alive", false]}};
                private _ei = SX_events findIf {(_x getOrDefault ["id", -1]) == _eventId};
                if (_ci >= 0 && {_ei >= 0}) then {
                    private _event = SX_events select _ei;
                    private _text = format ["%1: %2", _event getOrDefault ["place", ""], _event getOrDefault ["text", ""]];
                    [SX_casters select _ci, _channel, _text, _eventId] call SX_fnc_casterSay;
                };
            } else {
                _keep pushBack _x;
            };
        } forEach SX_broadcastQueue;
        SX_broadcastQueue = _keep;

        if (time >= (missionNamespace getVariable ["SX_casterPublishAt", 0])) then {
            SX_casterPublishAt = time + 60;
            call SX_fnc_casterPublish;
        };
    };
};

SX_fnc_casterCall = {
    params [["_player", objNull, [objNull]], ["_id", "", [""]], ["_text", "", [""]]];
    if (!isServer || {isNull _player} || {!isPlayer _player} || {_text == ""}) exitWith {};
    if (isRemoteExecuted && {remoteExecutedOwner != owner _player}) exitWith {};
    private _c = _id call SX_fnc_casterFind;
    if (count _c == 0 || {!(_c getOrDefault ["alive", false])}) exitWith {
        [false, "Собеседник сейчас не выходит в эфир."] remoteExecCall ["NF_fnc_radioReply", _player];
    };
    private _unit = _c getOrDefault ["unit", objNull];
    if (isNull _unit || {!alive _unit} || {isNil "NF_fnc_talkAsk"}) exitWith {
        [false, "Собеседник сейчас не отвечает."] remoteExecCall ["NF_fnc_radioReply", _player];
    };
    private _armed = currentWeapon _player != "" && {!weaponLowered _player};
    private _aim = if (isNil "NF_fnc_obAim") then {[]} else {[_unit] call NF_fnc_obAim};
    [_player, _unit, _text, _armed, _aim] remoteExec ["NF_fnc_talkAsk", 2];
}; 
