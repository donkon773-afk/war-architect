// «Южный крест · Фронт» — целеуказание отряду текстом.
//
// Беда, которую чиним: движок Arma опознаёт контакт медленно. Бот видит человека, докладывает «неизвестный» и не стреляет,
// хотя командир уже видит, что это противник. Раньше команда «по цели» срабатывала на короткий список фраз и брала цель
// только из cursorObject (на дальности он попадает в куст или в пустоту), а остальные фразы уходили нейросети отряда,
// которая умеет только отвечать словами.
//
// Теперь:
//   1. Клиент командира при отправке приказа в чат группы сам находит, о ком речь: прицел (cursorTarget / cursorObject),
//      затем ближайший к линии взгляда контакт, известный отряду (nearTargets бойцов — они локальны у командира),
//      и если игрок никуда не навёлся — ближайший настоящий противник из этих контактов (тот, о ком бот только что доложил).
//   2. Сервер на приказ «огонь по нему / стреляй / вали его / работай по …» передаёт цель бойцам с полным знанием
//      (reveal 4 — движок считает цель опознанной), снимает запрет огня, даёт doWatch, doTarget, doFire у владельца бойца
//      и ещё 40 секунд поддерживает знание о цели, пока движок не «забудет».
//   3. Приказ выполняется по настоящей стороне цели, а не по тому, что успел понять движок. Если наведено на гражданского
//      или на своего, бойцы отвечают об этом и не стреляют.
//   4. «Это противник / вон он / контакт» — та же передача цели без приказа на огонь: дальше по режиму огня группы.
//
// Модуль загружается после nf\squad.sqf и оборачивает NF_fnc_sqCommand: свои фразы разбирает сам, остальное отдаёт дальше.

// ---------------------------------------------------------------- настройки
SX_ds_cfg = createHashMapFromArray [
    ["maxDist",     1500],   // м: дальше этого цель не берём
    ["coneCos",     0.9945], // косинус угла от линии взгляда (≈6°), в котором ищем контакт, если прицел мимо
    ["aimRadius",   40],     // м: поиск цели вокруг точки, куда смотрит командир
    ["keepTime",    40],     // с: сколько поддерживать знание о цели после приказа
    ["keepStep",    4],      // с: шаг поддержки
    ["shooters",    8]       // сколько бойцов получают приказ на огонь
];

// [объект] → то, по чему стрелять: экипаж в машине — сама машина
SX_fnc_dsBody = {
    params [["_o", objNull, [objNull]]];
    if (isNull _o) exitWith { objNull };
    private _v = vehicle _o;
    if (_v != _o) exitWith { _v };
    _o
};

// [объект] → настоящая сторона цели (а не то, как её видит движок). Машина без экипажа — гражданская.
SX_fnc_dsSide = {
    params [["_o", objNull, [objNull]]];
    if (isNull _o) exitWith { civilian };
    if (_o isKindOf "CAManBase") exitWith { side group _o };
    private _crew = (crew _o) select { alive _x };
    if (_crew isEqualTo []) exitWith { civilian };
    side group (_crew select 0)
};

// [объект, игрок] → подходит ли как цель вообще
SX_fnc_dsValid = {
    params [["_o", objNull, [objNull]], ["_pl", objNull, [objNull]]];
    !isNull _o && {alive _o} && {_o != _pl} && {_o != vehicle _pl}
        && {(_o isKindOf "CAManBase") || {_o isKindOf "LandVehicle"} || {_o isKindOf "Air"} || {_o isKindOf "Ship"} || {_o isKindOf "StaticWeapon"}}
        && {!(_o isKindOf "CAManBase") || {group _o != group _pl}}
        && {_o distance _pl < (SX_ds_cfg get "maxDist")}
};

// ---------------------------------------------------------------- клиент командира
// [] → объект, о котором говорит командир, или objNull
SX_fnc_dsPick = {
    private _pl = player;
    // 1. то, что под прицелом
    private _direct = [cursorTarget, cursorObject] apply { [_x] call SX_fnc_dsBody };
    private _hit = _direct findIf { [_x, _pl] call SX_fnc_dsValid };
    if (_hit >= 0) exitWith { _direct select _hit };

    // 2. контакты, которые знает отряд (бойцы группы игрока локальны у него, их знание — здесь)
    private _cand = [];
    {
        if (alive _x) then {
            { _cand pushBackUnique ([_x select 4] call SX_fnc_dsBody) } forEach (_x nearTargets (SX_ds_cfg get "maxDist"));
        };
    } forEach (units group _pl);
    _cand = _cand select { [_x, _pl] call SX_fnc_dsValid };
    if (_cand isEqualTo []) exitWith { objNull };

    // ближе всех к линии взгляда
    private _eye = AGLToASL (positionCameraToWorld [0, 0, 0]);
    private _dir = (AGLToASL (positionCameraToWorld [0, 0, 1])) vectorDiff _eye;
    private _best = objNull;
    private _bestCos = SX_ds_cfg get "coneCos";
    {
        private _c = _dir vectorCos ((aimPos _x) vectorDiff _eye);
        if (_c > _bestCos) then { _bestCos = _c; _best = _x };
    } forEach _cand;
    if (!isNull _best) exitWith { _best };

    // 3. никуда не навёлся — ближайший настоящий противник среди контактов отряда (о нём бот и докладывал)
    private _mine = side group _pl;
    private _foes = _cand select { private _s = [_x] call SX_fnc_dsSide; _s != civilian && {(_mine getFriend _s) < 0.6} };
    if (_foes isEqualTo []) exitWith { objNull };
    ([_foes, _pl] call NF_fnc_sqSorted) select 0
};

