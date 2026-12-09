/*
    A38_fnc_rpContext — what an NPC knows and may do in a conversation (MACS rpContext hook, server).

    Context for the role-play agent: the NPC's army, the place (nearest sector), the enemy it
    actually knows about, the state of the war. Permissions on top of the mod's defaults:
      - a soldier of an allied WEST unit joins a player of rank 1+ (squad leader) whose group
        has fewer than 12 men; the people the group evacuates do not count;
      - an enemy may surrender when badly hurt or alone (mod default), demoralised (formation
        morale under 25) or when the campaign agent announced defectors nearby (DEFECTORS).

    By radio (MACS rpRadio): the side's headquarters knows the stage, what NATO can give, the
    confirmed targets, the enemy its side has seen near the player, its plan and his trust. It has
    exactly eight commands (A38_fnc_macsRp): it marks that enemy on his map, passes his report and
    his support requests on. The mission decides and answers on a line of its own, so the words of
    the model promise nothing. The supreme command knows its last directive and the whole war and
    passes the player's report on to its next decision. An allied unit called by radio comes to
    support anyone; to an officer (rank 1+) it also moves, holds, attacks and defends.

    A person the group evacuates (A38_sofEvac) walks in the player's group but stays a civilian:
    a civilian's persona, and no commands at all.

    Budget (the transport drops requests over 7900 bytes): a command description up to 120
    characters, a situation line up to 150, a persona up to 200.

    Params: 0 player, 1 NPC (objNull for HQ / COMMAND), 2 relation, 3 default commands,
            4 "NPC" | "SQUAD" | "HQ" | "ALLY" | "COMMAND"
    Returns: [extra key/values for the request, commands(, mission commands [[key, description]])]
*/
#include "..\..\a38_macros.hpp"
params ["_player", "_npc", "_relation", "_allowed", "_target"];

