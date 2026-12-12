// WarKit — каналы связи: свой канал у каждого отряда, блокпоста и НП, скрытые каналы противника, взлом.
// Грузится на сервере и на клиенте после net.sqf, wk_radio.sqf и radio.sqf. Включается параметром лобби WK_comms.
//  • Канал отряда/блокпоста/НП появляется сам, когда появляется точка, и пропадает вместе с ней.
//    На канале можно говорить: доклад, «что видите», «держать позицию», «ко мне», «отходить» — в любой формулировке.
//    Блокпосты и НП сами докладывают о замеченном противнике.
//  • Каналы противника не видны ни в списке, ни сканером, пока их не взломали.
//  • Взлом: захват вышки — один канал противника на 5 мин; анализатор спектра (DLC Contact) — канал ближней группы
//    или вышка на 2 мин. После взлома противник меняет частоту. Одну вышку нельзя взламывать чаще раза в 15 мин.
//    Работа анализатора может быть запеленгована: противник идёт на точку или накрывает её огнём.
if (!isNil "WK_commsLoaded") exitWith {};
WK_commsLoaded = true;

WK_comms_cfg = createHashMapFromArray [
    ["tick",          15],      // с: шаг серверного цикла
    ["reportCd",      120],     // с: точка докладывает о противнике не чаще
    ["seeRange",      900],     // м: на таком расстоянии точка замечает противника
    ["foeNear",       3000],    // м: группы противника в этом радиусе от игроков получают свой (скрытый) канал
    ["foeFar",        4500],    // м: …и теряют его дальше этого
    ["foeCap",        10],      // каналов групп противника на сторону, не больше
    ["towerHack",     300],     // с: захват вышки — канал противника открыт
    ["devHack",       180],     // с: анализатор — канал группы открыт
    ["devTowerHack",  120],     // с: анализатор у вышки — канал открыт
    ["towerCd",       900],     // с: вышку нельзя взломать повторно
    ["devCd",         60],      // с: перерыв между работами анализатора
    ["devRange",      1200],    // м: анализатор слышит группы в этом радиусе
    ["devTowerRange", 400],     // м: до вышки противника для её взлома
    ["dfGroup",       0.25],    // шанс пеленга при перехвате группы (+0,15, если ближе 400 м)
    ["dfTower",       0.35],    // шанс пеленга при взломе вышки
    ["dfWarn",        0.6],     // шанс, что анализатор предупредит об ответном пеленге
    ["dfStrike",      0.35],    // при пеленге: шанс удара артиллерией/авиацией (иначе — выдвижение пехоты)
    ["dfMoveRange",   1500],    // м: группы противника, которые идут на точку пеленга
    ["strikeAmmo",    ["Sh_82mm_AMOS", "Sh_155mm_AMOS"]],
    ["freqMin",       30.025],  // МГц: диапазон частот новых каналов (УКВ-1)
    ["freqMax",       87.975]
];

WK_fnc_commsOn = { (missionNamespace getVariable ["WK_comms", 1]) == 1 };
WK_fnc_now = { if (isMultiplayer) then { serverTime } else { time } };
WK_fnc_foes = { (["WEST", "EAST", "GUER"] - [_this]) };

// базовый список частот net.sqf (до сдвигов и новых каналов)
WK_baseFreqs = +NF_netFreqs;
if (isNil "WK_dynFreqs") then { WK_dynFreqs = [] };     // [ключ, МГц, сторона, диапазон, название, режим, канал]
if (isNil "WK_freqShift") then { WK_freqShift = [] };   // [[ключ, МГц]] — сменённые после взлома частоты net.sqf
if (isNil "WK_hacked") then { WK_hacked = [] };         // [[кто взломал, ключ, до (serverTime)]]

// [сторона, ключ] → канал сейчас взломан этой стороной?
WK_fnc_isHacked = {
    params ["_side", "_key"];
    private _now = call WK_fnc_now;
    (WK_hacked findIf { (_x select 0) == _side && {(_x select 1) == _key} && {(_x select 2) > _now} }) >= 0
};

// [ключ частоты, сторона слушателя] → частота скрыта от него (чужая и не взломана)
WK_fnc_isHidden = {
    params ["_key", "_mine"];
    if !(call WK_fnc_commsOn) exitWith { false };
    private _r = _key call NF_fnc_netFreq;
    if (_r isEqualTo []) exitWith { false };
    private _s = _r select 2;
    _s != "" && {_s != _mine} && {!([_mine, _key] call WK_fnc_isHacked)}
};

