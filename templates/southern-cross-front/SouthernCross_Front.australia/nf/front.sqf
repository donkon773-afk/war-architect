// «Южный крест · Фронт» — динамическая линия фронта. Только сервер. Контракт — docs/SOUTHERN_CROSS_FRONT.md.
// Карта делится на клетки (NF_mcfg "cell", 1280 м → сетка 32×32). У каждой клетки суши есть владелец (WEST или EAST).
// Клетка, у которой среди 8 соседей есть клетка противника, — мёртвая зона (полоса шириной около 2,5 км).
// Раз в тик считается сила сторон в клетках (один проход по allUnits), клетки переходят из рук в руки:
//   а) бой: сила в клетке ≥ 2 и вдвое больше силы владельца, клетка граничит со своей (или сила ≥ 8 — глубокий рейд), 2 тика подряд;
//   б) давление: пустая клетка мёртвой зоны уходит к стороне, чья сила в радиусе 3000 м втрое больше (и ≥ 4), 4 тика подряд.
// Города-секторы ядра войны: смена владельца города сдвигает фронт на NF_mcfg "townPush" вокруг него (NF_fnc_frontPush).
// Победа: у стороны осталось меньше NF_mcfg "winShare" суши или её главная база захвачена.
// Данные клеток — плоские массивы длиной N×N, индекс клетки = ix + iy × N. Владелец — код: 0 нет (вода), 1 WEST, 2 EAST, 3 GUER.
// Третья сторона (GUER) участвует во фронте, только если сценарий конструктора это включил (AW_frontSides с "GUER"):
// тогда у неё свои клетки, мёртвая зона на стыке с любой чужой клеткой, захват и победа — против обеих сторон.
if (!isServer) exitWith {};

NF_front_cfg = createHashMapFromArray [
    ["tick",        30],     // с: тик фронта (один перебор allUnits на тик)
    ["step",        5],      // с: шаг цикла — лёгкие проверки (запуск войны, владельцы городов)
    ["landProbe",   400],    // м: клетка — суша, если её центр или хотя бы 2 из 4 точек на таком удалении не вода
    ["wInf",        1],      // сила: пеший боец, пассажир, расчёт стационарного оружия, безоружная машина
    ["wVeh",        3],      // сила: боевая машина с экипажем (за машину, а не за каждого члена экипажа)
    ["wTank",       5],      // сила: основной танк
    ["airAlt",      3],      // м над поверхностью: выше — «в воздухе», силы не даёт
    ["capMin",      2],      // захват клетки боем: сила не меньше…
    ["capRatio",    2],      // …и во столько раз больше силы владельца
    ["raidForce",   8],      // с такой силой клетку берут и без своих соседних клеток (глубокий рейд)
    ["capTicks",    2],      // тиков подряд должно держаться условие захвата
    ["pressRadius", 3000],   // м: давление на пустую клетку мёртвой зоны — считается сила сторон в этом радиусе
    ["pressRatio",  3],      // давление: сила должна быть во столько раз больше…
    ["pressMin",    4],      // …и не меньше этого
    ["pressTicks",  4],      // тиков подряд должно держаться давление
    ["maxFlips",    12],     // не больше стольких переходов клеток за тик (бой — в первую очередь)
    ["alphaSide",   0.16],   // прозрачность маркера клетки стороны
    ["alphaDead",   0.45],   // прозрачность маркера мёртвой зоны
    ["mkBatch",     100],    // маркеров за одну порцию при первом построении
    ["histWindow",  300],    // с: «что изменилось» в сводке — за это время
    ["clusterDist", 4000],   // м: клетки мёртвой зоны ближе этого к центру участка — один участок фронта
    ["townHoldR",   1500],   // м: радиус удержания города-сектора (сдвиг фронта не кроет соседей при шаге секторов 4–5 км)
    ["maxPoints",   12],     // участков в NF_fnc_frontPoints, не больше
    ["textPoints",  4],      // участков фронта в сводке
    ["textMax",     900],    // символов в NF_fnc_frontText, не больше (с 23.11 в тексте ещё и цели наступления)
    ["winAfter",    120],    // с после запуска войны: раньше победу не проверяем
    ["baseHold",    180],    // с: клетка базы у противника и рядом нет своих наземных сил столько подряд — база потеряна
    ["endDelay",    20],     // с от объявления победы до конца миссии
    ["playerSide",  "WEST"], // сторона игрока: её победа — победа в миссии
    ["sideNames",   missionNamespace getVariable ["AW_sideNames", createHashMapFromArray [["WEST", "Коалиция"], ["EAST", "Восточный блок"], ["GUER", "Третья сила"]]]],
    // оружие, которое не делает машину боевой (подстроки имён классов оружия в нижнем регистре)
    ["noWeapon",    ["horn", "smoke", "flare", "laserdesignator", "fake", "dummy"]]
];

