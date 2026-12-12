// «Южный крест · Фронт» — стартовый выбор сторон и фракций (перенос механики DCW «Гражданская война», Ops31).
// Решение владельца от 03.12.2026: совмещение, а не замена; выбор в начале игры обязателен (docs/SOUTHERN_CROSS_FRONT.md, 1а).
//
// Как работает
//   1. init.sqf грузит этот файл на каждой машине и ЖДЁТ SX_setupDone, прежде чем грузить модули войны.
//   2. Сервер назначает «ведущего выбора» SX_setupHost: в одиночной игре — игрока, в сетевой — первого админа, иначе первого
//      подключившегося. У ведущего открывается окно SX_SETUP_DIALOG (sx\setup.hpp), остальные видят «ждём выбора».
//   3. Ведущий выбирает свою сторону (любую из трёх), сторону противника, фракции, час, погоду, число возрождений и место базы.
//      Выбор уходит на сервер (SX_fnc_setupCommit), сервер проверяет его, собирает составы фракций и публикует SX_setupArr.
//   4. Каждая машина применяет выбор (SX_fnc_setupLocal): роли лагерей "WEST"/"EAST"/"GUER" (игроки/противник/третья сила)
//      получают настоящие стороны SX_sideW/SX_sideE/SX_sideG. Сервер переводит отряд игрока на выбранную сторону
//      (SX_fnc_setupServer), после загрузки модулей подменяет составы патрулей, вертолётов и жителей (SX_fnc_setupApply).
//   Параметр лобби SX_setup = 0 — окна нет, сразу расклад по умолчанию (коалиция против Восточного блока, как в Напфе).
//
// В этом файле стороны пишутся литералами (выбор между ними — его работа); tools\sx_sides.py этот файл не трогает.
//
// Публичные данные
//   SX_setupHost  — игрок, который выбирает; SX_setupArr — пары [ключ, значение] выбора; SX_setupDone — выбор сделан.
//   SX_setup (hashmap на каждой машине): sideW/sideE/sideG — номера сторон BIS (0 восток, 1 запад, 2 независимые),
//   facP/facA/facE/facC — фракции (""= как в миссии), hour (-1 = из лобби), wx (""= случайно), respawns (0…5, сверх — поражение),
//   origin (ключ группы из SX_origins: AUS US UK USMC CA FR DE UA PMC), rosterO — состав её фракции,
//   mode ("pmc" — ЧВК Sharp End International, "gur" — сюжет ГУР МО, "army" — свободная игра), occ (% посёлков, занятых противником на старте),
//   base ([] = база по умолчанию), rosterP/rosterA/rosterE/rosterC — составы [[роль, [классы]], …].

// ---------------- общие ----------------
SX_setup_cfg = createHashMapFromArray [
    ["baseRange", 8000],     // м: место базы можно выбрать не дальше стольких от исходной базы лагеря игроков
    ["baseClear", 17]        // м: свободный радиус площадки базы
];

// Комплект из конфига класса (getUnitLoadout (configFile >> "CfgVehicles" >> класс)) приходит с ПУСТЫМИ заряженными
// магазинами: оружие в руках не заряжено, патроны лежат только в жилете, форме и рюкзаке. Эта функция заряжает оружие
// (основное, ПТ/ПЗРК, пистолет; подствольник — вторым магазином) магазином из запаса и следит, чтобы запас основного
// оружия был не меньше трёх магазинов. [комплект] → тот же комплект (изменяется на месте).
SX_fnc_loFillMags = {
    params [["_lo", [], [[]]]];
    if (count _lo != 10) exitWith { _lo };
    private _boxes = [3, 4, 5];                    // форма, жилет, рюкзак: [класс, [[предмет, число, патронов в магазине], …]]
    {
        private _w = _lo select _x;
        if (_w isEqualType [] && {count _w >= 7} && {(_w select 0) != ""}) then {
            private _cfg = configFile >> "CfgWeapons" >> (_w select 0);
            private _muz = getArray (_cfg >> "muzzles") select { _x != "this" };
            private _lists = [getArray (_cfg >> "magazines"), if (_muz isEqualTo []) then { [] } else { getArray (_cfg >> (_muz select 0) >> "magazines") }];
            {
                private _slot = 4 + _forEachIndex;
                private _list = _x apply { toLower _x };
                if (_list isNotEqualTo [] && {(_w select _slot) isEqualTo []}) then {
                    private _done = false;
                    {
                        if (!_done) then {
                            private _bx = _lo select _x;
                            if (_bx isEqualType [] && {count _bx >= 2}) then {
                                private _items = _bx select 1;
                                private _i = _items findIf { count _x >= 3 && {(toLower (_x select 0)) in _list} };
                                if (_i >= 0) then {
                                    private _it = _items select _i;
                                    _w set [_slot, [_it select 0, _it select 2]];
                                    if ((_it select 1) <= 1) then { _items deleteAt _i } else { _it set [1, (_it select 1) - 1] };
                                    _done = true;
                                };
                            };
                        };
                    } forEach _boxes;
                    if (!_done) then {
                        private _m = (_x select { isClass (configFile >> "CfgMagazines" >> _x) }) param [0, ""];
                        if (_m != "") then { _w set [_slot, [_m, getNumber (configFile >> "CfgMagazines" >> _m >> "count")]] };
                    };
                };
            } forEach _lists;
            // запас основного оружия: хотя бы три магазина (добавляем в жилет, потом в форму, потом в рюкзак)
            if (_x == 0 && {(_w select 4) isNotEqualTo []}) then {
                private _mag = (_w select 4) select 0;
                private _have = 0;
                { private _bx = _lo select _x; if (_bx isEqualType [] && {count _bx >= 2}) then { { if (count _x >= 3 && {(_x select 0) == _mag}) then { _have = _have + (_x select 1) } } forEach (_bx select 1) } } forEach _boxes;
                private _need = 3 - _have;
                if (_need > 0) then {
                    private _put = false;
                    {
                        if (!_put) then {
                            private _bx = _lo select _x;
                            if (_bx isEqualType [] && {count _bx >= 2} && {(_bx select 0) != ""}) then {
                                (_bx select 1) pushBack [_mag, _need, getNumber (configFile >> "CfgMagazines" >> _mag >> "count") max 1];
                                _put = true;
                            };
                        };
                    } forEach [4, 3, 5];
                };
            };
        };
    } forEach [0, 1, 2];
    _lo
};