if (hasInterface) then {
    // тот же обработчик чата группы, что в nf\squad.sqf, но цель выбирает SX_fnc_dsPick
    if (!isNil "NF_sqChatEH") then { removeMissionEventHandler ["HandleChatMessage", NF_sqChatEH] };
    NF_sqChatEH = addMissionEventHandler ["HandleChatMessage", {
        params ["_channel", "_owner", "_from", "_text", "_person", "_name", "_strId", "_forced", "_playerMessage"];
        if (_channel in [3, 4] && {_playerMessage} && {_person isEqualTo player} && {alive player} && {(_text find "/") != 0}) then {
            private _t = _text;
            if (((_t call NF_fnc_talkLower) find "нпс:") == 0) then { _t = trim (toString ((toArray _t) select [count toArray "нпс:"])) };
            [player, _t, [objNull] call NF_fnc_obAim, call SX_fnc_dsPick] remoteExec ["NF_fnc_sqHandle", 2];
        };
        nil
    }];
};

// ---------------------------------------------------------------- сервер: разбор приказа
// [объект, от кого] → «пехотинец, 340 м, СВ»
SX_fnc_dsDescribe = {
    params ["_o", "_from"];
    private _what = if (_o isKindOf "CAManBase") then { "пехотинец" } else {
        if (_o isKindOf "Air") then { "воздушная цель" } else { if (_o isKindOf "Ship") then { "лодка" } else { "техника" } }
    };
    private _d = (round ((_from distance _o) / 10)) * 10;
    private _dirs = ["С", "СВ", "В", "ЮВ", "Ю", "ЮЗ", "З", "СЗ"];
    private _a = _from getDir _o;
    format ["%1, %2 м, %3", _what, _d, _dirs select ((round (_a / 45)) mod 8)]
};

// [бойцы, цель, огонь?] → передать цель (у владельца каждого бойца) и поддерживать знание о ней
SX_fnc_dsEngage = {
    params ["_who", "_tgt", "_fire", "_pl"];
    private _grp = group _pl;
    [_grp, "reveal", [_tgt, 4]] call NF_fnc_netCall;
    {
        [_x, "reveal", [_tgt, 4]] call NF_fnc_netCall;
        [_x, "doWatch", _tgt] call NF_fnc_netCall;
        if (_fire) then {
            [_x, "setUnitCombatMode", "YELLOW"] call NF_fnc_netCall;
            [_x, "doTarget", _tgt] call NF_fnc_netCall;
            [_x, "doFire", _tgt] call NF_fnc_netCall;
        };
    } forEach _who;
    // движок может «забыть» цель за укрытием: поддерживаем знание и приказ, пока цель жива и не вышло время
    _tgt setVariable ["SX_dsUntil", time + (SX_ds_cfg get "keepTime")];
    if (_tgt getVariable ["SX_dsKeeping", false]) exitWith {};
    _tgt setVariable ["SX_dsKeeping", true];
    [_who, _tgt, _fire, _grp] spawn {
        params ["_who", "_tgt", "_fire", "_grp"];
        private _n = 0;
        while { alive _tgt && {time < (_tgt getVariable ["SX_dsUntil", 0])} } do {
            sleep (SX_ds_cfg get "keepStep");
            _n = _n + 1;
            private _live = _who select { alive _x && {group _x == _grp} };
            if (_live isEqualTo []) exitWith {};
            [_grp, "reveal", [_tgt, 4]] call NF_fnc_netCall;
            {
                [_x, "reveal", [_tgt, 4]] call NF_fnc_netCall;
                if (_fire && {_n mod 2 == 0}) then { [_x, "doFire", _tgt] call NF_fnc_netCall };
            } forEach _live;
        };
        if (!isNull _tgt) then { _tgt setVariable ["SX_dsKeeping", false] };
    };
};

