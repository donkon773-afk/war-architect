// «Южный крест · Фронт» — игра за ЧВК Sharp End International: ударная группа Хансман (Альфа) и две группы ИИ — Омега и Гамма.
// Люди и снаряжение — sx\pmc_roster.sqf; сюжет ГУР «Warhammer» и запросы коалиции — sx\gur.sqf.
//
// Режим выбирается в стартовом окне: SX_setup "mode" = "pmc" (ЧВК, по умолчанию) или "army" (отряд стороны, как раньше).
// В режиме «army» отсюда работают только предел возрождений и откат к записи после поражения.
//
//   1. Облик, снаряжение и личности. Места отряда игрока в mission.sqm названы sx_a1 … sx_a10 (номер = номер в группе Хансман).
//   2. Омега и Гамма — живые группы ИИ стороны игроков. Приказы:
//        • текстом в группе или в сети ЧВК: «Омега, держите мост у Нортама», «Гамма, разведка туда», «всем группам — за мной»;
//        • High Command (Ctrl+Space): командир Хансмана ведёт обе группы по карте — пока есть его точки, группа идёт по ним.
//      Без приказов группа через 5 минут действует сама (нейросеть своей группы → при молчании основная нейросеть → правила)
//      или ждёт в безопасном месте — как ей сказали («действуйте сами» / «ждите в безопасном месте»).
//   3. FPV: у каждого оператора 3 дрона; пополнение у своей базы. Удар — действие у игрока, слово в чате у бойцов ИИ.
//   4. Потери. Погибшим считается только убитый (раненый без сознания, которого ещё можно спасти, — нет). Провал:
//        • погибло больше половины группы Хансман (6 из 10); • две группы потеряли больше половины людей;
//        • погибло больше половины всей ЧВК (16 из 30); • игрок исчерпал 5 возрождений.
//      Провал → сообщение, конец миссии и при следующем запуске откат к последней контрольной точке (SX_rollback в профиле сервера).
//   5. Нейросети групп: запросы «…_u_<группа>_sqchat» (разговор) и «…_u_<группа>_brain» (решение без приказа) несут поле unit —
//      служба разговоров отдаёт их нейросети этой группы, при её молчании — основной (tools\southcross_roles.py, раздел units).

SX_pmc = ((missionNamespace getVariable ["SX_setup", createHashMap]) getOrDefault ["mode", "pmc"]) == "pmc";
// сюжет ГУР идёт в двух режимах: "pmc" (рядом с Хансманом) и "gur" (отряд игрока — группа ГУР МО «Оберег»)
SX_story = ((missionNamespace getVariable ["SX_setup", createHashMap]) getOrDefault ["mode", "pmc"]) in ["pmc", "gur"];

SX_pmc_cfg = createHashMapFromArray [
    ["respawns", 5],          // возрождений на игрока, дальше — провал
    ["half", 5],              // больше стольких погибших из 10 — группа потеряна
    ["total", 15],            // больше стольких погибших из 30 — провал
    ["fpvMax", 3],            // FPV-дронов у оператора
    ["fpvRange", 2500],       // дальность удара, м
    ["fpvAutoGap", 420],      // группа сама бьёт FPV не чаще, с
    ["idle", 300],            // без приказа столько секунд → автономия или ожидание
    ["orderAge", 1800],       // приказ считается исчерпанным через, с
    ["brainEvery", 240],      // как часто группа без приказа решает, что делать, с
    ["brainWait", 60],        // сколько ждать нейросеть, с
    ["reportEvery", 60],      // доклады о противнике, с
    ["refill", 200]           // радиус пополнения FPV у базы, м
];

// ---------------------------------------------------------------- общие (все машины)
SX_fnc_pmcUnitName = { SX_pmcUnitNames getOrDefault [_this, _this] };

// текст → [ключ группы ("omega"|"gamma"|"wh"|"both"|""), остаток текста]
SX_fnc_pmcAddr = {
    params [["_text", "", [""]]];
    _text = trim _text;
    private _low = _text call NF_fnc_talkLower;
    private _res = ["", _text];
    {
        _x params ["_key", "_words"];
        private _hit = _words findIf {
            private _w = _x;
            (_low find _w) == 0 && {
                private _next = (toArray _low) param [count toArray _w, 32];
                !((_next >= 1072 && {_next <= 1103}) || {_next >= 97 && {_next <= 122}})
            }
        };
        if (_hit >= 0) exitWith {
            private _rest = toString ((toArray _text) select [count toArray (_words select _hit)]);
            _res = [_key, trim (_rest trim [" ,.:;!-—", 1])];
        };
    } forEach [
        ["both", ["всем группам", "все группы", "омега и гамма", "гамма и омега", "омега, гамма", "гамма, омега"]],
        ["omega", ["омега", "omega"]],
        ["gamma", ["гамма", "gamma"]],
        ["wh", ["warhammer", "вархаммер", "варгаммер", "кобзарь", "гур"]]
    ];
    _res
};