// Группы на выбор (перенос из Australia2038, fn_sofOrigin/fn_sofChoose; даты сдвинуты на апрель 2035).
// [ключ, название, режим, [фракции по порядку предпочтения], краткое имя группы, личное дело]
// Режимы: "army" — свободная игра (штаб даёт приказы и задания), "gur" — сюжетная линия ГУР МО (отряд игрока ведёт её сам),
// "pmc" — ЧВК Sharp End International: группа Хансман, Омега, Гамма; сюжет ГУР идёт рядом, Хансману приходят просьбы.
SX_origins = [
    ["AUS", "САСР · группа «Бэнксия»", "army", ["ADFRC_F_MD", "ADFRC_F_GWOT", "BLU_T_F", "BLU_F"], "Бэнксия",
        "Вы выросли на западе Австралии и с 5 апреля показывали гостям учений под Пертом свою землю. 7 апреля группу подняли и отправили в Порт-Линкольн: после обстрела надо было вывозить людей. Вы сами посадили в автобус старика из порта, а 9 апреля нашли его фамилию в списке погибших на дороге. Сейчас ваши девять бойцов нужны Перту. Вопрос к тем, кто стрелял, остаётся за вами."],
    ["US", "5-я группа специального назначения · «Койот»", "army", ["rhs_faction_usarmy_d", "rhs_faction_usarmy_wd", "BLU_F"], "Койот",
        "С 5 апреля вы учили австралийский гарнизон работать без спутниковой связи. 8 апреля это перестало быть учением: глушилки погасили всё, что у вас было. Двое суток вы выводили колонну к Налларбору с бумажными картами и ручными рациями и потеряли двух человек. 11 апреля вам велели держаться и ждать основные силы. Сроков никто не назвал."],
    ["UK", "22-й полк SAS · группа «Линнет»", "army", ["B_UKMBAdesert", "UK3CB_BAF_Faction_Army_Desert", "UK3CB_BAF_Faction_Army_MTP", "BLU_F"], "Линнет",
        "На учениях ваше отделение отвечало за связь британского контингента. 9 апреля радист колонны пропал у Леоноры, успев передать номер чужого передатчика. Штаб считает его погибшим, но 11 апреля его контрольный сигнал снова вышел в эфир. С полком связи нет, и решать, идти ли за ним, придётся вам."],
    ["USMC", "Marine Raiders · группа «Прибой»", "army", ["rhs_faction_usmc_d", "rhs_faction_usmc_wd", "CUP_B_USMC", "BLU_F"], "Прибой",
        "С 5 апреля вы отрабатывали высадку у Гарден-Айленда. 9 апреля вас отправили снимать экипажи с судов у побережья, и неизвестная станция передала катерам ложные координаты. Погибли морпехи и местные спасатели. Теперь группа работает на суше и сверяет перехваты с журналом береговой службы, пока дело не закрыли как ошибку штурмана."],
    ["CA", "JTF 2 · группа «Бореаль»", "army", ["TFC_DRESS_1997_2019_A3", "TFC_DRESS_2002_2019_A3", "TFC_CAF_A3_ARMY", "BLU_F"], "Бореаль",
        "На учениях вы охраняли наблюдателей. После обстрела 7 апреля они поехали в Порт-Линкольн фиксировать ущерб, и 8 апреля вы вывозили их уже под огнём. Один вернулся за архивом и пропал. Оттава успела передать одно: найти его и сохранить оригиналы. Кому их потом отдать, решать вам."],
    ["FR", "1-й парашютный полк морской пехоты · «Мистраль»", "army", ["France", "BLU_F"], "Мистраль",
        "С 5 апреля вы учили санитарные колонны ходить под охраной. 8 апреля это пригодилось. 10 апреля несколько грузовиков ушли по подменённому распоряжению и не вернулись, а среди раненых были люди с обеих сторон. У вас на руках список пропавших, который штаб до сих пор не смог сверить, и девять бойцов, которые знают, зачем вы его носите."],
    ["DE", "KSK · группа «Фальке»", "army", ["CUP_B_GER", "CFP_B_DEARMY_WDL", "BLU_F"], "Фальке",
        "На учения вы приехали с двумя инженерами связи. 8 апреля вы снимали их с линии связи у Налларбора и записали две разные версии одного приказа на отход. Инженер, который мог подтвердить запись, пропал 10 апреля. Бундесвер почти весь дома, помощи ждать неоткуда. Журнал ретранслятора и тех, кто может дать показания, придётся искать самим."],
    ["UA", "ГУР МО · группа «Оберег»", "gur", ["CUP_B_AFU", "b_afougf", "BLU_F"], "Оберег",
        "У Киева с Пертом договор о военном сотрудничестве, не союз. 5 апреля ваше отделение и ещё 60 инструкторов-ветеранов прилетели на учения под Перт. 7 апреля обстреляли Порт-Линкольн, и виновными назвали участников учений, вас в том числе. Глушилки отрезали Киев. 12 апреля ГУР МО решает действовать само: выяснить, кто стрелял, вывезти граждан Украины, вести разведку. Первыми не стреляете. Рядом работает вторая группа ГУР — «Warhammer»."],
    ["PMC", "ЧВК Sharp End International · группа «Хансман»", "pmc", [], "Хансман",
        "Частная военная компания: ударная группа Хансман и две группы поддержки, Омега и Гамма. Вы готовили операторов коалиции, когда противник заглушил связь острова. Контрактов на прямые бои у вас нет: штаб коалиции и группа ГУР «Warhammer» просят о помощи, брать или нет — решаете вы. Потеря больше половины людей — конец контракта."]
];
// [ключ] → строка группы (нет такой — ЧВК)
SX_fnc_originRow = {
    private _i = SX_origins findIf { (_x select 0) == _this };
    SX_origins select (if (_i < 0) then { count SX_origins - 1 } else { _i })
};
// подпись режима для окна и дневника
SX_fnc_originModeText = {
    switch (_this) do {
        case "gur": { "Сюжетная линия ГУР МО: отряд ведёт расследование сам." };
        case "pmc": { "Сюжет идёт рядом: просьбы штаба и группы ГУР можно принимать или отклонять." };
        default { "Свободная игра: штаб выдаёт основные приказы и дополнительные задания." };
    }
};

