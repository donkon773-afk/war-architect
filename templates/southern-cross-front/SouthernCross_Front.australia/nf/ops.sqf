// «Южный крест · Фронт» — боевые задания доски: обычные, ночные и авиационные. Дополняет missions.sqf (режимы "x_…").
// Грузится на сервере и клиентах (общий список видов; логика и спаун — только сервер).
// [запись доски] call NF_fnc_opStart → данные задания (пусто — начать нельзя); [запись] call NF_fnc_opTick → "" | "win" | "fail"
if (!isNil "NF_opsLoaded") exitWith {};
NF_opsLoaded = true;

// Взаимодействие с объектами заданий (вместо удалённой системы улик: сетевые addAction с исполнением логики на сервере)
NF_fnc_opExecAction = {
    params [["_obj", objNull], ["_caller", objNull], ["_args", []]];
    if (!hasInterface || {isNull _obj}) exitWith {};
    [_caller, _args param [0, ""], _args param [1, ""], _obj] remoteExecCall ["NF_fnc_opAct", 2];
};

NF_fnc_opBindClient = {
    params [["_obj", objNull], ["_acts", []]];
    if (!hasInterface || {isNull _obj}) exitWith {};
    private _old = _obj getVariable ["NF_opActIds", []];
    { _obj removeAction _x } forEach _old;
    private _ids = [];
    {
        _x params ["_key", "_cmd", "_title"];
        private _id = _obj addAction [
            format ["<t color='#ffd24a'>%1</t>", _title],
            { params ["_target", "_caller", "_actionId", "_arguments"]; [_target, _caller, _arguments] call NF_fnc_opExecAction },
            [_key, _cmd],
            6, true, true, "",
            "alive _target && {(_this distance _target) < 4.5}"
        ];
        _ids pushBack _id;
    } forEach _acts;
    _obj setVariable ["NF_opActIds", _ids];
};

NF_fnc_opUnbindClient = {
    params [["_obj", objNull]];
    if (!hasInterface || {isNull _obj}) exitWith {};
    private _old = _obj getVariable ["NF_opActIds", []];
    { _obj removeAction _x } forEach _old;
    _obj setVariable ["NF_opActIds", nil];
};

// ключ → [набор, вид, где, [сторона, роли или классы], резервныйФлаг]
// где: efront — земля противника у фронта, edeep — его тыл, wtown — свой прифронтовой посёлок, etown — посёлок противника, cmt — спорная полоса и пустоши, road — дорога противника, air — дальний район противника
NF_opDefs = createHashMapFromArray [
    ["x1", ["job", "assault", "efront", ["EAST", ["sl", "mg", "rifle", "at", "rifle", "gl", "medic"]], false]],
    ["x2", ["job", "ambush",  "road",   ["EAST", ["light", "truck", "apc"]], false]],
    ["x3", ["job", "destroy", "edeep",  ["EAST", ["aa"], ["sl", "rifle", "mg"]], false]],
    ["x4", ["job", "destroy", "edeep",  ["EAST", ["ammo", "ammo", "truck"], ["sl", "rifle", "rifle", "mg"]], false]],
    ["x5", ["job", "defend",  "wtown",  ["EAST", ["sl", "rifle", "mg", "rifle", "at"]], false]],
    ["x6", ["job", "rescue",  "etown",  ["EAST", ["sl", "rifle", "mg", "rifle"], 2, "west"], false]],
    ["x7", ["job", "recon",   "efront", ["EAST", ["sl", "rifle", "mg", "at", "rifle"]], false]],
    ["x8", ["job", "destroy", "efront", ["EAST", ["mortar", "mortar"], ["sl", "rifle", "mg"]], false]],
    ["g1", ["job", "assault", "cmt",    ["GUER", ["sl", "mg", "rifle", "rifle", "at", "marksman"]], false]],
    ["g2", ["job", "ambush",  "road",   ["GUER", ["van", "pickup"]], false]],
    ["g3", ["job", "destroy", "cmt",    ["GUER", ["van", "ammo"], ["sl", "rifle", "mg", "rifle"]], false]],
    ["g4", ["job", "collect", "etown",  ["EAST", ["sl", "rifle", "rifle"], 2, "Land_Suitcase_F"], false]],
    ["g5", ["job", "rescue",  "cmt",    ["GUER", ["sl", "rifle", "mg", "rifle"], 1, "civ"], false]],
    ["n1", ["night", "assault", "efront", ["EAST", ["sl", "mg", "rifle", "at", "rifle", "marksman", "gl", "medic"]], false]],
    ["n2", ["night", "ambush",  "road",   ["EAST", ["light", "truck", "ifv"]], false]],
    ["n3", ["night", "destroy", "edeep",  ["EAST", ["ifv", "truck"], ["sl", "rifle", "rifle"]], false]],
    ["n4", ["night", "rescue",  "etown",  ["EAST", ["sl", "rifle", "mg", "rifle"], 2, "west"], false]],
    ["n5", ["night", "recon",   "edeep",  ["EAST", ["sl", "rifle", "mg", "rifle", "at"]], false]],
    ["n6", ["night", "assault", "cmt",    ["GUER", ["sl", "mg", "rifle", "sapper", "rifle", "marksman"]], false]],
    ["v1", ["air", "cap",    "air",    ["heli"], false]],
    ["v2", ["air", "cas",    "efront", ["EAST", ["tank", "ifv", "apc"]], false]],
    ["v3", ["air", "destroy","edeep",  ["EAST", ["aa", "aa"], ["rifle", "rifle"]], false]],
    ["v4", ["air", "destroy","edeep",  ["EAST", ["ammo", "ammo", "truck", "truck"], ["rifle", "mg"]], false]],
    ["v5", ["air", "lift",   "wtown",  ["squad"], false]],
    ["v6", ["air", "lift",   "wtown",  ["wounded"], false]],
    ["v7", ["air", "recce",  "air",    [], false]],
    ["v8", ["air", "cap",    "air",    ["plane"], false]]
];

NF_jobTypes append [
    ["x1", "Опорный пункт", "Штурмом взять опорный пункт Восточного блока у линии фронта.", "x_assault", "man", 220],
    ["x2", "Засада на колонну", "Колонна снабжения пройдёт через отмеченный участок. Встретить и уничтожить, к концу маршрута не пропустить.", "x_ambush", "light", 240],
    ["x3", "Зенитка на позиции", "Уничтожить зенитную установку в тылу противника.", "x_destroy", "air", 260],
    ["x4", "Полевой склад", "Уничтожить полевой склад боеприпасов и грузовик.", "x_destroy", "a_ground", 240],
    ["x5", "Удержать посёлок", "Разведка ждёт налёт на прифронтовой посёлок. Прибыть, занять оборону и отбить три волны.", "x_defend", "man", 260],
    ["x6", "Свои в плену", "Двоих бойцов коалиции держат в посёлке противника. Освободить и вывести к штабу.", "x_rescue", "man", 280],
    ["x7", "Глаза на позиции", "Вскрыть позицию противника: наблюдать её 75 секунд с расстояния до 900 метров, не обязательно вступая в бой.", "x_recon", "arty", 180],
    ["x8", "Миномётная батарея", "Заставить замолчать два миномёта, которые бьют по нашим у фронта.", "x_destroy", "a_arty", 240],
    ["g1", "Лагерь налётчиков", "Выбить вооружённый отряд боевиков со стоянки в пустошах.", "x_assault", "light", 250],
    ["g2", "Контрабандный рейс", "Перехватить фургон и пикап налётчиков с оружием до конца маршрута.", "x_ambush", "eng", 260],
    ["g3", "Схрон в буше", "В пустошах стоит фургон боевиков с боеприпасами под охраной. Уничтожить.", "x_destroy", "eng", 220],
    ["g4", "Штабные сводки", "Связные спрятали два чемодана с журналами связи противника. Забрать в занятом посёлке.", "x_collect", "arty", 240],
    ["g5", "Захваченный врач", "Боевики удерживают гражданского врача на дальней стоянке. Освободить и доставить к штабу.", "x_rescue", "man", 280],
    ["n1", "Ночной штурм", "Взять опорный пункт под покровом темноты.", "x_assault", "man", 340],
    ["n2", "Ночная засада", "Противник гонит колонну по темноте. Встретить на дороге.", "x_ambush", "light", 360],
    ["n3", "Тихая диверсия", "Экипажи отдыхают. Уничтожить броню и грузовик на ночной стоянке.", "x_destroy", "heavy", 340],
    ["n4", "Вытащить до рассвета", "Пленных на рассвете перевезут в глубокий тыл. Освободить ночью и вывести к штабу.", "x_rescue", "man", 360],
    ["n5", "Ночная разведка", "Подойти к позиции в тылу и наблюдать 75 секунд.", "x_recon", "arty", 260],
    ["n6", "Ночной рейд в буше", "Ночной налёт на стоянку боевиков в спорной полосе.", "x_assault", "light", 340],
    ["v1", "Охота на вертолёт", "Ударный вертолёт противника работает у фронта. Сбить.", "x_cap", "air", 400],
    ["v2", "Поддержка с воздуха", "Бронегруппа идёт к нашим позициям. Уничтожить три машины.", "x_cas", "heavy", 420],
    ["v3", "Подавить ПВО", "Две зенитные установки закрывают небо. Уничтожить.", "x_destroy", "air", 420],
    ["v4", "Удар по складу", "Уничтожить склад и грузовики в глубине.", "x_destroy", "a_air", 380],
    ["v5", "Переброска отделения", "Забрать отделение с площадки и высадить у второй точки. Нужен вертолёт с местами.", "x_lift", "man", 320],
    ["v6", "Санитарный рейс", "Забрать раненых с площадки и доставить на базу. Нужен вертолёт с местами.", "x_lift", "man", 340],
    ["v7", "Воздушная разведка", "Пройти над тремя точками в тылу противника, не выше 1200 метров.", "x_recce", "eng", 300],
    ["v8", "Перехват", "Штурмовик противника заходит в наш район. Перехватить.", "x_cap", "air", 450]
];