// ---------------------------------------------------------------- сервер
if (isServer) then {
    if (isNil "SX_pmcU") then { SX_pmcU = createHashMap };             // группа → состояние
    if (isNil "SX_pmcLoss") then { SX_pmcLoss = createHashMap };       // группа → погибших
    if (isNil "SX_pmcDeadPids") then { SX_pmcDeadPids = [] };
    if (isNil "SX_pmcRespawn") then { SX_pmcRespawn = createHashMap };  // ключ игрока → смертей
    if (isNil "SX_pmcFpv") then { SX_pmcFpv = createHashMap };         // pid → дронов осталось
    if (isNil "SX_pmcPending") then { SX_pmcPending = createHashMap };
    if (isNil "SX_pmcSeq") then { SX_pmcSeq = 0 };
    if (isNil "SX_pmcLog") then { SX_pmcLog = createHashMap };         // группа → последние реплики сети
    if (isNil "SX_pmcSeen") then { SX_pmcSeen = createHashMap };       // netId замеченного противника → время доклада
    if (isNil "SX_pmcLost") then { SX_pmcLost = [] };                 // группы, о потере которых уже объявлено

    // ---- снаряжение
    SX_fnc_pmcKitClass = {
        params ["_role", ["_gur", false]];
        private _l = if (_gur) then { SX_gurKits getOrDefault [_role, SX_gurKits get "rifle"] } else { (SX_pmcKits getOrDefault [_role, SX_pmcKits get "rifle"]) select 0 };
        [_l] call NF_fnc_firstClass
    };
    SX_fnc_pmcFirstItem = {
        params ["_list", ["_root", "CfgWeapons"]];
        private _i = _list findIf { isClass (configFile >> _root >> _x) };
        if (_i < 0) then { "" } else { _list select _i }
    };
    SX_fnc_pmcPackAdd = {
        params ["_lo", "_item", ["_count", 1], ["_mag", false]];
        private _bp = _lo select 5;
        if (_bp isEqualTo [] || {(_bp param [0, ""]) == ""}) then {
            private _pack = ["B_AssaultPack_blk", "B_AssaultPack_rgr", "B_AssaultPack_mcamo"] call {
                private _i = _this findIf { isClass (configFile >> "CfgVehicles" >> _x) }; if (_i < 0) then { "" } else { _this select _i }
            };
            if (_pack == "") exitWith {};
            _bp = [_pack, []];
        };
        if (_bp isEqualTo []) exitWith {};
        private _items = +(_bp param [1, []]);
        if (_items findIf { (_x select 0) == _item } < 0) then {
            if (_mag) then {
                _items pushBack [_item, _count, getNumber (configFile >> "CfgMagazines" >> _item >> "count") max 1];
            } else {
                _items pushBack [_item, _count];
            };
        };
        _lo set [5, [_bp select 0, _items]];
    };
    // [роль, ГУР?] → комплект getUnitLoadout (или [] — нет ни одного класса-образца)
    SX_fnc_pmcLoadout = {
        params ["_role", ["_gur", false]];
        private _cls = [_role, _gur] call SX_fnc_pmcKitClass;
        if (_cls == "") exitWith { [] };
        private _lo = getUnitLoadout (configFile >> "CfgVehicles" >> _cls);
        if (count _lo != 10) exitWith { [] };
        switch (_role) do {
            case "at": {
                private _lw = (_lo select 1) param [0, ""];
                private _guided = _lw != "" && {getNumber (configFile >> "CfgWeapons" >> _lw >> "canLock") > 0};
                if (!_guided) then {
                    private _w = [SX_pmcAtgm] call SX_fnc_pmcFirstItem;
                    if (_w != "") then {
                        private _m = (getArray (configFile >> "CfgWeapons" >> _w >> "magazines")) param [0, ""];
                        if (_m != "") then {
                            _lo set [1, [_w, "", "", "", [_m, 1], [], ""]];
                            [_lo, _m, 1, true] call SX_fnc_pmcPackAdd;
                        };
                    };
                };
            };
            case "rto";
            case "ew": {
                private _r = [SX_pmcRadioPacks, "CfgVehicles"] call SX_fnc_pmcFirstItem;
                if (_r != "") then { _lo set [5, [_r, ((_lo select 5) param [1, []])]] };
            };
            case "fpv": {
                // терминал своей стороны: номер стороны BIS из стартового выбора (0 — восток, 1 — запад, 2 — независимые)
                private _term = ["O_UavTerminal", "B_UavTerminal", "I_UavTerminal"] param [(missionNamespace getVariable ["SX_setup", createHashMap]) getOrDefault ["sideW", 1], "B_UavTerminal"];
                private _ai = +(_lo select 9);
                if (count _ai >= 2) then { _ai set [1, _term]; _lo set [9, _ai] };
            };
            case "lead";
            case "eng": { [_lo, "ToolKit"] call SX_fnc_pmcPackAdd };
            case "medic": { [_lo, "Medikit"] call SX_fnc_pmcPackAdd };
        };
        // оружие из конфига приходит незаряженным — заряжаем из запаса (SX_fnc_loFillMags, sx\setup.sqf)
        [_lo] call SX_fnc_loFillMags
    };
    // женская форма: облик тела в Arma задаёт форма; без модов Max Women / Woman_Uniform облик остаётся прежним
    SX_fnc_pmcFemaleUniform = {
        private _u = "";
        {
            private _c = getText (configFile >> "CfgVehicles" >> _x >> "uniformClass");
            if (_c != "" && {isClass (configFile >> "CfgWeapons" >> _c)}) exitWith { _u = _c };
        } forEach (missionNamespace getVariable ["NF_femaleMilClasses", []]);
        if (_u == "" && {isClass (configFile >> "CfgWeapons" >> "Woman_Uniform2")}) then { _u = "Woman_Uniform2" };
        _u
    };

    // [боец, карточка] → имя, позывной, нрав для нейросети, облик (лицо, голос), трейты
    SX_fnc_pmcPersona = {
        params ["_u", "_p"];
        if (isNull _u || {_p isEqualTo []}) exitWith {};
        _p params ["_pid", "_unit", "_n", "_role", "_call", "_name", "_sex", "_age", "_from", "_temper", "_detail"];
        private _full = format ["%1 «%2»", _name, _call];
        private _parts = _name splitString " ";
        { _u setVariable [_x select 0, _x select 1, true] } forEach [
            ["SX_pid", _pid], ["SX_unit", _unit], ["SX_role", _role], ["SX_call", _call], ["SX_keep", true],
            ["SX_temper", _temper], ["SX_detail", format ["%1. %2", _from, _detail]],
            ["NF_npcId", "pmc_" + _pid], ["NF_npcName", _full], ["NF_npcSex", _sex], ["NF_npcAge", _age],
            ["NF_npcRole", SX_pmcRoleNames getOrDefault [_role, "боец"]], ["NF_npcJob", SX_pmcRoleNames getOrDefault [_role, "боец"]]
        ];
        if (!isPlayer _u) then {
            [_u, [_full, _parts param [count _parts - 2, _name], _parts param [count _parts - 1, _name]]] remoteExecCall ["setName", 0, _u];
        };
        private _traits = ((SX_pmcKits getOrDefault [_role, [[], []]]) select 1);
        { [_u, [_x, true]] remoteExecCall ["setUnitTrait", _u] } forEach _traits;
        if (_sex == "f") then {
            private _seed = [_pid, 4] call NF_fnc_talkHash;
            private _face = "";
            { if (isClass (configFile >> "CfgFaces" >> "Man_A3" >> _x)) exitWith { _face = _x } } forEach [format ["max_female%1", 1 + (_seed mod 12)], "max_female3", "max_female1"];
            private _voices = missionNamespace getVariable ["NF_femaleVoices", []];
            private _voice = if (_voices isEqualTo []) then { "" } else { _voices select (_seed mod count _voices) };
            _u setVariable ["NF_woman", true, true];
            _u setVariable ["not_Random", true, true];
            _u setVariable ["NF_femalePresentation", [_face, _voice], true];
            [_u, _face, _voice] remoteExecCall ["NF_fnc_applyAppearance", 0, _u];
        };
        if (_role == "fpv") then {
            if !(_pid in SX_pmcFpv) then { SX_pmcFpv set [_pid, SX_pmc_cfg get "fpvMax"] };
            _u setVariable ["SX_fpv", SX_pmcFpv get _pid, true];
        };
    };
    // [боец, карточка, ГУР?] → снаряжение по роли (у владельца бойца) + личность
    SX_fnc_pmcDress = {
        params ["_u", "_p", ["_gur", false]];
        if (isNull _u || {_p isEqualTo []}) exitWith {};
        private _lo = [_p select 3, _gur] call SX_fnc_pmcLoadout;
        if (_lo isNotEqualTo []) then {
            if ((_p select 6) == "f") then {
                private _fu = call SX_fnc_pmcFemaleUniform;
                if (_fu != "") then { _lo set [3, [_fu, ((_lo select 3) param [1, []])]] };
            };
            [_u, _lo] remoteExecCall ["setUnitLoadout", _u];
        };
        [_u, _p] call SX_fnc_pmcPersona;
    };

    // ---- сеть ЧВК: свой канал рации (если не вышло — системный чат с подписью)
    SX_fnc_pmcChanAdd = {
        params ["_units"];
        if ((missionNamespace getVariable ["SX_pmcChan", 0]) > 0) then { SX_pmcChan radioChannelAdd _units };
    };
    SX_fnc_pmcTo = { (call NF_fnc_utilPlayers) select { side group _x == SX_sideW } };
    // [группа, боец (или objNull), текст] — сказать в сеть ЧВК; помнится для нейросети группы
    SX_fnc_pmcSay = {
        params ["_key", ["_u", objNull], ["_text", ""]];
        if (_text == "") exitWith {};
        private _who = if (isNull _u) then { _key call SX_fnc_pmcUnitName } else { format ["%1 (%2)", _key call SX_fnc_pmcUnitName, _u getVariable ["SX_call", name _u]] };
        private _log = SX_pmcLog getOrDefault [_key, [], true];
        _log pushBack format ["%1: %2", _who, _text];
        while { count _log > 20 } do { _log deleteAt 0 };
        private _to = call SX_fnc_pmcTo;
        if (_to isEqualTo []) exitWith {};
        // ГУР слышно и в рации, на частоте W_gur (nf\net.sqf)
        if (_key == "wh" && {!isNil "NF_fnc_radioEmit"}) then { ["WEST", "gur", _who, _text, "", "W_gur"] call NF_fnc_radioEmit };
        private _ch = missionNamespace getVariable [["SX_pmcChan", "SX_gurChan"] select (_key == "wh"), 0];
        if (!isNull _u && {alive _u} && {_ch > 0}) then {
            [_u, [_ch, _text]] remoteExecCall ["customChat", _to];      // customChat — номер канала; +5 только в чате и setCurrentChannel
        } else {
            (format ["[%1] %2", _who, _text]) remoteExecCall ["systemChat", _to];
        };
    };

    // ---- группы ИИ
    // ключ → группа; "wh" — отряд ГУР «Warhammer» (sx\gur.sqf): он не в SX_pmcU и Хансману не подчиняется, но говорит по тем же правилам
    SX_fnc_pmcGrp = {
        params ["_key"];
        if (_key == "wh") exitWith { missionNamespace getVariable ["SX_gurGrp", grpNull] };
        (SX_pmcU getOrDefault [_key, createHashMap]) getOrDefault ["grp", grpNull]
    };
    SX_fnc_pmcAlive = { params ["_g"]; if (isNull _g) then { [] } else { (units _g) select { alive _x } } };
    SX_fnc_pmcLeader = {
        params ["_key"];
        private _g = [_key] call SX_fnc_pmcGrp;
        if (isNull _g) exitWith { objNull };
        private _l = leader _g;
        if (alive _l) then { _l } else { ([_g] call SX_fnc_pmcAlive) param [0, objNull] }
    };
    SX_fnc_pmcAlpha = {
        private _g = missionNamespace getVariable ["NF_playerGroup", grpNull];
        if (isNull _g) exitWith { objNull };
        leader _g
    };
    // [ключ, позиция, [карточки] (необяз.), [[pid, поз, комплект]] (необяз.)] → группа
    SX_fnc_pmcSpawn = {
        params ["_key", "_pos", ["_people", []], ["_rows", []], ["_gur", false]];
        if (_people isEqualTo []) then { _people = [_key] call SX_fnc_pmcPeopleOf };
        private _g = createGroup [SX_sideW, true];
        if (isNull _g) exitWith { grpNull };
        {
            private _p = _x;
            private _row = _rows select { (_x select 0) == (_p select 0) };
            private _at = if (_row isNotEqualTo []) then { (_row select 0) select 1 } else { _pos getPos [6 + 3 * _forEachIndex, 360 * random 1] };
            private _cls = [_p select 3, _gur] call SX_fnc_pmcKitClass;
            if (_cls == "") then { _cls = "B_Soldier_F" };
            private _u = _g createUnit [_cls, _at, [], 0, "NONE"];
            if (!isNull _u) then {
                _u setPosATL [_at select 0, _at select 1, 0];
                _u setSkill (0.6 + random 0.15);
                [_u, _p, _gur] call SX_fnc_pmcDress;
                if (_row isNotEqualTo [] && {((_row select 0) param [2, []]) isNotEqualTo []}) then {
                    [_u, (_row select 0) select 2] remoteExecCall ["setUnitLoadout", _u];
                };
            };
        } forEach _people;
        _g setGroupIdGlobal [_key call SX_fnc_pmcUnitName];
        _g setVariable ["SX_unit", _key, true];
        [_g] call SX_fnc_noHC;
        _g setBehaviour "AWARE";
        _g setCombatMode "YELLOW";
        if (_gur) then {
            if ((missionNamespace getVariable ["SX_gurChan", 0]) > 0) then { SX_gurChan radioChannelAdd (units _g) };
        } else { [units _g] call SX_fnc_pmcChanAdd };
        _g
    };
    SX_fnc_pmcState = {
        params ["_key", "_g"];
        private _s = createHashMapFromArray [
            ["grp", _g], ["mode", "idle"], ["policy", "auto"], ["since", time], ["order", ""], ["pos", []],
            ["brainT", time + 120], ["reportT", time + 60], ["fpvT", time + 300], ["hcSay", 0]
        ];
        SX_pmcU set [_key, _s];
        _s
    };

    // ---- движение. Наши точки помечены «SX»: точка без пометки (номер > 0) — приказ командира через High Command.
    SX_fnc_pmcWp = {
        params ["_g", "_pos", ["_type", "MOVE"], ["_beh", "AWARE"], ["_speed", "NORMAL"], ["_comb", "YELLOW"]];
        while { count (waypoints _g) > 1 } do { deleteWaypoint ((waypoints _g) select (count (waypoints _g) - 1)) };
        private _w = _g addWaypoint [[_pos select 0, _pos select 1, 0], 0];
        _w setWaypointType _type;
        _w setWaypointBehaviour _beh;
        _w setWaypointSpeed _speed;
        _w setWaypointCombatMode _comb;
        _w setWaypointCompletionRadius 25;
        _w setWaypointDescription "SX";
        _g setCurrentWaypoint _w;
        _w
    };
    SX_fnc_pmcHcOrders = {
        params ["_g"];
        private _cur = currentWaypoint _g;
        ((waypoints _g) findIf { (_x select 1) > 0 && {(_x select 1) >= _cur} && {waypointDescription _x != "SX"} }) >= 0
    };
    // безопасное место: своя база, если рядом; иначе ближайший свой город далеко от фронта
    SX_fnc_pmcSafeSpot = {
        params ["_g"];
        private _from = getPosATL (leader _g);
        private _base = "WEST" call NF_fnc_basePos;
        if (_from distance2D _base < 6000 || {isNil "NF_fnc_jobOwnerAt"}) exitWith { _base getPos [40 + random 60, random 360] };
        private _best = _base;
        private _bd = _from distance2D _base;
        {
            private _p = (_x select 1) + [0];
            private _d = _from distance2D _p;
            if (_d < _bd && {([_p] call NF_fnc_jobOwnerAt) == "WEST"} && {isNil "NF_fnc_jobFrontDist" || {([_p] call NF_fnc_jobFrontDist) > 1500}}) then { _best = _p; _bd = _d };
        } forEach (missionNamespace getVariable ["NF_towns", []]);
        _best getPos [30 + random 50, random 360]
    };
    // известный противник рядом с точкой: [[объект, позиция, описание], …] ближние первыми
    // [объект, сторона-наблюдатель] → настоящий боец или техника противника?
    // Раньше годилось всё, что вернул nearTargets с «чужой» стороной, — в том числе логика (сторона LOGIC: слоты HC и модули
    // стоят прямо у места появления отряда). Автоматика ЧВК раз в 30 с пускала по ней FPV, и дроны падали на базу к игроку.
    SX_fnc_pmcCombat = {
        params ["_o", "_mine"];
        if (isNull _o || {!alive _o} || {_o isKindOf "Logic"}) exitWith { false };
        if !(_o isKindOf "CAManBase" || {_o isKindOf "LandVehicle"} || {_o isKindOf "Air"} || {_o isKindOf "Ship"} || {_o isKindOf "StaticWeapon"}) exitWith { false };
        private _real = [_o] call SX_fnc_dsSide;
        (_real in [west, east, resistance]) && {(_mine getFriend _real) < 0.6}
    };
    SX_fnc_pmcFoes = {
        params ["_who", "_r"];
        if (isNull _who) exitWith { [] };
        private _mine = side group _who;
        private _out = [];
        {
            _x params ["_p", "_type", "_side", "", "_obj"];
            if (!isNull _obj && {alive _obj} && {_side in [west, east, resistance]} && {(_mine getFriend _side) < 0.6} && {!captive _obj} && {[_obj, _mine] call SX_fnc_pmcCombat}) then {
                _out pushBack [_obj, _p, getText (configFile >> "CfgVehicles" >> _type >> "displayName")];
            };
        } forEach (_who nearTargets _r);
        _out = _out apply { [(_x select 1) distance2D _who, _x] };
        _out sort true;
        _out apply { _x select 1 }
    };

    // [ключ, действие, позиция, кто велел ("" — сама)] → выполнить. Действия: move, attack, hold, recon, safe, follow, come
    SX_fnc_pmcDo = {
        params ["_key", "_act", ["_pos", []], ["_by", ""]];
        private _s = SX_pmcU getOrDefault [_key, createHashMap];
        private _g = _s getOrDefault ["grp", grpNull];
        if (isNull _g || {([_g] call SX_fnc_pmcAlive) isEqualTo []}) exitWith { false };
        private _ldr = leader _g;
        if (_pos isEqualTo [] && {_act in ["move", "attack", "hold", "recon"]}) then { _pos = getPosATL _ldr };
        switch (_act) do {
            case "move": { [_g, _pos, "MOVE", "AWARE", "NORMAL", "YELLOW"] call SX_fnc_pmcWp };
            case "come": { [_g, _pos, "MOVE", "AWARE", "FULL", "YELLOW"] call SX_fnc_pmcWp };
            case "attack": { [_g, _pos, "SAD", "COMBAT", "FULL", "RED"] call SX_fnc_pmcWp };
            case "hold": { [_g, _pos, "HOLD", "AWARE", "NORMAL", "YELLOW"] call SX_fnc_pmcWp };
            case "recon": { [_g, _pos, "MOVE", "STEALTH", "LIMITED", "GREEN"] call SX_fnc_pmcWp };
            case "safe": {
                _pos = [_g] call SX_fnc_pmcSafeSpot;
                [_g, _pos, "HOLD", "STEALTH", "NORMAL", "GREEN"] call SX_fnc_pmcWp;
            };
            case "follow": {
                private _a = call SX_fnc_pmcAlpha;
                if (!isNull _a) then { _pos = _a getPos [120, (getDir _a) + 180]; [_g, _pos, "MOVE", "AWARE", "FULL", "YELLOW"] call SX_fnc_pmcWp };
            };
        };
        // решила сама — остаётся в автономии (через 4 минуты решит снова); иначе режим по приказу
        _s set ["mode", switch (true) do { case (_by == ""): { "auto" }; case (_act == "follow"): { "follow" }; case (_act == "safe"): { "wait" }; default { "order" } }];
        _s set ["order", _act];
        _s set ["pos", _pos];
        _s set ["since", time];
        true
    };

    // доклад группы: состав, раненые, дроны, режим, где
    SX_fnc_pmcReport = {
        params ["_key"];
        private _s = SX_pmcU getOrDefault [_key, createHashMap];
        private _g = _s getOrDefault ["grp", grpNull];
        private _al = [_g] call SX_fnc_pmcAlive;
        if (_al isEqualTo []) exitWith { "группа потеряна" };
        private _hurt = { ([_x] call NF_fnc_sqHurt) > 0 } count _al;
        private _drones = 0;
        { _drones = _drones + (SX_pmcFpv getOrDefault [_x getVariable ["SX_pid", ""], 0]) } forEach (_al select { (_x getVariable ["SX_role", ""]) == "fpv" });
        private _a = call SX_fnc_pmcAlpha;
        private _mode = switch (_s getOrDefault ["mode", "idle"]) do {
            case "hc": { "иду по вашим точкам на карте" }; case "follow": { "следую за вами" }; case "wait": { "жду в безопасном месте" };
            case "auto": { "действую по обстановке" }; case "order": { "выполняю приказ" }; default { "жду приказа" };
        };
        format ["в строю %1 из 10, раненых %2, FPV-дронов %3; %4; квадрат %5%6", count _al, _hurt, _drones, _mode, mapGridPosition leader _g,
            if (isNull _a) then { "" } else { format [", от вас %1 м на %2", round (_a distance leader _g), [_a, leader _g] call NF_fnc_sqSide] }]
    };

    // ---- разбор приказа текстом. [игрок, ключ группы, текст, точка взгляда, объект под прицелом]
    SX_fnc_pmcOrder = {
        params ["_pl", "_key", "_text", ["_aim", []], ["_cursor", objNull]];
        private _s = SX_pmcU getOrDefault [_key, createHashMap];
        private _g = _s getOrDefault ["grp", grpNull];
        private _ldr = [_key] call SX_fnc_pmcLeader;
        if (isNull _g || {isNull _ldr}) exitWith { [_key, objNull, "Группа не отвечает."] call SX_fnc_pmcSay };
        private _log = SX_pmcLog getOrDefault [_key, [], true];
        _log pushBack format ["Командир Хансмана: %1", _text];
        private _t = " " + (_text call NF_fnc_talkLower) + " ";
        private _has = { (_this findIf { (_t find _x) >= 0 }) >= 0 };
        private _place = [_t] call NF_fnc_sqPlaceFromText;
        private _pt = if (_place isNotEqualTo []) then { _place } else { _aim };
        private _where = { if (_pt isEqualTo []) then { "" } else { " — " + ([_pt] call SX_fnc_placeText) } };
        private _say = { [_key, _ldr, _this] call SX_fnc_pmcSay };
        switch (true) do {
            case ([" fpv", " фпв", " дрон", " коптер"] call _has): {
                private _ops = ([_g] call SX_fnc_pmcAlive) select { (_x getVariable ["SX_role", ""]) == "fpv" && {(SX_pmcFpv getOrDefault [_x getVariable ["SX_pid", ""], 0]) > 0} };
                if (_ops isEqualTo []) exitWith { "Дронов нет. Нужно пополнение на базе." call _say };
                private _op = _ops select 0;
                private _tgt = [_cursor] call SX_fnc_dsBody;
                if (isNull _tgt || {!([_tgt, _pl] call SX_fnc_dsValid)}) then {
                    private _f = [_op, SX_pmc_cfg get "fpvRange"] call SX_fnc_pmcFoes;
                    if (_aim isNotEqualTo []) then { _f = _f select { ((_x select 1) distance2D _aim) < 300 } };
                    _tgt = (_f param [0, []]) param [0, objNull];
                };
                if (isNull _tgt) exitWith { "Целей для дрона не вижу. Укажите точнее." call _say };
                if ([_op, _tgt] call SX_fnc_pmcFpvLaunch) then {
                    [_key, _op, format ["Дрон пошёл: %1. Осталось %2.", [_tgt, _op] call SX_fnc_dsDescribe, SX_pmcFpv getOrDefault [_op getVariable ["SX_pid", ""], 0]]] call SX_fnc_pmcSay;
                } else { "Дрон не поднять: связь давят или цель вне дальности." call _say };
            };
            case ([" доклад", " статус", " где вы", " обстановк", " как вы", " сколько вас", " что у вас"] call _has): {
                ("Докладываю: " + ([_key] call SX_fnc_pmcReport) + ".") call _say;
            };
            case ([" автоном", " действуйте сами", " сами решайте", " по обстановке", " самостоятельно", " свободная охота"] call _has): {
                _s set ["policy", "auto"];
                [_key, "hold", [], "сама"] call SX_fnc_pmcDo;
                _s set ["mode", "auto"]; _s set ["brainT", time + 5];
                "Принял, действуем по обстановке. Будем докладывать." call _say;
            };
            case ([" безопасн", " в укрыти", " отходите", " отход", " отступ", " на базу", " ждите", " переждите"] call _has): {
                if ([" ждите", " переждите", " безопасн"] call _has) then { _s set ["policy", "wait"] };
                [_key, "safe", [], name _pl] call SX_fnc_pmcDo;
                format ["Принял, отходим в безопасное место%1.", " — " + ([_s get "pos"] call SX_fnc_placeText)] call _say;
            };
            case ([" за мной", " следуй", " следуйте", " за нами", " держитесь рядом", " с нами"] call _has): {
                [_key, "follow", [], name _pl] call SX_fnc_pmcDo;
                "Принял, идём за вами, держим дистанцию." call _say;
            };
            case ([" ко мне", " к нам", " сюда", " подойди", " подойдите", " подтянитесь"] call _has): {
                [_key, "come", getPosATL _pl, name _pl] call SX_fnc_pmcDo;
                format ["Принял, выдвигаемся к вам. До вас %1 м.", round (_ldr distance _pl)] call _say;
            };
            case ([" стоп", " отставить", " стой", " стоять", " замри", " на месте"] call _has): {
                [_key, "hold", getPosATL _ldr, name _pl] call SX_fnc_pmcDo;
                "Стоим, держим место." call _say;
            };
            case ([" атак", " штурм", " зачист", " уничтож", " накрой", " вперёд на", " вперед на", " навались"] call _has): {
                if (_pt isEqualTo []) then {
                    private _f = [_ldr, 1500] call SX_fnc_pmcFoes;
                    if (_f isNotEqualTo []) then { _pt = (_f select 0) select 1 };
                };
                if (_pt isEqualTo []) exitWith { "Куда атаковать? Покажите точку или назовите место." call _say };
                [_key, "attack", _pt, name _pl] call SX_fnc_pmcDo;
                format ["Принял, атакуем%1. Дистанция %2 м.", call _where, round (_ldr distance2D _pt)] call _say;
            };
            case ([" развед", " осмотр", " проверь", " проверьте", " понаблюд", " наблюдай", " наблюдайте", " глянь"] call _has): {
                if (_pt isEqualTo []) then { _pt = _ldr getPos [600, getDir _ldr] };
                [_key, "recon", _pt, name _pl] call SX_fnc_pmcDo;
                format ["Принял, тихо идём на разведку%1. Огонь только в ответ.", call _where] call _say;
            };
            case ([" держ", " оборон", " займите позиц", " занять позиц", " охраня", " прикрой", " прикройте", " закрепи"] call _has): {
                if (_pt isEqualTo []) then { _pt = getPosATL _ldr };
                [_key, "hold", _pt, name _pl] call SX_fnc_pmcDo;
                format ["Принял, держим%1.", call _where] call _say;
            };
            case (_pt isNotEqualTo [] && {[" выдвиг", " идите", " иди ", " двигай", " на точку", " туда", " к ", " в сторону", " марш"] call _has}): {
                [_key, "move", _pt, name _pl] call SX_fnc_pmcDo;
                format ["Принял, выдвигаемся%1. Дистанция %2 м.", call _where, round (_ldr distance2D _pt)] call _say;
            };
            default { [_pl, _key, _text, _aim] call SX_fnc_pmcAsk };
        };
    };

    // ---- нейросеть группы: разговор (тем же путём, что чат отделения, но с полем unit)
    SX_fnc_pmcFacts = {
        params ["_key"];
        if (_key == "wh" && {!isNil "SX_fnc_gurFacts"}) exitWith { call SX_fnc_gurFacts };
        private _s = SX_pmcU getOrDefault [_key, createHashMap];
        private _g = _s getOrDefault ["grp", grpNull];
        private _ldr = [_key] call SX_fnc_pmcLeader;
        private _f = [format ["Вы — %1 частной военной компании %2. Связи с материком нет: противник глушит связь, оперативный центр компании («Арбитр») молчит. Действует протокол полной автономии: решения принимает командир группы Хансман.", SX_pmcUnitTitles getOrDefault [_key, _key], SX_pmcCompany],
            "С коалицией заключён временный договор о взаимопомощи: коалиция снабжает, ЧВК выполняет важные для неё поручения. Прямых боевых контрактов нет, задачи коалиции — рекомендации."];
        private _a = call SX_fnc_pmcAlpha;
        if (!isNull _a && {!isNull _ldr}) then { _f pushBack format ["Командир Хансмана говорит с вами по рации, он в %1 м на %2 от вас.", round (_a distance _ldr), [_ldr, _a] call NF_fnc_sqSide] };
        _f pushBack ("Состояние группы: " + ([_key] call SX_fnc_pmcReport) + ".");
        if (!isNull _ldr) then {
            private _foes = [_ldr, 1500] call SX_fnc_pmcFoes;
            _f pushBack (if (_foes isEqualTo []) then { "Противника рядом не видно." } else {
                format ["Видим противника: %1.", ((_foes select [0, 4]) apply { format ["%1 в %2 м на %3", _x select 2, round (_ldr distance2D (_x select 1)), [_ldr, _x select 1] call NF_fnc_sqSide] }) joinString "; "]
            });
            _f append ([_ldr] call NF_fnc_sqFacts);
        };
        _f
    };
    SX_fnc_pmcRoster = {
        params ["_key", ["_first", objNull]];
        private _g = [_key] call SX_fnc_pmcGrp;
        private _m = ([_g] call SX_fnc_pmcAlive) select { !([_x] call NF_fnc_sqDown) };
        if (!isNull _first && {_first in _m}) then { _m = [_first] + (_m - [_first]) } else { _m = [leader _g] + (_m - [leader _g]) };
        (_m select [0, 10]) apply {
            createHashMapFromArray [
                ["name", [_x] call NF_fnc_sqName], ["key", format ["%1_pmc_%2", NF_talk_game, _x getVariable ["SX_pid", ""]]],
                ["role", _x getVariable ["NF_npcRole", "боец"]], ["state", [_x] call NF_fnc_sqState], ["dist", 0],
                ["skills", []], ["sex", _x getVariable ["NF_npcSex", "m"]], ["age", _x getVariable ["NF_npcAge", 0]],
                ["temperament", _x getVariable ["SX_temper", ""]], ["detail", _x getVariable ["SX_detail", ""]], ["named", false]
            ]
        }
    };
    SX_fnc_pmcAsk = {
        params ["_pl", "_key", "_text", ["_aim", []]];
        private _ldr = [_key] call SX_fnc_pmcLeader;
        if (isNull _ldr) exitWith {};
        private _id = format ["%1_%2_u_%3_sqchat", NF_talk_game, _pl call NF_fnc_rpPlayerKey, _key];
        SX_pmcSeq = SX_pmcSeq + 1;
        private _seq = SX_pmcSeq;
        SX_pmcPending set [_id, createHashMapFromArray [["seq", _seq], ["player", _pl], ["key", _key], ["aim", _aim], ["done", false]]];
        private _roster = [_key] call SX_fnc_pmcRoster;
        private _json = [
            ["id", _id], ["seq", _seq], ["t", round time], ["game", NF_talk_game], ["unit", _key], ["player", "командир Хансмана (по рации)"],
            ["text", _text], ["trigger", "say"], ["roster", _roster], ["chat", (SX_pmcLog getOrDefault [_key, []]) select [((count (SX_pmcLog getOrDefault [_key, []])) - 12) max 0]],
            ["facts", [_key] call SX_fnc_pmcFacts], ["can", ["come", "go", "stay", "hide", "follow", "guard", "stop"]],
            ["npc", createHashMapFromArray [["name", _key call SX_fnc_pmcUnitName], ["town", ""]]]
        ] call NF_fnc_jsonPairs;
        private _live = !(missionNamespace getVariable ["NF_talk_fb", false]);
        if (_live) then { [_id, _seq, _json] call NF_fnc_talkEmit };
        [_id, _seq, _key, _live] spawn {
            params ["_id", "_seq", "_key", "_live"];
            sleep ([1, 55] select _live);
            private _p = SX_pmcPending getOrDefault [_id, createHashMap];
            if ((_p getOrDefault ["seq", -1]) != _seq || {_p getOrDefault ["done", true]}) exitWith {};
            _p set ["done", true];
            [_key, [_key] call SX_fnc_pmcLeader, selectRandom ["Принял.", "Понял вас.", "Принял, Хансман."]] call SX_fnc_pmcSay;
        };
    };
    // ответ службы разговоров для группы: [id, номер, [[имя, реплика, действия], …]]
    SX_fnc_pmcReply = {
        if (isRemoteExecuted && {remoteExecutedOwner > 2}) exitWith { "server only" };
        params [["_id", "", [""]], ["_seq", -1, [0]], ["_lines", [], [[]]]];
        private _p = SX_pmcPending getOrDefault [_id, createHashMap];
        if (count _p == 0 || {(_p get "seq") != _seq}) exitWith { "stale" };
        if (_p get "done") exitWith { "duplicate" };
        _p set ["done", true];
        NF_talkAlive = time;
        NF_talk_fb = false;
        private _key = _p get "key";
        private _pl = _p get "player";
        private _g = [_key] call SX_fnc_pmcGrp;
        private _m = [_g] call SX_fnc_pmcAlive;
        private _done = false;
        {
            if (_forEachIndex >= 3) exitWith {};
            _x params [["_who", "", [""]], ["_say", "", [""]], ["_acts", [], [[]]]];
            private _i = _m findIf { ([_x] call NF_fnc_sqName) == _who };
            private _u = if (_i >= 0) then { _m select _i } else { leader _g };
            _say = [_say, 300] call NF_fnc_talkClean;
            [_key, _u, _say, _forEachIndex * 2.5] spawn { params ["_k", "_u", "_s", "_d"]; sleep _d; [_k, _u, _s] call SX_fnc_pmcSay };
            if (!_done && {_acts isNotEqualTo []}) then {
                (_acts select 0) params [["_a", "", [""]], ["_arg", ""]];
                _done = true;
                private _aim = _p getOrDefault ["aim", []];
                switch (_a) do {
                    case "come": { [_key, "come", if (isNull _pl) then { [] } else { getPosATL _pl }, "нейросеть"] call SX_fnc_pmcDo };
                    case "follow": { [_key, "follow", [], "нейросеть"] call SX_fnc_pmcDo };
                    case "hide": { [_key, "safe", [], "нейросеть"] call SX_fnc_pmcDo };
                    case "stay"; case "guard"; case "stop": { [_key, "hold", if (_aim isNotEqualTo [] && {_a == "guard"}) then { _aim } else { [] }, "нейросеть"] call SX_fnc_pmcDo };
                    case "go": {
                        private _to = switch (true) do {
                            case (_arg == "base"): { "WEST" call NF_fnc_basePos };
                            case (_arg find "dir:" == 0): {
                                private _q = _arg splitString ":";
                                private _dirs = ["n", "ne", "e", "se", "s", "sw", "w", "nw"];
                                private _d = (_dirs find (_q param [1, "n"])) max 0;
                                (leader _g) getPos [(parseNumber (_q param [2, "300"])) max 50 min 3000, _d * 45]
                            };
                            default { _aim };
                        };
                        if (_to isNotEqualTo []) then { [_key, "move", _to, "нейросеть"] call SX_fnc_pmcDo };
                    };
                };
            };
        } forEach _lines;
        "ok"
    };

    // ---- нейросеть группы: решение без приказа. Варианты собирает сервер, нейросеть выбирает номер и говорит доклад.
    SX_fnc_pmcOptions = {
        params ["_key"];
        private _g = [_key] call SX_fnc_pmcGrp;
        private _ldr = leader _g;
        private _opts = [];
        private _a = call SX_fnc_pmcAlpha;
        if (!isNull _a && {alive _a}) then {
            _opts pushBack ["follow", format ["Выдвинуться к группе Хансман (%1 м на %2) и прикрывать её", round (_ldr distance _a), [_ldr, _a] call NF_fnc_sqSide], getPosATL _a];
        };
        private _foes = [_ldr, 1500] call SX_fnc_pmcFoes;
        if (_foes isNotEqualTo []) then {
            private _f = _foes select 0;
            _opts pushBack ["attack", format ["Атаковать противника: %1, %2 м на %3", _f select 2, round (_ldr distance2D (_f select 1)), [_ldr, _f select 1] call NF_fnc_sqSide], _f select 1];
        };
        if (!isNil "NF_fnc_jobFrontSpot") then {
            private _fs = ["EAST"] call NF_fnc_jobFrontSpot;
            if (_fs isEqualType [] && {count _fs >= 2} && {(_fs select 0) isEqualType 0}) then {
                _opts pushBack ["recon", format ["Скрытная разведка у линии фронта: %1", [_fs] call SX_fnc_placeText], [_fs select 0, _fs select 1, 0]];
            };
        };
        private _gc = missionNamespace getVariable ["SX_gurContact", []];
        if (_gc isNotEqualTo []) then { _opts pushBack ["attack", format ["Помочь группе ГУР «Warhammer» в бою: %1", [_gc] call SX_fnc_placeText], _gc] };
        _opts pushBack ["hold", "Занять оборону на месте и наблюдать", getPosATL _ldr];
        _opts pushBack ["safe", "Отойти в безопасное место и ждать", []];
        _opts
    };
    // правило без нейросети: Омега прикрывает Хансмана, Гамма разведывает; большие потери — отход
    SX_fnc_pmcRule = {
        params ["_key", "_opts"];
        private _pick = { params ["_k"]; _opts findIf { (_x select 0) == _k } };
        private _lost = SX_pmcLoss getOrDefault [_key, 0];
        if (_lost >= 4) exitWith { ["safe"] call _pick };
        private _a = call SX_fnc_pmcAlpha;
        private _i = -1;
        if (_key == "omega") then {
            private _at = ["attack"] call _pick;
            if (_at >= 0 && {!isNull _a} && {((_opts select _at) select 2) distance2D _a < 700}) then { _i = _at } else { _i = ["follow"] call _pick };
        } else {
            _i = ["recon"] call _pick;
        };
        if (_i < 0) then { _i = ["hold"] call _pick };
        _i
    };
    SX_fnc_pmcBrain = {
        params ["_key"];
        private _s = SX_pmcU getOrDefault [_key, createHashMap];
        private _g = _s getOrDefault ["grp", grpNull];
        if (([_g] call SX_fnc_pmcAlive) isEqualTo []) exitWith {};
        private _opts = [_key] call SX_fnc_pmcOptions;
        SX_pmcSeq = SX_pmcSeq + 1;
        private _seq = SX_pmcSeq;
        private _id = format ["%1_u_%2_brain", NF_talk_game, _key];
        SX_pmcPending set [_id, createHashMapFromArray [["seq", _seq], ["key", _key], ["opts", _opts], ["done", false]]];
        private _live = !(missionNamespace getVariable ["NF_talk_fb", false]);
        if (_live) then {
            private _json = [
                ["id", _id], ["seq", _seq], ["t", round time], ["game", NF_talk_game], ["unit", _key], ["brain", true],
                ["leader", [leader _g] call NF_fnc_sqName], ["roster", [_key] call SX_fnc_pmcRoster],
                ["chat", (SX_pmcLog getOrDefault [_key, []]) select [((count (SX_pmcLog getOrDefault [_key, []])) - 8) max 0]],
                ["facts", [_key] call SX_fnc_pmcFacts], ["options", _opts apply { [_forEachIndex + 1, _x select 1] }]
            ] call NF_fnc_jsonPairs;
            [_id, _seq, _json] call NF_fnc_talkEmit;
        };
        [_id, _seq, _key, [0.5, SX_pmc_cfg get "brainWait"] select _live] spawn {
            params ["_id", "_seq", "_key", "_wait"];
            sleep _wait;
            private _p = SX_pmcPending getOrDefault [_id, createHashMap];
            if ((_p getOrDefault ["seq", -1]) != _seq || {_p getOrDefault ["done", true]}) exitWith {};
            private _opts = _p get "opts";
            [_id, _seq, ([_key, _opts] call SX_fnc_pmcRule) + 1, ""] call SX_fnc_pmcBrainReply;
        };
    };
    // [id, номер, выбранный вариант (с 1), доклад] — от службы разговоров или от правила
    SX_fnc_pmcBrainReply = {
        if (isRemoteExecuted && {remoteExecutedOwner > 2}) exitWith { "server only" };
        params [["_id", "", [""]], ["_seq", -1, [0]], ["_choice", 0, [0]], ["_say", "", [""]]];
        private _p = SX_pmcPending getOrDefault [_id, createHashMap];
        if (count _p == 0 || {(_p get "seq") != _seq}) exitWith { "stale" };
        if (_p get "done") exitWith { "duplicate" };
        _p set ["done", true];
        private _key = _p get "key";
        private _opts = _p get "opts";
        if (_choice < 1 || {_choice > count _opts}) then { _choice = ([_key, _opts] call SX_fnc_pmcRule) + 1 };
        (_opts select (_choice - 1)) params ["_act", "_desc", "_pos"];
        private _s = SX_pmcU getOrDefault [_key, createHashMap];
        // группа уже получила приказ, пока думала — решение не нужно
        if !((_s getOrDefault ["mode", ""]) in ["auto", "idle"]) exitWith { "late" };
        [_key, _act, _pos, ""] call SX_fnc_pmcDo;
        _say = [_say, 300] call NF_fnc_talkClean;
        if (_say == "") then { _say = format ["Действуем сами: %1.", _desc] };
        [_key, [_key] call SX_fnc_pmcLeader, _say] call SX_fnc_pmcSay;
        "ok"
    };

    // ---- FPV. [оператор, цель] → дрон пошёл?
    SX_fnc_pmcFpvLaunch = {
        params ["_op", "_tgt"];
        if (isNull _op || {!alive _op} || {[_op] call NF_fnc_sqDown} || {isNull _tgt} || {!alive _tgt}) exitWith { false };
        private _pid = _op getVariable ["SX_pid", ""];
        private _left = SX_pmcFpv getOrDefault [_pid, 0];
        if (_left <= 0 || {(_op distance _tgt) > (SX_pmc_cfg get "fpvRange")}) exitWith { false };
        if (call SX_fnc_held) exitWith { false };                                   // стартовая пауза (sx\hold.sqf)
        if !([_tgt, SX_sideW] call SX_fnc_pmcCombat) exitWith { false };           // только настоящий противник, не логика и не пустой объект
        // свои ближе 30 м от цели — дрон не поднимаем (подрыв заденет своих)
        if (((_tgt nearEntities [["CAManBase"], 30]) findIf { alive _x && {side group _x == SX_sideW} }) >= 0) exitWith { false };
        private _ok = false;
        if (!isNil "BFW_fnc_uasLaunch") then { _ok = [SX_sideW, "fpv", _tgt, getPosASL _tgt, _op] call BFW_fnc_uasLaunch };
        if (isNil "_ok" || {!(_ok isEqualType true)}) then { _ok = false };
        if (!_ok && {!isNil "SX_fnc_fpvStrike"}) then { _ok = ["WEST", getPosATL _op, _tgt] call SX_fnc_fpvStrike };
        if (!(_ok isEqualType true) || {!_ok}) exitWith { false };
        SX_pmcFpv set [_pid, _left - 1];
        _op setVariable ["SX_fpv", _left - 1, true];
        ["PMC", format ["FPV %1 → %2 (%3 м), осталось %4", _op getVariable ["SX_call", name _op], typeOf _tgt, round (_op distance _tgt), _left - 1]] call SX_fnc_log;
        true
    };
    // действие игрока-оператора: [игрок, цель]
    SX_fnc_pmcFpvPlayer = {
        params [["_pl", objNull, [objNull]], ["_tgt", objNull, [objNull]]];
        if !([_pl] call NF_fnc_rpOwn) exitWith {};
        private _t = [_tgt] call SX_fnc_dsBody;
        if (isNull _t || {!([_t, _pl] call SX_fnc_dsValid)}) then {
            _t = (([_pl, SX_pmc_cfg get "fpvRange"] call SX_fnc_pmcFoes) param [0, []]) param [0, objNull];
        };
        private _msg = if (isNull _t) then { "Цели для дрона нет: наведите прицел на противника." } else {
            if ([_pl, _t] call SX_fnc_pmcFpvLaunch) then { format ["Дрон пошёл: %1. Осталось %2.", [_t, _pl] call SX_fnc_dsDescribe, SX_pmcFpv getOrDefault [_pl getVariable ["SX_pid", ""], 0]] }
            else { "Дрон не поднять: нет дронов, давят связь или цель дальше 2,5 км." };
        };
        _msg remoteExecCall ["hint", _pl];
    };

    // ---- High Command: командир Хансмана ведёт Омегу и Гамму по карте
    SX_fnc_pmcHcSync = {
        private _a = call SX_fnc_pmcAlpha;
        if (isNull _a || {!isPlayer _a}) exitWith {};
        private _gs = (values SX_pmcU) apply { _x get "grp" } select { !isNull _x && {([_x] call SX_fnc_pmcAlive) isNotEqualTo []} };
        if (_gs isEqualTo []) exitWith {};
        private _sig = [_a, _gs];
        if (_sig isEqualTo (missionNamespace getVariable ["SX_pmcHcSig", []])) exitWith {};
        SX_pmcHcSig = _sig;
        [_gs] remoteExecCall ["SX_fnc_pmcHcAdd", _a];
    };

    // ---- потери и поражение
    SX_fnc_pmcLatestSlot = {
        private _best = -1;
        private _bestT = [];
        for "_s" from 0 to 5 do {
            private _row = (_s call NF_fnc_saveRead) select 0;
            if (_row isNotEqualTo []) then {
                private _t = _row select 4;
                private _newer = _bestT isEqualTo [] || {
                    private _r = 0;
                    { if (_r == 0) then { private _o = _bestT param [_forEachIndex, 0]; if (_x > _o) then { _r = 1 }; if (_x < _o) then { _r = -1 } } } forEach _t;
                    _r > 0
                };
                if (_newer) then { _best = _s; _bestT = _t };
            };
        };
        _best
    };
    SX_fnc_pmcDefeat = {
        params [["_reason", "", [""]]];
        if (missionNamespace getVariable ["SX_defeat", false]) exitWith {};
        SX_defeat = true;
        publicVariable "SX_defeat";
        private _slot = if (isNil "NF_fnc_saveRead") then { -1 } else { call SX_fnc_pmcLatestSlot };
        if (_slot >= 0) then { profileNamespace setVariable ["SX_rollback", _slot]; saveProfileNamespace };
        private _msg = format ["Миссия провалена: %1. %2", _reason,
            if (_slot >= 0) then { "Через несколько секунд — откат к последней контрольной точке." } else { "Контрольных точек нет: война начнётся заново." }];
        ["PMC", "ПОРАЖЕНИЕ: " + _reason + format [" (откат: слот %1)", _slot]] call SX_fnc_log;
        [_msg, "PLAIN", 3] remoteExecCall ["titleText", 0];
        _msg remoteExecCall ["systemChat", 0];
        ["defeat", getPosATL (call SX_fnc_pmcAlpha), "Группа ЧВК Sharp End International понесла тяжёлые потери и вышла из боя.", [["side", "WEST"], ["scale", 2]]] call SX_fnc_event;
        [] spawn {
            sleep 14;
            if (isMultiplayer) then { ["SX_Defeat", false] call BIS_fnc_endMissionServer } else { ["SX_Defeat", false] call BIS_fnc_endMission };
        };
    };
    SX_fnc_pmcCheck = {
        if (!SX_pmc || {missionNamespace getVariable ["SX_defeat", false]}) exitWith {};
        private _half = SX_pmc_cfg get "half";
        private _l = ["alpha", "omega", "gamma"] apply { SX_pmcLoss getOrDefault [_x, 0] };
        _l params ["_a", "_o", "_g"];
        {
            if ((_l select _forEachIndex) > _half && {!(_x in SX_pmcLost)}) then {
                SX_pmcLost pushBack _x;
                private _m = format ["Группа %1 потеряла больше половины людей (%2 из 10).", _x call SX_fnc_pmcUnitName, _l select _forEachIndex];
                _m remoteExecCall ["systemChat", call SX_fnc_pmcTo];
                ["PMC", _m] call SX_fnc_log;
            };
        } forEach ["alpha", "omega", "gamma"];
        private _total = _a + _o + _g;
        switch (true) do {
            case (_a > _half): { [format ["погибла большая часть группы Хансман (%1 из 10)", _a]] call SX_fnc_pmcDefeat };
            case (({ _x > _half } count _l) >= 2): { ["две группы ЧВК потеряли больше половины людей"] call SX_fnc_pmcDefeat };
            case (_total > (SX_pmc_cfg get "total")): { [format ["погибло больше половины личного состава ЧВК (%1 из 30)", _total]] call SX_fnc_pmcDefeat };
        };
    };
    SX_fnc_pmcPlayerDied = {
        params ["_u"];
        if (!isMultiplayer) exitWith {};
        private _key = _u call NF_fnc_rpPlayerKey;
        private _n = (SX_pmcRespawn getOrDefault [_key, 0]) + 1;
        SX_pmcRespawn set [_key, _n];
        private _lim = ((missionNamespace getVariable ["SX_setup", createHashMap]) getOrDefault ["respawns", SX_pmc_cfg get "respawns"]) min (SX_pmc_cfg get "respawns");
        if (_lim < 0) then { _lim = SX_pmc_cfg get "respawns" };
        if (_n > _lim) exitWith { [format ["%1 исчерпал предел возрождений (%2)", name _u, _lim]] call SX_fnc_pmcDefeat };
        (format ["Возрождений осталось: %1 из %2.", _lim - _n, _lim]) remoteExecCall ["hint", _u];
    };
    if (!isNil "SX_pmcKillEH") then { removeMissionEventHandler ["EntityKilled", SX_pmcKillEH] };
    SX_pmcKillEH = addMissionEventHandler ["EntityKilled", {
        params ["_u"];
        if !(_u isKindOf "CAManBase") exitWith {};
        if (isPlayer _u) exitWith { [_u] call SX_fnc_pmcPlayerDied };
        private _unit = _u getVariable ["SX_unit", ""];
        if (!SX_pmc || {!(_unit in ["alpha", "omega", "gamma"])}) exitWith {};
        private _pid = _u getVariable ["SX_pid", ""];
        if (_pid == "" || {_pid in SX_pmcDeadPids}) exitWith {};
        SX_pmcDeadPids pushBack _pid;
        SX_pmcLoss set [_unit, (SX_pmcLoss getOrDefault [_unit, 0]) + 1];
        if (_unit != "alpha") then {
            private _al = [group _u] call SX_fnc_pmcAlive;
            if (_al isNotEqualTo []) then { [_unit, _al select 0, format [selectRandom ["Потеряли %1.", "%1 погиб.", "%1 — двухсотый."], _u getVariable ["SX_call", name _u]]] call SX_fnc_pmcSay };
        };
        call SX_fnc_pmcCheck;
    }];

    // ---- запись и загрузка (через SX_saveHooks в nf\save.sqf)
    SX_fnc_pmcSave = {
        [
            SX_pmcLoss call NF_fnc_saveMapRows, +SX_pmcDeadPids, SX_pmcRespawn call NF_fnc_saveMapRows, SX_pmcFpv call NF_fnc_saveMapRows,
            (keys SX_pmcU) apply {
                private _s = SX_pmcU get _x;
                [_x, _s getOrDefault ["policy", "auto"], ([_s get "grp"] call SX_fnc_pmcAlive) apply { [_x getVariable ["SX_pid", ""], getPosATL _x, getUnitLoadout _x] }]
            },
            +SX_pmcLost
        ]
    };
    SX_fnc_pmcLoad = {
        params ["_v"];
        if !(_v isEqualType [] && {count _v >= 5}) exitWith {};
        _v params ["_loss", "_dead", "_resp", "_fpv", "_units", ["_lost", []]];
        SX_pmcLoss = createHashMapFromArray _loss;
        SX_pmcDeadPids = +_dead;
        SX_pmcRespawn = createHashMapFromArray _resp;
        SX_pmcFpv = createHashMapFromArray _fpv;
        SX_pmcLost = +_lost;
        {
            _x params ["_key", "_policy", "_rows"];
            private _old = (SX_pmcU getOrDefault [_key, createHashMap]) getOrDefault ["grp", grpNull];
            if (!isNull _old) then { { deleteVehicle _x } forEach units _old; deleteGroup _old };
            private _people = ([_key] call SX_fnc_pmcPeopleOf) select { private _p = _x select 0; (_rows findIf { (_x select 0) == _p }) >= 0 };
            if (_people isNotEqualTo []) then {
                private _g = [_key, (_rows select 0) select 1, _people, _rows] call SX_fnc_pmcSpawn;
                private _s = [_key, _g] call SX_fnc_pmcState;
                _s set ["policy", _policy];
            } else { SX_pmcU deleteAt _key };
        } forEach _units;
        // Хансман: дроны и имена по местам (бойцы восстановлены движком)
        { private _p = [_x getVariable ["SX_pid", ""]] call SX_fnc_pmcPerson; if (_p isNotEqualTo []) then { [_x, _p] call SX_fnc_pmcPersona } } forEach (units (missionNamespace getVariable ["NF_playerGroup", grpNull]));
        SX_pmcHcSig = [];
        ["PMC", format ["восстановлено: потери %1, групп %2", SX_pmcLoss, count SX_pmcU]] call SX_fnc_log;
    };
    if (isNil "SX_saveHooks") then { SX_saveHooks = [] };
    if ((SX_saveHooks findIf { (_x select 0) == "pmc" }) < 0) then { SX_saveHooks pushBack ["pmc", "SX_fnc_pmcSave", "SX_fnc_pmcLoad"] };

    // ---- Хансман: места sx_a1 … sx_a10 получают людей и снаряжение
    SX_fnc_pmcAlphaSetup = {
        private _g = missionNamespace getVariable ["NF_playerGroup", grpNull];
        if (isNull _g) exitWith {};
        _g setGroupIdGlobal ["Хансман"];
        _g setVariable ["SX_unit", "alpha", true];
        private _people = ["alpha"] call SX_fnc_pmcPeopleOf;
        {
            private _u = _x;
            private _vn = vehicleVarName _u;
            private _n = if (_vn find "sx_a" == 0) then { parseNumber (_vn select [4]) } else { _forEachIndex + 1 };
            private _i = _people findIf { (_x select 2) == _n };
            if (_i >= 0) then { [_u, _people select _i] call SX_fnc_pmcDress };
        } forEach units _g;
        [units _g] call SX_fnc_pmcChanAdd;
    };
    // возрождение: тот же человек и снаряжение своей роли
    SX_fnc_pmcRespawned = {
        params [["_u", objNull, [objNull]]];
        if (!SX_pmc || {isNull _u} || {isRemoteExecuted && {remoteExecutedOwner != owner _u}}) exitWith {};
        private _vn = vehicleVarName _u;
        private _p = [];
        if (_vn find "sx_a" == 0) then {
            private _n = parseNumber (_vn select [4]);
            _p = (["alpha"] call SX_fnc_pmcPeopleOf) select { (_x select 2) == _n };
            _p = _p param [0, []];
        };
        if (_p isNotEqualTo []) then { [_u, _p] call SX_fnc_pmcDress };
        [[_u]] call SX_fnc_pmcChanAdd;
        SX_pmcHcSig = [];
    };

    // ---- запуск
    if (SX_pmc) then {
        SX_pmcChan = radioChannelCreate [[0.96, 0.78, 0.35, 1], "ЧВК · Хансман", "%UNIT_NAME", [], true];
        publicVariable "SX_pmcChan";
        call SX_fnc_pmcAlphaSetup;
        private _a = call SX_fnc_pmcAlpha;
        private _c = if (isNull _a) then { "WEST" call NF_fnc_basePos } else { getPosATL _a };
        {
            _x params ["_key", "_off"];
            if !(_key in SX_pmcU) then {
                private _p = _c getPos [70, _off];
                private _e = _p findEmptyPosition [0, 60, "B_Soldier_F"];
                if (_e isNotEqualTo []) then { _p = _e };
                private _g = [_key, _p] call SX_fnc_pmcSpawn;
                if (!isNull _g) then { [_key, _g] call SX_fnc_pmcState };
            };
        } forEach [["omega", 90], ["gamma", 270]];
        ["PMC", format ["ЧВК: Хансман %1 чел., Омега и Гамма на базе; канал %2", count units (missionNamespace getVariable ["NF_playerGroup", grpNull]), SX_pmcChan]] call SX_fnc_log;
    };

    // ---- цикл групп (10 с)
    if (!isNil "SX_pmcLoop") then { terminate SX_pmcLoop };
    SX_pmcLoop = [] spawn {
        sleep 5;
        private _tick = 0;
        while { !(missionNamespace getVariable ["SX_defeat", false]) } do {
            _tick = _tick + 1;
            if (SX_pmc) then {
                if (_tick mod 3 == 0) then { call SX_fnc_pmcHcSync; [call SX_fnc_pmcTo] call SX_fnc_pmcChanAdd };
                {
                    private _key = _x;
                    private _s = _y;
                    private _g = _s get "grp";
                    private _al = [_g] call SX_fnc_pmcAlive;
                    if (_al isEqualTo []) then { continue };
                    private _ldr = leader _g;
                    private _mode = _s get "mode";
                    // приказ командира через High Command
                    if ([_g] call SX_fnc_pmcHcOrders) then {
                        if (_mode != "hc") then {
                            _s set ["mode", "hc"]; _s set ["since", time];
                            if (time > (_s getOrDefault ["hcSay", 0])) then { _s set ["hcSay", time + 120]; [_key, _ldr, "Принял, идём по вашим точкам."] call SX_fnc_pmcSay };
                        };
                        continue;
                    };
                    if (_mode == "hc") then { _s set ["mode", "idle"]; _s set ["since", time]; _mode = "idle" };
                    switch (_mode) do {
                        case "follow": {
                            private _a = call SX_fnc_pmcAlpha;
                            if (!isNull _a && {_ldr distance _a > 220}) then { [_g, _a getPos [120, (getDir _a) + 180], "MOVE", "AWARE", "FULL", "YELLOW"] call SX_fnc_pmcWp };
                        };
                        case "order": {
                            if (time - (_s get "since") > (SX_pmc_cfg get "orderAge")) then { _s set ["mode", "idle"]; _s set ["since", time] };
                        };
                        case "idle": {
                            if (time - (_s get "since") > (SX_pmc_cfg get "idle")) then {
                                if ((_s get "policy") == "wait") then {
                                    [_key, "safe", [], "ожидание"] call SX_fnc_pmcDo;
                                    [_key, _ldr, "Приказов нет — отходим в безопасное место и ждём."] call SX_fnc_pmcSay;
                                } else {
                                    _s set ["mode", "auto"]; _s set ["brainT", time];
                                };
                            };
                        };
                        case "auto": {
                            if (time > (_s get "brainT")) then { _s set ["brainT", time + (SX_pmc_cfg get "brainEvery")]; [_key] call SX_fnc_pmcBrain };
                        };
                    };
                    // доклады о противнике (разведка — всегда, остальные — когда действуют сами или по приказу вне Хансмана)
                    if (time > (_s get "reportT") && {_key == "gamma" || {(_s get "mode") in ["auto", "order", "wait"]}}) then {
                        _s set ["reportT", time + (SX_pmc_cfg get "reportEvery")];
                        private _new = ([_ldr, [900, 1200] select (_key == "gamma")] call SX_fnc_pmcFoes) select {
                            private _nid = netId (_x select 0);
                            time > ((SX_pmcSeen getOrDefault [_nid, -1e6]) + 300)
                        };
                        if (_new isNotEqualTo []) then {
                            { SX_pmcSeen set [netId (_x select 0), time] } forEach _new;
                            private _f = _new select 0;
                            private _what = if (count _new > 1) then { format ["%1 и ещё %2", _f select 2, count _new - 1] } else { _f select 2 };
                            [_key, _ldr, format ["Вижу противника: %1, %2 м на %3 от нас, квадрат %4.", _what, round (_ldr distance2D (_f select 1)), [_ldr, _f select 1] call NF_fnc_sqSide, mapGridPosition (_f select 1)]] call SX_fnc_pmcSay;
                            private _m = format ["SX_pmcSeen_%1_%2", _key, round time];
                            createMarker [_m, _f select 1];
                            _m setMarkerType "o_unknown";
                            _m setMarkerColor "ColorOPFOR";
                            _m setMarkerText format ["%1 · %2", _key call SX_fnc_pmcUnitName, [dayTime, "HH:MM"] call BIS_fnc_timeToString];
                            [_m] spawn { sleep 600; deleteMarker (_this select 0) };
                        };
                    };
                    // сама бьёт FPV по броне, когда действует без приказа
                    if ((_s get "mode") == "auto" && {time > (_s get "fpvT")}) then {
                        _s set ["fpvT", time + 30];
                        private _ops = _al select { (_x getVariable ["SX_role", ""]) == "fpv" && {(SX_pmcFpv getOrDefault [_x getVariable ["SX_pid", ""], 0]) > 0} };
                        if (_ops isNotEqualTo []) then {
                            private _arm = ([_ldr, 1500] call SX_fnc_pmcFoes) select { !((_x select 0) isKindOf "CAManBase") };
                            if (_arm isNotEqualTo [] && {[_ops select 0, (_arm select 0) select 0] call SX_fnc_pmcFpvLaunch}) then {
                                _s set ["fpvT", time + (SX_pmc_cfg get "fpvAutoGap")];
                                [_key, _ops select 0, format ["Работаю дроном по %1.", (_arm select 0) select 2]] call SX_fnc_pmcSay;
                            };
                        };
                    };
                } forEach SX_pmcU;
                // пополнение FPV у своей базы
                if (_tick mod 3 == 0) then {
                    private _base = "WEST" call NF_fnc_basePos;
                    {
                        private _pid = _x getVariable ["SX_pid", ""];
                        if (alive _x && {(_x getVariable ["SX_role", ""]) == "fpv"} && {_x distance2D _base < (SX_pmc_cfg get "refill")}
                            && {(SX_pmcFpv getOrDefault [_pid, 0]) < (SX_pmc_cfg get "fpvMax")}) then {
                            SX_pmcFpv set [_pid, SX_pmc_cfg get "fpvMax"];
                            _x setVariable ["SX_fpv", SX_pmc_cfg get "fpvMax", true];
                            if (isPlayer _x) then { "FPV-дроны пополнены: 3." remoteExecCall ["hint", _x] };
                        };
                    } forEach (allUnits select { (_x getVariable ["SX_unit", ""]) in ["alpha", "omega", "gamma"] });
                };
            };
            sleep 10;
        };
    };

    // ---- встраивание в чат отделения (после nf\squad.sqf и sx\designate.sqf)
    // группе текстом: «Омега, …», «Гамма, …», «всем группам …», «Warhammer, …» — в обычном чате группы
    SX_fnc_pmcRoute = {
        params ["_pl", "_text", ["_aim", []], ["_cursor", objNull], ["_net", ""]];
        if (!SX_story || {!([_pl] call NF_fnc_rpOwn)}) exitWith { false };
        _text = [_text, 300] call NF_fnc_talkClean;
        ([_text] call SX_fnc_pmcAddr) params ["_key", "_rest"];
        if (_key == "" && {_net == "pmc"}) then { _key = "both"; _rest = _text };
        if (_key == "" && {_net == "wh"}) then { _key = "wh"; _rest = _text };
        if (_key == "") exitWith { false };
        if (_rest == "") then { _rest = "доклад" };
        if (_key == "wh") exitWith {
            if (!isNil "SX_fnc_gurHear") then { [_pl, _rest, _aim] call SX_fnc_gurHear };
            true
        };
        private _keys = if (_key == "both") then { ["omega", "gamma"] } else { [_key] };
        { if (_x in SX_pmcU) then { [_pl, _x, _rest, _aim, _cursor] call SX_fnc_pmcOrder } } forEach _keys;
        true
    };
    // из своего канала рации: [игрок, "pmc"|"wh", текст, точка, объект]
    SX_fnc_pmcNet = {
        params [["_pl", objNull, [objNull]], ["_net", "", [""]], ["_text", "", [""]], ["_aim", [], [[]]], ["_cursor", objNull, [objNull]]];
        if (count _aim != 3 || {(_aim findIf { !(_x isEqualType 0) || {!finite _x} }) >= 0}) then { _aim = [] };
        [_pl, _text, _aim, _cursor, _net] call SX_fnc_pmcRoute;
    };
    if (!isNil "NF_fnc_sqHandle") then {
        if (isNil "SX_pmcOrigHandle") then { SX_pmcOrigHandle = NF_fnc_sqHandle };
        NF_fnc_sqHandle = {
            private _a = _this param [2, []];
            if (!(_a isEqualType []) || {count _a != 3} || {(_a findIf { !(_x isEqualType 0) || {!finite _x} }) >= 0}) then { _a = [] };
            if ([_this param [0, objNull], _this param [1, ""], _a, _this param [3, objNull]] call SX_fnc_pmcRoute) exitWith {};
            _this call SX_pmcOrigHandle
        };
    };
    // ответы нейросети для групп идут своим путём
    if (!isNil "NF_fnc_squadReply") then {
        if (isNil "SX_pmcOrigReply") then { SX_pmcOrigReply = NF_fnc_squadReply };
        NF_fnc_squadReply = {
            private _id = _this param [0, ""];
            if (_id isEqualType "" && {(_id find "_u_") >= 0} && {_id in SX_pmcPending}) exitWith { _this call SX_fnc_pmcReply };
            _this call SX_pmcOrigReply
        };
    };
    // Хансман: «Оса, дрон по цели» — оператор группы бьёт FPV по указанной цели
    if (!isNil "NF_fnc_sqCommand") then {
        if (isNil "SX_pmcOrigCommand") then { SX_pmcOrigCommand = NF_fnc_sqCommand };
        NF_fnc_sqCommand = {
            params ["_pl", "_text", "_aim", "_cursor"];
            private _t = " " + (_text call NF_fnc_talkLower) + " ";
            if (SX_pmc && {([" fpv", " фпв", " дрон", " коптер"] findIf { (_t find _x) >= 0 }) >= 0}) exitWith {
                private _ops = ([_pl] call NF_fnc_sqMembers) select { (_x getVariable ["SX_role", ""]) == "fpv" && {!([_x] call NF_fnc_sqDown)} };
                private _named = [_ops, _text] call NF_fnc_talkNamed;
                if (!isNull _named) then { _ops = [_named] };
                if (_ops isEqualTo []) exitWith { false };
                private _op = _ops select 0;
                if ((SX_pmcFpv getOrDefault [_op getVariable ["SX_pid", ""], 0]) <= 0) exitWith { [_op, "Дронов нет, командир. Нужно на базу за новыми.", 0.6] call NF_fnc_sqSay; true };
                private _tgt = [_cursor] call SX_fnc_dsBody;
                if (isNull _tgt || {!([_tgt, _pl] call SX_fnc_dsValid)}) then {
                    private _f = [_pl, SX_pmc_cfg get "fpvRange"] call SX_fnc_pmcFoes;
                    if (_aim isNotEqualTo []) then { _f = _f select { ((_x select 1) distance2D _aim) < 300 } };
                    _tgt = (_f param [0, []]) param [0, objNull];
                };
                if (isNull _tgt) exitWith { [_op, "Не вижу цели для дрона. Покажи прицелом.", 0.6] call NF_fnc_sqSay; true };
                if ([_op, _tgt] call SX_fnc_pmcFpvLaunch) then {
                    [_op, format ["Дрон в воздухе, цель — %1. Осталось %2.", [_tgt, _op] call SX_fnc_dsDescribe, SX_pmcFpv getOrDefault [_op getVariable ["SX_pid", ""], 0]], 0.8] call NF_fnc_sqSay;
                } else {
                    [_op, "Не могу поднять дрон: давят связь или далеко.", 0.8] call NF_fnc_sqSay;
                };
                true
            };
            _this call SX_pmcOrigCommand
        };
    };

    // ---- откат после поражения: стартовый выбор уже взят из записи (sx\setup.sqf), здесь — сама запись
    if (!isNil "SX_rollbackSlot") then {
        [] spawn {
            waitUntil { sleep 1; time > 3 && {!isNil "NF_fnc_saveRestore"} && {(call NF_fnc_utilPlayers) isNotEqualTo [] || {!isMultiplayer}} };
            sleep 2;
            private _row = (SX_rollbackSlot call NF_fnc_saveRead) select 0;
            if (_row isEqualTo []) exitWith { ["PMC", "откат: запись не читается"] call SX_fnc_log };
            NF_saveSelected = +_row;
            NF_saveRestoring = true;
            ["Откат", "Возвращаемся к последней контрольной точке…"] call NF_fnc_notify;
            [createHashMapFromArray (_row select 8)] call NF_fnc_saveRestore;
        };
    };
};