// номер стороны BIS → сторона
SX_fnc_setupSide = {
    [east, west, resistance] param [_this, civilian]
};

// [номер] → подпись стороны для окна и журнала
SX_fnc_setupSideName = {
    ["Восток (OPFOR)", "Запад (BLUFOR)", "Независимые (INDFOR)"] param [_this, "?"]
};

// применить опубликованный выбор на этой машине (вызывает init.sqf после SX_setupDone, до модулей)
SX_fnc_setupLocal = {
    SX_setup = createHashMapFromArray (missionNamespace getVariable ["SX_setupArr", []]);
    SX_sideW = (SX_setup getOrDefault ["sideW", 1]) call SX_fnc_setupSide;
    SX_sideE = (SX_setup getOrDefault ["sideE", 0]) call SX_fnc_setupSide;
    SX_sideG = (SX_setup getOrDefault ["sideG", 2]) call SX_fnc_setupSide;
    // место базы лагеря игроков
    private _b = SX_setup getOrDefault ["base", []];
    if (_b isEqualType [] && {count _b >= 2}) then {
        (NF_mcfg get "base") set ["WEST", [_b select 0, _b select 1]];
        NF_mcfg set ["playerStart", [(_b select 0) - 30, (_b select 1) + 60]];
    };
    // выбранная группа: личное дело в дневнике (у игрока)
    private _or = (SX_setup getOrDefault ["origin", "PMC"]) call SX_fnc_originRow;
    SX_originName = _or select 4;
    if (hasInterface) then {
        _or spawn {
            waitUntil { uiSleep 1; !isNull player && {alive player} };
            if !(player diarySubjectExists "sx_origin") then { player createDiarySubject ["sx_origin", "Личное дело"] };
            player createDiaryRecord ["sx_origin", [_this select 1, format ["%1<br/><br/>%2", _this select 5, (_this select 2) call SX_fnc_originModeText]]];
        };
    };
    diag_log text format ["SX|SETUP|игроки %1, противник %2, третья сила %3, фракции %4/%5/%6/%7, база %8",
        SX_sideW, SX_sideE, SX_sideG, SX_setup getOrDefault ["facP", ""], SX_setup getOrDefault ["facA", ""],
        SX_setup getOrDefault ["facE", ""], SX_setup getOrDefault ["facC", ""], (NF_mcfg get "base") get "WEST"];
};

// [роль-ключ] → hashmap состава фракции из SX_setup (пусто — фракция не выбрана)
SX_fnc_setupRoster = {
    createHashMapFromArray (SX_setup getOrDefault [_this, []])
};

// ---------------- сервер ----------------
// [фракция] → [[роль, [классы]], …]: пехота по ролям отделения NF_nationRoles, техника по ролям патрулей NF_amb_cls,
// "heli" — транспортные вертолёты, "men" — все бойцы (для гражданских — все жители). Пусто, если фракции нет.
// Вместо фракции можно передать список классов (армия из конструктора Architect War): роли считаются так же.
SX_fnc_facRoster = {
    params [["_fac", "", ["", []]]];
    private _cfgs = [];
    if (_fac isEqualType []) then {
        _cfgs = (_fac select { _x isEqualType "" && {isClass (configFile >> "CfgVehicles" >> _x)} }) apply { configFile >> "CfgVehicles" >> _x };
    } else {
        if (_fac == "" || {!isClass (configFile >> "CfgFactionClasses" >> _fac)}) exitWith {};
        _cfgs = (format ["getNumber (_x >> 'scope') == 2 && {getText (_x >> 'faction') == '%1'}", _fac]) configClasses (configFile >> "CfgVehicles");
    };
    if (_cfgs isEqualTo []) exitWith { [] };
    private _r = createHashMap;
    private _add = { params ["_k", "_c"]; private _l = _r getOrDefault [_k, []]; _l pushBack _c; _r set [_k, _l] };
    private _has = { params ["_s", "_words"]; (_words findIf { (_s find _x) >= 0 }) >= 0 };
    {
        private _cfg = _x;
        private _c = configName _cfg;
        call {
            if (_c isKindOf "CAManBase") exitWith {
                private _dn = toLower getText (_cfg >> "displayName");
                if ([_dn, ["pilot", "crew", "driver", "uav", "diver", "unarmed", "survivor", "story", "vr ", "пилот", "экипаж", "водител"]] call _has) exitWith {};
                ["men", _c] call _add;
                private _icon = toLower getText (_cfg >> "icon");
                private _role = call {
                    if (_icon in ["iconmanleader", "iconmanofficer"] || {[_dn, ["leader", "officer", "commander", "командир", "офицер"]] call _has}) exitWith { "sl" };
                    if (_icon == "iconmanmedic" || {getNumber (_cfg >> "attendant") > 0}) exitWith { "medic" };
                    if (_icon == "iconmanmg" || {[_dn, ["autorifle", "machine", "пулем"]] call _has}) exitWith { "mg" };
                    if (_icon == "iconmanat" || {[_dn, ["anti-tank", "anti tank", "rpg", "launcher", "гранатомёт", "гранатомет"]] call _has}) exitWith { "at" };
                    if ([_dn, ["marksman", "sniper", "sharpshooter", "снайп", "марксман"]] call _has) exitWith { "marksman" };
                    if ([_dn, ["grenadier", "(gl)", " gl", "гренад"]] call _has) exitWith { "gl" };
                    "rifle"
                };
                [_role, _c] call _add;
            };
            if (_c isKindOf "StaticMGWeapon") exitWith { ["hmg", _c] call _add };
            if (_c isKindOf "StaticGrenadeLauncher") exitWith { ["gmg", _c] call _add };
            if (_c isKindOf "Helicopter") exitWith { if (getNumber (_cfg >> "transportSoldier") >= 6) then { ["heli", _c] call _add } };
            if (_c isKindOf "Wheeled_APC_F") exitWith { ["apc", _c] call _add };
            if (_c isKindOf "Tank") exitWith { [["tank", "ifv"] select (getNumber (_cfg >> "transportSoldier") >= 4), _c] call _add };
            if (_c isKindOf "Car") exitWith {
                private _armed = (("true" configClasses (_cfg >> "Turrets")) findIf { getArray (_x >> "weapons") isNotEqualTo [] }) >= 0;
                if (_armed) then { ["light", _c] call _add };
            };
        };
    } forEach _cfgs;
    _r toArray false
};