// Полевые задания: [ключ, название, приказ, слот, район, пул, оплата, роли,
// объекты [класс/ключ машины, удаление, азимут], этапы [действие, индекс, секунды, подсказка], задержка подкрепления].
NF_opField = createHashMap;
{
    _x params ["_key","_title","_story","_slot","_zone","_pool","_pay","_roles","_assets","_steps",["_relief",0]];
    NF_opDefs set [_key,[_slot,"field",_zone,["EAST",_roles],false]];
    NF_opField set [_key,[_assets,_steps,_relief]];
    NF_jobTypes pushBack [_key,_title,_story,"x_field",_pool,_pay];
} forEach [
    ["roadhold","Дорога для своих","Займите участок трассы и удерживайте его три минуты подряд. Восточный блок пришлёт резерв.","job","road","man",260,
        ["gl","at","medic","rifle"],[],[["hold",-1,180,"Удерживайте дорогу в радиусе 55 м. Вытесните противника за этот рубеж."]],90],
    ["hunter","Два стрелка","У дороги замечена стрелковая пара. Найдите обоих и лишите их возможности вести огонь.","job","road","man",190,
        ["marksman","marksman"],[],[["clear",-1,0,"Проверьте обе позиции стрелков у дороги."]]],
    ["trophy","Трофейная БМП","На стоянке есть исправная БМП. Угоните её и остановите у штаба. Потеря машины сорвёт задание.","job","road","heavy",330,
        ["at","medic","rifle","gl"],[["ifv",0,0]],[["drive",0,0,"Займите место водителя БМП и доставьте её к офицеру штаба."]]],
    ["radarlog","Память радара","Скачайте журнал с ноутбука и уничтожьте машину РЛС. Журнал придётся читать на месте.","job","edeep","static",290,
        ["sl","marksman","gl","medic"],[["Land_Laptop_unfolded_F",5,50],["O_Radar_System_02_F",32,180]],
        [["read",0,40,"Оставайтесь в шести метрах от ноутбука 40 секунд."],["wreck",1,0,"Журнал получен. Уничтожьте РЛС."]]],
    ["fuelraid","Последняя цистерна","На складе две машины. Сожгите цистерну и вывезите грузовик снабжения к штабу.","job","edeep","eng",310,
        ["gl","mg","medic","at"],[["O_Truck_03_fuel_F",42,140],["truck",0,0]],
        [["wreck",0,0,"Уничтожьте цистерну. Берегите грузовик."],["drive",1,0,"Доставьте уцелевший грузовик в штаб."]]],
    ["maprunner","Карты курьера","Курьер с охраной остановился у дороги. Отбейте его сумку и доставьте карты в штаб.","job","road","arty",290,
        ["sl","gl","marksman"],[["Land_Suitcase_F",8,90]],[["clear",-1,0,"Обезвредьте курьера и охрану."],["take",0,0,"Забрать карты курьера"],["return",-1,0,"Вернитесь с картами к офицеру штаба."]]],
    ["fieldrelay","Эфир под огнём","Включите передатчик и защищайте его две минуты, пока связисты передают пакеты.","job","efront","static",260,
        ["rifle","marksman","medic"],[["Land_PortableLongRangeRadio_F",3,0]],[["take",0,0,"Включить передатчик"],["guard",0,120,"Держите передатчик целым. Оставайтесь в радиусе 55 м."]],75],
    ["roadtest","Проверка маршрута","Возьмите штабной внедорожник и проведите его через два контрольных пункта. На каждом остановитесь на десять секунд.","job","wtown","light",190,
        ["marksman","rifle"],[["C_Offroad_01_F",0,0],["Land_RoadCone_F",110,40],["Land_RoadCone_F",145,230]],
        [["checkpoint",1,10,"Остановите выданный внедорожник у первого конуса."],["checkpoint",2,10,"Теперь ко второму конусу. За рулём должен быть боец группы."]]],
    ["nightwire","Тихий провод","Ночью снимите показания с двух полевых терминалов. Первый боец должен остаться у своего терминала, пока второй читает соседний. Подойдёт и боец ИИ.","night","etown","eng",320,
        ["marksman","gl","medic"],[["Land_Laptop_unfolded_F",8,25],["Land_Laptop_unfolded_F",55,210]],
        [["read",0,5,"Найдите первый терминал и задержитесь у него на пять секунд."],["pair",1,25,"Оставьте бойца у первого терминала. Второй нужен у новой метки на 25 секунд (радиус 8 м)."]]],
    ["blackout","Погасить свет","Уничтожьте осветительную машину. В темноте заберите журнал ночного караула.","night","efront","light",300,
        ["mg","gl","marksman"],[["C_Offroad_01_F",12,20],["Land_Suitcase_F",75,190]],
        [["wreck",0,0,"Уничтожьте машину с включёнными фарами."],["take",1,0,"Забрать журнал караула"]]],
    ["airlink","Воздушное реле","Вертолёт или БПЛА должен держать связь над маяком 45 секунд подряд. Высота от 20 до 150 м.","air","efront","a_air",300,
        ["gl","mg","rifle"],[],[["hover",-1,45,"Держитесь в радиусе 100 м над меткой, скорость до 25 км/ч."]]],
    ["landing","Почта с передовой","Группа прикрывает посадку. Посадите вертолёт, заберите пакет у связиста и верните борт с группой на базу.","air","wtown","air",310,
        ["marksman","rifle","gl"],[["Land_Suitcase_F",0,0]],[["land",-1,10,"Посадите вертолёт группы в радиусе 120 м на десять секунд."],["take",0,0,"Забрать пакет связиста"],["flyhome",-1,0,"Посадите вертолёт с носителем пакета в радиусе 250 м от штаба."]]],
    ["relayrepair","Запасной блок","Найдите блок питания у разбитого поста. Отнесите его к радиостанции и задержитесь на полминуты для проверки.","job","wtown","eng",190,
        ["rifle","gl","medic"],[["Land_Suitcase_F",0,0],["Land_PortableLongRangeRadio_F",100,270]],
        [["take",0,0,"Взять запасной блок"],["read",1,30,"Подключите блок и дождитесь проверки в шести метрах от станции."]]],
    ["stores","Склад без потерь","Отбейте полевой склад. Сохраните оба ящика БК и проверьте пломбы на каждом.","job","etown","a_ground",250,
        ["sl","mg","at","medic","gl"],[["ammo",10,10],["ammo",32,200]],
        [["clear",-1,0,"Отбейте склад. Оба ящика должны уцелеть."],["take",0,0,"Проверить пломбу первого ящика"],["take",1,0,"Проверить пломбу второго ящика"]]]
];

NF_fnc_opSlot = {
    params ["_key", "_mode"];
    if (_mode == "operation") exitWith { "op" };
    (NF_opDefs getOrDefault [_key, ["job"]]) select 0
};

if (!isServer) exitWith {};

NF_opCls = createHashMapFromArray [
    ["aa",     ["CUP_O_2S6M_RU", "rhs_zsu234_aa", "O_APC_Tracked_02_AA_F"]],
    ["truck",  ["CUP_O_Ural_RU", "rhs_gaz66_msv", "O_Truck_02_transport_F"]],
    ["mortar", ["CUP_O_2b14_82mm_RU", "rhs_2b14_82mm_msv", "O_Mortar_01_F"]],
    ["ammo",   ["Box_East_AmmoVeh_F", "O_supplyCrate_F"]],
    ["van",    ["C_Van_01_box_F", "C_Offroad_01_F"]],
    ["pickup", ["CUP_I_Datsun_PK", "I_C_Offroad_02_LMG_F"]],
    ["heli",   ["CUP_O_Mi24_V_Dynamic_RU", "RHS_Mi24P_vvsc", "O_Heli_Attack_02_dynamicLoadout_F"]],
    ["plane",  ["CUP_O_Su25_Dyn_RU", "RHS_Su25SM_vvsc", "O_Plane_CAS_02_dynamicLoadout_F"]]
];
{ NF_opCls set [_x, [_y] call NF_fnc_firstClass] } forEach +NF_opCls;

NF_opTrash = [];                     // [[объекты], [группы], не раньше, позиция]
NF_opAirNext = 0; NF_opNightNext = 0; NF_opPilotT = -1e6;
NF_opState = createHashMap;          // состояние этапов и курьерских сумок по id задания
NF_opItems = createHashMap;          // ключ предмета → [объект, jipId]

// ---------------- вспомогательные серверные функции для группы, предметов и декораций ----------------

NF_fnc_opTeamPlayers = {
    (call NF_fnc_utilPlayers) select { alive _x && {side group _x == SX_sideW} }
};

NF_fnc_opTeamUnits = {
    private _pls = call NF_fnc_opTeamPlayers;
    if (_pls isEqualTo []) exitWith { [] };
    private _out = [];
    {
        {
            if (alive _x) then { _out pushBackUnique _x };
        } forEach units group _x;
    } forEach _pls;
    _out
};

NF_fnc_opTeamGroup = {
    private _pls = call NF_fnc_opTeamPlayers;
    if (_pls isNotEqualTo []) exitWith { group (_pls select 0) };
    grpNull
};

NF_fnc_opIsTeamUnit = {
    params [["_u", objNull]];
    if (isNull _u) exitWith { false };
    if (isPlayer _u && {side group _u == SX_sideW}) exitWith { true };
    (units group _u) findIf { isPlayer _x && {side group _x == SX_sideW} } >= 0
};

NF_fnc_opHQPos = {
    if (!isNil "NF_jobHQ" && {!isNull NF_jobHQ}) exitWith { getPosATL NF_jobHQ };
    "WEST" call SX_fnc_basePos
};

NF_fnc_opItemBind = {
    params ["_key", "_obj", "_acts"];
    if (isNull _obj || {_key == ""}) exitWith {};
    [_key] call NF_fnc_opItemGone;
    private _rows = _acts apply { [_key, _x select 0, _x select 1] };
    private _jip = format ["NF_opAct_%1_%2", netId _obj, _key];
    NF_opItems set [_key, [_obj, _jip]];
    [_obj, _rows] remoteExecCall ["NF_fnc_opBindClient", 0, _jip];
};

NF_fnc_opItemGone = {
    params ["_key"];
    private _rec = NF_opItems getOrDefault [_key, []];
    if (_rec isEqualTo []) exitWith {};
    _rec params ["_obj", "_jip"];
    NF_opItems deleteAt _key;
    if (_jip != "") then { remoteExec ["", _jip] };
    if (!isNull _obj) then { [_obj] remoteExecCall ["NF_fnc_opUnbindClient", 0] };
};

NF_fnc_opTell = {
    params ["_pl", "_txt"];
    if (isNull _pl) exitWith {};
    ["Штаб", _txt] remoteExecCall ["NF_fnc_clientNotify", _pl];
};