// пересобрать NF_netFreqs/NF_netFreqIndex из базы, сдвигов и новых каналов (на каждой машине)
WK_fnc_freqSync = {
    private _sh = createHashMapFromArray WK_freqShift;
    private _all = WK_baseFreqs apply {
        private _r = +_x;
        if ((_r select 0) in _sh) then { _r set [1, _sh get (_r select 0)] };
        _r
    };
    _all append (WK_dynFreqs apply { +_x });
    NF_netFreqs = _all;
    NF_netFreqIndex = createHashMapFromArray (_all apply { [_x select 0, _x] });
    if (hasInterface && {!isNull player} && {!isNil "NF_rKnown"}) then {
        private _mine = player call NF_fnc_sideStr;
        NF_rKnown = NF_rKnown select { (_x call NF_fnc_netFreq) isNotEqualTo [] && {!([_x, _mine] call WK_fnc_isHidden)} };
        { if ((_x select 2) == _mine) then { NF_rKnown pushBackUnique (_x select 0) } } forEach WK_dynFreqs;
        { if ((_x select 0) == _mine) then { NF_rKnown pushBackUnique (_x select 1) } } forEach (WK_hacked select { [_mine, _x select 1] call WK_fnc_isHacked });
        if (!isNil "NF_rMon") then { NF_rMon = NF_rMon select { (_x call NF_fnc_netFreq) isNotEqualTo [] && {!([_x, _mine] call WK_fnc_isHidden)} } };
        if (!isNil "NF_fnc_radioUiLabels") then { [] call NF_fnc_radioUiLabels };
    };
};
"WK_dynFreqs" addPublicVariableEventHandler { call WK_fnc_freqSync };
"WK_freqShift" addPublicVariableEventHandler { call WK_fnc_freqSync };
"WK_hacked" addPublicVariableEventHandler { call WK_fnc_freqSync };
call WK_fnc_freqSync;

// ---------------------------------------------------------------- клиент
if (hasInterface) then {
    // в руках анализатор спектра (DLC Contact)?
    WK_fnc_hasEsd = { ((toLower (handgunWeapon player)) find "hgun_esd_01") == 0 };

    // клиент: канал взломан нашей стороной — показать и поставить на дежурный приём
    WK_fnc_hackedLocal = {
        params ["_key", "_secs", "_why"];
        call WK_fnc_freqSync;
        private _r = _key call NF_fnc_netFreq;
        if (_r isEqualTo []) exitWith {};
        NF_rKnown pushBackUnique _key;
        if (!isNil "NF_rMon") then { NF_rMon pushBackUnique _key };
        ["Перехват", format ["%1: открыт канал противника «%2», %3 МГц, на %4 мин.", _why, _r select 4, (_r select 1) call NF_fnc_netMHz, round (_secs / 60)]] call NF_fnc_clientNotify;
    };

    WK_fnc_commsMenuRows = {
        private _rows = [];
        private _mine = player call NF_fnc_sideStr;
        // свои отряды под командованием игрока: сделать блокпостом или НП
        {
            private _g = _x;
            private _post = _g getVariable ["WK_post", ""];
            private _nm = _g getVariable ["WK_call", groupId _g];
            if (_post != "cp") then { _rows pushBack [format ["%1: стать блокпостом здесь", _nm], "wk_post", [_g, "cp"], "Отряд держит позицию, получает свой канал и докладывает о противнике."] };
            if (_post != "op") then { _rows pushBack [format ["%1: стать НП здесь", _nm], "wk_post", [_g, "op"], "Наблюдательный пост: держит позицию и докладывает обо всём, что видит."] };
            if (_post != "") then { _rows pushBack [format ["%1: снова обычный отряд", _nm], "wk_post", [_g, ""], ""] };
        } forEach ((hcAllGroups player) select { !isNull _x && {({ alive _x } count units _x) > 0} });
        if (call WK_fnc_hasEsd) then {
            _rows pushBack ["Анализатор спектра: перехватить ближнюю группу", "wk_esd", "grp", format ["Радиус %1 км. Канал откроется на %2 мин. Могут запеленговать.", (WK_comms_cfg get "devRange") / 1000, round ((WK_comms_cfg get "devHack") / 60)]];
            private _i = (missionNamespace getVariable ["NF_towers", []]) findIf {
                (_x get "alive") && {(_x get "side") in (_mine call WK_fnc_foes)} && {((_x get "pos") distance2D player) <= (WK_comms_cfg get "devTowerRange")}
            };
            if (_i >= 0) then { _rows pushBack ["Анализатор спектра: взломать вышку противника", "wk_esd", "tower", "Канал противника на 2 мин. Риск обнаружения выше."] };
        };
        _rows
    };

    if (!isNil "SX_menuRows") then {
        SX_menuRows pushBack { if (call WK_fnc_commsOn) then { call WK_fnc_commsMenuRows } else { [] } };
        SX_menuDo set ["wk_post", { params ["", "_d"]; [player, _d select 0, _d select 1] remoteExec ["WK_fnc_setPost", 2] }];
        SX_menuDo set ["wk_esd", { params ["", "_d"]; [player, _d] remoteExec ["WK_fnc_esd", 2] }];
    };
    [] spawn {
        waitUntil { !isNull player && {!isNil "NF_rKnown"} };
        call WK_fnc_freqSync;
        // командование отрядами (High Command) локально у игрока: сообщаем серверу, какие группы у него под рукой
        while { true } do {
            private _hc = (hcAllGroups player) select { !isNull _x };
            if !(_hc isEqualTo (player getVariable ["WK_hc", []])) then { player setVariable ["WK_hc", _hc, true] };
            sleep 15;
        };
    };
};