// Сервер: принять выбор ведущего. [[ключ, значение], …] — см. SX_fnc_setupSubmit.
SX_fnc_setupCommit = {
    params [["_in", [], [[]]]];
    if (!isServer || {missionNamespace getVariable ["SX_setupDone", false]}) exitWith {};
    if (isRemoteExecuted) then {
        private _host = missionNamespace getVariable ["SX_setupHost", objNull];
        if (isNull _host || {remoteExecutedOwner != owner _host}) then { _in = [] };
    };
    if (_in isEqualTo []) exitWith { diag_log text "SX|SETUP|выбор отклонён: прислал не ведущий" };
    private _h = createHashMapFromArray (_in select { _x isEqualType [] && {count _x == 2} && {(_x select 0) isEqualType ""} });
    private _num = { params ["_k", "_d", "_lo", "_hi"]; private _v = _h getOrDefault [_k, _d]; if !(_v isEqualType 0) then { _v = _d }; round ((_v max _lo) min _hi) };
    private _str = { params ["_k"]; private _v = _h getOrDefault [_k, ""]; if (_v isEqualType "") then { _v } else { "" } };
    private _w = ["sideW", 1, 0, 2] call _num;
    private _e = ["sideE", 0, 0, 2] call _num;
    if (_w == _e) then { _e = [0, 1] select (_w == 0) };
    private _g = ([0, 1, 2] - [_w, _e]) select 0;
    // сценарий конструктора задаёт фракции по умолчанию (AW_setupDefault): «как в миссии» в окне = фракция сценария
    private _awDef = createHashMapFromArray (missionNamespace getVariable ["AW_setupDefault", []]);
    private _facs = ["facP", "facA", "facE", "facC"] apply {
        private _f = [_x] call _str;
        if (_f == "") then { _f = _awDef getOrDefault [_x, ""] };
        if (_f != "" && {!isClass (configFile >> "CfgFactionClasses" >> _f)}) then { "" } else { _f }
    };
    _facs params ["_fP", "_fA", "_fE", "_fC"];
    // группа игрока: ключ из SX_origins; старый вызов без ключа — по полю mode (ЧВК или отряд стороны)
    private _origin = ["origin"] call _str;
    if ((SX_origins findIf { (_x select 0) == _origin }) < 0) then { _origin = if ((["mode"] call _str) == "army") then { "" } else { "PMC" } };
    private _mode = if (_origin == "") then { "army" } else { (_origin call SX_fnc_originRow) select 2 };
    private _rO = [];
    if (_origin != "" && {_mode != "pmc"}) then {
        { if (_rO isEqualTo []) then { _rO = [_x] call SX_fnc_facRoster } } forEach ((_origin call SX_fnc_originRow) select 3);
    };
    private _wx = ["wx"] call _str;
    if !(_wx in ["clear", "fair", "cloudy", "overcast", "drizzle", "rain", "storm", "fog", "haze", "dust"]) then { _wx = "" };
    private _base = _h getOrDefault ["base", []];
    if !(_base isEqualType [] && {count _base >= 2} && {(_base select 0) isEqualType 0} && {(_base select 1) isEqualType 0}) then { _base = [] };
    if (_base isNotEqualTo []) then {
        private _def = (NF_mcfg get "base") get "WEST";
        if (surfaceIsWater [_base select 0, _base select 1] || {(_base distance2D _def) > (SX_setup_cfg get "baseRange") + 50}) then { _base = [] };
    };
    SX_setupArr = [
        ["sideW", _w], ["sideE", _e], ["sideG", _g],
        ["facP", _fP], ["facA", _fA], ["facE", _fE], ["facC", _fC],
        ["hour", ["hour", -1, -1, 23] call _num], ["wx", _wx], ["respawns", ["respawns", 5, 0, 5] call _num],
        ["mode", _mode], ["origin", _origin], ["rosterO", _rO], ["occ", ["occ", 5, 0, 50] call _num],
        ["base", if (_base isEqualTo []) then { [] } else { [_base select 0, _base select 1] }],
        ["rosterP", [_fP] call SX_fnc_facRoster], ["rosterA", [_fA] call SX_fnc_facRoster],
        ["rosterE", [_fE] call SX_fnc_facRoster], ["rosterC", [_fC] call SX_fnc_facRoster],
        // третья сила: фракция только из сценария конструктора (в окне выбора её нет)
        ["rosterG", [_awDef getOrDefault ["facG", ""]] call SX_fnc_facRoster]
    ];
    // армии из пресетов конструктора (AW_armies: роль лагеря "WEST"/"EAST"/"GUER" → классы) заменяют состав фракции,
    // если на сторону лагеря пришлась та же настоящая сторона, что задумана в сценарии
    private _armies = missionNamespace getVariable ["AW_armies", createHashMap];
    if ((_awDef getOrDefault ["sideW", _w]) != _w || {(_awDef getOrDefault ["sideE", _e]) != _e}) then {
        diag_log text "SX|SETUP|стороны выбраны не как в сценарии: армии конструктора не применяются, составы — по фракциям";
        _armies = createHashMap;
    };
    {
        _x params ["_role", "_key"];
        private _cls = _armies getOrDefault [_role, []];
        if (_cls isNotEqualTo []) then {
            private _ro = [_cls] call SX_fnc_facRoster;
            if (_ro isNotEqualTo []) then {
                private _i = SX_setupArr findIf { (_x select 0) == _key };
                (SX_setupArr select _i) set [1, _ro];
                diag_log text format ["SX|SETUP|%1: состав из армии конструктора (%2 классов)", _role, count _cls];
            };
        };
    } forEach [["WEST", "rosterP"], ["EAST", "rosterE"], ["GUER", "rosterG"]];
    publicVariable "SX_setupArr";
    SX_setupDone = true;
    publicVariable "SX_setupDone";
    diag_log text format ["SX|SETUP|выбор принят: стороны %1/%2/%3, режим %4, группа %5", _w, _e, _g, _mode, _origin];
};