NF_fnc_opProp = {
    params ["_cls", "_center", "_dist", "_dir", ["_orient", -999]];
    if !(isClass (configFile >> "CfgVehicles" >> _cls)) exitWith { objNull };
    private _p = _center getPos [_dist, _dir];
    private _l = [[_p select 0, _p select 1, 0], 14, 2, 0.4] call SX_fnc_landPos;
    if (_l isNotEqualTo []) then { _p = _l } else { _p = [_p select 0, _p select 1, 0] };
    private _o = createVehicle [_cls, _p, [], 0, "CAN_COLLIDE"];
    private _az = if (_orient == -999) then { _dir } else { _orient };
    _o setDir _az;
    _o setVectorUp (surfaceNormal getPosATL _o);
    _o
};

NF_fnc_opCaptiveUnit = {
    params ["_cls", "_pos", "_side", "_title"];
    if (_cls == "" || {!(isClass (configFile >> "CfgVehicles" >> _cls))}) then {
        _cls = [["C_man_1", "B_Survivor_F", "B_Soldier_F"]] call NF_fnc_firstClass;
    };
    if (_cls == "") exitWith { objNull };
    private _l = [_pos, 25, 2, 0.35] call SX_fnc_landPos;
    if (_l isEqualTo []) then { _l = [_pos select 0, _pos select 1, 0] };
    private _g = createGroup [_side, true];
    private _u = [_g, [_cls, _l, [], 0, "NONE"]] call NF_fnc_utilCreateMan;
    if (isNull _u) exitWith { deleteGroup _g; objNull };
    [_u, "removeAllWeapons", []] call NF_fnc_netCall;
    [_u, "setCaptive", true] call NF_fnc_netCall;
    [_u, "disableAI", "PATH"] call NF_fnc_netCall;
    [_u, "allowFleeing", 0] call NF_fnc_netCall;
    [_u, "setUnitPos", "MIDDLE"] call NF_fnc_netCall;
    _u setVariable ["NF_opCaptiveTitle", _title, true];
    _u
};

NF_fnc_opWitnessCount = {
    params ["_pos", ["_r", 900]];
    private _n = 0;
    {
        if (alive _x && {(_x distance2D _pos) <= _r} && {side group _x == civilian || {isPlayer _x}}) then {
            _n = _n + 1;
        };
    } forEach (_pos nearEntities ["CAManBase", _r]);
    _n
};

NF_fnc_opNight = { dayTime >= 20 || {dayTime < 6} };

// воздушные машины, которыми сейчас управляет группа: своё кресло лётчика/оператора или БПЛА
NF_fnc_opCraft = {
    private _out = [];
    {
        private _v = objectParent _x;
        if (!isNull _v && {_v isKindOf "Air"} && {!(_v isKindOf "ParachuteBase")} && {_x in [driver _v, gunner _v, commander _v, currentPilot _v]}) then { _out pushBackUnique _v };
        private _uav = getConnectedUAV _x;
        if (!isNull _uav && {alive _uav} && {_uav isKindOf "Air"}) then { _out pushBackUnique _uav };
    } forEach (call NF_fnc_opTeamPlayers);
    _out
};

// [игрок, набор] → "" или почему нельзя принять
NF_fnc_opMay = {
    params ["_pl", "_slot"];
    switch (_slot) do {
        case "air": { ["Авиационное задание берут с борта: займите место лётчика, оператора или управляйте БПЛА.", ""] select ((call NF_fnc_opCraft) isNotEqualTo []) };
        case "night": { ["Ночное задание берут с 20:00 до 6:00.", ""] select (call NF_fnc_opNight) };
        default { "" };
    }
};

// ================= места (адаптировано под карту 40 км) =================
NF_fnc_opFrom = {
    private _pls = call NF_fnc_opTeamPlayers;
    if (_pls isEqualTo []) then { "WEST" call SX_fnc_basePos } else { getPosATL vehicle (_pls select 0) }
};

// [где, ближе, дальше] → сухая ровная точка или []
NF_fnc_opSpot = {
    params ["_zone", "_min", "_max"];
    private _c = call NF_fnc_opFrom;
    private _res = [];
    private _pl = call NF_fnc_opTeamPlayers;
    for "_i" from 1 to 90 do {
        private _p = if (_i <= 55 || {NF_towns isEqualTo []}) then {
            _c getPos [_min + random (_max - _min), random 360]
        } else {
            ((selectRandom NF_towns) select 1) getPos [500 + random 2600, random 360]
        };
        _p = [_p select 0, _p select 1, 0];
        if (surfaceIsWater _p || {(_p select 0) < 600} || {(_p select 1) < 600} || {(_p select 0) > worldSize - 600} || {(_p select 1) > worldSize - 600}) then { continue };
        if (((surfaceNormal _p) select 2) < 0.9 || {_pl findIf { _x distance2D _p < 1100 } >= 0}) then { continue };
        private _own = _p call NF_fnc_ownerAt;
        private _good = switch (_zone) do {
            case "efront": { _own == "EAST" && {[_p, "EAST"] call NF_fnc_frontDist < 5200} };
            case "edeep"; case "air": { _own == "EAST" && {[_p, "EAST"] call NF_fnc_frontDist > 3000} };
            case "cmt": {
                if (!isNil "NF_fnc_cellZone") then {
                    (_p call NF_fnc_cellZone) in ["front", "mid"]
                } else {
                    [_p, _own] call NF_fnc_frontDist < 4500
                }
            };
            default { false };
        };
        if (!_good || {NF_towns findIf { (_x select 1) distance2D _p < 420 } >= 0}) then { continue };
        private _q = [_p, 220, 8, 0.25] call SX_fnc_landPos;
        if (_q isEqualTo []) then { continue };
        _res = _q;
        break;
    };
    _res
};

NF_fnc_opTownSpot = {                // [сторона, у фронта] → [имя, точка] подходящий посёлок
    params ["_side", "_front"];
    private _c = call NF_fnc_opFrom;
    private _l = NF_towns select {
        private _p = _x select 1;
        (_p call NF_fnc_ownerAt) == _side && {_p distance2D _c > 1500} && {!_front || {[_p, _side] call NF_fnc_frontDist < 7500}}
    };
    if (_l isEqualTo [] && {_front}) then {
        _l = NF_towns select {
            private _p = _x select 1;
            (_p call NF_fnc_ownerAt) == _side && {_p distance2D _c > 1500} && {[_p, _side] call NF_fnc_frontDist < 12000}
        };
    };
    if (_l isEqualTo []) exitWith { [] };
    private _t = selectRandom _l;
    private _anchor = [(_t select 1) select 0, (_t select 1) select 1, 0];
    private _p = [_anchor, 280, 6, 0.3] call SX_fnc_landPos;
    if (_p isEqualTo []) exitWith { [] };
    [_t select 0, _p]
};

// вид задания → [место, точка, objNull] или []
NF_fnc_opTarget = {
    params ["_mode", "_key"];
    private _def = NF_opDefs getOrDefault [_key, []];
    if (_def isEqualTo [] || {(count allUnits) > (missionNamespace getVariable ["NF_perfAi", 170]) + 45}) exitWith { [] };
    _def params ["_slot", "_kind", "_zone"];
    if (_key in ["airlink","landing"] && {(call NF_fnc_opCraft) findIf {
        _x isKindOf "Helicopter" || {_key == "airlink" && {unitIsUAV _x}}
    } < 0}) exitWith { [] };
    if (_slot == "air" && {_kind == "lift"} && {(call NF_fnc_opCraft) findIf { _x isKindOf "Helicopter" && {_x emptyPositions "cargo" >= 4} } < 0}) exitWith { [] };
    if (_key == "v8" && {(call NF_fnc_opCraft) findIf { _x isKindOf "Plane" } < 0}) exitWith { [] };
    if (_zone in ["wtown", "etown"]) exitWith {
        private _t = [["WEST", "EAST"] select (_zone == "etown"), _zone == "wtown" && {_kind == "defend"}] call NF_fnc_opTownSpot;
        if (_t isEqualTo []) then { [] } else { [_t select 0, _t select 1, objNull] }
    };
    if (_zone == "road") exitWith {
        private _res = [];
        for "_i" from 1 to 10 do {
            private _p = ["edeep", 2400, 11500] call NF_fnc_opSpot;
            if (_p isEqualTo []) then { _p = ["efront", 2200, 10000] call NF_fnc_opSpot };
            if (_p isEqualTo []) exitWith {};
            private _road = (_p nearRoads 850) param [0, objNull];
            if (!isNull _road && {(getPosATL _road call NF_fnc_ownerAt) == "EAST"} && {_kind != "ambush" || {([getPosATL _road] call NF_fnc_opEnds) isNotEqualTo []}}) exitWith { _res = getPosATL _road };
        };
        if (_res isEqualTo []) then { [] } else { [[_res] call SX_fnc_placeText, [_res select 0, _res select 1, 0], objNull] }
    };
    private _range = if (_slot == "air") then { [5500, 19000] } else { [2400, 11500] };
    private _p = [_zone, _range select 0, _range select 1] call NF_fnc_opSpot;
    if (_p isEqualTo []) then { [] } else { [[_p] call SX_fnc_placeText, _p, objNull] }
};

// точка на дороге → [откуда, куда]: два населённых пункта или дорожные плечи по разные стороны
NF_fnc_opEnds = {
    params ["_m"];
    private _l = (NF_towns select { (_x select 1) distance2D _m > 1200 && {(_x select 1) distance2D _m < 10500} }) apply { [(_x select 1) distance2D _m, [(_x select 1) select 0, (_x select 1) select 1, 0]] };
    _l sort true;
    private _res = [];
    {
        private _a = _x select 1;
        private _i = _l findIf { private _d = abs ((_m getDir _a) - (_m getDir (_x select 1))); ((_d min (360 - _d)) > 95) };
        if (_i >= 0) exitWith { _res = [_a, (_l select _i) select 1] };
    } forEach _l;
    if (_res isNotEqualTo []) exitWith { _res };
    // В пустынях Австралии города далеко — запасной поиск плеч маршрута прямо по дорожной сети
    private _rds = _m nearRoads 2600;
    private _far = (_rds select { (_x distance2D _m) > 1300 }) apply { [_x distance2D _m, getPosATL _x] };
    _far sort false;
    {
        private _a = _x select 1;
        private _i = _far findIf { private _d = abs ((_m getDir _a) - (_m getDir (_x select 1))); ((_d min (360 - _d)) > 110) };
        if (_i >= 0) exitWith { _res = [[_a select 0, _a select 1, 0], [((_far select _i) select 1) select 0, ((_far select _i) select 1) select 1, 0]] };
    } forEach _far;
    _res
};