// ---------- состояние ----------
NF_gCell    = NF_mcfg get "cell";
NF_gN       = ceil (worldSize / NF_gCell);   // клеток по стороне (32)
NF_gSides   = ["", "WEST", "EAST", "GUER"];  // код владельца → строка стороны
// стороны фронта: коды участников (2 или 3) и их настоящие стороны Arma
NF_gCodes   = [1, 2];
if ("GUER" in (missionNamespace getVariable ["AW_frontSides", []])) then { NF_gCodes = [1, 2, 3] };
NF_gNames   = NF_gCodes apply { NF_gSides select _x };     // ["WEST","EAST"(,"GUER")]
NF_gLand    = [];                            // клетка — суша? (bool)
NF_gOwner   = [];                            // код владельца
NF_gDead    = [];                            // мёртвая зона? (bool)
NF_gCtr     = [];                            // центр клетки [x, y]
NF_gNbr     = [];                            // индексы соседних клеток суши (до 8)
NF_gHold    = [];                            // тиков подряд держится условие захвата боем
NF_gPress   = [];                            // тиков подряд держится давление
NF_gMk      = [];                            // показанное состояние маркера: -1 маркера нет, 1 WEST, 2 EAST, 3 мёртвая зона
NF_gZero    = [];                            // шаблон нулей (копия = чистый счётчик на тик)
NF_gLandIdx = [];                            // индексы клеток суши (включая острова)
NF_gMain    = [];                            // клетка связана сушей с материком? (bool)
NF_gMainIdx = [];                            // индексы клеток материковой суши
NF_gPressOff = [];                           // смещения клеток [dx, dy] в радиусе давления
NF_gCount   = [0, 0, 0, 0];                  // клеток всех владельцев [нет, WEST, EAST, GUER]
NF_gMainCount = [0, 0, 0, 0];                // клеток материка у владельцев [нет, WEST, EAST, GUER]
NF_gVer     = 0;                             // версия линии фронта: растёт при каждом изменении
NF_gPts     = [-1, []];                      // кэш NF_fnc_frontPoints: [версия, точки]
NF_gHist    = [];                            // история: [время, код стороны, сколько клеток взяла]
NF_gWeight  = createHashMap;                 // класс техники → сила (кэш)
NF_gTickN   = 0;                             // номер тика
NF_gAtBase  = [true, true, true];            // на последнем тике у базы были свои наземные силы [WEST, EAST, GUER]
NF_gBaseLost = [-1, -1, -1, -1];             // с какого времени база стороны считается оставленной (по коду стороны)
NF_gOut     = [];                            // коды сторон, выбывших из войны (только при трёх сторонах)
NF_gWarT0   = -1;                            // A3W_t0 партии, для которой уже выставлены владельцы городов
NF_frontShare = createHashMapFromArray (NF_gNames apply { [_x, 1 / count NF_gNames] });
NF_frontTowns = createHashMap;               // имя города → владелец ("WEST"/"EAST"), ведётся этим модулем
{ NF_frontTowns set [_x select 0, _x select 2] } forEach NF_towns;
if (isNil "NF_townHooks") then { NF_townHooks = [] };
if (isNil "NF_winHooks") then { NF_winHooks = [] };
NF_winner = "";
publicVariable "NF_winner";

// ---------- сетка ----------

// позиция [x,y(,z)] или объект → индекс клетки или -1 (вне карты)
NF_fnc_frontIdx = {
    private _p = _this;
    if (_p isEqualType objNull) then { _p = getPosASL _p };
    if !(_p isEqualType [] && {count _p >= 2}) exitWith { -1 };
    private _ix = floor ((_p select 0) / NF_gCell);
    private _iy = floor ((_p select 1) / NF_gCell);
    if (_ix < 0 || {_iy < 0} || {_ix >= NF_gN} || {_iy >= NF_gN}) exitWith { -1 };
    _ix + _iy * NF_gN
};

// позиция → "WEST" | "EAST" | "GUER" | "" (вода или вне карты)
NF_fnc_ownerAt = {
    private _i = _this call NF_fnc_frontIdx;
    if (_i < 0) then { "" } else { NF_gSides select (NF_gOwner select _i) }
};

// позиция → клетка в мёртвой зоне?
NF_fnc_isDead = {
    private _i = _this call NF_fnc_frontIdx;
    _i >= 0 && {NF_gDead select _i}
};