// Radio desks: the side's headquarters and the supreme command
if (_target in ["HQ", "COMMAND"]) exitWith {
    private _clip = { params ["_line", "_max"]; forceUnicode 1; _line select [0, _max] };
    private _sideIdx = [west, east, independent] find (side group _player);
    private _ranked = A38_SECTORS apply { [(_x select S_POS) distance2D _player, _x] };
    _ranked sort true;
    (_ranked select 0) params ["_dist", "_sec"];
    private _owner = _sec select S_OWNER;
    private _place = format ["Ближайший к собеседнику район — %1, примерно %2 км. %3", _sec select S_NAME, round (_dist / 100) / 10,
        if (_owner in [0, 1, 2]) then { ["Район держит НАТО", "Район держит ОСПД", "Район держит ОРА"] select _owner } else { "Контроль над районом спорный" }];
    private _origin = _player getVariable ["A38_sofOrigin", A38_ORIGIN];
    private _gur = _origin == "UA";
    private _c = (A38_STORY select ST_CHAINS) select { (_x select 0) == "COALITION" };
    private _phase = if (count _c > 0) then { (_c select 0) select 1 } else { 0 };
    private _front = ["Держим Перт и подступы, основные силы ещё в пути.", "Часть сил НАТО высадилась, штаб готовит наступление тем, что есть."] select (_phase == 2);
    private _order = A38_MACS_ORDERS getOrDefault [_sideIdx, []];
    private _situation = [];
    if (_target == "HQ") then {
        // situation, strictly in this order: stage and capabilities, confirmed targets, contacts, plan, directions, trust
        (missionNamespace getVariable ["A38_ACT_PUBLIC", []]) params [["_stage", 0], ["_title", ""], "", "", "", "", "", "", ["_engaged", false]];
        private _public = missionNamespace getVariable ["A38_SUPPORT_PUBLIC", []];
        private _stock = [["SQUAD", "отделения"], ["ARMOR", "броня"], ["ARTY", "артиллерия"], ["MLRS", "РСЗО"], ["CAS", "штурмовики"], ["INTERCEPT", "перехватчики"]] apply {
            _x params ["_key", "_label"];
            private _row = _public select { (_x select 0) == _key };
            format ["%1 %2", _label, if (count _row > 0) then { (_row select 0) select 1 } else { 0 }]
        };
        private _head = switch (true) do {
            case (_stage in [1, 2, 3, 4]): { format ["Этап %1 из 4, «%2».", _stage, _title] };
            case (_phase == 2): { "Фаза II." };
            case (_stage >= 5): { "Рубеж удержан, ждём высадку." };
            default { "Этап уточняется." };
        };
        _situation pushBack ([format ["%1 Запас НАТО: %2.", _head, _stock joinString ", "], 150] call _clip);

        private _kinds = createHashMapFromArray [["INF", "пехота"], ["ARM", "бронетехника"], ["AIR", "авиация"], ["AD", "ПВО"], ["ARTY", "артиллерия"], ["LOG", "снабжение"]];
        private _targets = (missionNamespace getVariable ["A38_SUPPORT_TARGETS", []]) apply { [(_x select 2) distance2D _player, _x select 1] };
        _targets sort true;
        _situation pushBack (if (_targets isEqualTo []) then { "Подтверждённых целей у штаба нет." } else {
            format ["Подтверждённых целей: %1. Ближайшая: %2, %3 км от собеседника.", count _targets, _kinds getOrDefault [(_targets select 0) select 1, "цель"], round (((_targets select 0) select 0) / 100) / 10]
        });

        private _seen = ([_player, 3000] call A38_fnc_knownEnemies) select [0, 2];
        _situation pushBack (if (_seen isEqualTo []) then { "Подтверждённых контактов у собеседника нет. Это не значит, что район безопасен." } else {
            [format ["Контакты: %1.", (_seen apply { format ["%1, около %2 м %3", _x select 0, (round ((_x select 2) / 50)) * 50, _x select 3] }) joinString "; "], 150] call _clip
        });

        private _plan = (missionNamespace getVariable ["JLC_strategies", createHashMap]) getOrDefault [["WEST", "EAST", "GUER"] select (_sideIdx max 0), []];
        _situation pushBack (["План штаба: " + (if (count _plan > 6) then { _plan select 6 } else { _front }), 150] call _clip);
        _situation pushBack ([if (count _order > 0 && {(_order select 3) != ""}) then { "Действующие указания: " + (_order select 3) } else { "Действующих указаний нет." }, 150] call _clip);

        private _uid = getPlayerUID _player;
        if (_uid == "") then { _uid = "_SP_PLAYER_"; };
        private _trustRow = ((A38_EXT getOrDefault ["SUPPORT", [[], []]]) param [1, []]) select { (_x select 0) == _uid };
        _situation pushBack format ["Доверие к собеседнику: %1 из 100. Ниже 20 штаб не даёт огонь по его слову.", if (count _trustRow > 0) then { round ((_trustRow select 0) select 1) } else { 50 }];

        // story, strictly in this order: the group, its standing, what HQ can and cannot do, no promises
        private _squad = (units group _player) select { alive _x };
        private _men = _squad select { !(_x getVariable ["A38_sofEvac", false]) };
        private _story = [
            format ["На связи сержант, %1, позывной «%2». В строю %3, раненых %4, гражданских при группе %5.", ([_origin] call A38_fnc_sofOrigin) select 1, ["Группа", "Оберег"] select _gur,
                count _men, { damage _x > 0.25 } count _men, count _squad - count _men],
            switch (true) do {
                case (_gur && {_stage in [1, 2]} && {!_engaged}): { "ГУР МО, союзом с НАТО не связаны. Киев не отвечает, ГУР действует само. Группа первой не стреляет. Штаб не даёт ей артиллерию, РСЗО и штурмовики, пока её не втянули в бой." };
                case (_gur): { "ГУР МО, союзом с НАТО не связаны, но уже в бою. Киев не отвечает, решения группа принимает сама. Приказывать ей штаб не может, только просить." };
                default { "Группа работает на штаб сил НАТО. Внешнюю связь режут глушилки, поэтому всё решается здесь." };
            },
            if (_phase == 2) then {
                "Дошла малая часть сил. В НАТО спорят о вводе сил, европейские правительства держат боеспособные части дома из-за угрозы РФ, срок следующей волны не подтверждён. Сверх запаса штаб не даст."
            } else {
                "Штаб принимает донесения, ставит отметки и разбирает запросы поддержки. Он не даёт сверх запаса и не бьёт по жилым кварталам без подтверждённой цели."
            },
            "Не обещай огонь, технику, авиацию и сроки. Подтверди, что принял, одной короткой фразой. Вопросов не задавай и ничего не уточняй. Решение штаба придёт отдельной строкой."
        ];
        private _custom = [
            ["HQ_MARK", "Передать подтверждённые отметки противника на карту собеседника."],
            ["HQ_REPORT", "Принять донесение о противнике. Выбирай при любом докладе о противнике, даже без просьбы. Тип врага и куда он идёт не требуй: до 1 км хватит стороны света, дальше нужны координаты 011 122."],
            ["HQ_SQUAD", "Передать на решение штаба запрос отделения на машине к точке."],
            ["HQ_ARMOR", "Передать на решение штаба запрос бронетехники с экипажем к точке."],
            ["HQ_ARTY", "Передать на решение штаба запрос удара артиллерии по точке."],
            ["HQ_MLRS", "Передать на решение штаба запрос удара РСЗО по точке."],
            ["HQ_CAS", "Передать на решение штаба запрос штурмовика в сектор."],
            ["HQ_INTERCEPT", "Передать на решение штаба запрос перехватчика в сектор."]
        ];
        [["name", "Перт", "faction", "Штаб сил НАТО в Перте", "persona", "Капитан Грег Холт, дежурный штаба сил НАТО, позывной «Перт». Усталый профессионал: отвечает коротко, по делу, переспрашивает только недостающее.",
            "place", _place, "situation", _situation, "story", _story], _custom apply { _x select 0 }, _custom]
    } else {
        private _story = [["На связи сержант ССО", "На связи сержант ГУР МО"] select _gur];
        if (_sideIdx == SIDE_W && {count _c > 0}) then { _situation pushBack _front; };
        if (count _order > 0) then {
            if ((_order select 2) != "") then { _situation pushBack (["Указания: " + (_order select 2), 150] call _clip); };
        } else { _situation pushBack "Директив верховного командования пока не было"; };
        { if ((_x find "WEST:") == 0 || {(_x find "War:") == 0}) then { _situation pushBack ([_x, 150] call _clip); }; } forEach (missionNamespace getVariable ["JLC_overlordBriefing", []]);
        if (count A38_MACS_REQUESTS > 0) then { _story pushBack format ["Донесений с передовой уже ждут рассмотрения: %1", count A38_MACS_REQUESTS]; };
        private _custom = [["CMD_FORWARD", "Передать донесение оперативному дежурному. Это только передача сведений, без решения или обещания помощи."]];
        [["name", "Верховное командование", "faction", "Верховное командование НАТО", "persona", "офицер оперативного управления: сухо, по делу, ничего не обещает сверх директивы",
            "place", _place, "situation", _situation, "story", _story], ["CMD_FORWARD"], _custom]
    };
};