// [игрок, текст, точка взгляда, цель от клиента] → true, если приказ разобран здесь
SX_fnc_dsCommand = {
    if (!isServer) exitWith { false };
    params ["_pl", "_text", "_aim", "_cursor"];
    private _t = " " + (_text call NF_fnc_talkLower) + " ";
    private _has = { (_this findIf { (_t find _x) >= 0 }) >= 0 };
    // «не стреляй по нему», «отставить огонь» — это запрет, его разбирает nf\squad.sqf
    if ([" не стрел", " не стреля", " не открыва", " отставить", " прекрат", " не бей", " не трогай"] call _has) exitWith { false };

    private _fireWords = [" огонь по", " огонь туда", " огонь на", " стреляй", " стреляйте", " стрельба по", " по нему", " по ним",
        " по цели", " по той цели", " цель вон", " вали ", " валите", " гаси", " бей по", " бейте по", " убей", " убейте",
        " убери его", " уберите его", " сними его", " снимите его", " мочи", " работай по", " работайте по", " огонь на поражение",
        " завали", " шмаляй", " накрой его"];
    private _markWords = [" это враг", " это противник", " это цель", " вон он", " вон они", " вон там противник", " контакт",
        " вижу противника", " вижу врага", " опознай", " противник там", " враг там", " чужой", " чужие"];
    private _fire = _fireWords call _has;
    private _mark = !_fire && {_markWords call _has};
    if (!_fire && {!_mark}) exitWith { false };

    // цель: от клиента командира, иначе — вокруг точки взгляда
    private _tgt = [_cursor] call SX_fnc_dsBody;
    if !([_tgt, _pl] call SX_fnc_dsValid) then {
        _tgt = objNull;
        if (_aim isNotEqualTo []) then {
            private _near = (_aim nearEntities [["CAManBase", "LandVehicle", "Air", "Ship", "StaticWeapon"], SX_ds_cfg get "aimRadius"])
                apply { [_x] call SX_fnc_dsBody } select { [_x, _pl] call SX_fnc_dsValid };
            if (_near isNotEqualTo []) then { _tgt = ([_near, _aim] call NF_fnc_sqSorted) select 0 };
        };
    };
    // цели нет: приказ на огонь по точке и прочее остаётся прежней логике nf\squad.sqf
    if (isNull _tgt) exitWith { false };

    private _all = ([_pl] call NF_fnc_sqMembers) select { !([_x] call NF_fnc_sqDown) };
    if (_all isEqualTo []) exitWith { false };
    _all = [_all, _tgt] call NF_fnc_sqSorted;
    private _named = [_all, _text] call NF_fnc_talkNamed;
    private _who = if (isNull _named) then { _all select [0, SX_ds_cfg get "shooters"] } else { [_named] };
    private _first = _who select 0;
    private _desc = [_tgt, _first] call SX_fnc_dsDescribe;

    private _side = [_tgt] call SX_fnc_dsSide;
    private _mine = side group _pl;
    if (_side == civilian) exitWith {
        { [_x, "doWatch", _tgt] call NF_fnc_netCall } forEach _who;
        [_who, [format ["Это гражданский (%1), огонь не открываю.", _desc], format ["Командир, там гражданский — %1. Не стреляю.", _desc]]] call NF_fnc_sqAck;
        true
    };
    if ((_mine getFriend _side) >= 0.6) exitWith {
        { [_x, "doWatch", _tgt] call NF_fnc_netCall } forEach _who;
        [_who, [format ["Это свои (%1), не стреляю.", _desc], format ["Отставить, там наши — %1.", _desc]]] call NF_fnc_sqAck;
        true
    };

    [_who, _tgt, _fire, _pl] call SX_fnc_dsEngage;
    if (_fire) then {
        [_who, [format ["Принял, противник — %1. Работаю.", _desc], format ["Вижу, %1. Огонь!", _desc],
            format ["Есть, цель — %1, открываю огонь.", _desc], format ["Понял, бью по нему: %1.", _desc]]] call NF_fnc_sqAck;
    } else {
        [_who, [format ["Принял, противник — %1. Держу на прицеле.", _desc], format ["Вижу его: %1.", _desc],
            format ["Опознал, %1. Веду.", _desc]]] call NF_fnc_sqAck;
    };
    if (!isNil "NF_fnc_sqLog") then { ["Целеуказание", format ["%1: %2", ["пометка", "огонь"] select _fire, _desc]] call NF_fnc_sqLog };
    true
};

// встраиваемся перед разбором команд nf\squad.sqf (один раз: повторная загрузка не наслаивает обёртки)
if (!isNil "NF_fnc_sqCommand") then {
    if (isNil "SX_dsOrigCommand") then { SX_dsOrigCommand = NF_fnc_sqCommand };
    NF_fnc_sqCommand = {
        if (_this call SX_fnc_dsCommand) exitWith { true };
        _this call SX_dsOrigCommand
    };
} else {
    ["DS", "nf\squad.sqf не загружен — целеуказание текстом выключено"] call SX_fnc_log;
};
