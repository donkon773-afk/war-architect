// «Южный крест · Фронт» — клиент: брифинг, метки союзников на карте, Зевс, строка состояния внизу экрана.
// Грузится и на сервере, и на клиенте (в одиночной игре это одна машина): серверная часть — под isServer,
// клиентская — под hasInterface. Повторная загрузка файла ничего не делает. Победу и поражение ведёт другой модуль.
if (!isNil "NF_clientLoaded") exitWith {};
NF_clientLoaded = true;

// ---------------------------------------------------------------- настройки
NF_client_cfg = createHashMapFromArray [
    ["tick",       5],       // с: шаг клиентского цикла (метки, строка состояния, проверка Зевса)
    ["serverTick", 10],      // с: шаг серверного цикла (расстояние до фронта для игроков)
    ["zeusEvery",  3],       // каждые столько серверных шагов проверяется доступ к аддонам Зевса
    ["zeusRetry",  20],      // с: если Зевс не назначился — просим ещё раз не чаще
    ["frontStep",  50],      // м: расстояние до фронта рассылается, только если изменилось больше чем на столько
    ["taskLen",    18],      // символов задачи группы в подписи метки
    ["hud",        true],    // показывать строку состояния
    ["markers",    true]     // показывать метки союзников
];

// ---------------------------------------------------------------- сервер
if (isServer) then {
    NF_zeusMods = createHashMap;   // UID игрока (или owner при отсутствии UID) → модуль

    NF_clientZeusLive = createHashMap; // номер → объект, для позднего подключения
    NF_clientZeusSerial = 0;
    NF_clientZeusCreated = [];
    NF_fnc_clientZeusTrack = {
        params ["_obj"];
        if (isNull _obj || {!alive _obj}) exitWith {};
        private _id = _obj getVariable ["NF_clientZeusId",-1];
        if ((NF_clientZeusLive getOrDefault [_id,objNull]) isEqualTo _obj) exitWith {};
        NF_clientZeusSerial = NF_clientZeusSerial + 1;
        _obj setVariable ["NF_clientZeusId",NF_clientZeusSerial];
        NF_clientZeusLive set [NF_clientZeusSerial,_obj];
        { (_y getVariable "NF_clientZeusQueue") pushBack _obj } forEach NF_zeusMods;
    };
    NF_fnc_clientZeusForget = {
        params ["_obj"];
        private _id = _obj getVariable ["NF_clientZeusId",-1];
        if ((NF_clientZeusLive getOrDefault [_id,objNull]) isEqualTo _obj) then {
            NF_clientZeusLive deleteAt _id;
        };
    };
    addMissionEventHandler ["EntityKilled",NF_fnc_clientZeusForget];
    addMissionEventHandler ["EntityDeleted",NF_fnc_clientZeusForget];
    private _createdEH = addMissionEventHandler ["EntityCreated",{ params ["_e"]; NF_clientZeusCreated pushBack _e }];
    [_createdEH,allUnits + vehicles] spawn {
        params ["_createdEH","_initial"];
        { isNil { [_x] call NF_fnc_clientZeusTrack } } forEach _initial;
        while {NF_winner == ""} do {
            sleep 5;
            private _new = [];
            isNil { _new = NF_clientZeusCreated; NF_clientZeusCreated = [] };
            if (_new isNotEqualTo []) then {
                // Списки движка фильтруют только накопившиеся события, включая нестандартные классы модов.
                { isNil { [_x] call NF_fnc_clientZeusTrack } } forEach ((_new arrayIntersect allUnits) + (_new arrayIntersect vehicles));
            };
        };
        removeMissionEventHandler ["EntityCreated",_createdEH];
        NF_clientZeusCreated = [];
    };

    [] spawn {
        while {NF_winner == ""} do {
            {
                private _z = _y;
                if (!isNull _z) then {
                    private _queue = _z getVariable "NF_clientZeusQueue";
                    private _tag = _z getVariable "NF_clientZeusTag";
                    private _batch = [];
                    for "_i" from 1 to (128 min count _queue) do {
                        private _obj = _queue deleteAt ((count _queue) - 1);
                        if (!isNull _obj && {alive _obj} && {(_obj getVariable [_tag,objNull]) isNotEqualTo _obj}) then {
                            _obj setVariable [_tag,_obj];
                            _batch pushBack _obj;
                            // Экипаж входит в тот же бюджет, включая виртуальных пилотов БПЛА.
                            if !(_obj isKindOf "Man") then { _queue append (crew _obj) };
                        };
                    };
                    if (_batch isNotEqualTo []) then { _z addCuratorEditableObjects [_batch,false] };
                };
            } forEach NF_zeusMods;
            sleep 1;
        };
    };

    NF_fnc_zeusRelease = {
        params ["_uid", "_owner"];
        {
            private _z = NF_zeusMods getOrDefault [_x,objNull];
            if (!isNull _z && {(_z getVariable ["NF_zeusOwnerId",-1]) == _owner}) then {
                NF_zeusMods deleteAt _x;
                private _pending = _z getVariable ["NF_zeusAssignment",scriptNull];
                if (!isNull _pending) then {terminate _pending};
                private _g = group _z;
                unassignCurator _z;
                deleteVehicle _z;
                if (!isNull _g && {units _g isEqualTo []}) then {deleteGroup _g};
            };
        } forEach [_uid,_owner];
    };
    addMissionEventHandler ["PlayerDisconnected", {
        params ["_id","_uid","_name","_jip","_owner"];
        [_uid,_owner] call NF_fnc_zeusRelease;
    }];

    // [юнит игрока] — выдать ему Зевса: один модуль куратора на игрока, все аддоны, без платы за действия
    NF_fnc_zeusGive = {
        params [["_unit", objNull, [objNull]]];
        if (!isServer || {isNull _unit} || {!isPlayer _unit}) exitWith {};
        private _owner = owner _unit;
        if (isRemoteExecuted && {remoteExecutedOwner != 2} && {remoteExecutedOwner != _owner}) exitWith {};
        if (NF_mcfg getOrDefault ["zeusOff",false]) exitWith {};
        private _key = getPlayerUID _unit;
        if (_key == "") then {_key = _owner};
        private _z = NF_zeusMods getOrDefault [_key, objNull];
        if (isNull _z && {_key isNotEqualTo _owner} && {_owner in NF_zeusMods}) then {
            _z = NF_zeusMods deleteAt _owner;
            NF_zeusMods set [_key,_z];
        };
        if (isNull _z) then {
            private _g = createGroup [sideLogic, true];
            _z = _g createUnit ["ModuleCurator_F", [0, 0, 0], [], 0, "NONE"];
            _z setVariable ["Addons", 3, true];
            _z setVariable ["BIS_fnc_initModules_disableAutoActivation", false, true];
            { _z setCuratorCoef [_x, 0] } forEach ["place", "edit", "delete", "destroy", "group", "synchronize"];
            _z addCuratorPoints 1;
            [_z] call NF_fnc_zeusConfigure;
            removeAllCuratorEditingAreas _z;
            _z allowCuratorLogicIgnoreAreas true;
            isNil {
                NF_clientZeusSerial = NF_clientZeusSerial + 1;
                _z setVariable ["NF_clientZeusTag",format ["NF_clientZeusSeen%1",NF_clientZeusSerial]];
                _z setVariable ["NF_clientZeusQueue",values NF_clientZeusLive];
                NF_zeusMods set [_key,_z];
            };
            ["ZEUS", format ["куратор создан для %1", name _unit]] call NF_fnc_log;
        };
        _z setVariable ["NF_zeusOwnerId",_owner];
        private _pending = _z getVariable ["NF_zeusAssignment",scriptNull];
        if (!isNull _pending && {!scriptDone _pending}) then {terminate _pending};
        if ((getAssignedCuratorUnit _z) isNotEqualTo _unit) then {
            // переназначение — с паузами: снять и назначить куратора в одном кадре движок не успевает
            _pending = [_z, _unit] spawn {
                params ["_z", "_unit"];
                if (!isNull (getAssignedCuratorUnit _z)) then { unassignCurator _z; sleep 0.5 };
                private _other = getAssignedCuratorLogic _unit;
                if (!isNull _other && {_other isNotEqualTo _z}) then { unassignCurator _other; sleep 0.5 };
                if (!isNull _unit && {!isNull _z} && {isPlayer _unit}) then { _unit assignCurator _z };
            };
            _z setVariable ["NF_zeusAssignment",_pending];
        };
    };

    [] spawn {
        waitUntil { time > 1 && {!isNil "NF_fnc_sideStr"} };
        private _c = NF_client_cfg;
        private _n = 0;
        while { NF_winner == "" } do {
            // расстояние до линии фронта каждому игроку — для строки состояния (front.sqf работает только на сервере)
            if (!isNil "NF_fnc_frontDist") then {
                private _players = (call NF_fnc_utilPlayers) select { alive _x };
                if (_players isEqualTo [] && {hasInterface} && {!isNull player}) then { _players = [player] };
                {
                    private _u = _x;
                    private _s = _u call NF_fnc_sideStr;
                    private _p = getPosATL _u;
                    // на своей земле меряем до ближайшей чужой клетки, на чужой — до ближайшей клетки не её хозяина
                    private _ask = _s;
                    if (!isNil "NF_fnc_ownerAt") then {
                        private _o = _p call NF_fnc_ownerAt;
                        if (!isNil "_o" && {_o isEqualType ""} && {_o != ""}) then { _ask = _o };
                    };
                    private _d = -1;
                    private _r = [_p, _ask] call NF_fnc_frontDist;
                    if (!isNil "_r" && {_r isEqualType 0}) then { _d = _r };
                    if (abs (_d - (_u getVariable ["NF_frontDist", -1e6])) > (_c get "frontStep")) then {
                        _u setVariable ["NF_frontDist", _d, true];
                    };
                } forEach _players;
            };
            // Проверка аддонов уже назначенных кураторов
            _n = _n + 1;
            if ((_n mod (_c get "zeusEvery")) == 0) then {
                {
                    private _z = _y;
                    if (!isNull _z) then {
                        [_z] call NF_fnc_zeusUnlockAddons;
                    };
                } forEach NF_zeusMods;
            };
            sleep (_c get "serverTick");
        };
    };
};