private _factions = createHashMapFromArray [
    ["AUS", "Силы обороны Австралии"],
    ["US", "Армия США, НАТО"], ["USMC", "Морская пехота США, НАТО"],
    ["UK", "Британская армия, НАТО"], ["CA", "Вооружённые силы Канады, НАТО"], ["FR", "Армия Франции, НАТО"],
    ["DE", "Бундесвер, НАТО"], ["UA", "ГУР МО и инструкторы ВСУ, союзом с НАТО не связаны"],
    ["PLA", "НОАК, ОСПД"], ["RU", "Российский контингент ОСПД"], ["IR", "Иранский контингент ОСПД"],
    ["TK", "Армия Такистана, ОСПД"], ["ARD", "Армия Ардистана, ОСПД"],
    ["SEP", "Вооружённые силы ОРА"], ["SEPMIL", "Ополченцы ОРА"]
];
private _gur = (_player getVariable ["A38_sofOrigin", A38_ORIGIN]) == "UA";
private _evac = _npc getVariable ["A38_sofEvac", false];
private _fid = _npc getVariable ["A38_fid", ""];
private _fi = if (_fid == "") then { -1 } else { A38_FORMATIONS findIf { (_x select F_ID) == _fid } };
private _form = if (_fi >= 0) then { A38_FORMATIONS select _fi } else { [] };
private _npcSide = side group _npc;
// The player's own soldiers carry no origin of their own: they are of his.
private _code = if (count _form > 0) then { _form select F_FACTION } else { ["", _npc getVariable ["A38_sofOrigin", [A38_ORIGIN, _player getVariable ["A38_sofOrigin", A38_ORIGIN]] select (group _npc == group _player)]] select (_npcSide == west) };
private _faction = if (_npcSide == civilian) then { "Мирный житель" } else { _factions getOrDefault [_code, _code] };
private _morale = if (count _form > 0) then { _form select F_MORALE } else { 60 };