// приказ группе там, где она локальна: [группа, "hold"|"move"|"sad", позиция]
WK_fnc_grpOrderLocal = {
    params [["_g", grpNull, [grpNull]], ["_mode", "hold", [""]], ["_to", [0, 0, 0], [[]]]];
    if (isNull _g || {!local _g}) exitWith {};
    for "_i" from ((count waypoints _g) - 1) to 0 step -1 do { deleteWaypoint [_g, _i] };
    if (_mode == "hold") exitWith {
        private _w = _g addWaypoint [getPosATL (leader _g), 0];
        _w setWaypointType "HOLD";
        _g setBehaviour "AWARE";
    };
    private _w = _g addWaypoint [_to, 20];
    _w setWaypointType (["MOVE", "SAD"] select (_mode == "sad"));
    _w setWaypointSpeed (["NORMAL", "FULL"] select (_mode == "sad"));
};

// ---------------------------------------------------------------- сервер
if (isServer) then {
    WK_comms = ["WK_comms", 1] call SX_fnc_param;
    publicVariable "WK_comms";
    WK_units = createHashMap;     // ключ → [группа, вид "sqd"|"cp"|"op"|"foe", позывной, последний доклад, замеченные (hashmap)]
    WK_chanN = 0;
    WK_towerCd = createHashMap;   // id вышки → когда можно снова
    WK_devCd = createHashMap;     // uid → когда можно снова

    WK_fnc_freqPick = {
        private _lo = WK_comms_cfg get "freqMin";
        private _hi = WK_comms_cfg get "freqMax";
        private _f = 0;
        for "_try" from 1 to 40 do {
            _f = _lo + (floor (random ((_hi - _lo) / 0.025))) * 0.025;
            _f = (round (_f * 1000)) / 1000;
            if ((NF_netFreqs findIf { abs ((_x select 1) - _f) < 0.05 }) < 0) exitWith {};
        };
        _f
    };

    WK_fnc_publish = {
        publicVariable "WK_dynFreqs";
        publicVariable "WK_freqShift";
        publicVariable "WK_hacked";
        call WK_fnc_freqSync;
    };

    // [ключ, сторона, название] — новый канал (УКВ, открытая речь)
    WK_fnc_chanAdd = {
        params ["_key", "_side", "_name"];
        WK_dynFreqs pushBack [_key, call WK_fnc_freqPick, _side, "VL", _name, "open", "unit"];
        call WK_fnc_publish;
    };
    WK_fnc_chanDel = {
        private _key = _this;
        WK_dynFreqs = WK_dynFreqs select { (_x select 0) != _key };
        WK_hacked = WK_hacked select { (_x select 1) != _key };
        call WK_fnc_publish;
    };
    WK_fnc_chanRename = {
        params ["_key", "_name"];
        { if ((_x select 0) == _key) then { _x set [4, _name] } } forEach WK_dynFreqs;
        call WK_fnc_publish;
    };
    // ключ → новая частота (после взлома)
    WK_fnc_freqShift = {
        private _key = _this;
        private _f = call WK_fnc_freqPick;
        private _i = WK_dynFreqs findIf { (_x select 0) == _key };
        if (_i >= 0) then {
            (WK_dynFreqs select _i) set [1, _f];
        } else {
            WK_freqShift = WK_freqShift select { (_x select 0) != _key };
            WK_freqShift pushBack [_key, _f];
        };
        call WK_fnc_publish;
        _f
    };

    WK_fnc_sidePlayers = { private _s = _this; allPlayers select { !(_x isKindOf "HeadlessClient_F") && {(_x call NF_fnc_sideStr) isEqualTo _s} } };

    // позывной для новой точки
    WK_fnc_callsign = {
        params ["_side", "_kind", "_g"];
        WK_chanN = WK_chanN + 1;
        private _list = NF_radioNames get (["grpW", "grpE"] select (_side == "EAST"));
        private _base = format ["%1-%2", _list select (WK_chanN mod (count _list)), WK_chanN];
        switch (_kind) do {
            case "cp": { format ["Блокпост %1 (%2)", _base, (getPosATL (leader _g)) call NF_fnc_placeName] };
            case "op": { format ["НП %1 (%2)", _base, (getPosATL (leader _g)) call NF_fnc_placeName] };
            default    { format ["Отряд %1", _base] };
        }
    };

    WK_fnc_track = {
        params ["_g", "_kind"];
        private _side = _g call NF_fnc_sideStr;
        private _call = [_side, _kind, _g] call WK_fnc_callsign;
        private _key = format ["D_%1", WK_chanN];
        _g setVariable ["WK_key", _key, true];
        _g setVariable ["WK_call", _call, true];
        WK_units set [_key, [_g, _kind, _call, -1e6, createHashMap]];
        [_key, _side, _call] call WK_fnc_chanAdd;
        if (_kind != "foe") then {
            [format ["Связь: на %1 МГц новый канал — %2.", ((_key call NF_fnc_netFreq) select 1) call NF_fnc_netMHz, _call]] remoteExec ["systemChat", _side call WK_fnc_sidePlayers];
        };
        _key
    };

    // [игрок, группа, "cp"|"op"|""] — точка из своего отряда
    WK_fnc_setPost = {
        params [["_pl", objNull, [objNull]], ["_g", grpNull, [grpNull]], ["_kind", "", [""]]];
        if (isNull _pl || {isNull _g} || {isRemoteExecuted && {owner _pl != remoteExecutedOwner}}) exitWith {};
        if ((_g call NF_fnc_sideStr) != (_pl call NF_fnc_sideStr)) exitWith {};
        _g setVariable ["WK_post", _kind, true];
        private _key = _g getVariable ["WK_key", ""];
        if (_key == "") then { _key = [_g, ["sqd", _kind] select (_kind != "")] call WK_fnc_track };
        private _rec = WK_units getOrDefault [_key, []];
        if (_rec isEqualTo []) exitWith {};
        private _side = _g call NF_fnc_sideStr;
        private _old = _rec select 2;
        private _num = (_old splitString " ") param [1, _old];
        private _call = switch (_kind) do {
            case "cp": { format ["Блокпост %1 (%2)", _num, (getPosATL (leader _g)) call NF_fnc_placeName] };
            case "op": { format ["НП %1 (%2)", _num, (getPosATL (leader _g)) call NF_fnc_placeName] };
            default    { format ["Отряд %1", _num] };
        };
        _rec set [1, ["sqd", _kind] select (_kind != "")];
        _rec set [2, _call];
        _g setVariable ["WK_call", _call, true];
        [_key, _call] call WK_fnc_chanRename;
        if (_kind != "") then { [_g, "hold", []] remoteExec ["WK_fnc_grpOrderLocal", groupOwner _g] };
        [_side, "unit", _call, format ["%1 на связи, %2 МГц. Позицию заняли.", _call, ((_key call NF_fnc_netFreq) select 1) call NF_fnc_netMHz], "", _key] call NF_fnc_radioEmit;
    };

    // группа → короткая сводка о замеченном противнике: [текст, сколько новых]
    WK_fnc_seen = {
        params ["_g", "_memo", ["_onlyNew", true]];
        private _l = leader _g;
        if (isNull _l || {!alive _l}) exitWith { ["", 0] };
        private _side = _g call NF_fnc_sideStr;
        private _ts = (_l targets [true, WK_comms_cfg get "seeRange"]) select { alive _x && {side (group _x) != side _g} && {side (group _x) != civilian} };
        private _now = time;
        private _new = _ts select { (_now - (_memo getOrDefault [netId _x, -1e6])) > 300 };
        { _memo set [netId _x, _now] } forEach _ts;
        private _list = [_ts, _new] select _onlyNew;
        if (_list isEqualTo []) exitWith { ["", 0] };
        private _men = { _x isKindOf "CAManBase" } count _list;
        private _veh = (count _list) - _men;
        private _near = _list select 0;
        { if ((_x distance2D _l) < (_near distance2D _l)) then { _near = _x } } forEach _list;
        private _rose = ["север", "северо-восток", "восток", "юго-восток", "юг", "юго-запад", "запад", "северо-запад"] select ((round ((_l getDir _near) / 45)) mod 8);
        private _what = [];
        if (_men > 0) then { _what pushBack format ["пехота: %1", _men] };
        if (_veh > 0) then { _what pushBack format ["техника: %1", _veh] };
        [format ["вижу противника — %1; ближайший в %2 м на %3, %4", _what joinString ", ", (round ((_near distance2D _l) / 50)) * 50, _rose, (getPosATL _near) call NF_fnc_placeName], count _new]
    };

    // группа → доклад о состоянии
    WK_fnc_status = {
        params ["_g", "_memo"];
        private _all = units _g;
        private _alive = _all select { alive _x };
        private _hurt = { damage _x > 0.3 || {(lifeState _x) == "INCAPACITATED"} } count _alive;
        private _ammo = 0;
        { _ammo = _ammo + (if (someAmmo _x) then { 1 } else { 0 }) } forEach _alive;
        private _seen = ([_g, _memo, false] call WK_fnc_seen) select 0;
        format ["%1. В строю %2%3%4. %5",
            (getPosATL (leader _g)) call NF_fnc_placeName, count _alive,
            ["", format [", раненых %1", _hurt]] select (_hurt > 0),
            ["", ", боекомплект на исходе"] select (_ammo < (count _alive) / 2),
            ["Противника не наблюдаем.", (toUpper (_seen select [0, 1])) + (_seen select [1]) + "."] select (_seen != "")]
    };

    // [игрок, ключ, текст] — разговор игрока с отрядом/точкой на её канале (команды разбираются по смыслу, без точной формулировки)
    WK_fnc_unitTalk = {
        params ["_u", "_key", "_text"];
        private _rec = WK_units getOrDefault [_key, []];
        private _reply = { params ["_ok", "_m"]; [_ok, _m] remoteExecCall ["NF_fnc_radioReply", _u] };
        if (!isNil "NF_fnc_rpRecord") then { [_u, _key, name _u, _text, "radio", 0] call NF_fnc_rpRecord };
        if (_rec isEqualTo []) exitWith { [false, "на этой частоте никто не отвечает"] call _reply };
        _rec params ["_g", "_kind", "_call", "", "_memo"];
        private _side = _u call NF_fnc_sideStr;
        if ((_g call NF_fnc_sideStr) != _side) exitWith { [true, "передано на частоте противника. Ответа не будет, а запеленговать могут."] call _reply };
        if (isNull _g || {({ alive _x } count units _g) == 0}) exitWith { [false, format ["%1 не отвечает", _call]] call _reply };
        // дальность рации WarKit
        private _d = _u distance2D (leader _g);
        if (!isNil "WK_fnc_radioOn" && {call WK_fnc_radioOn}) then {
            private _r = (_u call WK_fnc_radioRange) select 0;
            if (_d > _r) exitWith { [false, format ["%1 вне дальности рации: %2 км, а ваша бьёт на %3 км", _call, (round (_d / 100)) / 10, (round (_r / 100)) / 10]] call _reply; _rec = [] };
        };
        if (_rec isEqualTo []) exitWith {};
        [_side, "unit", name _u, _text, "", _key] call NF_fnc_radioEmit;
        private _low = _text call NF_fnc_talkLower;
        private _has = { params ["_words"]; (_words findIf { (_low find _x) >= 0 }) >= 0 };
        private _ans = "";
        switch (true) do {
            case ([["отход", "отступ", "назад", "уход", "сваливай", "на базу", "оттянит"]] call _has): {
                [_g, "move", _side call NF_fnc_basePos] remoteExec ["WK_fnc_grpOrderLocal", groupOwner _g];
                _g setVariable ["WK_post", "", true];
                _ans = "Понял, отходим к базе.";
            };
            case ([["ко мне", "сюда", "подойд", "подтян", "на мою", "к нам", "выдвигай", "подкреп", "помоги", "помощь"]] call _has): {
                [_g, "move", getPosATL _u] remoteExec ["WK_fnc_grpOrderLocal", groupOwner _g];
                _ans = format ["Понял, выдвигаемся к вам, %1 м.", (round (_d / 50)) * 50];
            };
            case ([["атак", "зачист", "штурм", "в бой", "уничтож"]] call _has): {
                private _seen = (leader _g) targets [true, 1200];
                if (_seen isEqualTo []) then { _ans = "Целей не наблюдаем, атаковать некого." } else {
                    [_g, "sad", getPosATL (_seen select 0)] remoteExec ["WK_fnc_grpOrderLocal", groupOwner _g];
                    _ans = "Понял, атакуем.";
                };
            };
            case ([["держ", "оборон", "стой", "стоять", "оставай", "закреп", "окоп", "на месте"]] call _has): {
                [_g, "hold", []] remoteExec ["WK_fnc_grpOrderLocal", groupOwner _g];
                _ans = "Понял, держим позицию.";
            };
            case ([["противник", "враг", "контакт", "видите", "видно", "наблюда", "кто там", "движени", "цели"]] call _has): {
                private _s = ([_g, _memo, false] call WK_fnc_seen) select 0;
                _ans = ["Противника не наблюдаем.", (toUpper (_s select [0, 1])) + (_s select [1]) + "."] select (_s != "");
            };
            default { _ans = [_g, _memo] call WK_fnc_status };
        };
        [true, "передано"] call _reply;
        [_side, _ans, _call, _key] spawn {
            params ["_side", "_ans", "_call", "_key"];
            sleep (3 + random 4);
            [_side, "unit", _call, _ans, "", _key] call NF_fnc_radioEmit;
        };
    };

    // ---------------- взлом
    // [кто, ключ, секунд, причина] — канал открыт; по окончании противник меняет частоту
    WK_fnc_hack = {
        params ["_side", "_key", "_secs", "_why"];
        private _r = _key call NF_fnc_netFreq;
        if (_r isEqualTo []) exitWith {};
        WK_hacked = WK_hacked select { (_x select 2) > (call WK_fnc_now) };
        WK_hacked pushBack [_side, _key, (call WK_fnc_now) + _secs];
        call WK_fnc_publish;
        [_key, _secs, _why] remoteExecCall ["WK_fnc_hackedLocal", _side call WK_fnc_sidePlayers];
        [_side, format ["ПЕРЕХВАТ: %1 — открыт канал противника «%2» на %3 мин.", _why, _r select 4, round (_secs / 60)]] call NF_fnc_eventSide;
        ["WK", format ["%1 взломал %2 (%3) на %4 с", _side, _key, _why, _secs]] call NF_fnc_log;
        [_side, _key, _secs, _r select 2, _r select 4] spawn {
            params ["_side", "_key", "_secs", "_victim", "_name"];
            sleep _secs;
            if ((_key call NF_fnc_netFreq) isEqualTo []) exitWith {};
            WK_hacked = WK_hacked select { !((_x select 0) == _side && {(_x select 1) == _key}) };
            private _f = _key call WK_fnc_freqShift;
            ["Перехват", format ["Противник сменил частоту канала «%1». Канал снова закрыт.", _name]] remoteExecCall ["NF_fnc_clientNotify", _side call WK_fnc_sidePlayers];
            ["Связь", format ["Канал «%1» был скомпрометирован, перешли на %2 МГц.", _name, _f call NF_fnc_netMHz]] remoteExecCall ["NF_fnc_clientNotify", _victim call WK_fnc_sidePlayers];
            [_victim, format ["Связь: канал «%1» мог прослушиваться противником, частота сменена.", _name]] call NF_fnc_eventSide;
        };
    };

    // [кто, позиция или [], радиус] → ключ канала противника для взлома ("" — нечего)
    WK_fnc_hackPick = {
        params ["_side", ["_pos", []], ["_rad", 0]];
        private _foes = _side call WK_fnc_foes;
        if (_pos isNotEqualTo []) exitWith {
            private _best = ""; private _bd = 1e9;
            {
                _y params ["_g", "_kind"];
                if (!isNull _g && {(_g call NF_fnc_sideStr) in _foes} && {!([_side, _x] call WK_fnc_isHacked)}) then {
                    private _d = (leader _g) distance2D _pos;
                    if (_d <= _rad && {_d < _bd}) then { _bd = _d; _best = _x };
                };
            } forEach WK_units;
            _best
        };
        private _c = (NF_netFreqs select { (_x select 2) in _foes && {!([_side, _x select 0] call WK_fnc_isHacked)} }) apply { _x select 0 };
        if (_c isEqualTo []) then { "" } else { selectRandom _c }
    };

    // захват вышки (зовётся из radio.sqf)
    WK_fnc_onTowerCapture = {
        params ["_t", "_new"];
        if !(call WK_fnc_commsOn) exitWith {};
        private _id = _t get "id";
        if (time < (WK_towerCd getOrDefault [_id, -1])) exitWith {
            ["Перехват", "Эту вышку недавно уже использовали для взлома: противник настороже, попробуйте позже."] remoteExecCall ["NF_fnc_clientNotify", _new call WK_fnc_sidePlayers];
        };
        private _key = [_new] call WK_fnc_hackPick;
        if (_key == "") exitWith {};
        WK_towerCd set [_id, time + (WK_comms_cfg get "towerCd")];
        [_new, _key, WK_comms_cfg get "towerHack", format ["захват вышки «%1»", _t get "name"]] call WK_fnc_hack;
    };

    // пеленг работы анализатора: противник идёт на точку или бьёт по ней
    WK_fnc_dfResponse = {
        params ["_pl", "_victims"];
        private _pos = getPosATL _pl;
        if (random 1 < (WK_comms_cfg get "dfWarn")) then {
            ["Анализатор спектра", "Зафиксирован ответный пеленг: нас засекли. Уходите с точки!"] remoteExecCall ["NF_fnc_clientNotify", _pl];
        };
        {
            [_x, format ["РАДИОПЕЛЕНГ: работа станции радиоразведки противника, %1.", _pos call NF_fnc_placeName]] call NF_fnc_eventSide;
        } forEach _victims;
        if (random 1 < (WK_comms_cfg get "dfStrike")) exitWith {
            [_pos] spawn {
                params ["_pos"];
                sleep (45 + random 45);
                private _ammo = selectRandom (WK_comms_cfg get "strikeAmmo");
                for "_i" from 1 to (4 + floor random 3) do {
                    private _p = _pos getPos [random 70, random 360];
                    private _s = createVehicle [_ammo, [_p select 0, _p select 1, 250], [], 0, "CAN_COLLIDE"];
                    _s setVelocity [0, 0, -120];
                    sleep (1.5 + random 2.5);
                };
                ["WK", format ["удар по точке пеленга %1", _pos]] call NF_fnc_log;
            };
        };
        private _gs = allGroups select {
            (_x call NF_fnc_sideStr) in _victims && {({ alive _x } count units _x) > 0} && {!isPlayer (leader _x)}
            && {((leader _x) distance2D _pos) < (WK_comms_cfg get "dfMoveRange")} && {vehicle (leader _x) isKindOf "CAManBase" || {vehicle (leader _x) isKindOf "LandVehicle"}}
        };
        _gs = [_gs, [], { (leader _x) distance2D _pos }, "ASCEND"] call BIS_fnc_sortBy;
        { [_x, "sad", _pos] remoteExec ["WK_fnc_grpOrderLocal", groupOwner _x] } forEach (_gs select [0, 2]);
    };

    // [игрок, "grp"|"tower"] — работа анализатора спектра
    WK_fnc_esd = {
        params [["_pl", objNull, [objNull]], ["_mode", "grp", [""]]];
        if (isNull _pl || {!alive _pl} || {isRemoteExecuted && {owner _pl != remoteExecutedOwner}}) exitWith {};
        private _say = { ["Анализатор спектра", _this] remoteExecCall ["NF_fnc_clientNotify", _pl] };
        if (((toLower (handgunWeapon _pl)) find "hgun_esd_01") != 0) exitWith { "Нужен анализатор спектра в руках." call _say };
        private _uid = getPlayerUID _pl;
        if (time < (WK_devCd getOrDefault [_uid, -1])) exitWith { "Антенна ещё не готова, подождите минуту." call _say };
        WK_devCd set [_uid, time + (WK_comms_cfg get "devCd")];
        private _side = _pl call NF_fnc_sideStr;
        private _foes = _side call WK_fnc_foes;
        if (_mode == "tower") exitWith {
            private _ts = (missionNamespace getVariable ["NF_towers", []]) select {
                (_x get "alive") && {(_x get "side") in _foes} && {((_x get "pos") distance2D _pl) <= (WK_comms_cfg get "devTowerRange")}
            };
            if (_ts isEqualTo []) exitWith { "Рядом нет вышки противника." call _say };
            private _t = _ts select 0;
            if (time < (WK_towerCd getOrDefault [_t get "id", -1])) exitWith { "Эту вышку взламывали недавно: защита усилена, попробуйте позже." call _say };
            private _key = [_side] call WK_fnc_hackPick;
            if (_key == "") exitWith { "Каналов противника не найдено." call _say };
            WK_towerCd set [_t get "id", time + (WK_comms_cfg get "towerCd")];
            [_side, _key, WK_comms_cfg get "devTowerHack", format ["взлом вышки «%1»", _t get "name"]] call WK_fnc_hack;
            if (random 1 < (WK_comms_cfg get "dfTower")) then { [_pl, [_t get "side"]] call WK_fnc_dfResponse };
        };
        private _key = [_side, getPosATL _pl, WK_comms_cfg get "devRange"] call WK_fnc_hackPick;
        if (_key == "") exitWith { format ["В радиусе %1 км групповых передач противника не слышно.", (WK_comms_cfg get "devRange") / 1000] call _say };
        private _g = (WK_units get _key) select 0;
        private _d = (leader _g) distance2D _pl;
        [_side, _key, WK_comms_cfg get "devHack", format ["анализатор спектра, %1 м", (round (_d / 50)) * 50]] call WK_fnc_hack;
        private _df = (WK_comms_cfg get "dfGroup") + ([0, 0.15] select (_d < 400));
        if (random 1 < _df) then { [_pl, [_g call NF_fnc_sideStr]] call WK_fnc_dfResponse };
    };

    // ---------------- цикл: каналы появляются и исчезают вместе с точками, точки докладывают
    [] spawn {
        waitUntil { time > 5 && {!isNil "NF_fnc_radioEmit"} };
        if !(call WK_fnc_commsOn) exitWith {};
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            private _c = WK_comms_cfg;
            private _pls = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };
            // свои: отряды под командованием игроков и точки, которые поставил сценарий (переменная группы WK_post)
            private _own = [];
            { _own append ((_x getVariable ["WK_hc", []]) select { _x isEqualType grpNull }) } forEach _pls;
            _own append (allGroups select { (_x getVariable ["WK_post", ""]) != "" });
            {
                if (!isNull _x && {({ alive _x } count units _x) > 0} && {(_x getVariable ["WK_key", ""]) == ""} && {!isPlayer (leader _x)}) then {
                    private _p = _x getVariable ["WK_post", ""];
                    [_x, ["sqd", _p] select (_p != "")] call WK_fnc_track;
                };
            } forEach (_own arrayIntersect _own);
            // противник рядом с игроками: скрытые каналы групп (их можно взломать анализатором)
            private _plSides = _pls apply { _x call NF_fnc_sideStr };
            {
                private _fs = _x;
                if (_fs in _plSides) then { continue };
                private _have = { (_y select 1) == "foe" && {((_y select 0) call NF_fnc_sideStr) isEqualTo _fs} } count WK_units;
                {
                    if (_have >= (_c get "foeCap")) exitWith {};
                    private _g = _x;
                    if ((_g getVariable ["WK_key", ""]) == "" && {(_g call NF_fnc_sideStr) == _fs} && {({ alive _x } count units _g) > 0}
                        && {(_pls findIf { (_x distance2D (leader _g)) < (_c get "foeNear") }) >= 0}) then {
                        [_g, "foe"] call WK_fnc_track;
                        _have = _have + 1;
                    };
                } forEach allGroups;
            } forEach ["WEST", "EAST", "GUER"];
            // уборка и доклады
            {
                _y params ["_g", "_kind", "_call", "_last", "_memo"];
                private _dead = isNull _g || {({ alive _x } count units _g) == 0};
                private _far = !_dead && {_kind == "foe"} && {(_pls findIf { (_x distance2D (leader _g)) < (_c get "foeFar") }) < 0};
                if (_dead || {_far}) then {
                    if (!isNull _g) then { _g setVariable ["WK_key", "", true] };
                    WK_units deleteAt _x;
                    _x call WK_fnc_chanDel;
                    if (_dead && {_kind in ["cp", "op"]} && {!isNull _g}) then {
                        ["Связь", format ["Связь с «%1» потеряна.", _call]] remoteExecCall ["NF_fnc_clientNotify", (_g call NF_fnc_sideStr) call WK_fnc_sidePlayers];
                    };
                    continue;
                };
                if (time - _last >= (_c get "reportCd")) then {
                    ([_g, _memo, true] call WK_fnc_seen) params ["_txt", "_n"];
                    if (_n > 0) then {
                        _y set [3, time];
                        private _side = _g call NF_fnc_sideStr;
                        [_side, "unit", _call, format ["%1: %2.", _call, _txt], "", _x] call NF_fnc_radioEmit;
                        if (_kind in ["cp", "op"]) then { [_side, format ["ДОКЛАД %1: %2.", _call, _txt]] call NF_fnc_eventSide };
                    };
                };
            } forEach +WK_units;
            sleep (_c get "tick");
        };
    };
};