// ================= бойцы и техника =================
NF_fnc_opArmy = { params ["_p"]; private _a = [_p, "EAST"] call NF_fnc_ambArmy; if (_a in NF_amb_cls && {_a in ["RU", "IR", "CN"]}) then { _a } else { "RU" } };

NF_fnc_opFoes = {                    // [сторона, точка, роли] → группа
    params ["_side", "_p", "_roles"];
    private _k = [count _roles, 5] select (missionNamespace getVariable ["NF_perfLow", false]);
    private _r = _roles select [0, _k];
    private _g = if (_side == "GUER" && {!isNil "NF_fnc_cellGroup"}) then {
        [_r, _p] call NF_fnc_cellGroup
    } else {
        [_p, _side, [_p] call NF_fnc_opArmy, _r, "op"] call NF_fnc_ambMakeGroup
    };
    if (!isNull _g) then { _g setVariable ["NF_amb", nil, true]; _g setVariable ["NF_op", true, true] };
    _g
};

NF_fnc_opVeh = {                     // [вид, точка, сторона, группа или grpNull] → машина (с группой — с экипажем)
    params ["_what", "_p", "_side", ["_g", grpNull]];
    private _cls = NF_opCls getOrDefault [_what, ""];
    if (_cls == "") then { _cls = (NF_amb_cls get ([_p] call NF_fnc_opArmy)) getOrDefault [_what, ""] };
    if (_cls == "") exitWith { objNull };
    private _sp = [_p, 35, 6, 0.3] call SX_fnc_landPos;
    if (_sp isEqualTo []) then { _sp = _p };
    if (!isNull _g && {_side == "EAST"}) exitWith { [_cls, _sp, random 360, _g] call NF_fnc_ambMakeVeh };
    private _v = createVehicle [_cls, _sp, [], 4, "NONE"];
    [_v, "setVectorUp", (surfaceNormal getPosATL _v)] call NF_fnc_netCall;
    _v
};

// оборона точки: групповая тактика LAMBS выключена — она уводила бойцов на 200–300 м от метки
NF_fnc_opDefend = {
    params ["_g", "_p"];
    if (!isNull _g) then {
        _g setVariable ["lambs_danger_disableGroupAI", true, true];
        [[_g, _p], "taskDefend"] call NF_fnc_utilTaskCall;
        _g enableDynamicSimulation true;
    };
};

NF_fnc_opDown = { isNull _this || {!alive _this} || {(_this isKindOf "LandVehicle" || {_this isKindOf "Air"}) && {!canMove _this} && {(crew _this) findIf { alive _x } < 0}} };

// ================= начало =================
NF_fnc_opStart = {
    params ["_offer"];
    createHashMapFromArray [["id",_offer select 0],["key",_offer select 1],["pos",_offer select 4],["pending",true],["t0",time]]
};

NF_fnc_opDeploy = {
    params ["_offer"];
    _offer params ["_id", "_key", "_title", "_story", "_pos"];
    private _def = NF_opDefs getOrDefault [_key, []];
    if (_def isEqualTo []) exitWith { createHashMap };
    _def params ["_slot", "_kind", "_zone", "_args"];
    private _lpos = [_pos, 60, 6, 0.3] call SX_fnc_landPos;
    if (_lpos isNotEqualTo []) then { _pos = _lpos };
    private _d = createHashMapFromArray [
        ["id", _id], ["key", _key], ["title", _title], ["kind", _kind], ["pos", +_pos], ["mark", +_pos],
        ["t0", time], ["grps", []], ["units", []], ["vehs", []], ["objs", []], ["n", 0], ["side", _args param [0, ""]]
    ];
    private _ok = true;
    private _grps = _d get "grps"; private _units = _d get "units"; private _vehs = _d get "vehs"; private _objs = _d get "objs";
    switch (_kind) do {
        case "field": {
            (NF_opField get _key) params ["_assets","_steps","_relief"];
            private _gp = [_pos getPos [25,140], 35, 5, 0.35] call SX_fnc_landPos;
            if (_gp isEqualTo []) then { _gp = _pos getPos [25,140] };
            private _g = ["EAST", _gp, _args select 1] call NF_fnc_opFoes;
            if (isNull _g || {units _g isEqualTo []}) exitWith { _ok = false };
            _grps pushBack _g;
            _units append units _g;
            [_g,_pos] call NF_fnc_opDefend;
            if (_key == "hunter") then {
                {
                    private _hp = [_pos getPos [25 + 35 * _forEachIndex, 100 + 180 * _forEachIndex], 18, 3, 0.35] call SX_fnc_landPos;
                    if (_hp isEqualTo []) then { _hp = _pos getPos [25 + 35 * _forEachIndex, 100 + 180 * _forEachIndex] };
                    [_x, "setUnitPos", "DOWN"] call NF_fnc_netCall;
                    [_x, "doStop", []] call NF_fnc_netCall;
                    [_x, "setPosATL", _hp] call NF_fnc_netCall;
                } forEach units _g;
            };
            {
                _x params ["_class","_dist","_dir"];
                private _q = _pos getPos [_dist,_dir];
                private _p = [_q, 32, 4, 0.35] call SX_fnc_landPos;
                if (_p isEqualTo []) then { _p = [_q select 0, _q select 1, 0] };
                private _obj = if (_class in ["ifv","truck","ammo"]) then {
                    [_class,_p,"EAST"] call NF_fnc_opVeh
                } else {
                    if (isClass (configFile >> "CfgVehicles" >> _class)) then { createVehicle [_class,_p,[],0,"NONE"] } else { objNull }
                };
                if (isNull _obj) exitWith { _ok = false };
                _objs pushBack _obj;
                if (_obj isKindOf "LandVehicle") then { _obj lock 0 };
                if (_key == "blackout" && {_forEachIndex == 0}) then { _obj setPilotLight true };
            } forEach _assets;
            _d set ["stage", NF_opState getOrDefault ["jobStage_" + _id, 0]];
            _d set ["relief",-1];
            _d set ["reliefDelay",_relief];
        };
        case "assault"; case "recon": {
            _args params ["_side", "_roles"];
            private _g = [_side, _pos, _roles] call NF_fnc_opFoes;
            if (isNull _g || {units _g isEqualTo []}) exitWith { _ok = false };
            _grps pushBack _g;
            { private _o = ["Land_BagFence_Long_F", _pos, 9, _x, _x] call NF_fnc_opProp; if (!isNull _o) then { _objs pushBack _o } } forEach [20, 110, 200, 290];
            private _t = ["Land_TentDome_F", _pos, 5, 60] call NF_fnc_opProp;
            if (!isNull _t) then { _objs pushBack _t };
            [_g, _pos] call NF_fnc_opDefend;
            _d set ["n", count units _g];
            if (_side == "GUER" && {!isNil "NF_fnc_cellLeaderEH"}) then { [leader _g] call NF_fnc_cellLeaderEH };
        };
        case "destroy": {
            _args params ["_side", "_what", "_roles"];
            {
                private _q = _pos getPos [12 + 10 * _forEachIndex, 80 * _forEachIndex];
                private _crewed = _x in ["aa", "mortar"];
                private _g = grpNull;
                if (_crewed) then { _g = createGroup [SX_sideE, true]; _g setVariable ["NF_op", true, true]; _grps pushBack _g };
                private _v = [_x, [_q select 0, _q select 1, 0], _side, _g] call NF_fnc_opVeh;
                if (!isNull _v) then { _vehs pushBack _v } else { if (!isNull _g) then { _grps deleteAt (_grps find _g); deleteGroup _g } };
            } forEach _what;
            if (_vehs isEqualTo []) exitWith { _ok = false };
            private _g = [_side, _pos getPos [16, 200], _roles] call NF_fnc_opFoes;
            if (!isNull _g) then { _grps pushBack _g; [_g, _pos] call NF_fnc_opDefend };
        };
        case "rescue": {
            _args params ["_side", "_roles", "_n", "_who"];
            for "_i" from 1 to _n do {
                private _f = _who == "civ";
                private _cls = if (_f && {!isNil "NF_fnc_civBody"}) then { [false, floor random 1000] call NF_fnc_civBody } else { if (_f) then { "C_man_1" } else { "B_Soldier_F" } };
                private _u = [_cls, _pos getPos [3 * _i, 130 * _i], [SX_sideW, civilian] select _f, ["Пленный боец", "Захваченный врач"] select _f] call NF_fnc_opCaptiveUnit;
                if (!isNull _u) then {
                    _u setVariable ["NF_npcRole", ["soldier", "civilian"] select _f, true];
                    _units pushBack _u;
                    private _ug = group _u;
                    if (!isNull _ug) then { _grps pushBackUnique _ug };
                };
            };
            if (_units isEqualTo []) exitWith { _ok = false };
            private _g = [_side, _pos getPos [10, 300], _roles] call NF_fnc_opFoes;
            if (!isNull _g) then { _grps pushBack _g; [_g, _pos] call NF_fnc_opDefend };
            { [format ["op_%1#%2", _id, _forEachIndex], _x, [["free", "Освободить: " + _title]]] call NF_fnc_opItemBind } forEach _units;
        };
        case "collect": {
            _args params ["_side", "_roles", "_n", "_cls"];
            for "_i" from 1 to _n do {
                private _q = [_pos getPos [12 + 25 * _i, 110 * _i], 28, 3, 0.4] call SX_fnc_landPos;
                if (_q isEqualTo []) then { _q = [_pos select 0, _pos select 1, 0] };
                private _o = createVehicle [_cls, _q, [], 0, "CAN_COLLIDE"];
                _objs pushBack _o;
                [format ["op_%1#%2", _id, _i], _o, [["grab", "Забрать: " + _title]]] call NF_fnc_opItemBind;
            };
            _d set ["n", _n];
            private _g = [_side, _pos getPos [60, random 360], _roles] call NF_fnc_opFoes;
            if (!isNull _g) then { _grps pushBack _g; [[_g, _pos, 90], "taskPatrol"] call NF_fnc_utilTaskCall; _g enableDynamicSimulation true };
        };
        case "ambush": {
            private _e = [_pos] call NF_fnc_opEnds;
            if (_e isEqualTo []) exitWith { _ok = false };
            _d set ["ends", _e];
            _d set ["go", time + 300 + random 120];
            _d set ["what", _args select 1];
        };
        case "defend": { _d set ["phase", 0]; _d set ["wave", 0]; _d set ["away", 0]; _d set ["roles", _args select 1] };
        case "cap": {
            private _what = _args select 0;
            _d set ["side", "EAST"];
            private _cls = NF_opCls getOrDefault [_what, ""];
            if (_cls == "") exitWith { _ok = false };
            private _g = createGroup [SX_sideE, true];
            _g setVariable ["NF_op", true, true];
            private _v = createVehicle [_cls, [_pos select 0, _pos select 1, 500], [], 0, "FLY"];
            createVehicleCrew _v;
            [(crew _v), "joinSilent", _g] call NF_fnc_netCall;
            [_v, "flyInHeight", ([160, 500] select (_what == "plane"))] call NF_fnc_netCall;
            if (_what == "plane") then { [_v, "setVelocityModelSpace", [0, 140, 0]] call NF_fnc_netCall };
            _grps pushBack _g; _vehs pushBack _v;
            private _front = [_pos, "WEST" call SX_fnc_basePos] call { params ["_a", "_b"]; _a getPos [(_a distance2D _b) * 0.35, _a getDir _b] };
            { private _w = _g addWaypoint [_x, 300]; _w setWaypointType "SAD"; _w setWaypointCombatMode "RED" } forEach [_front, _pos];
            private _w = _g addWaypoint [_front, 300]; _w setWaypointType "CYCLE";
        };
        case "cas": {
            private _g = createGroup [SX_sideE, true];
            _g setVariable ["NF_op", true, true];
            { private _q = _pos getPos [24 * _forEachIndex, 180]; private _v = [_x, [_q select 0, _q select 1, 0], "EAST", _g] call NF_fnc_opVeh; if (!isNull _v) then { _vehs pushBack _v } } forEach (_args select 1);
            if (_vehs isEqualTo []) exitWith { deleteGroup _g; _ok = false };
            _grps pushBack _g;
            private _b = "WEST" call SX_fnc_basePos;
            private _w = _g addWaypoint [_pos getPos [(_pos distance2D _b) min 3500, _pos getDir _b], 60];
            _w setWaypointType "SAD"; _w setWaypointSpeed "LIMITED"; _w setWaypointCombatMode "RED";
        };
        case "lift": {
            private _wounded = (_args select 0) == "wounded";
            private _lz = [_pos, 420, 16, 0.14] call SX_fnc_landPos;
            if (_lz isEqualTo []) then { _lz = [_pos, 500, 10, 0.22] call SX_fnc_landPos };
            if (_lz isEqualTo []) exitWith { _ok = false };
            _d set ["mark", _lz]; _d set ["pos", _lz]; _d set ["phase", 0];
            private _g = createGroup [SX_sideW, true];
            _grps pushBack _g;
            for "_i" from 1 to ([4, 3] select _wounded) do {
                private _u = [_g, [["B_Soldier_F", "B_Survivor_F"] select _wounded, _lz getPos [12, 90 * _i], [], 2, "NONE"]] call NF_fnc_utilCreateMan;
                if (!isNull _u) then { [[_u], "joinSilent", _g] call NF_fnc_netCall; if (_wounded) then { [_u, "setDamage", 0.4] call NF_fnc_netCall; [_u, "removeAllWeapons", []] call NF_fnc_netCall }; _units pushBack _u };
            };
            if (_units isEqualTo []) exitWith { _ok = false };
            private _to = if (_wounded) then { "WEST" call SX_fnc_basePos } else {
                private _t = ["WEST", true] call NF_fnc_opTownSpot;
                if (_t isEqualTo []) then { "WEST" call SX_fnc_basePos } else {
                    private _q = [_t select 1, 420, 16, 0.14] call SX_fnc_landPos;
                    if (_q isEqualTo []) then { _t select 1 } else { _q }
                }
            };
            _d set ["to", _to];
            private _sm = createVehicle ["SmokeShellGreen", _lz, [], 8, "NONE"];
            _objs pushBack _sm;
        };
        case "recce": {
            private _pts = [_pos];
            for "_i" from 1 to 2 do { private _p = ["air", 5500, 19000] call NF_fnc_opSpot; if (_p isNotEqualTo []) then { _pts pushBack _p } };
            _d set ["pts", _pts];
        };
    };
    if (!_ok) exitWith { [_d, 0] call NF_fnc_opDrop; createHashMap };
    private _guards = [];
    { _guards append units _x } forEach (_grps select {side _x in [SX_sideE,SX_sideG]});
    _d set ["guards",_guards];

    // Регистрация реально созданных объектов операции в шине событий мира
    private _created = ((_d get "vehs") + (_d get "units") + (_d get "objs") + _guards) select { !isNull _x };
    if (_created isNotEqualTo [] && {!isNil "SX_fnc_event"}) then {
        private _evKind = switch (_kind) do {
            case "lift": { ["airlift", "medevac"] select ((_args param [0, ""]) == "wounded") };
            case "cap"; case "cas": { "strike" };
            default { "raid" };
        };
        private _sideTxt = ["подразделения Восточного блока", "вооружённой группы"] select ((_d get "side") == "GUER");
        private _evTxt = switch (_kind) do {
            case "lift": {
                if ((_args param [0, ""]) == "wounded") then { "Санитарная группа подала дымовой сигнал для эвакуации раненых" }
                else { "Пехотное отделение коалиции вышло на площадку ожидания борта" }
            };
            case "cap": { "В районе линии фронта замечена боевая авиация Восточного блока" };
            case "cas": { "Бронегруппа Восточного блока выдвинулась в сторону передовых позиций" };
            case "rescue": { format ["Очевидцы сообщили о захваченных людях под охраной %1", _sideTxt] };
            default { format ["Разведка зафиксировала активность %1 (%2)", _sideTxt, _title] };
        };
        private _ev = [_evKind, _d get "pos", _evTxt, [
            ["side", if (_kind == "lift") then { "WEST" } else { _d get "side" }],
            ["objs", _created],
            ["witnesses", [_d get "pos"] call NF_fnc_opWitnessCount],
            ["scale", [1, 2] select (_kind in ["cas", "cap", "destroy", "assault"])],
            ["open", true]
        ]] call SX_fnc_event;
        _d set ["sxEvent", _ev];
    };

    ["OPS", format ["%1 %2 (%3) %4: групп %5, машин %6", _id, _key, _kind, [_pos] call SX_fnc_placeText, count _grps, count _vehs]] call NF_fnc_log;
    _d
};