// Сервер, после SX_fnc_setupLocal и до модулей: отношения сторон, отряд игрока, точка возрождения.
SX_fnc_setupServer = {
    // отношения ролей берём из исходной расстановки миссии (запад-восток-независимые) и переносим на выбранные стороны
    private _rel = [
        [west getFriend east, SX_sideW, SX_sideE],
        [west getFriend resistance, SX_sideW, SX_sideG],
        [east getFriend resistance, SX_sideE, SX_sideG]
    ];
    { _x params ["_v", "_a", "_b"]; _a setFriend [_b, _v]; _b setFriend [_a, _v] } forEach _rel;
    // отряд игрока и все игровые места — на сторону лагеря игроков
    private _host = missionNamespace getVariable ["SX_setupHost", objNull];
    private _groups = [];
    { if (side group _x in [west, east, resistance]) then { _groups pushBackUnique group _x } } forEach (playableUnits + switchableUnits + allPlayers - entities "HeadlessClient_F");
    private _main = grpNull;
    {
        private _old = _x;
        private _g = _old;
        if (side _old != SX_sideW) then {
            private _lead = leader _old;
            _g = createGroup [SX_sideW, true];
            (units _old) joinSilent _g;
            if (!isNull _lead) then { _g selectLeader _lead };
        };
        if (isNull _main || {!isNull _host && {_host in units _g}}) then { _main = _g };
    } forEach _groups;
    if (!isNull _main) then { NF_playerGroup = _main; publicVariable "NF_playerGroup" };
    // если место базы выбрано — переносим отряд к нему
    private _b = SX_setup getOrDefault ["base", []];
    if (_b isNotEqualTo [] && {!isNull _main}) then {
        private _p = NF_mcfg get "playerStart";
        {
            private _q = [(_p select 0) + 3 * (_forEachIndex mod 4), (_p select 1) + 3 * floor (_forEachIndex / 4), 0];
            if (isNull objectParent _x) then { _x setVehiclePosition [_q, [], 0, "NONE"] };
        } forEach units _main;
    };
    // точка возрождения стороны игроков у её главной базы
    if (isMultiplayer) then {
        private _m = switch (SX_sideW) do { case east: { "respawn_east" }; case resistance: { "respawn_guerrila" }; default { "respawn_west" } };
        private _bp = (NF_mcfg get "base") get "WEST";
        createMarker [_m, [_bp select 0, _bp select 1, 0]];
        _m setMarkerAlpha 0;
    };
    // снаряжение отряда — по выбранной фракции (роль бойца сохраняется, если в фракции такая есть)
    // группа из списка (САСР, SAS, ГУР МО …) одевается по своей фракции; нет её модов — по выбранной фракции стороны
    private _rP = "rosterO" call SX_fnc_setupRoster;
    if ((_rP getOrDefault ["men", []]) isEqualTo []) then { _rP = "rosterP" call SX_fnc_setupRoster };
    if (!isNull _main && {(SX_setup getOrDefault ["mode", "pmc"]) != "pmc"} && {(SX_setup getOrDefault ["origin", ""]) != ""}) then {
        _main setGroupIdGlobal [((SX_setup get "origin") call SX_fnc_originRow) select 4];
        (leader _main) setRank "SERGEANT";
    };
    // в режиме ЧВК снаряжение и личности группы Хансман ставит sx\pmc.sqf
    if ((_rP getOrDefault ["men", []]) isNotEqualTo [] && {!isNull _main} && {(SX_setup getOrDefault ["mode", "pmc"]) != "pmc"}) then {
        {
            private _u = _x;
            private _icon = toLower getText (configOf _u >> "icon");
            private _role = switch (true) do {
                case (_icon in ["iconmanleader", "iconmanofficer"]): { "sl" };
                case (_icon == "iconmanmedic"): { "medic" };
                case (_icon == "iconmanmg"): { "mg" };
                case (_icon == "iconmanat"): { "at" };
                default { "rifle" };
            };
            private _l = _rP getOrDefault [_role, _rP get "men"];
            if (_l isEqualTo []) then { _l = _rP get "men" };
            private _lo = getUnitLoadout (configFile >> "CfgVehicles" >> selectRandom _l);
            if (count _lo == 10) then { _lo = [_lo] call SX_fnc_loFillMags; [_u, _lo] remoteExecCall ["setUnitLoadout", _u] };
        } forEach units _main;
    };
};