// построение сетки (один раз при загрузке): суша, начальные владельцы по ближайшему городу, соседи
NF_fnc_frontBuild = {
    private _n = NF_gN;
    private _c = NF_gCell;
    private _d = NF_front_cfg get "landProbe";
    private _probe = [[-1, -1], [1, -1], [-1, 1], [1, 1]];
    // Architect War: стартовая линия фронта, нарисованная в конструкторе (AW_frontCells = [[индекс клетки, код стороны], ...];
    // AW_frontN — размер сетки, для которой рисовали). Ненарисованные клетки — по ближайшему городу, как раньше.
    private _paint = createHashMap;
    if ((missionNamespace getVariable ["AW_frontN", -1]) == _n) then {
        { if ((_x select 1) in NF_gCodes) then { _paint set [_x select 0, _x select 1] } } forEach (missionNamespace getVariable ["AW_frontCells", []]);
    } else {
        if ((missionNamespace getVariable ["AW_frontCells", []]) isNotEqualTo []) then {
            diag_log text format ["NF|FRONT|нарисованный фронт пропущен: сетка конструктора %1, сетка карты %2", missionNamespace getVariable ["AW_frontN", -1], _n];
        };
    };
    // У прибрежного аэродрома точка штаба может быть сухой, хотя большая часть клетки покрыта водой.
    private _baseCells = createHashMap;
    {
        private _pos = _x call NF_fnc_basePos;
        if !(surfaceIsWater _pos) then { _baseCells set [_pos call NF_fnc_frontIdx, NF_gSides find _x] };
    } forEach NF_gNames;
    // города: [[x,y], код владельца]; города стороны, которая не участвует во фронте, не в счёт
    private _towns = (NF_towns apply { [_x select 1, NF_gSides find (toUpper (_x select 2))] }) select { (_x select 1) in NF_gCodes };
    for "_iy" from 0 to (_n - 1) do {
        for "_ix" from 0 to (_n - 1) do {
            private _cx = (_ix + 0.5) * _c;
            private _cy = (_iy + 0.5) * _c;
            private _baseOwner = _baseCells getOrDefault [_ix + _iy * _n, 0];
            private _land = _baseOwner > 0 || {!(surfaceIsWater [_cx, _cy])};
            if (!_land) then {
                _land = ({ !(surfaceIsWater [_cx + (_x select 0) * _d, _cy + (_x select 1) * _d]) } count _probe) >= 2;
            };
            private _own = 0;
            if (_land) then {
                private _best = 1e12;
                {
                    private _dd = (_x select 0) distance2D [_cx, _cy];
                    if (_dd < _best) then { _best = _dd; _own = _x select 1 };
                } forEach _towns;
                _own = _paint getOrDefault [_ix + _iy * _n, _own];
                if (_baseOwner > 0) then { _own = _baseOwner };
                NF_gLandIdx pushBack (_ix + _iy * _n);
            };
            NF_gCtr pushBack [_cx, _cy];
            NF_gLand pushBack _land;
            NF_gOwner pushBack _own;
            NF_gDead pushBack false;
            NF_gNbr pushBack [];
            NF_gMain pushBack false;
            NF_gMk pushBack -1;
            NF_gZero pushBack 0;
        };
    };
    // города в нарисованных клетках принадлежат хозяину клетки
    if (count _paint > 0) then {
        {
            private _i = (_x select 1) call NF_fnc_frontIdx;
            if (_i >= 0 && {(NF_gOwner select _i) > 0}) then { NF_frontTowns set [_x select 0, NF_gSides select (NF_gOwner select _i)] };
        } forEach NF_towns;
    };
    NF_gHold = +NF_gZero;
    NF_gPress = +NF_gZero;
    NF_gFW = +NF_gZero;                      // сила WEST в клетках на последнем тике
    NF_gFE = +NF_gZero;                      // сила EAST в клетках на последнем тике
    NF_gFG = +NF_gZero;                      // сила GUER в клетках на последнем тике (при трёх сторонах)
    NF_gF  = [[], NF_gFW, NF_gFE, NF_gFG];   // сила по коду стороны
    // соседи (только суша)
    private _around = [[-1, -1], [0, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [0, 1], [1, 1]];
    {
        private _i = _x;
        private _ix = _i mod _n;
        private _iy = floor (_i / _n);
        private _nb = [];
        {
            private _jx = _ix + (_x select 0);
            private _jy = _iy + (_x select 1);
            if (_jx >= 0 && {_jy >= 0} && {_jx < _n} && {_jy < _n}) then {
                private _j = _jx + _jy * _n;
                if (NF_gLand select _j) then { _nb pushBack _j };
            };
        } forEach _around;
        NF_gNbr set [_i, _nb];
    } forEach NF_gLandIdx;
    // материк (самая крупная связная область суши): Тасмания и мелкие острова в расчёте доли победы не участвуют
    private _seen = +NF_gZero;
    private _bestComp = [];
    {
        if ((_seen select _x) == 0) then {
            private _comp = [];
            private _q = [_x];
            _seen set [_x, 1];
            private _head = 0;
            while { _head < count _q } do {
                private _cur = _q select _head;
                _head = _head + 1;
                _comp pushBack _cur;
                {
                    if ((_seen select _x) == 0) then {
                        _seen set [_x, 1];
                        _q pushBack _x;
                    };
                } forEach (NF_gNbr select _cur);
            };
            if (count _comp > count _bestComp) then { _bestComp = _comp };
        };
    } forEach NF_gLandIdx;
    NF_gMainIdx = _bestComp;
    { NF_gMain set [_x, true] } forEach NF_gMainIdx;

    // смещения клеток, чьи центры лежат в радиусе давления
    private _r = NF_front_cfg get "pressRadius";
    private _k = ceil (_r / _c);
    for "_dy" from -_k to _k do {
        for "_dx" from -_k to _k do {
            if ((_dx * _dx + _dy * _dy) * _c * _c <= _r * _r) then { NF_gPressOff pushBack [_dx, _dy] };
        };
    };
};

// ---------- маркеры ----------

// [индекс клетки, состояние 1|2|3|4] — перекрасить маркер клетки: 1–3 владелец, 4 мёртвая зона (последняя команда глобальная: рассылает всё состояние разом)
NF_fnc_frontMarkSet = {
    params ["_i", "_st"];
    private _mk = format ["NF_c_%1_%2", _i mod NF_gN, floor (_i / NF_gN)];
    if (_st == 4) then {
        _mk setMarkerColorLocal "ColorBlack";
        _mk setMarkerBrushLocal "FDiagonal";
        _mk setMarkerAlpha (NF_front_cfg get "alphaDead");
    } else {
        _mk setMarkerColorLocal (["ColorGrey", "ColorWEST", "ColorEAST", "ColorGUER"] select _st);
        _mk setMarkerBrushLocal "Solid";
        _mk setMarkerAlpha (NF_front_cfg get "alphaSide");
    };
    NF_gMk set [_i, _st];
};

// [индекс клетки] — создать маркер клетки суши
NF_fnc_frontMarkCreate = {
    params ["_i"];
    private _mk = format ["NF_c_%1_%2", _i mod NF_gN, floor (_i / NF_gN)];
    createMarkerLocal [_mk, NF_gCtr select _i];
    _mk setMarkerShapeLocal "RECTANGLE";
    _mk setMarkerSizeLocal [NF_gCell / 2, NF_gCell / 2];
    [_i, if (NF_gDead select _i) then { 4 } else { NF_gOwner select _i }] call NF_fnc_frontMarkSet;
};

// обновить только изменившиеся маркеры (клетки без маркера пропускаются)
NF_fnc_frontMarkers = {
    {
        private _shown = NF_gMk select _x;
        if (_shown >= 0) then {
            private _st = if (NF_gDead select _x) then { 4 } else { NF_gOwner select _x };
            if (_st != _shown) then { [_x, _st] call NF_fnc_frontMarkSet };
        };
    } forEach NF_gLandIdx;
};

// При захвате меняются только сама клетка и её восемь соседей.
NF_fnc_frontCellsChanged = {
    params ["_affected"];
    {
        private _i = _x;
        private _side = NF_gOwner select _i;
        private _nb = NF_gNbr select _i;
        // мёртвая зона: рядом клетка любой другой стороны (вода — код 0 — не в счёт)
        private _dead = _nb findIf { private _o = NF_gOwner select _x; _o > 0 && {_o != _side} } >= 0;
        NF_gDead set [_i,_dead];
        // При поиске расстояния внутренние клетки сплошной территории никогда не ближайшие.
        {
            if (_x == _side && {count _nb < 8 || {_nb findIf {(NF_gOwner select _x) != _side} >= 0}}) then {
                (NF_frontEdges select _x) set [_i,true];
            } else { (NF_frontEdges select _x) deleteAt _i };
        } forEach NF_gCodes;
        private _shown = NF_gMk select _i;
        private _st = [_side,4] select _dead;
        if (_shown >= 0 && {_shown != _st}) then { [_i,_st] call NF_fnc_frontMarkSet };
    } forEach _affected;
    private _main = (count NF_gMainIdx) max 1;
    NF_frontShare = createHashMapFromArray (NF_gCodes apply { [NF_gSides select _x, (NF_gMainCount select _x) / _main] });
    NF_gVer = NF_gVer + 1;
};

// Полный проход нужен при построении и после загрузки из save.sqf.
NF_fnc_frontRefresh = {
    NF_frontEdges = [createHashMap,createHashMap,createHashMap,createHashMap];
    NF_gCount = [0,0,0,0];
    NF_gMainCount = [0,0,0,0];
    {
        private _s = NF_gOwner select _x;
        NF_gCount set [_s, (NF_gCount select _s) + 1];
        if (NF_gMain select _x) then { NF_gMainCount set [_s, (NF_gMainCount select _s) + 1] };
    } forEach NF_gLandIdx;
    [NF_gLandIdx] call NF_fnc_frontCellsChanged;
};

NF_fnc_frontFlip = {
    params ["_i","_side","_affected"];
    private _old = NF_gOwner select _i;
    NF_gCount set [_old,(NF_gCount select _old) - 1];
    NF_gCount set [_side,(NF_gCount select _side) + 1];
    if (NF_gMain select _i) then {
        NF_gMainCount set [_old,(NF_gMainCount select _old) - 1];
        NF_gMainCount set [_side,(NF_gMainCount select _side) + 1];
    };
    NF_gOwner set [_i,_side];
    _affected pushBack _i;
    _affected append (NF_gNbr select _i);
};

// ---------- сила ----------

// класс техники → есть ли настоящее оружие (гудки, дымы, ловушки и целеуказатели не в счёт)
NF_fnc_frontArmed = {
    private _cfg = configFile >> "CfgVehicles" >> _this;
    private _weapons = [];
    _weapons append (getArray (_cfg >> "weapons"));
    // башни всех уровней: у части танков и БМП модов главное орудие сидит во вложенной башне
    private _turrets = configProperties [_cfg >> "Turrets", "isClass _x", true];
    private _guard = 0;
    while { _turrets isNotEqualTo [] && {_guard < 40} } do {
        _guard = _guard + 1;
        private _t = _turrets deleteAt 0;
        _weapons append (getArray (_t >> "weapons"));
        _turrets append (configProperties [_t >> "Turrets", "isClass _x", true]);
    };
    private _skip = NF_front_cfg get "noWeapon";
    (_weapons findIf {
        private _w = toLower _x;
        (_skip findIf { (_w find _x) >= 0 }) < 0
    }) >= 0
};

// класс техники → сила за машину (кэш): танк 5, боевая машина 3, прочее 1
NF_fnc_frontWeight = {
    private _cls = _this;
    private _w = NF_gWeight getOrDefault [_cls, -1];
    if (_w >= 0) exitWith { _w };
    _w = NF_front_cfg get "wInf";
    if (!(_cls isKindOf "StaticWeapon") && {!(_cls isKindOf "Air")} && {_cls call NF_fnc_frontArmed}) then {
        _w = NF_front_cfg get "wVeh";
        if (_cls isKindOf "Tank") then {
            // «основной танк» определяет экономика (тяжёлая БТ); без неё — по броне
            private _heavy = if (isNil "NF_fnc_poolOf") then {
                getNumber (configFile >> "CfgVehicles" >> _cls >> "armor") >= 550
            } else {
                ([_cls, "armor"] call NF_fnc_poolOf) == "heavy"
            };
            if (_heavy) then { _w = NF_front_cfg get "wTank" };
        };
    };
    NF_gWeight set [_cls, _w];
    _w
};

// ---------- публичные функции контракта ----------

// [pos, sideStr] → м до ближайшей клетки противника (0 — позиция уже в клетке противника)
NF_fnc_frontDist = {
    params [["_pos", [0, 0], [[], objNull]], ["_side", "", [""]]];
    if (_pos isEqualType objNull) then { _pos = getPosASL _pos };
    private _s = NF_gSides find (toUpper _side);
    if (_s < 1 || {count _pos < 2}) exitWith { 0 };
    private _i = _pos call NF_fnc_frontIdx;
    if (_i < 0 || {(NF_gOwner select _i) != _s}) exitWith { 0 };
    private _bestSquared = 1e18;
    {
        private _center = NF_gCtr select _x;
        private _dx = ((abs ((_pos select 0) - (_center select 0))) - NF_gCell / 2) max 0;
        private _dy = ((abs ((_pos select 1) - (_center select 1))) - NF_gCell / 2) max 0;
        _bestSquared = _bestSquared min (_dx * _dx + _dy * _dy);
    } forEach (flatten ((NF_gCodes - [_s]) apply { keys (NF_frontEdges select _x) }));
    if (_bestSquared >= 1e18) exitWith {worldSize * 2};
    sqrt _bestSquared
};

// [] → до 12 точек [x,y] вдоль фронта: центры участков мёртвой зоны (крупные участки — первыми)
NF_fnc_frontPoints = {
    if ((NF_gPts select 0) == NF_gVer) exitWith { +(NF_gPts select 1) };
    private _ver = NF_gVer;
    private _r = NF_front_cfg get "clusterDist";
    private _cl = [];                                      // участок: [сумма x, сумма y, число клеток, [индексы клеток]]
    {
        if (NF_gDead select _x) then {
            private _i = _x;
            private _p = NF_gCtr select _i;
            private _k = _cl findIf { ([(_x select 0) / (_x select 2), (_x select 1) / (_x select 2)] distance2D _p) < _r };
            if (_k < 0) then {
                _cl pushBack [_p select 0, _p select 1, 1, [_i]];
            } else {
                private _c = _cl select _k;
                _c set [0, (_c select 0) + (_p select 0)];
                _c set [1, (_c select 1) + (_p select 1)];
                _c set [2, (_c select 2) + 1];
                (_c select 3) pushBack _i;
            };
        };
    } forEach NF_gLandIdx;
    private _keys = [];
    { _keys pushBack [_x select 2, _forEachIndex] } forEach _cl;
    _keys sort false;
    private _out = [];
    {
        private _c = _cl select (_x select 1);
        private _ctr = [(_c select 0) / (_c select 2), (_c select 1) / (_c select 2)];
        // точка участка — центр его клетки, ближайшей к середине (середина может попасть в воду)
        private _bi = (_c select 3) select 0;
        private _bd = 1e9;
        {
            private _dd = (NF_gCtr select _x) distance2D _ctr;
            if (_dd < _bd) then { _bd = _dd; _bi = _x };
        } forEach (_c select 3);
        _out pushBack +(NF_gCtr select _bi);
    } forEach (_keys select [0, NF_front_cfg get "maxPoints"]);
    NF_gPts = [_ver, _out];
    +_out
};

// [центр, радиус, sideStr, причина] → отдать стороне клетки суши в радиусе, кроме клеток, где противник сейчас
// сильнее (его сила ≥ 2 и больше силы захватившего). Возвращает число перешедших клеток.
NF_fnc_frontPush = {
    params [["_center", [0, 0], [[], objNull]], ["_radius", 0, [0]], ["_side", "", [""]], ["_reason", "", [""]]];
    if (_center isEqualType objNull) then { _center = getPosASL _center };
    private _s = NF_gSides find (toUpper _side);
    if (_s < 1 || {count _center < 2}) exitWith { 0 };
    private _moved = 0;
    private _affected = [];
    isNil {
        private _fMine = NF_gF select _s;
        private _foes = (NF_gCodes - [_s]) apply { NF_gF select _x };
        private _min = NF_front_cfg get "capMin";
        {
            if ((NF_gOwner select _x) != _s && {((NF_gCtr select _x) distance2D _center) <= _radius}) then {
                private _ci = _x;
                private _ff = 0;
                { _ff = _ff max (_x param [_ci, 0]) } forEach _foes;
                if !(_ff >= _min && {_ff > (_fMine param [_x, 0])}) then {
                    [_x,_s,_affected] call NF_fnc_frontFlip;
                    NF_gHold set [_x, 0];
                    NF_gPress set [_x, 0];
                    _moved = _moved + 1;
                };
            };
        } forEach NF_gLandIdx;
        if (_moved > 0) then {
            NF_gHist pushBack [time, _s, _moved];
            [_affected arrayIntersect _affected] call NF_fnc_frontCellsChanged;
        };
    };
    ["FRONT", format ["сдвиг фронта (%1): стороне %2 перешло клеток %3 в радиусе %4 м, центр %5", _reason, toUpper _side, _moved, round _radius, _center call NF_fnc_placeName]] call NF_fnc_log;
    _moved
};

// sideStr → текст для сводки генерала: доли суши, участки фронта, изменения за 5 минут, города сторон
NF_fnc_frontText = {
    private _side = toUpper _this;
    private _foe = _side call NF_fnc_enemyOf;
    private _s = NF_gSides find _side;
    private _pct = { str (round (100 * (NF_frontShare getOrDefault [_this, 0]))) + "%" };
    private _parts = [if (count NF_gCodes > 2) then {
        format ["Территория: ваша (%1) %2; %3.", _side, _side call _pct, ((NF_gNames - [_side]) apply { format ["%1 %2", _x, _x call _pct] }) joinString ", "]
    } else {
        format ["Территория: ваша (%1) %2, противника (%3) %4.", _side, _side call _pct, _foe, _foe call _pct]
    }];
    // участки фронта
    private _pts = ([] call NF_fnc_frontPoints) select [0, NF_front_cfg get "textPoints"];
    if (_pts isEqualTo []) then {
        _parts pushBack "Соприкосновения с противником нет.";
    } else {
        _parts pushBack format ["Участки фронта (мёртвая зона): %1.", (_pts apply {
            format ["%1 [%2,%3]", _x call NF_fnc_placeName, (round ((_x select 0) / 100)) * 100, (round ((_x select 1) / 100)) * 100]
        }) joinString "; "];
    };
    // цели наступления: города противника, ближайшие к линии (первый прогон 23.11: за 55 минут три приказа attack на восьмерых
    // командиров — без названной цели нейросети сидели в обороне, и фронт стоял)
    private _tg = [];
    {
        private _tw = NF_frontTowns getOrDefault [_x select 0, _x select 2];
        if ((_x param [3, false]) && {_tw != _side} && {_tw in NF_gNames}) then {
            _tg pushBack [[_x select 1, _tw] call NF_fnc_frontDist, _x select 0, _x select 1];
        };
    } forEach NF_towns;
    _tg sort true;
    if (_tg isNotEqualTo []) then {
        _parts pushBack format ["ЦЕЛИ НАСТУПЛЕНИЯ (города противника у линии): %1.", ((_tg select [0, 3]) apply {
            format ["%1 [%2,%3] — %4 км за линией", _x select 1, (_x select 2) select 0, (_x select 2) select 1, (round ((_x select 0) / 100)) / 10]
        }) joinString "; "];
    };
    // изменения за последние минуты
    private _win = NF_front_cfg get "histWindow";
    private _got = [0, 0, 0, 0];
    { if (time - (_x select 0) <= _win) then { _got set [_x select 1, (_got select (_x select 1)) + (_x select 2)] } } forEach NF_gHist;
    private _mine = if (_s > 0) then { _got select _s } else { 0 };
    private _theirs = 0;
    { if (_x != _s) then { _theirs = _theirs + (_got select _x) } } forEach NF_gCodes;
    if (_mine + _theirs == 0) then {
        _parts pushBack format ["За %1 мин линия не менялась: её двигает только наступление — attack по городу-цели или move наземной группы в клетку мёртвой зоны.", round (_win / 60)];
    } else {
        _parts pushBack format ["За %1 мин: вы взяли клеток %2, противник %3.", round (_win / 60), _mine, _theirs];
    };
    // города-секторы
    private _my = [];
    private _their = [];
    {
        if (_x param [3, false]) then {
            if ((NF_frontTowns getOrDefault [_x select 0, _x select 2]) == _side) then { _my pushBack (_x select 0) } else { _their pushBack (_x select 0) };
        };
    } forEach NF_towns;
    _parts pushBack format ["Города: ваши — %1; противника — %2.",
        if (_my isEqualTo []) then { "нет" } else { _my joinString ", " },
        if (_their isEqualTo []) then { "нет" } else { _their joinString ", " }];
    // обрезка по символам (toArray — по символам, а не по байтам)
    private _txt = _parts joinString " ";
    private _chars = toArray _txt;
    private _max = NF_front_cfg get "textMax";
    if (count _chars > _max) then { _txt = (toString (_chars select [0, _max - 1])) + "…" };
    _txt
};

// ---------- тик фронта ----------

NF_fnc_frontTick = {
    NF_gTickN = NF_gTickN + 1;
    private _tn = NF_gTickN;
    private _n = NF_gN;
    private _c = NF_gCell;
    private _fW = +NF_gZero;
    private _fE = +NF_gZero;
    private _fG = +NF_gZero;
    private _fs = [_fW, _fE, _fG];
    private _alt = NF_front_cfg get "airAlt";
    private _wInf = NF_front_cfg get "wInf";
    private _bases = ["WEST" call NF_fnc_basePos, "EAST" call NF_fnc_basePos, "GUER" call NF_fnc_basePos];
    private _bR = NF_mcfg get "baseRadius";
    private _atBase = [false, false, false];
    private _sideObjs = [SX_sideW, SX_sideE, [sideUnknown, SX_sideG] select (3 in NF_gCodes)];

    // один проход по юнитам: сила сторон по клеткам (только на земле) и присутствие у своей базы
    {
        private _u = _x;
        if (alive _u && {!captive _u}) then {
            private _sn = _sideObjs find (side group _u);
            if (_sn >= 0) then {
                private _v = vehicle _u;
                private _w = 0;
                if (_v isEqualTo _u) then {
                    _w = _wInf;                                       // пеший
                } else {
                    if ((_v getCargoIndex _u) >= 0) then {
                        _w = _wInf;                                   // пассажир считается как пеший
                    } else {
                        // экипаж: машина считается один раз за тик
                        if ((_v getVariable ["NF_ft", -1]) != _tn) then {
                            _v setVariable ["NF_ft", _tn];
                            _w = (typeOf _v) call NF_fnc_frontWeight;
                        };
                    };
                };
                if (_w > 0 && {((getPos _v) select 2) < _alt}) then {
                    private _p = getPosASL _v;
                    private _ix = floor ((_p select 0) / _c);
                    private _iy = floor ((_p select 1) / _c);
                    if (_ix >= 0 && {_iy >= 0} && {_ix < _n} && {_iy < _n}) then {
                        private _i = _ix + _iy * _n;
                        private _f = _fs select _sn;
                        _f set [_i, (_f select _i) + _w];
                    };
                    if (!(_atBase select _sn) && {(_p distance2D (_bases select _sn)) < _bR}) then { _atBase set [_sn, true] };
                };
            };
        };
    } forEach allUnits;

    // правила перехода клеток
    private _capMin = NF_front_cfg get "capMin";
    private _capRatio = NF_front_cfg get "capRatio";
    private _raid = NF_front_cfg get "raidForce";
    private _capTicks = NF_front_cfg get "capTicks";
    private _pressMin = NF_front_cfg get "pressMin";
    private _pressRatio = NF_front_cfg get "pressRatio";
    private _pressTicks = NF_front_cfg get "pressTicks";
    private _own = NF_gOwner;
    private _newHold = +NF_gZero;
    private _newPress = +NF_gZero;
    private _flips = [];                                              // [0 бой | 1 давление, индекс клетки, новый владелец]
    {
        private _i = _x;
        private _o = _own select _i;
        if (_o > 0) then {
            // наступающий — самая сильная в клетке из чужих сторон (при трёх сторонах их две)
            private _fOwn = _fs select (_o - 1);
            private _e = 0;
            private _fe = 0;
            { if (_x != _o) then { private _v = (_fs select (_x - 1)) select _i; if (_v > _fe) then { _fe = _v; _e = _x } } } forEach NF_gCodes;
            if (_e == 0) then { _e = (NF_gCodes - [_o]) select 0 };
            private _fFoe = _fs select (_e - 1);
            private _fo = _fOwn select _i;
            if (_fe >= _capMin && {_fe >= _capRatio * _fo}) then {
                // (а) бой: клетка граничит с клеткой наступающего или его сила достаточна для глубокого рейда
                if (_fe >= _raid || {((NF_gNbr select _i) findIf { (_own select _x) == _e }) >= 0}) then {
                    private _h = (NF_gHold select _i) + 1;
                    _newHold set [_i, _h];
                    if (_h >= _capTicks) then { _flips pushBack [0, _i, _e] };
                };
            } else {
                // (б) давление: пустая клетка мёртвой зоны, вокруг которой противник втрое сильнее
                if (_fo == 0 && {_fe == 0} && {NF_gDead select _i}) then {
                    private _ix = _i mod _n;
                    private _iy = floor (_i / _n);
                    private _so = 0;
                    private _sAll = [0, 0, 0, 0];
                    {
                        private _jx = _ix + (_x select 0);
                        private _jy = _iy + (_x select 1);
                        if (_jx >= 0 && {_jy >= 0} && {_jx < _n} && {_jy < _n}) then {
                            private _j = _jx + _jy * _n;
                            _so = _so + (_fOwn select _j);
                            { if (_x != _o) then { _sAll set [_x, (_sAll select _x) + ((_fs select (_x - 1)) select _j)] } } forEach NF_gCodes;
                        };
                    } forEach NF_gPressOff;
                    // давит сильнейшая из чужих сторон
                    private _se = 0;
                    { if (_x != _o && {(_sAll select _x) > _se}) then { _se = _sAll select _x; _e = _x } } forEach NF_gCodes;
                    if (_se >= _pressMin && {_se >= _pressRatio * _so}) then {
                        private _h = (NF_gPress select _i) + 1;
                        _newPress set [_i, _h];
                        if (_h >= _pressTicks) then { _flips pushBack [1, _i, _e] };
                    };
                };
            };
        };
    } forEach NF_gLandIdx;
    _flips sort true;                                                 // бой раньше давления
    _flips = _flips select [0, NF_front_cfg get "maxFlips"];          // остальные сохранят счётчик и перейдут следующим тиком

    // применение — атомарно (NF_fnc_frontPush может прийти из unscheduled-кода)
    private _done = [0, 0, 0, 0];
    private _affected = [];
    isNil {
        {
            _x params ["", "_i", "_e"];
            if ((NF_gOwner select _i) != _e) then {
                [_i,_e,_affected] call NF_fnc_frontFlip;
                _newHold set [_i, 0];
                _newPress set [_i, 0];
                _done set [_e, (_done select _e) + 1];
            };
        } forEach _flips;
        NF_gHold = _newHold;
        NF_gPress = _newPress;
        NF_gFW = _fW;
        NF_gFE = _fE;
        NF_gFG = _fG;
        NF_gF = [[], _fW, _fE, _fG];
        NF_gAtBase = _atBase;
        private _win = NF_front_cfg get "histWindow";
        NF_gHist = NF_gHist select { time - (_x select 0) <= _win };
        if ((_done select 1) + (_done select 2) + (_done select 3) > 0) then {
            { if ((_done select _x) > 0) then { NF_gHist pushBack [time, _x, _done select _x] } } forEach NF_gCodes;
            [_affected arrayIntersect _affected] call NF_fnc_frontCellsChanged;
        };
    };
    if ((_done select 1) + (_done select 2) + (_done select 3) > 0) then {
        ["FRONT", format ["тик %1: WEST взял клеток %2, EAST %3, GUER %4; материк WEST %5, EAST %6, GUER %7 (клеток)", _tn, _done select 1, _done select 2, _done select 3, NF_gMainCount select 1, NF_gMainCount select 2, NF_gMainCount select 3]] call NF_fnc_log;
    };
    if (NF_gVer != (missionNamespace getVariable ["NF_frontShareSent",-1])) then {
        publicVariable "NF_frontShare";
        NF_frontShareSent = NF_gVer;
    };
    call NF_fnc_frontWinCheck;
};

// ---------- города-секторы ядра ----------

// Шаг цикла: при запуске войны один раз выставить владельцев секторов; дальше ловить смену владельца города.
NF_fnc_frontTowns = {
    if !(call NF_fnc_warOn) exitWith {};
    private _t0 = missionNamespace getVariable ["A3W_t0", -1];
    if (_t0 != NF_gWarT0) then {
        // новая партия: владельцы секторов — как у городов сейчас (на старте миссии — из NF_towns)
        private _set = 0;
        isNil {
            NF_gWarT0 = _t0;
            {
                private _sec = _x;
                _sec params [["_nm", "", [""]], ["_p", [0, 0], [[]]]];
                private _o = NF_frontTowns getOrDefault [_nm, ""];
                if (_o == "") then {
                    _o = _p call NF_fnc_ownerAt;                      // сектор не из NF_towns — по клетке фронта
                    NF_frontTowns set [_nm, _o];
                };
                if (_o != "") then {
                    _sec set [3, _o];
                    private _col = A3W_colors getOrDefault [_o, "ColorGrey"];
                    { if (_x isEqualType "" && {_x != ""}) then { _x setMarkerColor _col } } forEach [_sec param [5, ""], _sec param [6, ""]];
                    _set = _set + 1;
                };
            } forEach A3W_sectors;
        };
        ["FRONT", format ["война запущена: владельцы выставлены у %1 секторов из %2", _set, count A3W_sectors]] call NF_fnc_log;
    };
    // смена владельца города ядром
    private _changes = [];
    isNil {
        {
            _x params [["_nm", "", [""]], ["_p", [0, 0], [[]]], "", ["_o", "", [""]]];
            private _old = NF_frontTowns getOrDefault [_nm, ""];
            if (_o in NF_gNames && {_o != _old}) then {
                NF_frontTowns set [_nm, _o];
                _changes pushBack [_nm, +_p, _o, _old];
            };
        } forEach A3W_sectors;
    };
    private _foeSecs = [];
    {
        private _nm = _x select 0;
        if (_x param [3, false]) then {
            _foeSecs pushBack [_nm, _x select 1, NF_frontTowns getOrDefault [_nm, _x select 2]];
        };
    } forEach NF_towns;
    private _holdR = NF_front_cfg get "townHoldR";
    {
        _x params ["_nm", "_p", "_new", "_old"];
        private _r = NF_mcfg get "townPush";
        {
            _x params ["_snm", "_sp", "_so"];
            if (_snm != _nm && {_so == _old}) then {
                private _d = (_p distance2D _sp) - _holdR;
                if (_d > NF_gCell && {_d < _r}) then { _r = _d };
            };
        } forEach _foeSecs;
        private _cells = [_p, _r, _new, format ["город %1", _nm]] call NF_fnc_frontPush;
        private _txt = format ["Город %1 взят стороной %2: фронт вокруг него сдвинут на %3 км (клеток перешло: %4)", _nm, _new, (round (_r / 100)) / 10, _cells];
        { [_x, _txt] call NF_fnc_eventSide } forEach NF_gNames;
        { if (_x isEqualType {}) then { [_nm, _new, _old] call _x } } forEach NF_townHooks;
        ["Линия фронта", format ["%1: взят город %2. Фронт вокруг него сдвинут.", (NF_front_cfg get "sideNames") getOrDefault [_new, _new], _nm]] call NF_fnc_notify;
        ["FRONT", format ["город %1: %2 → %3, клеток перешло %4", _nm, _old, _new, _cells]] call NF_fnc_log;
    } forEach _changes;
};

// ---------- победа ----------

// [сторона-победитель, причина]
NF_fnc_frontWin = {
    params ["_side", "_why"];
    if (NF_winner != "") exitWith {};
    NF_winner = _side;
    publicVariable "NF_winner";
    ["WIN", format ["победа %1: %2", _side, _why]] call NF_fnc_log;
    { [_x, format ["ВОЙНА ОКОНЧЕНА: победа %1 (%2)", _side, _why]] call NF_fnc_eventSide } forEach NF_gNames;
    ["Война окончена", format ["Победа: %1. %2", (NF_front_cfg get "sideNames") getOrDefault [_side, _side], _why]] call NF_fnc_notify;
    { if (_x isEqualType {}) then { [_side] call _x } } forEach NF_winHooks;
    [_side == (NF_front_cfg get "playerSide")] spawn {
        params ["_win"];
        sleep (NF_front_cfg get "endDelay");
        if (_win) then {
            ["end1", true] remoteExec ["BIS_fnc_endMission", 0];
        } else {
            ["loser", false] remoteExec ["BIS_fnc_endMission", 0];
        };
    };
};

// проверка победы (раз в тик): доля суши и главная база.
// Сторона выбывает, если у неё осталось меньше winShare суши или её главная база в чужой клетке без своих наземных сил baseHold с.
// Две стороны: выбыла одна — победила другая. Три стороны: выбывшая выходит из войны (её клетки остаются, пока их не возьмут);
// победа — у последней оставшейся; выбыла сторона игроков — поражение сразу.
NF_fnc_frontWinCheck = {
    if (NF_winner != "" || {!(call NF_fnc_warOn)}) exitWith {};
    if (time - (missionNamespace getVariable ["A3W_t0", time]) < (NF_front_cfg get "winAfter")) exitWith {};
    private _hold = NF_front_cfg get "baseHold";
    private _alive = NF_gCodes - NF_gOut;
    {
        private _s = _x;
        private _name = NF_gSides select _s;
        private _why = "";
        if ((NF_frontShare getOrDefault [_name, 0]) < (NF_mcfg get "winShare")) then {
            _why = format ["у стороны %1 осталось меньше %2 территории", _name, str (round (100 * (NF_mcfg get "winShare"))) + "%"];
        } else {
            private _bi = (_name call NF_fnc_basePos) call NF_fnc_frontIdx;
            private _bo = if (_bi >= 0) then { NF_gOwner select _bi } else { 0 };
            private _lost = _bo > 0 && {_bo != _s} && {!(NF_gAtBase select (_s - 1))};
            if (_lost) then {
                if ((NF_gBaseLost select _s) < 0) then {
                    NF_gBaseLost set [_s, time];
                    ["FRONT", format ["главная база %1 в чужой клетке и без своих наземных сил: отсчёт %2 с", _name, _hold]] call NF_fnc_log;
                    [_name, format ["ГЛАВНАЯ БАЗА в руках противника и без наших наземных сил: через %1 с она будет потеряна — верните войска на базу", _hold]] call NF_fnc_eventSide;
                };
                if (time - (NF_gBaseLost select _s) >= _hold) then { _why = format ["главная база стороны %1 захвачена", _name] };
            } else {
                if ((NF_gBaseLost select _s) >= 0) then {
                    NF_gBaseLost set [_s, -1];
                    ["FRONT", format ["главная база %1 снова удерживается", _name]] call NF_fnc_log;
                };
            };
        };
        if (_why != "") then {
            NF_gOut pushBackUnique _s;
            ["FRONT", format ["сторона %1 выбыла: %2", _name, _why]] call NF_fnc_log;
            if (count NF_gCodes > 2) then {
                private _txt = format ["%1 выходит из войны: %2.", (NF_front_cfg get "sideNames") getOrDefault [_name, _name], _why];
                { [_x, _txt] call NF_fnc_eventSide } forEach NF_gNames;
                ["Линия фронта", _txt] call NF_fnc_notify;
            };
            missionNamespace setVariable ["NF_frontWhy", _why];
        };
    } forEach _alive;
    private _left = NF_gCodes - NF_gOut;
    private _why = missionNamespace getVariable ["NF_frontWhy", ""];
    private _player = NF_gSides find (NF_front_cfg get "playerSide");
    call {
        if (count _left == 1) exitWith { [NF_gSides select (_left select 0), _why] call NF_fnc_frontWin };
        if (_left isEqualTo []) exitWith { [NF_gSides select ((NF_gCodes - [_player]) select 0), _why] call NF_fnc_frontWin };
        // три стороны: игроки выбыли — поражение, победу записываем сильнейшей из оставшихся
        if (_player in NF_gOut) exitWith {
            private _best = _left select 0;
            { if ((NF_gMainCount select _x) > (NF_gMainCount select _best)) then { _best = _x } } forEach _left;
            [NF_gSides select _best, _why] call NF_fnc_frontWin;
        };
    };
};

// ---------- запуск ----------

call NF_fnc_frontBuild;
call NF_fnc_frontRefresh;
["FRONT", format ["сетка %1×%1 по %2 м: суши %3 клеток (материк %4), WEST %5, EAST %6, GUER %7; стороны фронта %8", NF_gN, NF_gCell, count NF_gLandIdx, count NF_gMainIdx, NF_gMainCount select 1, NF_gMainCount select 2, NF_gMainCount select 3, NF_gNames]] call NF_fnc_log;

// один цикл: при повторной загрузке файла прежний завершается
if (!isNil "NF_frontH") then { terminate NF_frontH };
NF_frontH = [] spawn {
    // первое построение маркеров — порциями, чтобы не было рывка на старте
    private _batch = (NF_front_cfg get "mkBatch") max 1;
    {
        [_x] call NF_fnc_frontMarkCreate;
        if ((_forEachIndex + 1) mod _batch == 0) then { sleep 1 };
    } forEach NF_gLandIdx;
    isNil { call NF_fnc_frontMarkers };                               // клетки, сменившие состояние за время построения
    publicVariable "NF_frontShare";
    ["FRONT", format ["маркеры клеток построены: %1", count NF_gLandIdx]] call NF_fnc_log;

    private _step = (NF_front_cfg get "step") max 5;
    private _next = time + (NF_front_cfg get "tick");
    while {NF_winner == ""} do {
        sleep _step;
        call NF_fnc_frontTowns;
        if (time >= _next) then {
            _next = time + ((NF_front_cfg get "tick") max 10);
            call NF_fnc_frontTick;
        };
    };
};