// ================= действия у предметов =================
NF_fnc_opAct = {
    params ["_pl", "_key", "_cmd", "_obj"];
    if (!isServer || {_key == ""}) exitWith {};
    if (isRemoteExecuted && {!isNull _pl} && {owner _pl != remoteExecutedOwner} && {remoteExecutedOwner != 2}) exitWith {};
    private _raw = _key select [3];
    private _id = (_raw splitString "#") select 0;
    private _slot = (keys NF_jobOpen) select { (((NF_jobOpen get _x) get "offer") select 0) == _id };
    if (_slot isEqualTo []) exitWith { [_key] call NF_fnc_opItemGone };
    private _m = NF_jobOpen get (_slot select 0);
    private _d = _m getOrDefault ["op", createHashMap];
    [_key] call NF_fnc_opItemGone;
    private _hqPos = call NF_fnc_opHQPos;
    if (_cmd == "recoverBag" && {_key == "op_" + _id + "#bag"} && {(_d get "key") in ["maprunner","landing"]}) exitWith {
        NF_opState set ["jobBag_" + _id, [getPlayerUID _pl, name _pl, getPosATL _pl]];
        deleteVehicle _obj;
        [_id, _hqPos] call BIS_fnc_taskSetDestination;
    };
    switch (_d getOrDefault ["kind", ""]) do {
        case "field": {
            private _stage = _d get "stage";
            private _step = ((NF_opField get (_d get "key")) select 1) select _stage;
            if (_cmd == "fieldUse" && {(_step select 0) == "take"} && {_obj == ((_d get "objs") select (_step select 1))}) then {
                _d set ["used",true];
                if ((_d get "key") in ["maprunner","landing"]) then { NF_opState set ["jobBag_" + _id, [getPlayerUID _pl, name _pl, getPosATL _pl]] };
            };
        };
        case "rescue": {
            private _pref = "op_" + _id + "#";
            { if (_x find _pref == 0) then { [_x] call NF_fnc_opItemGone } } forEach +(keys NF_opItems);
            private _tg = if (!isNull _pl) then { group _pl } else { call NF_fnc_opTeamGroup };
            {
                if (alive _x) then {
                    [_x, "setCaptive", true] call NF_fnc_netCall;
                    [_x, "setUnitPos", "AUTO"] call NF_fnc_netCall;
                    [_x, "enableAI", "PATH"] call NF_fnc_netCall;
                    if (!isNull _tg) then {
                        [[_x], "joinSilent", _tg] call NF_fnc_netCall;
                        [_x, "doFollow", leader _tg] call NF_fnc_netCall;
                    };
                };
            } forEach (_d get "units");
            _m set ["dest", _hqPos];
            [_id, _hqPos] call BIS_fnc_taskSetDestination;
            ["Штаб", "Освобождены. Ведите к офицеру штаба."] call NF_fnc_notify;
        };
        case "collect": {
            deleteVehicle _obj;
            _d set ["n", (_d get "n") - 1];
            [_pl, format ["Забрано. Осталось: %1.", _d get "n"]] call NF_fnc_opTell;
        };
    };
};