// ---------------------------------------------------------------- клиент
if (hasInterface) then {

    // метры → «11,4» (километры с одним знаком)
    NF_fnc_clientKm = {
        private _v = round (_this / 100);
        format ["%1,%2", floor (_v / 10), _v mod 10]
    };

    // состояние связи игрока: 2 — есть, 1 и 0 — нет (считает radio.sqf раз в 5 с; пока его нет — спрашиваем сами)
    NF_fnc_clientComm = {
        private _cs = missionNamespace getVariable ["NF_commState", -1];
        if (_cs < 0 && {!isNil "NF_fnc_commOk"} && {!isNull player}) then { _cs = [0, 2] select (player call NF_fnc_commOk) };
        _cs
    };

    // брифинг в дневнике (карта → «Южный крест · Фронт»); записи создаются снизу вверх: последняя окажется первой
    NF_fnc_clientBriefing = {
        if (isNull player || {player diarySubjectExists "nf"}) exitWith {};
        private _zeusOff = NF_mcfg getOrDefault ["zeusOff", false];
        // другая карта или сценарий конструктора: тексты без Перта и Австралии
        private _gen = !isNil "AW_scenarioTitle" || {toLower worldName != "australia"};
        private _region = getText (configFile >> "CfgWorlds" >> worldName >> "description");
        if (_region == "") then { _region = worldName };
        private _sn = missionNamespace getVariable ["AW_sideNames", createHashMapFromArray [["WEST", "Коалиция"], ["EAST", "Восточный блок"], ["GUER", "Третья сила"]]];
        private _title = missionNamespace getVariable ["AW_scenarioTitle", _region];
        private _townsOf = { private _s = _this; ((NF_towns select { (_x select 2) == _s }) select [0, 6]) apply { _x select 0 } };
        player createDiarySubject ["nf", if (_gen) then { format ["%1 · Фронт", _title] } else { "Южный крест · Фронт" }]];

        player createDiaryRecord ["nf", ["Управление", format [
"<font color='#9fd0ff'>Колёсико мыши → «Рация»</font> — окно рации. То же с клавиатуры: Ctrl+R (меняется в «Настройки → Управление → Настроить аддоны»).<br/>
<font color='#9fd0ff'>Разговор с людьми</font> — «Поговорить», вкладка «Разговор вне рации» или сообщение в канале «Прямой» с началом «нпс:». Бойцам своей группы проще: пишите в канал «Группа» — это и разговор, и приказы (за мной, стой, ложись, укрыться, в машину, огонь, не стрелять, по цели, подави, дым, скрытно, к бою, колонной, цепью, клином, бегом, присесть, фонари, лазер, ПНВ, за руль, в башню, поехали, смотри на север, чини, медик, доклад, боезапас, тишина в эфире). Слышно до 25 м. Имя или специальность в реплике выбирает собеседника, «Бойцы, …» — вся группа рядом.<br/>
<font color='#9fd0ff'>Сохранение</font> — колёсико → «Контрольные точки».<br/>
<font color='#9fd0ff'>Карта (M)</font>: линия фронта и мёртвая зона, значки вышек связи, значки союзных отрядов (видны, только пока у вас есть связь).<br/>
<font color='#9fd0ff'>Строка внизу справа</font>: репутация, территория, расстояние до базы и до линии фронта, состояние связи.<br/>
<font color='#9fd0ff'>Зевс</font> (клавиша Y): %1.",
            ["доступен с первой минуты", "отключён в параметрах миссии"] select _zeusOff]]];

        player createDiaryRecord ["nf", ["Действия со штабом и флот", (if (_gen) then { format ["Вы начинаете у главной базы стороны «%1». ", _sn getOrDefault ["WEST", "Коалиция"]] } else { "Вы начинаете у главной базы коалиции (аэродром Перта). " }) +
"Задания можно взять на базе либо через командное меню при наличии связи со штабом.<br/><br/>
У базы связь есть всегда: штабу и генералам можно писать напрямую — докладывать обстановку, запрашивать вертолётный десант, огневую поддержку флота и артиллерии, уточнять положение войск.<br/><br/>
" + (if (_gen) then { "Если у сторон есть военно-морские базы, их флот поддерживает береговые части огнём и морским десантом." } else { "У коалиции (ВМБ Кейп-Перон) и у Восточного блока (ВМБ Порт-Линкольн) действует боевой флот, который поддерживает береговые части огнём и морским десантом." }) + "<br/><br/>
Исход войны: побеждает сторона, которая возьмёт главную базу противника или оставит ему меньше десятой части суши."]];

        player createDiaryRecord ["nf", ["Разговоры с людьми",
"К человеку рядом — местному жителю, ведущему радиостанции или союзному бойцу — можно обратиться: посмотрите на него с расстояния до 25 м и выберите в колёсике мыши «Поговорить».<br/><br/>
Собеседник отвечает сам, своими словами, и помнит, о чём вы говорили лично и в эфире. У жителей стоит спрашивать про округу: где блокпосты, где видели патруль, свободна ли дорога. Не все они на вашей стороне, и не всё, что вам скажут, правда.<br/><br/>
Союзные бойцы расскажут, что происходит на их участке."]];

        player createDiaryRecord ["nf", ["Командное меню",
"Колёсико мыши → «Командное меню» или Ctrl+M. Сверху всегда видны очки стороны: лимиты по классам и боекомплект. Это общие очки с генералами.<br/><br/>
<font color='#9fd0ff'>Покупки.</font> Бойцы, отряды, техника, авиация, ПВО и ПРО. Получатель: своя группа, отдельный отряд под вашим командованием или генерал. Выдаётся у базы, своего склада БК или развёрнутой КШМ.<br/>
<font color='#9fd0ff'>КШМ.</font> Купите, доведите до места, выйдите и выберите «Развернуть КШМ»: точка возрождения, снабжения и узел связи.<br/>
<font color='#9fd0ff'>Логистика.</font> Рейсы снабжения, автозаказ, грузовики с боекомплектом. Склад ставится щелчком по карте.<br/>
<font color='#9fd0ff'>Мои отряды.</font> Приказы купленным отрядам: нужна связь или расстояние до 600 м."]];

        player createDiaryRecord ["nf", ["Рация и радиосеть",
"<font color='#9fd0ff'>Частоты.</font> У каждой сети своя частота: у войск, полиции, спасателей, диспетчеров аэропортов" + (if (_gen) then { "" } else { " (Перт, Аделаида, Дарвин, Алис-Спрингс, Мельбурн, Сидней, Брисбен)" }) + ", морского канала, дальнобойщиков. Настраивайтесь из списка, вводите частоту вручную или ищите сканером. Чужие военные частоты вначале неизвестны.<br/><br/>
<font color='#9fd0ff'>Рация решает.</font> Носимая — 5 Вт, без КВ. Ранцевая радиста — 20 Вт и КВ; ею можно пользоваться в 12 м от радиста своей группы. Возимая — 50 Вт. " + (if (_gen) then { "На большой карте" } else { "На просторах Австралии" }) + " КВ и ретрансляторы особенно важны.<br/><br/>
<font color='#9fd0ff'>Рельеф и погода.</font> Хребты заслоняют сигнал, в лесу и доме он слабее, гроза шумит на КВ и УКВ. КВ и УКВ-1 огибают холмы лучше, ДМВ требует прямой видимости. Плохой приём — пропуски в словах.<br/><br/>
<font color='#9fd0ff'>Сеть.</font> Вышки, передвижные станции, КШМ и мачты связаны между собой. Станция без линии до базы — вне сети и связи со штабом не даёт. Вышки можно захватывать.<br/><br/>
<font color='#9fd0ff'>Карта покрытия.</font> Кнопка в окне рации переключает слои: своя связь, КВ, ДМВ, гражданское радио, слышимость противника, зона пеленга.<br/><br/>
<font color='#ff9a9a'>Пеленг.</font> Противник слышит ваши передачи и может прислать патруль. Аварийный канал 121,5 МГц свои слушают всегда."]];

        player createDiaryRecord ["nf", ["Задания и эфир",
"<font color='#9fd0ff'>Доска заданий</font> — «Командное меню» → «Задания». Боевые и тыловые поручения доступны в любое время.<br/>
<font color='#9fd0ff'>Авиационные</font> появляются, когда кто-то из группы за штурвалом, в кабине оператора или управляет БПЛА. Принимаются прямо с борта.<br/>
<font color='#9fd0ff'>Ночные</font> (с 20:00 до 6:00): засады, штурмы, рейды. Награда за них выше.<br/><br/>
<font color='#9fd0ff'>Эфир.</font> В гражданских и служебных каналах идут сводки новостей, переговоры служб и живые выступления. За каждым голосом стоит реальный ведущий или корреспондент на карте — его можно найти и поговорить лично. Всё, о чём передают в эфире, происходит на самом деле.<br/>
<font color='#9fd0ff'>Происшествия.</font> Аварии на трассах, крушения, пожары, перестрелки, конвои. При большом числе свидетелей они попадают в новости и сводки служб. Помощь людям на месте повышает репутацию.<br/>
<font color='#9fd0ff'>Репутация.</font> Видна внизу экрана. Растёт от выполненных заданий и помощи жителям, падает от угроз и гибели мирных людей."]];

        player createDiaryRecord ["nf", ["Обстановка", if (_gen) then {
            format ["%1. Карта: %2. Территория разделена линией фронта.<br/><br/><font color='#9fd0ff'>%3</font> на старте удерживает: %4.<br/><font color='#ff9a9a'>%5</font> на старте удерживает: %6.%7<br/><br/>Линия фронта подвижна: она смещается вслед за боями, а захват ключевого сектора сдвигает её вокруг него. Между сторонами лежит ничья полоса под огнём обеих армий.<br/><br/>Каждой стороной командуют генералы: пехота, бронетехника, авиация с ПВО, артиллерия с ракетами. Война идёт с первой минуты.",
                _title, _region, _sn getOrDefault ["WEST", "Коалиция"], ("WEST" call _townsOf) joinString ", ", _sn getOrDefault ["EAST", "Восточный блок"], ("EAST" call _townsOf) joinString ", ",
                if ((missionNamespace getVariable ["AW_sideCount", 2]) > 2) then { format ["<br/><font color='#9fe09f'>%1</font> на старте удерживает: %2.", _sn getOrDefault ["GUER", "Третья сила"], ("GUER" call _townsOf) joinString ", "] } else { "" }]
        } else {
"Австралия, апрель 2035 года. Континент разделён линией фронта.<br/><br/>
<font color='#9fd0ff'>Коалиция</font> удерживает запад побережья и подступы к пустыне: Перт, Кейп-Перон, Леонору, Хребет Стерлинг и западный Налларбор. Главная база — аэродром Перта, военно-морская база — Кейп-Перон.<br/>
<font color='#ff9a9a'>Восточный блок</font> занимает центр, юг и восток страны: Аделаиду, Порт-Линкольн, Кубер-Педи, Пайн-Гэп, Алис-Спрингс и Брокен-Хилл. Главная база — аэродром Аделаиды (в 18,3 км по суше через Налларбор от базы коалиции), флот базируется в Порт-Линкольне.<br/><br/>
В глубине материка действуют независимые вооружённые отряды — третья сила, вступающая в бой с обеими армиями.<br/><br/>
Линия фронта подвижна: она смещается вслед за боями, а захват ключевого сектора сдвигает её на пять километров вокруг него. Между сторонами лежит ничья полоса шириной два-три километра под огнём обеих армий.<br/><br/>
Каждой стороной командуют четыре генерала: пехота, бронетехника, авиация с ПВО, артиллерия с ракетами. Война идёт с первой минуты."
        }]];
    };

    // метки своей стороны на карте (локальные). Без связи видна только своя группа.
    NF_fnc_clientMarkers = {
        private _made = missionNamespace getVariable ["NF_allyMarkers", []];
        private _seen = [];
        if (!isNull player && {NF_client_cfg get "markers"}) then {
            private _link = (call NF_fnc_clientComm) == 2;
            private _mySide = side (group player);
            private _myGrp = group player;
            private _pref = switch (_mySide) do {
                case SX_sideE: { "o_" };
                case SX_sideG: { "n_" };
                default { "b_" };
            };
            private _color = switch (_mySide) do {
                case SX_sideE: { "ColorEAST" };
                case SX_sideG: { "ColorGUER" };
                default { "ColorWEST" };
            };
            private _taskLen = NF_client_cfg get "taskLen";
            {
                private _g = _x;
                private _mine = _g isEqualTo _myGrp;
                if (side _g == _mySide && {_link || {_mine}} && {((units _g) findIf { alive _x }) >= 0}) then {
                    private _n = _g getVariable ["NF_allyMk", ""];
                    if (_n == "") then {
                        NF_allyMkSeq = (missionNamespace getVariable ["NF_allyMkSeq", 0]) + 1;
                        _n = format ["nf_ally_%1", NF_allyMkSeq];
                        _g setVariable ["NF_allyMk", _n];
                    };
                    _seen pushBack _n;
                    private _l = leader _g;
                    private _v = vehicle _l;
                    if !(_n in _made) then {
                        createMarkerLocal [_n, getPosATL _v];
                        _made pushBack _n;
                        _n setMarkerShapeLocal "ICON";
                        _n setMarkerSizeLocal [0.7, 0.7];
                    };
                    _n setMarkerPosLocal (getPosATL _v);
                    // род войск: по категории ядра войны, иначе — по технике командира
                    private _kind = switch (_g getVariable ["A3W_cat", ""]) do {
                        case "artillery"; case "missile": { "art" };
                        case "air_defense": { "antiair" };
                        case "radar"; case "static": { "installation" };
                        case "uav": { "uav" };
                        case "hq": { "hq" };
                        default { "" };
                    };
                    if (_kind == "") then {
                        _kind = "inf";
                        if (_v != _l) then {
                            _kind = "motor_inf";
                            if (_v isKindOf "Wheeled_APC_F") then { _kind = "mech_inf" };
                            if (_v isKindOf "Tank") then { _kind = "armor" };
                            if (_v isKindOf "StaticWeapon") then { _kind = "art" };
                            if (_v isKindOf "Helicopter") then { _kind = "air" };
                            if (_v isKindOf "Plane") then { _kind = "plane" };
                            if (_v isKindOf "Ship") then { _kind = "naval" };
                        };
                    };
                    private _type = _pref + _kind;
                    if !(isClass (configFile >> "CfgMarkers" >> _type)) then { _type = _pref + "unknown" };
                    _n setMarkerTypeLocal _type;
                    _n setMarkerColorLocal (if (_mine) then { "ColorYellow" } else { _color });
                    // подпись: позывной группы из эфира и её задача; у прочих групп — имя группы
                    private _txt = "";
                    if (_mine) then {
                        _txt = "Моя группа";
                    } else {
                        private _num = _g getVariable ["A3W_id", -1];
                        private _gen = _g getVariable ["A3W_gen", ""];
                        if (_num >= 0 && {_gen isEqualType ""} && {_gen != ""}) then {
                            private _call = if (isNil "NF_fnc_radioGrpName") then { format ["G%1", _num] } else { [_gen, _num] call NF_fnc_radioGrpName };
                            private _task = toArray (_g getVariable ["A3W_task", ""]);
                            _txt = format ["%1 %2", _call, toString (_task select [0, _taskLen])];
                        } else {
                            _txt = toString ((toArray (groupId _g)) select [0, 24]);
                        };
                    };
                    _n setMarkerTextLocal _txt;
                };
            } forEach allGroups;
        };
        { if !(_x in _seen) then { deleteMarkerLocal _x } } forEach _made;
        NF_allyMarkers = _made arrayIntersect _seen;
    };

    // строка состояния внизу справа: «репутация 0 · территория 50 % · база 0,8 км · фронт 9,2 км · связь 100 %»
    NF_fnc_clientHud = {
        private _d = findDisplay 46;
        if (isNull _d || {isNull player}) exitWith {};
        private _ctrl = uiNamespace getVariable ["NF_hudCtrl", controlNull];
        if !(NF_client_cfg get "hud") exitWith { if (!isNull _ctrl) then { ctrlDelete _ctrl } };
        if (isNull _ctrl) then {
            _ctrl = _d ctrlCreate ["RscStructuredText", -1];
            _ctrl ctrlSetPosition [safezoneX + safezoneW * 0.34, safezoneY + safezoneH * 0.968, safezoneW * 0.655, safezoneH * 0.03];
            _ctrl ctrlSetBackgroundColor [0, 0, 0, 0];
            _ctrl ctrlCommit 0;
            uiNamespace setVariable ["NF_hudCtrl", _ctrl];
        };
        private _side = player call NF_fnc_sideStr;
        private _rep = missionNamespace getVariable ["NF_rep", 0];
        private _parts = [format ["репутация <t color='%3'>%1</t> (%2)", _rep, _rep call NF_fnc_repName, ["#9fe09f", "#ff9a8a"] select (_rep < 0)]];
        private _share = missionNamespace getVariable ["NF_frontShare", 0];
        if (_share isEqualType createHashMap) then {
            private _v = _share getOrDefault [_side, -1];
            if (_v isEqualType 0 && {_v >= 0}) then { _parts pushBack format ["территория %1 %2", round (_v * 100), "%"] };
        };
        _parts pushBack format ["база %1 км", (player distance2D (_side call NF_fnc_basePos)) call NF_fnc_clientKm];
        private _fd = player getVariable ["NF_frontDist", -1];
        if (_fd >= 0) then { _parts pushBack format ["фронт %1 км", _fd call NF_fnc_clientKm] };
        _parts pushBack (if ((call NF_fnc_clientComm) == 2) then { format ["связь <t color='#8fd18f'>%1 %2</t>", round (100 * (missionNamespace getVariable ["NF_netLinkQ", 0])), "%"] } else { "связь <t color='#ff8a8a'>нет</t>" });
        private _line = _parts joinString " · ";
        if (_line != (_ctrl getVariable ["NF_hudText",""])) then {
            _ctrl setVariable ["NF_hudText",_line];
            _ctrl ctrlSetStructuredText parseText format ["<t align='right' size='0.8' color='#c8d2dc' shadow='1'>%1</t>",_line];
        };
    };

    [] spawn {
        waitUntil { !isNull player && {time > 1} };
        waitUntil { !isNil "NF_mcfg" && {!isNil "NF_fnc_sideStr"} && {!isNil "NF_fnc_basePos"} };
        [] call NF_fnc_clientBriefing;
        hintSilent parseText "<t size='1.2' color='#9fd0ff'>Южный крест · Фронт</t><br/>Брифинг — на карте, раздел «Южный крест · Фронт».<br/>Рация — колёсико мыши или Ctrl+R.";
        [] spawn { sleep 20; hintSilent "" };

        addMissionEventHandler ["Map",{
            params ["_open"];
            if (_open) then {[] spawn NF_fnc_clientMarkers};
        }];
        private _c = NF_client_cfg;
        private _zeusAsked = -1e6;
        while {NF_winner == ""} do {
            // после переключения на другого бойца дневник у него пустой — повторяем брифинг
            [] call NF_fnc_clientBriefing;
            // Зевс доступен сразу (если не отключён в параметрах миссии); после смены бойца назначается заново
            private _zeusOk = !(NF_mcfg getOrDefault ["zeusOff", false]);
            if (_zeusOk && {alive player} && {isNull (getAssignedCuratorLogic player)} && {(time - _zeusAsked) > (_c get "zeusRetry")}) then {
                _zeusAsked = time;
                [player] remoteExec ["NF_fnc_zeusGive", 2];
            };
            if (visibleMap || {visibleGPS} || {!isNull findDisplay 312}) then {[] call NF_fnc_clientMarkers};
            [] call NF_fnc_clientHud;
            sleep (_c get "tick");
        };
    };
};