// ---------------------------------------------------------------- клиент
if (hasInterface) then {
    SX_fnc_pmcHcAdd = {
        params [["_gs", [], [[]]]];
        if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};
        { if (!isNull _x && {!(_x in hcAllGroups player)}) then { player hcSetGroup [_x, groupId _x] } } forEach _gs;
    };
    [] spawn {
        waitUntil { uiSleep 1; !isNull player && {!isNil "SX_pmc"} };
        if (!SX_story) exitWith {};
        // свой канал рации ЧВК и канал ГУР: сказанное там уходит группам
        if (!isNil "SX_pmcChatEH") then { removeMissionEventHandler ["HandleChatMessage", SX_pmcChatEH] };
        SX_pmcChatEH = addMissionEventHandler ["HandleChatMessage", {
            params ["_channel", "_owner", "_from", "_text", "_person", "_name", "_strId", "_forced", "_playerMessage"];
            if (_playerMessage && {_person isEqualTo player} && {alive player} && {(_text find "/") != 0}) then {
                private _net = switch (_channel) do {
                    case ((missionNamespace getVariable ["SX_pmcChan", -10]) + 5): { "pmc" };
                    case ((missionNamespace getVariable ["SX_gurChan", -10]) + 5): { "wh" };
                    default { "" };
                };
                if (_net != "") then {
                    private _cur = if (isNil "SX_fnc_dsPick") then { cursorObject } else { call SX_fnc_dsPick };
                    [player, _net, _text, [objNull] call NF_fnc_obAim, _cur] remoteExecCall ["SX_fnc_pmcNet", 2];
                };
            };
            nil
        }];
        // FPV: действие у оператора
        while { true } do {
            private _u = player;
            if (alive _u && {(_u getVariable ["SX_role", ""]) == "fpv"} && {(_u getVariable ["SX_fpvAct", -1]) < 0}) then {
                private _id = _u addAction ["", {
                    private _cur = if (isNil "SX_fnc_dsPick") then { cursorTarget } else { call SX_fnc_dsPick };
                    [player, _cur] remoteExecCall ["SX_fnc_pmcFpvPlayer", 2];
                }, nil, 1.4, false, true, "", "_this == _target && {(_target getVariable ['SX_fpv', 0]) > 0} && {vehicle _target == _target}"];
                _u setVariable ["SX_fpvAct", _id];
            };
            private _id = _u getVariable ["SX_fpvAct", -1];
            if (_id >= 0) then { _u setUserActionText [_id, format ["<t color='#ffb35c'>FPV-удар по цели (%1)</t>", _u getVariable ["SX_fpv", 0]]] };
            uiSleep 2;
        };
    };
};