// ================= ход =================
NF_fnc_opFieldTick = {
    params ["_d","_players","_men"];
    private _id = _d get "id";
    private _key = _d get "key";
    private _objs = _d get "objs";
    private _steps = (NF_opField get _key) select 1;
    private _stage = _d get "stage";
    (_steps select _stage) params ["_verb","_index","_seconds","_hint"];
    private _pos = _d get "pos";
    private _obj = _objs param [_index max 0,objNull];
    if (_index >= 0 && {!isNull _obj}) then { _pos = getPosATL _obj };
    private _needed = _steps select [_stage];
    if (_needed findIf { _x params ["_action","_i"]; _i >= 0 && {_action != "wreck"} && {!alive (_objs select _i)} } >= 0) exitWith { "fail" };
    if (_key in ["stores","roadtest","nightwire"] && {_objs findIf {!alive _x} >= 0}) exitWith { "fail" };
    private _hqPos = call NF_fnc_opHQPos;
    private _groupDriving = { params ["_v"]; !isNull driver _v && {[driver _v] call NF_fnc_opIsTeamUnit} && {alive driver _v} };
    private _driving = _verb == "drive" && {[_obj] call _groupDriving};
    if (_driving) then { _pos = _hqPos };
    if (_stage != (_d getOrDefault ["shown",-1]) || {_driving != (_d getOrDefault ["driving",false])}) then {
        _d set ["shown",_stage]; _d set ["driving",_driving];
        [_id,_pos] call BIS_fnc_taskSetDestination;
        ["Штаб",_hint] call NF_fnc_notify;
        if (_verb == "take") then { [format ["op_%1#%2",_id,_stage],_obj,[["fieldUse",_hint]]] call NF_fnc_opItemBind };
    };
    if ((_d get "reliefDelay") > 0 && {_players findIf {_x distance2D _pos < 100} >= 0}) then {
        _d set ["relief",time + (_d get "reliefDelay")]; _d set ["reliefDelay",0];
    };
    if ((_d get "relief") >= 0 && {time >= (_d get "relief")} && {_players findIf {_x distance2D _pos < 1200} >= 0}) then {
        _d set ["relief",-1];
        private _q = if (!isNil "NF_fnc_cellSpot") then { [_pos,360,620] call NF_fnc_cellSpot } else { [] };
        if (_q isEqualTo []) then { _q = [_pos getPos [460, random 360], 90, 5, 0.35] call SX_fnc_landPos };
        if (_q isNotEqualTo []) then {
            private _g = ["EAST",_q,["gl","rifle","medic"]] call NF_fnc_opFoes;
            if (!isNull _g) then {
                (_d get "grps") pushBack _g; (_d get "units") append units _g;
                private _wp = _g addWaypoint [_pos,20]; _wp setWaypointType "SAD";
                ["Штаб","Перехватили вызов по рации. К вашей точке идёт резерв."] call NF_fnc_notify;
            };
        };
    };
    private _near = { params ["_r"]; _players findIf {_x distance2D _pos < _r} >= 0 };
    private _done = switch (_verb) do {
        case "clear": { _men == 0 && {[250] call _near} };
        case "wreck": { !alive _obj };
        case "take": { _d getOrDefault ["used",false] };
        case "read": { [6] call _near };
        case "guard": { [55] call _near };
        case "hold": { [55] call _near && {(_d get "grps") findIf {
            (units _x) findIf {alive _x && {!captive _x} && {!(_x getVariable ["ACE_isUnconscious",false])} && {_x distance2D _pos < 55}} >= 0
        } < 0} };
        case "drive": { _driving && {_obj distance2D _hqPos < 85} && {abs speed _obj < 5} && {[120] call _near} };
        case "checkpoint": { private _v = _objs select 0; [_v] call _groupDriving && {_v distance2D _pos < 22} && {abs speed _v < 4} && {[100] call _near} };
        case "pair": {
            private _team = (call NF_fnc_opTeamUnits) select {alive _x && {!(_x getVariable ["ACE_isUnconscious",false])}};
            _team findIf {
                private _first = _x;
                _first distance2D (_objs select 0) < 8 && {_team findIf {_x != _first && {_x distance2D _pos < 8}} >= 0}
            } >= 0 && {[120] call _near}
        };
        case "hover": { (call NF_fnc_opCraft) findIf {
            private _alt = (getPosATL _x) select 2;
            (_x isKindOf "Helicopter" || {unitIsUAV _x}) && {_x distance2D _pos < 100} && {abs speed _x < 25} && {_alt >= 20 && {_alt <= 150}}
        } >= 0 };
        case "land": {
            private _craft = (call NF_fnc_opCraft) select {_x isKindOf "Helicopter" && {isTouchingGround _x} && {abs speed _x < 4} && {_x distance2D _pos < 120}};
            _craft isNotEqualTo []
        };
        default {false};
    };
    if (!_done) exitWith { _d deleteAt "since"; "" };
    private _since = _d getOrDefault ["since",time];
    _d set ["since",_since];
    if (time - _since < _seconds) exitWith { "" };
    _stage = _stage + 1;
    if (_stage >= count _steps) exitWith { "win" };
    _d set ["stage",_stage]; _d deleteAt "since"; _d deleteAt "used";
    NF_opState set ["jobStage_" + _id, _stage];
    ""
};