// Сервер (составы) и все машины (вертолёты), ПОСЛЕ загрузки модулей: подменить классы выбранными фракциями.
SX_fnc_setupApply = {
    private _pick = { params ["_ro", "_role"]; private _l = _ro getOrDefault [_role, []]; if (_l isEqualTo []) then { "" } else { selectRandom _l } };
    // берём из состава то, что в нём есть; пустые роли (брони у своих патрулей нет) остаются пустыми
    private _over = {
        params ["_base", "_ro"];
        private _h = +_base;
        { private _c = [_ro, _x] call _pick; if (_c != "" && {(_base get _x) != ""}) then { _h set [_x, _c] } } forEach (keys _base);
        _h
    };
    private _rP = "rosterP" call SX_fnc_setupRoster;
    private _rA = "rosterA" call SX_fnc_setupRoster;
    private _rE = "rosterE" call SX_fnc_setupRoster;
    private _rC = "rosterC" call SX_fnc_setupRoster;
    // третья сила (ячейки nf\cells.sqf): роли бойцов из состава сценария конструктора
    private _rG = "rosterG" call SX_fnc_setupRoster;
    if (isServer && {count _rG > 0} && {!isNil "NF_cell_cls"}) then {
        {
            _x params ["_cellRole", "_roles"];
            private _c = "";
            { if (_c == "") then { _c = [_rG, _x] call _pick } } forEach _roles;
            if (_c != "") then { NF_cell_cls set [_cellRole, _c] };
        } forEach [["sl", ["sl", "rifle"]], ["rifle", ["rifle", "gl"]], ["mg", ["mg", "rifle"]], ["at", ["at", "rifle"]],
                   ["medic", ["medic", "rifle"]], ["marksman", ["marksman", "rifle"]], ["sapper", ["rifle"]]];
        diag_log text "SX|SETUP|третья сила: бойцы из состава сценария";
    };
    if (isServer && {!isNil "NF_amb_cls"} && {!isNil "NF_ambWestNations"}) then {
        if (count _rE > 0) then {
            { if !(_x in NF_ambWestNations) then { NF_amb_cls set [_x, [NF_amb_cls get _x, _rE] call _over] } } forEach (keys NF_amb_cls);
        };
        if (count _rP > 0) then {
            private _uk = NF_amb_cls get "UK";
            NF_amb_cls set ["UK", [_uk, _rP] call _over];
            // своя фракция выбрана: нации коалиции в патрулях заменяются союзной фракцией (или не участвуют)
            NF_ambWestNations = ["UK"];
            if (count _rA > 0) then {
                NF_amb_cls set ["ALLY", [_uk, _rA] call _over];
                NF_ambWestNations pushBack "ALLY";
            };
        } else {
            if (count _rA > 0) then {
                NF_amb_cls set ["ALLY", [NF_amb_cls get "UK", _rA] call _over];
                NF_ambWestNations pushBack "ALLY";
            };
        };
        if (count (_rC getOrDefault ["men", []]) >= 3 && {!isNil "NF_civ_men"}) then { NF_civ_men = _rC get "men" };
    };
    // транспортные вертолёты для десанта: сначала вертолёты выбранной фракции
    if (!isNil "SX_air_classes") then {
        { _x params ["_role", "_ro"]; private _hl = _ro getOrDefault ["heli", []]; if (_hl isNotEqualTo []) then { SX_air_classes set [_role, _hl + (SX_air_classes getOrDefault [_role, []])] } } forEach [["WEST", _rP], ["EAST", _rE]];
    };
};

// Сервер: кто выбирает. В одиночной игре — игрок; в сетевой — админ, иначе первый подключившийся; ушёл — следующий.
if (isServer) then {
    // откат после поражения (sx\pmc.sqf): стартовый выбор берётся из записи, саму запись загрузит pmc.sqf (SX_rollbackSlot)
    if (isNil "SX_setupDone") then {
        private _slot = profileNamespace getVariable ["SX_rollback", -1];
        if (_slot isEqualType 0 && {_slot >= 0}) then {
            profileNamespace setVariable ["SX_rollback", nil];
            saveProfileNamespace;
            private _raw = profileNamespace getVariable [format ["SX_Front_v1_slot_%1", _slot], []];
            private _row = if (_raw isEqualType []) then { (_raw select { _x isEqualType [] && {count _x == 9} }) param [0, []] } else { [] };
            private _body = _row param [8, []];
            if (_body isEqualType "") then { _body = parseSimpleArray _body };
            private _set = if (_body isEqualType []) then { ((_body select { _x isEqualType [] && {count _x == 2} && {(_x select 0) isEqualTo "setup"} }) param [0, ["", []]]) select 1 } else { [] };
            if (_set isEqualType [] && {_set isNotEqualTo []}) then {
                SX_rollbackSlot = _slot;
                [_set] call SX_fnc_setupCommit;
                diag_log text format ["SX|SETUP|откат к записи %1: выбор сторон взят из неё", _slot];
            } else { diag_log text format ["SX|SETUP|откат к записи %1 невозможен: в ней нет стартового выбора", _slot] };
        };
    };
    if (isNil "SX_setupDone") then {
        if ((["SX_setup", 1] call SX_fnc_param) == 0) then {
            [missionNamespace getVariable ["AW_setupDefault", [["sideW", 1], ["sideE", 0]]]] call SX_fnc_setupCommit;
        } else {
            [] spawn {
                while { !(missionNamespace getVariable ["SX_setupDone", false]) } do {
                    private _cur = missionNamespace getVariable ["SX_setupHost", objNull];
                    private _cands = (allPlayers - entities "HeadlessClient_F") select { !isNull _x };
                    if (!isMultiplayer && {hasInterface} && {!isNull player}) then { _cands = [player] };
                    if (isNull _cur || {!(_cur in _cands)}) then {
                        private _adm = _cands select { (admin owner _x) > 0 };
                        private _new = if (_adm isNotEqualTo []) then { _adm select 0 } else { _cands param [0, objNull] };
                        if (_new isNotEqualTo _cur) then {
                            SX_setupHost = _new;
                            publicVariable "SX_setupHost";
                            diag_log text format ["SX|SETUP|выбирает %1", if (isNull _new) then { "никто (ждём игрока)" } else { name _new }];
                        };
                    };
                    sleep 1;
                };
            };
        };
    };
};