// Place: the nearest sector
private _ranked = A38_SECTORS apply { [(_x select S_POS) distance2D _npc, _x] };
_ranked sort true;
(_ranked select 0) params ["_dist", "_sec"];
private _owner = _sec select S_OWNER;
private _place = if (_dist < (_sec select S_RADIUS) + 2500) then {
    private _control = if (_owner in [0, 1, 2]) then {
        ["Район держит НАТО.", "Район держит ОСПД.", "Район держит ОРА."] select _owner
    } else { "Контроль над районом спорный." };
    format ["Район %1. %2", _sec select S_NAME, _control]
} else {
    format ["Безлюдная местность, ближайший район — %1, %2 км", _sec select S_NAME, round (_dist / 100) / 10]
};

// Situation: only what the NPC knows
private _situation = [];
private _compass = ["к северу", "к северо-востоку", "к востоку", "к юго-востоку", "к югу", "к юго-западу", "к западу", "к северо-западу"];
if (_npcSide != civilian && {!_evac}) then {
    private _seen = ((_npc targets [true, 1500]) select { alive _x }) apply { [_npc distance _x, _x] };
    _seen sort true;
    {
        _x params ["_d", "_t"];
        private _what = switch (true) do { case (_t isKindOf "Tank"): {"бронетехника"}; case (_t isKindOf "Air"): {"авиация"}; case (_t isKindOf "LandVehicle"): {"машина"}; default {"пехота"}; };
        _situation pushBack format ["Противник: %1, около %2 м %3", _what, (round (_d / 50)) * 50, _compass select ((round ((_npc getDir _t) / 45)) mod 8)];
    } forEach (_seen select [0, 3]);
    if (count _seen == 0) then { _situation pushBack "Боец сам противника сейчас не видит. О безопасности района сведений нет."; };
} else {
    _situation pushBack (["Здесь пока спокойно", "Ходят слухи о боях неподалёку", "Бои совсем рядом, люди боятся выходить из домов"] select (((floor ((_sec select S_THREAT) / 34)) max 0) min 2));
};
if (_relation in ["subordinate", "ally"] && {count _form > 0} && {(_form select F_DEST) != ""}) then {
    private _k = A38_SECTORS findIf { (_x select S_ID) == (_form select F_DEST) };
    if (_k >= 0) then { _situation pushBack ("Подразделение направляется в район " + ((A38_SECTORS select _k) select S_NAME)); };
};

// Story: the player's rank, defectors
private _rank = ([_player] call A38_fnc_playerRecord) select PL_RANK;
private _story = [];
private _sideIdx = [west, east, independent] find _npcSide;
private _now = diag_tickTime;
private _defect = _sideIdx >= 0 && {(A38_RP_STORY findIf {
    private _entry = _x;
    private _k = A38_SECTORS findIf { (_x select S_ID) == (_entry select 1) };
    (_entry select 0) == _sideIdx && {(_entry select 2) > _now} && {_k >= 0}
        && {(_npc distance2D ((A38_SECTORS select _k) select S_POS)) < ((A38_SECTORS select _k) select S_RADIUS) + 2000}
}) >= 0};
if (_defect) then { _story pushBack "Командование этой стороны здесь деморализовано: многие бойцы готовы сдаться, если им сохранят жизнь"; };
if (_gur && {_relation == "subordinate"} && {!_evac}) then {
    (missionNamespace getVariable ["A38_ACT_PUBLIC", []]) params [["_stage", 0], "", "", "", "", "", "", "", ["_engaged", false]];
    _story pushBack (if (_stage in [1, 2] && {!_engaged}) then {
        "Мы группа ГУР МО «Оберег», с 1 ноября на учениях под Пертом. Договор с Пертом не союз, Киев не отвечает, решаем сами. Первыми не стреляем."
    } else {
        "Мы группа ГУР МО «Оберег». Договор с Пертом не союз, но мы уже в бою. Киев не отвечает, решаем сами."
    });
};

// Permissions
switch (_relation) do {
    case "friendly": {
        if (_sideIdx == SIDE_W && {_rank >= 1} && {({!(_x getVariable ["A38_sofEvac", false])} count units group _player) < 12} && {!isPlayer (leader group _npc)}) then { _allowed pushBackUnique "JOIN"; };
    };
    case "enemy": {
        if (_defect || {_morale < 25}) then { _allowed pushBackUnique "SURRENDER"; };
    };
    case "ally": {
        _allowed = [["GROUP_COME"], ["GROUP_COME", "GROUP_MOVE_LOOK", "GROUP_HOLD", "GROUP_ATTACK_LOOK", "GROUP_DEFEND_LOOK"]] select (_rank >= 1);
        _story pushBack (["Это союзный отряд на связи по рации. Игроку он не подчиняется: в его звании можно только попросить поддержки", "Это союзный отряд на связи по рации. Игроку он не подчиняется напрямую, но разумный приказ офицера на связи выполнит"] select (_rank >= 1));
    };
};