NF_fnc_opTick = {
    params ["_m"];
    private _d = _m getOrDefault ["op", createHashMap];
    if (count _d == 0) exitWith { "fail" };
    private _age = time - (_d get "t0");
    private _players = call NF_fnc_opTeamPlayers;
    private _pos = _d get "pos";
    private _hqPos = call NF_fnc_opHQPos;
    if (_age > 7200) exitWith { "fail" };

    if ((_d get "key") in ["maprunner","landing"] && {(NF_opState getOrDefault ["jobStage_" + (_d get "id"), 0]) == 2}) exitWith {
        private _delivery = ((NF_opField get (_d get "key")) select 1) select 2;
        if !(_d getOrDefault ["returning",false]) then {
            _d set ["returning",true];
            [_d get "id", _hqPos] call BIS_fnc_taskSetDestination;
            ["Штаб",_delivery select 3] call NF_fnc_notify;
            if !(_d getOrDefault ["pending",false]) then {
                [_d,120] call NF_fnc_opDrop;
                { _d set [_x,[]] } forEach ["units","objs","vehs","grps"];
            };
        };
        private _bagKey = "jobBag_" + (_d get "id");
        (NF_opState getOrDefault [_bagKey, ["","",_pos]]) params ["_uid","_name","_last"];
        private _i = _players findIf {if (_uid == "") then {name _x == _name} else {getPlayerUID _x == _uid}};
        if (_i >= 0) exitWith {
            private _carrier = _players select _i;
            NF_opState set [_bagKey, [_uid,_name,getPosATL _carrier]];
            private _done = switch (_delivery select 0) do {
                case "return": { _carrier distance2D _hqPos < 70 };
                case "flyhome": {
                    private _v = vehicle _carrier;
                    _v isKindOf "Helicopter" && {_v distance2D _hqPos < 260} && {isTouchingGround _v} && {abs speed _v < 4}
                };
                default {false};
            };
            ["","win"] select _done
        };
        NF_opState set [_bagKey, ["","",_last]];
        if (isNull (_d getOrDefault ["bag",objNull])) then {
            [_d get "id",_last] call BIS_fnc_taskSetDestination;
            if (_players findIf {_x distance2D _last < 1200} >= 0) then {
                private _bl = [_last, 20, 2, 0.4] call SX_fnc_landPos;
                if (_bl isEqualTo []) then { _bl = _last };
                private _bag = createVehicle ["Land_Suitcase_F", _bl, [], 0, "NONE"];
                _d set ["bag",_bag];
                ["op_" + (_d get "id") + "#bag",_bag,[["recoverBag","Подобрать документы"]]] call NF_fnc_opItemBind;
                ["Штаб","Связь с носителем потеряна. Подберите документы у метки."] call NF_fnc_notify;
            };
        };
        ""
    };

    private _observers = _players + (call NF_fnc_opCraft);
    if (_d getOrDefault ["pending",false]) exitWith {
        private _radius = [1800, 4800] select (((_m get "offer") select 7) == "air");
        if (_observers findIf {_x distance2D _pos <= _radius} < 0) exitWith { "" };
        private _active = [_m get "offer"] call NF_fnc_opDeploy;
        if (count _active == 0) exitWith { "fail" };
        if ((_active get "kind") == "field") then { _active set ["t0",_d get "t0"] };
        _m set ["op",_active];
        private _slot = (_m get "offer") select 7;
        if (((NF_jobOpen getOrDefault [_slot,createHashMap]) getOrDefault ["offer",[]]) isNotEqualTo (_m get "offer")) exitWith {
            [_m,"CANCELED"] call NF_fnc_opEnd;
            ""
        };
        [_active get "id",_active get "mark"] call BIS_fnc_taskSetDestination;
        ""
    };

    private _sites = [_pos] + (((_d get "vehs") + (_d get "units") + (_d get "objs")) select {!isNull _x});
    if ("pts" in _d) then { _sites append (_d get "pts") };
    if (_observers findIf {private _u = _x; _sites findIf {_u distance2D _x < 8500} >= 0} >= 0) then {
        _d deleteAt "absent";
    } else {
        if !("absent" in _d) then { _d set ["absent",time]; ["Штаб","Группа далеко от района задания. Через 15 минут штаб отзовёт приказ."] call NF_fnc_notify };
    };
    if ("absent" in _d && {time - (_d get "absent") > 900}) exitWith {"fail"};

    private _foes = [];                  // бойцы, способные драться: лежащие без сознания не в счёт
    {
        if (!isNull _x) then {
            _foes append ((units _x) select { alive _x && {!captive _x} && {(lifeState _x) != "INCAPACITATED"} && {!(_x getVariable ["ACE_isUnconscious", false])} });
        };
    } forEach (_d get "grps");
    private _men = count _foes;
    private _left = (_d get "vehs") select { !(_x call NF_fnc_opDown) };

    switch (_d get "kind") do {
        case "field": { [_d,_players,_men] call NF_fnc_opFieldTick };
        case "assault": { if (_men <= (1 max round (0.15 * (_d get "n")))) then { "win" } else {
                // половина выбита: метка идёт за ближайшим уцелевшим, если тот ушёл с точки
                if (_men <= (ceil (0.5 * (_d get "n"))) && {_players isNotEqualTo []}) then {
                    private _l = _foes apply { [(_players select 0) distance2D _x, _x] };
                    _l sort true;
                    private _u = (_l select 0) select 1;
                    if (_u distance2D (_d getOrDefault ["mk", _pos]) > 60) then {
                        _d set ["mk", getPosATL _u];
                        [_d get "id", getPosATL _u] call BIS_fnc_taskSetDestination;
                        if !(_d getOrDefault ["mkTold", false]) then {
                            _d set ["mkTold", true];
                            ["Штаб", format ["Уцелевшие отходят. Осталось %1, метка обновлена.", _men]] call NF_fnc_notify;
                        };
                    };
                };
                ["", "fail"] select (_age > 7200)
            } };
        case "destroy": { if (_left isEqualTo []) then { "win" } else { ["", "fail"] select (_age > 7200) } };
        case "collect": { if ((_d get "n") <= 0) then { "win" } else { ["", "fail"] select (_age > 7200) } };
        case "recon": {
            if (_men == 0) exitWith { "win" };
            private _seen = false;
            private _eye = AGLToASL [_pos select 0, _pos select 1, 2.5];
            { if (_x distance2D _pos < 900 && {_x distance2D _pos < 300 || {([vehicle _x, "VIEW"] checkVisibility [eyePos _x, _eye]) > 0.05}}) exitWith { _seen = true } } forEach _players;
            if (!_seen && {(call NF_fnc_opCraft) findIf { unitIsUAV _x && {_x distance2D _pos < 2000} } >= 0}) then { _seen = true };
            if (_seen) then { _d set ["seen", (_d getOrDefault ["seen", 0]) + 5] };
            if ((_d getOrDefault ["seen", 0]) < 75) exitWith { ["", "fail"] select (_age > 7200) };
            if (!isNil "NF_fnc_talkMarks" && {_players isNotEqualTo []}) then {
                [[["позиция противника", _pos, _men]], "по разведке группы"] remoteExec ["NF_fnc_talkMarks", _players];
            };
            ["WEST", format ["РАЗВЕДКА группы: вскрыта позиция противника %1 [%2,%3], численность до %4 чел.", [_pos] call SX_fnc_placeText, round (_pos select 0), round (_pos select 1), _men]] call NF_fnc_eventSide;
            "win"
        };
        case "rescue": {
            private _live = (_d get "units") select { alive _x };
            if (_live isEqualTo []) exitWith { "fail" };
            if (_live findIf { [_x] call NF_fnc_opIsTeamUnit && {_x distance2D _hqPos < 95} } >= 0) exitWith { "win" };
            ["", "fail"] select (_age > 7200)
        };
        case "ambush": {
            (_d get "ends") params ["_a", "_b"];
            if (time < (_d get "go")) exitWith { "" };
            if ((_d get "vehs") isEqualTo [] && {!(_d getOrDefault ["out", false])}) exitWith {
                if (_players findIf {_x distance2D _pos < 1800} < 0) exitWith {""};
                _d set ["out", true];
                private _side = _d get "side";
                private _road = (_a nearRoads 500) param [0, objNull];
                private _p0 = if (isNull _road) then { [_a, 120, 6, 0.3] call SX_fnc_landPos } else { getPosATL _road };
                if (_p0 isEqualTo []) then { _p0 = _a };
                private _g = if (_side == "GUER" && {!isNil "NF_fnc_cellGroup"}) then { [["sl", "rifle", "rifle", "mg", "rifle"], [_p0 select 0, _p0 select 1, 0]] call NF_fnc_cellGroup } else { createGroup [SX_sideE, true] };
                _g setVariable ["NF_op", true, true];
                (_d get "grps") pushBack _g;
                {
                    private _q = _p0 getPos [22 * _forEachIndex, _b getDir _a];
                    private _v = [_x, [_q select 0, _q select 1, 0], _side, if (_side == "EAST") then { _g } else { grpNull }] call NF_fnc_opVeh;
                    if (!isNull _v) then {
                        (_d get "vehs") pushBack _v;
                        [_v, "setDir", (_a getDir _pos)] call NF_fnc_netCall;
                        [_v, "setVectorUp", (surfaceNormal getPosATL _v)] call NF_fnc_netCall;
                        if (_side == "GUER") then { { if (vehicle _x == _x) exitWith { [_x, "moveInDriver", _v] call NF_fnc_netCall } } forEach units _g };
                    };
                } forEach (_d get "what");
                if (_side == "GUER") then { { if (vehicle _x == _x) then { private _u = _x; { if (vehicle _u == _u) then { [_u, "moveInAny", _x] call NF_fnc_netCall } } forEach (_d get "vehs") } } forEach units _g };
                [_g, "setFormation", "COLUMN"] call NF_fnc_netCall;
                { private _w = _g addWaypoint [_x, 0]; _w setWaypointType "MOVE"; _w setWaypointSpeed "NORMAL"; _w setWaypointBehaviour "SAFE" } forEach [_pos, _b];
                if ((_d get "vehs") isNotEqualTo [] && {!isNil "SX_fnc_event"}) then {
                    private _ev = ["convoy", _p0, format ["По дороге в район %1 вышла автоколонна %2", [_pos] call SX_fnc_placeText, ["Восточного блока", "вооружённой группы"] select (_side == "GUER")], [
                        ["side", _side],
                        ["objs", +(_d get "vehs")],
                        ["witnesses", [_p0] call NF_fnc_opWitnessCount],
                        ["scale", 1],
                        ["open", true]
                    ]] call SX_fnc_event;
                    _d set ["sxEvent", _ev];
                };
                ["Штаб", "Колонна вышла. Встречайте у отмеченного участка."] call NF_fnc_notify;
                ["", "fail"] select ((_d get "vehs") isEqualTo [] || {isNull _g} || {units _g isEqualTo []})
            };
            if (_left isEqualTo []) exitWith { "win" };
            if (_left findIf { _x distance2D _b < 160 } >= 0 || {_age > 4800}) then { "fail" } else { "" }
        };
        case "defend": {
            private _near = _players findIf { _x distance2D _pos < 280 } >= 0;
            if ((_d get "phase") == 0) exitWith {
                if (_near) then { _d set ["phase", 1]; _d set ["next", time + 100]; ["Штаб", "Вы на месте. Первая волна через полторы минуты."] call NF_fnc_notify };
                ["", "fail"] select (_age > 4800)
            };
            if (_near) then { _d set ["away", 0] } else { _d set ["away", (_d get "away") + 5] };
            if ((_d get "away") > 120) exitWith { "fail" };
            if (_near && {time >= (_d get "next")} && {(_d get "wave") < 3}) then {
                _d set ["wave", (_d get "wave") + 1];
                _d set ["next", time + 170];
                private _q = if (!isNil "NF_fnc_cellSpot") then { [_pos, 450, 750] call NF_fnc_cellSpot } else { [] };
                if (_q isEqualTo []) then {
                    private _z = _pos getPos [600, _pos getDir ("EAST" call SX_fnc_basePos)];
                    _q = [_z, 150, 5, 0.35] call SX_fnc_landPos;
                    if (_q isEqualTo []) then { _q = [_z select 0, _z select 1, 0] };
                };
                private _g = ["EAST", _q, _d get "roles"] call NF_fnc_opFoes;
                if (!isNull _g) then {
                    (_d get "grps") pushBack _g;
                    private _w = _g addWaypoint [_pos, 25];
                    _w setWaypointType "SAD"; _w setWaypointBehaviour "AWARE"; _w setWaypointCombatMode "RED";
                    if ((_d get "wave") == 1 && {!isNil "SX_fnc_event"}) then {
                        private _ev = ["raid", _pos, format ["Отряд Восточного блока пошёл на штурм позиций (%1)", [_pos] call SX_fnc_placeText], [
                            ["side", "EAST"],
                            ["objs", units _g],
                            ["witnesses", [_pos] call NF_fnc_opWitnessCount],
                            ["scale", 2],
                            ["open", true]
                        ]] call SX_fnc_event;
                        _d set ["sxEvent", _ev];
                    };
                };
                ["Штаб", format ["Волна %1 из 3.", _d get "wave"]] call NF_fnc_notify;
            };
            ["", "win"] select ((_d get "wave") >= 3 && {time > (_d get "next") - 90} && {_men <= 2})
        };
        case "cap"; case "cas": {
            if (_left isEqualTo []) exitWith { "win" };
            private _v = _left select 0;
            if (_v distance2D (_d getOrDefault ["mk", [0, 0, 0]]) > 900) then { _d set ["mk", getPosATL _v]; [_d get "id", getPosATL _v] call BIS_fnc_taskSetDestination };
            ["", "fail"] select (_age > 2700)
        };
        case "recce": {
            private _pts = _d get "pts";
            private _craft = call NF_fnc_opCraft;
            private _rest = _pts select { private _p = _x; _craft findIf { _x distance2D _p < 900 && {(getPosATL _x) select 2 < 1200} && {!isTouchingGround _x} } < 0 };
            if (count _rest < count _pts) then {
                _d set ["pts", _rest];
                if (_rest isNotEqualTo []) then { [_d get "id", _rest select 0] call BIS_fnc_taskSetDestination; ["Штаб", format ["Точка снята. Осталось: %1.", count _rest]] call NF_fnc_notify };
            };
            if (_rest isEqualTo []) then { "win" } else { ["", "fail"] select (_age > 3600) }
        };
        case "lift": {
            private _live = (_d get "units") select { alive _x };
            if (_live isEqualTo [] || {_age > 4200}) exitWith { "fail" };
            private _helis = (call NF_fnc_opCraft) select { _x isKindOf "Helicopter" && {alive _x} };
            if ((_d get "phase") == 0) exitWith {
                private _i = _helis findIf { _x distance2D (_d get "pos") < 100 && {isTouchingGround _x} && {abs speed _x < 4} && {_x emptyPositions "cargo" >= count _live} };
                if (_i >= 0) then {
                    private _h = _helis select _i;
                    if (isNil { _d get "board" }) then { _d set ["board", time]; { [_x, "assignAsCargo", _h] call NF_fnc_netCall } forEach _live; [_live, "orderGetIn", true] call NF_fnc_netCall; ["Борт", "Садимся, держите площадку."] call NF_fnc_notify };
                    if (time - (_d get "board") > 35) then { { if (isNull objectParent _x && {_x distance _h < 60}) then { [_x, "moveInCargo", _h] call NF_fnc_netCall } } forEach _live };
                    if (_live findIf { objectParent _x != _h } < 0) then {
                        _d set ["phase", 1];
                        _d set ["heli", _h];
                        [_d get "id", _d get "to"] call BIS_fnc_taskSetDestination;
                        ["Борт", "Все на борту. Идём ко второй точке."] call NF_fnc_notify;
                    };
                } else { _d deleteAt "board" };
                ""
            };
            private _h = _d get "heli";
            if (isNull _h || {!alive _h}) exitWith { "fail" };
            if (_h distance2D (_d get "to") < 180 && {isTouchingGround _h} && {abs speed _h < 4}) then {
                { [_x, "unassignVehicle", []] call NF_fnc_netCall; [_x, "action", ["GetOut", _h]] call NF_fnc_netCall } forEach (_live select { objectParent _x == _h });
                [_live, "orderGetIn", false] call NF_fnc_netCall;
                _d set ["outT", _d getOrDefault ["outT", time]];
                if (time - (_d get "outT") > 25) then { { [_x, "moveOut", []] call NF_fnc_netCall } forEach (_live select { objectParent _x == _h }) };
            };
            ["", "win"] select (_live findIf { !isNull objectParent _x || {_x distance2D (_d get "to") > 420} } < 0)
        };
        default { "fail" };
    }
};