// ---------------- клиент: окно выбора ----------------
if (hasInterface) then {
    // [номер стороны] → [[название, класс, значок], …] фракций, у которых есть бойцы (кэш на всю игру)
    SX_fnc_setupFactions = {
        params ["_sid"];
        if (isNil "SX_setupFacMen") then {
            SX_setupFacMen = createHashMap;
            {
                private _f = getText (_x >> "faction");
                SX_setupFacMen set [_f, (SX_setupFacMen getOrDefault [_f, 0]) + 1];
            } forEach ("getNumber (_x >> 'scope') == 2 && {getText (_x >> 'simulation') == 'soldier'}" configClasses (configFile >> "CfgVehicles"));
        };
        private _out = [];
        {
            private _c = configName _x;
            if (getNumber (_x >> "side") == _sid && {(SX_setupFacMen getOrDefault [_c, 0]) > 0}) then {
                _out pushBack [getText (_x >> "displayName"), _c, getText (_x >> "flag")];
            };
        } forEach ("true" configClasses (configFile >> "CfgFactionClasses"));
        _out sort true;
        _out
    };

    // [ctrl, номер стороны] → заполнить список фракций; первая строка — «как в миссии»
    SX_fnc_setupFillFactions = {
        params ["_ctrl", "_sid"];
        lbClear _ctrl;
        private _i = _ctrl lbAdd "Как в миссии (по умолчанию)";
        _ctrl lbSetData [_i, ""];
        {
            _x params ["_n", "_c", "_pic"];
            _i = _ctrl lbAdd format ["%1  [%2]", _n, _c];
            _ctrl lbSetData [_i, _c];
            if (_pic != "") then { _ctrl lbSetPicture [_i, _pic] };
        } forEach ([_sid] call SX_fnc_setupFactions);
        _ctrl lbSetCurSel 0;
    };

    SX_fnc_setupVal = { params ["_d", "_idc"]; private _c = _d displayCtrl _idc; _c lbValue (lbCurSel _c) };
    SX_fnc_setupData = { params ["_d", "_idc"]; private _c = _d displayCtrl _idc; _c lbData (lbCurSel _c) };

    // обновить третью силу и строку состояния
    SX_fnc_setupRefresh = {
        private _d = uiNamespace getVariable ["SX_setupDisplay", displayNull];
        if (isNull _d) exitWith {};
        private _w = [_d, 2111] call SX_fnc_setupVal;
        private _e = [_d, 2107] call SX_fnc_setupVal;
        private _g = ([0, 1, 2] - [_w, _e]) param [0, -1];
        (_d displayCtrl 2120) ctrlSetText (if (_w == _e) then { "— выберите разные стороны —" } else { _g call SX_fnc_setupSideName });
        private _b = missionNamespace getVariable ["SX_setupBasePick", []];
        private _or = ([_d, 2140] call SX_fnc_setupData) call SX_fnc_originRow;
        (_d displayCtrl 2130) ctrlSetText format [
            "Вы: %1, фракция %2. Противник: %3, фракция %4. База: %6.%5%7. %8%5%9",
            _w call SX_fnc_setupSideName, [[_d, 2103] call SX_fnc_setupData, "как в миссии"] select (([_d, 2103] call SX_fnc_setupData) == ""),
            _e call SX_fnc_setupSideName, [[_d, 2108] call SX_fnc_setupData, "как в миссии"] select (([_d, 2108] call SX_fnc_setupData) == ""),
            endl, if (_b isEqualTo []) then { "аэродром Перта (по умолчанию)" } else { format ["выбрана на карте, %1", mapGridPosition _b] },
            _or select 1, (_or select 2) call SX_fnc_originModeText, _or select 5
        ];
        (_d displayCtrl 2222) ctrlEnable (_w != _e);
    };

    SX_fnc_setupOpen = {
        disableSerialization;
        if (!isNull (uiNamespace getVariable ["SX_setupDisplay", displayNull])) exitWith {};
        if !(createDialog "SX_SETUP_DIALOG") exitWith { diag_log text "SX|SETUP|окно не открылось" };
        private _d = findDisplay 8841;
        _d displayAddEventHandler ["KeyDown", { (_this select 1) == 1 }];   // Esc не закрывает окно
        (_d displayCtrl 122) ctrlShow false;
        private _fill = {
            params ["_idc", "_rows", "_sel"];
            private _c = _d displayCtrl _idc;
            lbClear _c;
            { _x params ["_t", "_v", ["_data", ""]]; private _i = _c lbAdd _t; _c lbSetValue [_i, _v]; _c lbSetData [_i, _data] } forEach _rows;
            _c lbSetCurSel _sel;
        };
        [2100, [["Как в лобби", -1], ["00:00 полночь", 0], ["04:00 перед рассветом", 4], ["06:00 рассвет", 6], ["08:00 утро", 8],
            ["10:00", 10], ["12:00 полдень", 12], ["14:00", 14], ["16:00", 16], ["18:00 вечер", 18], ["20:00 закат", 20], ["22:00 ночь", 22]], 0] call _fill;
        [2101, [["Случайная", 0, ""], ["Ясно", 0, "clear"], ["Малооблачно", 0, "fair"], ["Облачно", 0, "cloudy"], ["Пасмурно", 0, "overcast"],
            ["Дождь", 0, "rain"], ["Гроза", 0, "storm"], ["Туман", 0, "fog"], ["Пыльная буря", 0, "dust"]], 0] call _fill;
        [2112, [["5 (наибольшее)", 5], ["4", 4], ["3", 3], ["2", 2], ["1", 1], ["Нет", 0]], 0] call _fill;
        [2140, SX_origins apply { [format ["%1 — %2", _x select 1, ["свободная игра", "сюжет ГУР МО", "сюжет рядом (ЧВК)"] select (["army", "gur", "pmc"] find (_x select 2))], 0, _x select 0] }, 0] call _fill;
        (_d displayCtrl 2140) ctrlAddEventHandler ["LBSelChanged", { [] call SX_fnc_setupRefresh }];
        (_d displayCtrl 2130) ctrlSetFontHeight (0.026 * safezoneH);
        [2102, [["Нет", 0], ["Мало (3 %)", 3], ["Стандарт (5 %)", 5], ["Много (25 %)", 25], ["Максимум (50 %)", 50]], 2] call _fill;
        private _sides = [[0 call SX_fnc_setupSideName, 0], [1 call SX_fnc_setupSideName, 1], [2 call SX_fnc_setupSideName, 2]];
        [2111, _sides, 1] call _fill;
        [2107, _sides, 0] call _fill;
        [_d displayCtrl 2103, 1] call SX_fnc_setupFillFactions;
        [_d displayCtrl 2113, 1] call SX_fnc_setupFillFactions;
        [_d displayCtrl 2108, 0] call SX_fnc_setupFillFactions;
        [_d displayCtrl 2110, 3] call SX_fnc_setupFillFactions;
        (_d displayCtrl 2111) ctrlAddEventHandler ["LBSelChanged", {
            params ["_c", "_i"];
            private _d = ctrlParent _c;
            private _s = _c lbValue _i;
            [_d displayCtrl 2103, _s] call SX_fnc_setupFillFactions;
            [_d displayCtrl 2113, _s] call SX_fnc_setupFillFactions;
            [] call SX_fnc_setupRefresh;
        }];
        (_d displayCtrl 2107) ctrlAddEventHandler ["LBSelChanged", {
            params ["_c", "_i"];
            [(ctrlParent _c) displayCtrl 2108, _c lbValue _i] call SX_fnc_setupFillFactions;
            [] call SX_fnc_setupRefresh;
        }];
        { (_d displayCtrl _x) ctrlAddEventHandler ["LBSelChanged", { [] call SX_fnc_setupRefresh }] } forEach [2103, 2108];
        // своя фракция → союзная по умолчанию та же
        (_d displayCtrl 2103) ctrlAddEventHandler ["LBSelChanged", {
            params ["_c", "_i"];
            private _a = (ctrlParent _c) displayCtrl 2113;
            private _f = _c lbData _i;
            for "_k" from 0 to (lbSize _a - 1) do { if ((_a lbData _k) == _f) exitWith { _a lbSetCurSel _k } };
        }];
        [] call SX_fnc_setupRefresh;
    };

    // кнопка «Место базы на карте»: щелчок по суше не дальше baseRange от исходной базы
    SX_fnc_setupChooseLocation = {
        disableSerialization;
        private _d = uiNamespace getVariable ["SX_setupDisplay", displayNull];
        if (isNull _d || {missionNamespace getVariable ["SX_setupPicking", false]}) exitWith {};
        SX_setupPicking = true;
        private _map = _d displayCtrl 122;
        _map ctrlShow true;
        ctrlSetFocus _map;
        private _def = (NF_mcfg get "base") get "WEST";
        _map ctrlMapAnimAdd [0, 0.25, _def];
        ctrlMapAnimCommit _map;
        (_d displayCtrl 2222) ctrlEnable false;
        hint format ["Щёлкните по суше не дальше %1 км от аэродрома Перта.", round ((SX_setup_cfg get "baseRange") / 1000)];
        SX_setupClick = [];
        private _eh = addMissionEventHandler ["MapSingleClick", { SX_setupClick = +(_this select 1); true }];
        private _done = false;
        while { !isNull _d && {!_done} } do {
            waitUntil { uiSleep 0.1; isNull _d || {count SX_setupClick >= 2} };
            if (!isNull _d) then {
                private _p = +SX_setupClick;
                SX_setupClick = [];
                if (surfaceIsWater _p || {(_p distance2D _def) > (SX_setup_cfg get "baseRange")}) then {
                    hint "Нужна суша рядом с аэродромом Перта. Выберите другую точку.";
                } else {
                    private _s = [_p, 0, 250, SX_setup_cfg get "baseClear", 0, 0.4, 0, [], [[], []]] call BIS_fnc_findSafePos;
                    if (count _s >= 2 && {(_s distance2D _p) <= 250} && {!surfaceIsWater _s}) then {
                        SX_setupBasePick = [_s select 0, _s select 1];
                        deleteMarkerLocal "SX_setupBase";
                        createMarkerLocal ["SX_setupBase", SX_setupBasePick];
                        "SX_setupBase" setMarkerTypeLocal "b_hq";
                        "SX_setupBase" setMarkerTextLocal "База";
                        _done = true;
                    } else {
                        hint "Рядом нет ровной свободной площадки. Выберите другую точку.";
                    };
                };
            };
        };
        removeMissionEventHandler ["MapSingleClick", _eh];
        SX_setupPicking = false;
        if (!isNull _d) then { _map ctrlShow false; hintSilent "" };
        [] call SX_fnc_setupRefresh;
    };

    // кнопка «Начать войну»
    SX_fnc_setupSubmit = {
        private _d = uiNamespace getVariable ["SX_setupDisplay", displayNull];
        if (isNull _d) exitWith {};
        private _w = [_d, 2111] call SX_fnc_setupVal;
        private _e = [_d, 2107] call SX_fnc_setupVal;
        if (_w == _e) exitWith { hint "Выберите разные стороны для своего отряда и противника." };
        private _out = [
            ["sideW", _w], ["sideE", _e],
            ["facP", [_d, 2103] call SX_fnc_setupData], ["facA", [_d, 2113] call SX_fnc_setupData],
            ["facE", [_d, 2108] call SX_fnc_setupData], ["facC", [_d, 2110] call SX_fnc_setupData],
            ["hour", [_d, 2100] call SX_fnc_setupVal], ["wx", [_d, 2101] call SX_fnc_setupData],
            ["respawns", [_d, 2112] call SX_fnc_setupVal], ["origin", [_d, 2140] call SX_fnc_setupData], ["occ", [_d, 2102] call SX_fnc_setupVal],
            ["base", missionNamespace getVariable ["SX_setupBasePick", []]]
        ];
        SX_setupSent = true;
        closeDialog 0;
        deleteMarkerLocal "SX_setupBase";
        titleText ["Готовим войну…", "BLACK FADED", 999];
        if (isServer) then { [_out] call SX_fnc_setupCommit } else { [_out] remoteExecCall ["SX_fnc_setupCommit", 2] };
    };

    // ожидание: ведущему — окно, остальным — сообщение
    [] spawn {
        waitUntil { uiSleep 0.2; !isNull player };
        while { !(missionNamespace getVariable ["SX_setupDone", false]) } do {
            private _host = missionNamespace getVariable ["SX_setupHost", objNull];
            if (_host isEqualTo player) then {
                if (isNull (uiNamespace getVariable ["SX_setupDisplay", displayNull]) && {!(missionNamespace getVariable ["SX_setupPicking", false])} && {!(missionNamespace getVariable ["SX_setupSent", false])}) then { [] call SX_fnc_setupOpen };
            } else {
                if (!isNull (uiNamespace getVariable ["SX_setupDisplay", displayNull])) then { closeDialog 0 };
                titleText [format ["Ждём, пока %1 выберет стороны и фракции…", if (isNull _host) then { "ведущий" } else { name _host }], "BLACK FADED", 2];
            };
            uiSleep 1;
        };
        titleText ["", "BLACK IN", 2];
        // предел возрождений и поражение считает сервер (sx\pmc.sqf): сверх предела — конец миссии и откат к записи
    };
};