private _persona = switch (_relation) do {
    case "civilian": {
        ([_player] call A38_fnc_sofWorldDisposition) params ["", "", "_trust"];
        switch (true) do {
            case (_trust >= 30): { "Местный житель, настроен доброжелательно. Говорит просто, делится только тем, что видел или слышал сам." };
            case (_trust <= -30): { "Местный житель, не доверяет военным НАТО. Отвечает настороженно, может уклониться от расспросов." };
            default { "Местный житель, осторожен с незнакомыми военными. Говорит бытовым языком и не всегда хочет обсуждать войну." };
        };
    };
    case "enemy": { ["боец, уверенный в своей стороне", "напуганный боец, который хочет выжить"] select (_morale < 40 || {_defect}) };
    default { ["Собранный солдат, в разговоре прямой. По рации отвечает коротко.", "Уставший после боёв солдат, говорит без показного энтузиазма."] select (_morale < 40) };
};
// Persistent role voices distinguish nine squad members without inventing combat facts.
private _role = _npc getVariable ["A38_sofRole", ""];
private _voices = createHashMapFromArray [
    ["Заместитель командира", "Спокойный заместитель. Сначала отвечает на вопрос, затем при необходимости отмечает одну практическую деталь."],
    ["Медик", "Сдержанный медик. Говорит по-человечески, замечает усталость и ранения; не ставит диагнозы по слухам."],
    ["Сапёр", "Терпеливый сапёр. Предпочитает точные короткие фразы, осторожен с неизвестными устройствами."],
    ["Марксман", "Немногословный марксман. Отделяет увиденное от догадки, без постоянных метафор и бравады."],
    ["Радист", "Общительный радист. Чёток в эфире, в разговоре допускает сухую шутку, не превращает каждый ответ в шутку."],
    ["Пулемётчик", "Прямой, терпеливый пулемётчик. В быту говорит просто; в бою отвечает несколькими словами."],
    ["Противотанковый стрелок", "Внимательный противотанковый стрелок. Не обещает поражения цели, которую ещё не видит."],
    ["Разведчик", "Осторожный разведчик. Задаёт конкретные вопросы, не приписывает себе знание всей карты."],
    ["Штурмовик", "Молодой штурмовик, старается говорить уверенно. Иногда задаёт бытовые вопросы, не спорит ради спора."]
];
if (_role in _voices) then {_persona = _voices get _role;};
if (_gur && {_role == "Заместитель командира"}) then {
    _persona = "Младший сержант Андрей Кравец, позывной «Кум», заместитель. Зовёт игрока «командир». Спокоен: сначала отвечает на вопрос, потом отмечает одну практическую деталь.";
};
// Stable everyday interests give conversation substance without inventing military intel.
private _personal = _npc getVariable ["A38_rpPersonal", ""];
if (_personal == "") then {
    private _seed = 0;
    {_seed = _seed + _x;} forEach toArray (name _npc + typeOf _npc);
    _personal = [
        "В свободное время любишь готовить; больше всего скучаешь по обычной домашней еде.",
        "Любишь чинить старую технику. Разговор о вещах, которые можно починить руками, тебя успокаивает.",
        "Следишь за футболом и любишь обсуждать матчи, но сейчас свежих результатов не знаешь.",
        "Любишь пешие прогулки и тишину. Хочешь когда-нибудь вернуться к спокойным путешествиям.",
        "Читаешь детективы. Тебе интереснее мотивы людей, чем эффектные погони.",
        "Любишь музыку и вспоминаешь, как слушал её по дороге домой. Не цитируй песни.",
        "Любишь собак; разговор о домашних животных помогает тебе отвлечься.",
        "Увлекаешься фотографией, любишь замечать мелочи и свет после дождя."
    ] select (_seed mod 8);
    _npc setVariable ["A38_rpPersonal", _personal];
};
_story pushBack _personal;
private _sceneId = _npc getVariable ["A38_sofOp", ""];
private _sceneOp = A38_OPS select {(_x select OP_ID) == _sceneId};
if (count _sceneOp > 0) then {
    private _op = _sceneOp select 0;
    private _code = (_op select OP_DATA) param [5, ""];
    if (_code == "WITNESS") then {
        _persona = "Мэтт Коул, связист гражданской эвакуации. Устал, говорит точно, боится за оставшихся людей. Видел замену журнала после удара, но не знает, кто отдал приказ.";
        _story pushBack "Ты согласен рассказать о замене журнала в безопасном месте. Не называй виновного: у тебя нет доказательств. Сержант сопровождает тебя к пункту вывоза.";
    };
    if (_code == "AFTERMATH") then {
        _persona = "Ноа Рид, муниципальный техник из Алис-Спрингса. Поддерживал ОРА, разочарован войной. Не скрывает недоверия к НАТО, отвечает спокойно, без политических речей.";
        _story pushBack "Ты сохранил журнал гражданских каналов. Согласился выйти с сержантом к месту передачи. Это не означает смены взглядов. Будущего решения комиссии ты ещё не знаешь.";
    };
    // The scene controller owns escort movement and objective completion.
    _allowed = _allowed - ["JOIN", "FOLLOW", "LEAVE"];
};
if (_evac) then {
    private _people = [
        ["Тарас Литвин", "Тарас Литвин, почётный консул Украины в Перте, гражданский. Собранный, уставший, хранит единственный полный список граждан и помнит каждого по имени."],
        ["Павел Гуменюк", "Павел Гуменюк, водитель консульства, гражданский. Немногословный, потерял консула и бережёт его список граждан."],
        ["Эдвард Грант", "Эдвард Грант из консульской службы, гражданский. Собранный, уставший, хранит единственный полный список граждан и помнит каждого по имени."],
        ["Рэй Коннор", "Рэй Коннор, водитель консульской службы, гражданский. Немногословный, потерял начальника и бережёт его список граждан."],
        ["Роман Ткач", "Роман Ткач, оператор аэросъёмки, гражданский. Говорит нервно и отрывисто. Ночью у Порт-Линкольна видел четыре орудия без знаков, расчёт говорил по-английски. Чьи, не знает, вины не называет."],
        ["Данило Бондар", "Данило Бондар, геодезист, гражданский, снимал геодезию причалов. Спокойный, точный в словах. Держит копию записей и боится, что копию легче оспорить, чем живого свидетеля."],
        ["Степан Олейник", "Степан Олейник, старый судовой механик, гражданский. Ворчит, шутит сухо, идёт с трудом и просит не нести его на руках."],
        ["Пол Дарби", "Пол Дарби, оператор аэросъёмки у подрядчика, гражданский. Нервный. Ночью у Порт-Линкольна видел четыре орудия без знаков, расчёт говорил по-английски. Чьи, не знает, вины не называет."],
        ["Льюис Гарнер", "Льюис Гарнер, геодезист у подрядчика, гражданский, снимал геодезию причалов. Спокойный, точный в словах. Держит копию записей и боится, что копию легче оспорить, чем свидетеля."],
        ["Билл Тодд", "Билл Тодд, старый механик у подрядчика, гражданский. Ворчит, шутит сухо, идёт с трудом и просит не нести его на руках."],
        ["Киран Уолш", "Киран Уолш, австралийский репортёр, гражданский. Измотан, злится, точен в датах. 5 ноября снял в Кубер-Педи казнь задержанных и хочет вывезти запись любой ценой."],
        ["Том Накано", "Том Накано, оператор, гражданский. Тихий, потрясён гибелью Уолша, не выпускает из рук карту памяти с видео из Кубер-Педи от 5 ноября."]
    ] select { (_x select 0) == (_npc getVariable ["A38_sofEvacName", name _npc]) };
    _persona = if (count _people > 0) then { (_people select 0) select 1 } else { "Гражданский, которого выводит группа. Устал, напуган, говорит просто и держится рядом с военными." };
    _faction = "Мирный житель";
    _story = ["Ты гражданское лицо под охраной группы. Оружия у тебя нет, приказов ты не выполняешь. Ты знаешь только то, что видели твои глаза, и кто бил по Порт-Линкольну, не знаешь."] + _story;
    _allowed = [];
};
if (_target == "SQUAD" && {!_evac}) exitWith {
    [["faction", _faction, "persona", _persona, "place", _place, "situation", _situation, "story", _story], _allowed + ["SQ_GOTO"],
     [["SQ_GOTO", "Выдвинуться в названный район или на координаты: за рулём, если человек в машине, иначе пешком. Для приказов вроде «езжай в Налларбор», «идите на 054 186»."]]]
};
[["faction", _faction, "persona", _persona, "place", _place, "situation", _situation, "story", _story], _allowed]