// ================= конец =================
NF_opNewsText = createHashMapFromArray [
    ["assault", "Разгромлена позиция %2 (%1)."],
    ["destroy", "Уничтожена техника и запасы %2 (%1)."],
    ["ambush",  "Колонна %2 попала в засаду (%1) и не дошла."],
    ["rescue",  "У %2 (%1) отбиты пленные и заложники."],
    ["defend",  "Налёт Восточного блока (%1) отбит."],
    ["cap",     "Сбит боевой борт Восточного блока, район %1."],
    ["cas",     "Бронегруппа Восточного блока разбита (%1)."],
    ["lift",    "Вертолётный рейс коалиции завершён (%1)."]
];

NF_fnc_opDrop = {                    // [данные, через сколько] → в очередь на уборку
    params ["_d", "_delay"];
    NF_opTrash pushBack [(_d getOrDefault ["units", []]) + (_d getOrDefault ["vehs", []]) + (_d getOrDefault ["objs", []]) + (_d getOrDefault ["guards",[]]), +(_d getOrDefault ["grps", []]), time + _delay, _d getOrDefault ["pos", [0, 0, 0]]];
};

NF_fnc_opEnd = {
    params ["_m", "_status"];
    private _d = _m getOrDefault ["op", createHashMap];
    if (count _d == 0) exitWith {};
    private _id = _d get "id";
    NF_opState deleteAt ("jobStage_" + _id);
    NF_opState deleteAt ("jobBag_" + _id);
    if ("bag" in _d) then {
        deleteVehicle (_d get "bag");
        ["op_" + _id + "#bag"] call NF_fnc_opItemGone;
    };
    if (_d getOrDefault ["pending",false]) exitWith {};
    private _pref = "op_" + _id;
    { if (_x == _pref || {_x find (_pref + "#") == 0}) then { [_x] call NF_fnc_opItemGone } } forEach +(keys NF_opItems);

    private _startEvent = _d getOrDefault ["sxEvent", createHashMap];
    if (count _startEvent > 0) then { _startEvent set ["open", false] };

    {
        if (!isNull _x && {alive _x} && {[_x] call NF_fnc_opIsTeamUnit} && {!isPlayer _x}) then {
            private _ng = createGroup [[SX_sideW, civilian] select (_x isKindOf "Civilian"), true];
            [[_x], "joinSilent", _ng] call NF_fnc_netCall;
            [_x, "doStop", []] call NF_fnc_netCall;
            (_d get "grps") pushBack _ng;
        };
    } forEach (_d get "units");

    if ("to" in _d) then { _d set ["pos", _d get "to"] };      // рейс: уборка — у места высадки

    private _allObjs = ((_d getOrDefault ["vehs", []]) + (_d getOrDefault ["units", []]) + (_d getOrDefault ["objs", []]) + (_d getOrDefault ["guards", []])) select { !isNull _x };
    [_d, 120] call NF_fnc_opDrop;

    if (_status != "SUCCEEDED") exitWith {
        if (_status == "FAILED" && {_allObjs isNotEqualTo []} && {!isNil "SX_fnc_event"}) then {
            private _kindFail = _d get "kind";
            if (_kindFail in ["ambush", "defend", "assault", "destroy"]) then {
                ["raid", _d get "pos", format ["Подразделение коалиции отошло после боя в районе %1", [_d get "pos"] call SX_fnc_placeText], [
                    ["side", _d getOrDefault ["side", "EAST"]],
                    ["objs", _allObjs],
                    ["witnesses", [_d get "pos"] call NF_fnc_opWitnessCount],
                    ["scale", 1],
                    ["open", false]
                ]] call SX_fnc_event;
            };
        };
    };

    private _kind = _d get "kind";
    private _place = [_d get "pos"] call SX_fnc_placeText;
    private _foeGen = ["Восточного блока", "вооружённых налётчиков"] select ((_d get "side") == "GUER");
    private _newsLine = if (_kind in NF_opNewsText) then {
        format [NF_opNewsText get _kind, _place, _foeGen]
    } else {
        format ["Группа коалиции выполнила боевую задачу «%1» (%2).", _d getOrDefault ["title", _d get "key"], _place]
    };

    if (_kind in NF_opNewsText && {!isNil "NF_fnc_liveAdd"}) then {
        ["war", _newsLine, _d get "pos"] call NF_fnc_liveAdd;
    };

    if (!isNil "SX_fnc_event" && {_allObjs isNotEqualTo [] || {_kind in ["recon", "recce", "field"]}}) then {
        private _evKindEnd = switch (_kind) do {
            case "lift": { "airlift" };
            case "cap"; case "cas"; case "destroy": { "strike" };
            case "ambush": { "shooting" };
            default { "raid" };
        };
        [_evKindEnd, _d get "pos", _newsLine, [
            ["side", "WEST"],
            ["objs", _allObjs],
            ["witnesses", [_d get "pos"] call NF_fnc_opWitnessCount],
            ["scale", [1, 2] select (_kind in ["assault", "destroy", "ambush", "defend", "cap", "cas"])],
            ["open", false]
        ]] call SX_fnc_event;
    };

    if ((_d get "side") == "GUER" && {!isNil "NF_cmt"} && {NF_cmt isEqualType createHashMap} && {"strength" in NF_cmt}) then {
        NF_cmt set ["strength", ((NF_cmt get "strength") - 4) max 10];
    };
};

NF_fnc_opSweep = {
    NF_opTrash = NF_opTrash select {
        _x params ["_objs", "_grps", "_t", "_p"];
        private _near = (call NF_fnc_utilPlayers) findIf { alive _x && {_x distance2D _p < 600} } >= 0;
        if (time < _t || {_near && {time < _t + 180}}) then { true } else {
            // живых врагов рядом с игроками не убираем на глазах: дождёмся, пока игроки уйдут
            private _left = false;
            {
                if (!isNull _x) then {
                    {
                        if (!isPlayer _x && {!([_x] call NF_fnc_opIsTeamUnit)}) then {
                            private _u = _x;
                            if (alive _u && {(call NF_fnc_utilPlayers) findIf { _x distance2D _u < 400 } >= 0}) then { _left = true } else { deleteVehicle _u };
                        };
                    } forEach units _x;
                    if (units _x isEqualTo []) then { deleteGroup _x };
                };
            } forEach _grps;
            _x set [1, _grps select { !isNull _x && {units _x isNotEqualTo []} }];
            private _keep = [];
            {
                if (isNull _x) then { continue };
                if (isPlayer _x || {[_x] call NF_fnc_opIsTeamUnit} || {(crew _x) findIf {isPlayer _x || {[_x] call NF_fnc_opIsTeamUnit}} >= 0}) then {
                    _keep pushBack _x;
                } else {
                    if (_x isKindOf "AllVehicles" && {!(_x isKindOf "CAManBase")}) then { deleteVehicleCrew _x };
                    deleteVehicle _x;
                };
            } forEach _objs;
            _x set [0,_keep];
            _keep isNotEqualTo [] || {_left}
        }
    };
};

// ================= доска: авиация и ночь =================
NF_fnc_opOffers = {
    params ["_slot", "_max"];
    private _n = { (_x select 7) == _slot } count NF_jobBoard;
    private _made = 0;
    {
        _x params ["_key", "_title", "_story", "_mode", "_pool", "_pay"];
        if (_n >= _max) exitWith {};
        if (([_key, _mode] call NF_fnc_opSlot) != _slot || {NF_jobBoard findIf { (_x select 1) == _key } >= 0}) then { continue };
        private _t = [_mode, _key] call NF_fnc_opTarget;
        if (_t isEqualTo []) then { continue };
        NF_jobSerial = NF_jobSerial + 1;
        private _id = format ["NF_contract_%1", NF_jobSerial];
        NF_jobBoard pushBack [_id, _key, _title, _story, _t select 1, _pool, _pay, _slot, _slot, time + 1200, _t select 0];
        NF_jobRefs set [_id, objNull];
        _n = _n + 1;
        _made = _made + 1;
        if (canSuspend) then { sleep 0.05 };
    } forEach (NF_jobTypes call BIS_fnc_arrayShuffle);
    if (_made > 0) then { publicVariable "NF_jobBoard" };
    _made
};

NF_fnc_opBoard = {
    call NF_fnc_opSweep;
    private _drop = {
        private _s = _this;
        if (NF_jobBoard findIf { (_x select 7) == _s } >= 0) then { NF_jobBoard = NF_jobBoard select { (_x select 7) != _s }; publicVariable "NF_jobBoard" };
    };
    if ((call NF_fnc_opCraft) isNotEqualTo []) then {
        NF_opPilotT = time;
        if (time > NF_opAirNext) then {
            NF_opAirNext = time + 300;
            if ((["air", 4] call NF_fnc_opOffers) > 0) then { ["Штаб", "Для экипажа есть авиационные задания: «Командное меню» → «Задания»."] call NF_fnc_notify };
        };
    } else { if (time - NF_opPilotT > 150) then { "air" call _drop; NF_opAirNext = 0 } };
    if (call NF_fnc_opNight) then {
        if (time > NF_opNightNext) then {
            NF_opNightNext = time + 480;
            if ((["night", 3] call NF_fnc_opOffers) > 0) then { ["Штаб", "На доске ночные задания."] call NF_fnc_notify };
        };
    } else { "night" call _drop; NF_opNightNext = 0 };
};

["OPS", format ["задания готовы: видов %1, классов %2 из %3", count NF_opDefs, { _x != "" } count values NF_opCls, count NF_opCls]] call NF_fnc_log;
