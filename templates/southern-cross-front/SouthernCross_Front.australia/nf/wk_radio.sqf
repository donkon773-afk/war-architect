// WarKit · рации по дальности. Грузится после nf\net.sqf и до nf\radio.sqf (сервер, HC и клиент).
// Параметр лобби WK_radio: 1 — модель WarKit (по умолчанию), 0 — прежняя физическая модель Напфа (дБм, SNR).
//
// Модель WarKit:
//   — четыре типа раций: 3, 6, 9 и 12 км. В начале у всех бойцов (игроков и ботов) есть стандартная коротковолновая на 3 км;
//     лучшие покупаются в командном меню (вкладка «Южный крест» → «Рации») за очки «инженерные машины».
//   — первые два типа плохо держат помехи: за 500 м до края дальности связь начинает рваться; у 9 и 12 км край — 250 м.
//   — рельеф между рацией и узлом связи режет дальность: тем меньше, чем лучше рация (3 км — до 55 %, 12 км — до 90 %).
//   — РЭБ противника (глушилки, War Kit) и погода тоже режут дальность, слабые рации — сильнее.
//   — рюкзак радиста: сам радист работает минимум на 6 км, а бойцы своей стороны не дальше 2,5 км от радиста получают +2 км:
//     рация на 3 км рядом с радистом бьёт на 5 км (от радиста, стоящего в 2,5 км, это 2,5 + 2 + 3 = 7,5 км), дальше 2,5 км бонус пропадает.
//   — покрытие динамическое: пересчитывается каждые 5 с на клиенте (как и раньше в net.sqf) по положению, рации, рельефу и помехам.
// Узлы связи (вышки, база, опорные узлы, КШМ, мачты) остаются из net.sqf: рация должна дотянуться хотя бы до одного своего узла.
if (!isNil "WK_radioLoaded") exitWith {};
WK_radioLoaded = true;

WK_radio_cfg = createHashMapFromArray [
    // [дальность м, название, край м (где рвётся связь), доля дальности за рельефом, чувствительность к РЭБ, цена очков eng]
    ["tiers", [
        [3000,  "коротковолновая, 3 км",  500, 0.55, 1.00, 0],
        [6000,  "УКВ носимая, 6 км",      500, 0.65, 0.85, 40],
        [9000,  "УКВ усиленная, 9 км",    250, 0.80, 0.60, 90],
        [12000, "цифровая дальняя, 12 км", 250, 0.90, 0.45, 160]
    ]],
    ["packRange",   6000],    // м: собственная дальность радиста с рюкзаком-рацией
    ["packBonus",   2000],    // м: прибавка к дальности бойцов рядом с радистом
    ["packReach",   2500],    // м: радиус действия бонуса радиста
    ["vehTier",     2],       // тип рации в боевой технике (9 км)
    ["giveEvery",   60],      // с: сервер выдаёт стандартную рацию новым бойцам
    ["stationCap",  createHashMapFromArray [["tower", 30000], ["base", 25000], ["town", 18000], ["mobile", 16000], ["march", 9000], ["hq", 14000], ["mast", 14000], ["relay", 10000]]]
];

WK_fnc_radioOn = { (missionNamespace getVariable ["WK_radioModel", 1]) == 1 };

// юнит → номер типа рации 0..3 или -1 (рации нет)
WK_fnc_radioTier = {
    private _u = _this;
    if (isNull _u || {!alive _u}) exitWith { -1 };
    private _v = vehicle _u;
    private _t = _u getVariable ["WK_radio", -1];
    if (_v != _u && {!(_v isKindOf "StaticWeapon")} && {getNumber (configOf _v >> "side") in [0, 1, 2]}) then { _t = _t max (WK_radio_cfg get "vehTier") };
    if (_t < 0 && {_u call NF_fnc_netHasHand}) then { _t = 0 };
    if (_t >= 0 && {!(_u call NF_fnc_netHasHand)} && {_v == _u} && {!((backpack _u) call NF_fnc_netIsPack)}) then { _t = -1 };   // рацию сняли
    _t
};

// юнит → радист? (рюкзак-рация)
WK_fnc_isRadioman = { !isNull _this && {alive _this} && {(backpack _this) call NF_fnc_netIsPack} };

// юнит → [дальность м, номер типа, пояснение]
WK_fnc_radioRange = {
    private _u = _this;
    private _t = _u call WK_fnc_radioTier;
    private _c = WK_radio_cfg;
    if (_t < 0 && {!(_u call WK_fnc_isRadioman)}) exitWith { [0, -1, "нет рации"] };
    private _tiers = _c get "tiers";
    private _r = if (_t >= 0) then { (_tiers select _t) select 0 } else { 0 };
    private _why = if (_t >= 0) then { (_tiers select _t) select 1 } else { "" };
    if (_u call WK_fnc_isRadioman) exitWith {
        private _rr = _r max (_c get "packRange");
        [_rr, _t max 1, "рюкзак радиста"]
    };
    private _side = side group _u;
    private _reach = _c get "packReach";
    private _near = (_u nearEntities ["CAManBase", _reach]) findIf { _x != _u && {side group _x == _side} && {_x call WK_fnc_isRadioman} };
    if (_near >= 0) then { _r = _r + (_c get "packBonus"); _why = _why + ", +2 км от радиста" };
    [_r, _t, _why]
};

// [юнит, позиция узла ASL, вид узла, высота антенны узла] → качество 0..1 по модели WarKit
WK_fnc_linkQ = {
    params ["_u", "_sp", ["_kind", "town"], ["_h", 25]];
    (_u call WK_fnc_radioRange) params ["_r", "_t"];
    if (_r <= 0) exitWith { 0 };
    private _c = WK_radio_cfg;
    private _tier = (_c get "tiers") select (_t max 0);
    _tier params ["", "", "_edge", "_terrK", "_jamK"];
    private _pos = getPosASL (vehicle _u);
    // рельеф: прямая видимость от рации (2 м над землёй) до антенны узла
    if (terrainIntersectASL [_pos vectorAdd [0, 0, 2], _sp vectorAdd [0, 0, _h]]) then { _r = _r * _terrK };
    // помехи РЭБ противника и погода
    private _jam = [_pos, _u call NF_fnc_sideStr] call NF_fnc_netJam;
    _r = _r * (1 - ((_jam / 30) * _jamK min 0.6));
    (call NF_fnc_netWeatherMod) params ["_wx"];
    _r = _r * (0.75 + 0.25 * _wx);
    _r = _r min ((_c get "stationCap") getOrDefault [_kind, 15000]);
    private _d = _pos distance2D _sp;
    if (_d >= _r) exitWith { 0 };
    if (_d <= _r - _edge) exitWith { 0.95 };
    // край дальности: качество падает, слабые рации рвутся
    private _k = (_d - (_r - _edge)) / _edge;     // 0 у начала края, 1 у границы
    if (_edge >= 500 && {random 1 < _k * 0.7}) exitWith { 0 };
    (0.95 - 0.8 * _k) max 0.12
};

// командное меню: строки «Рации»
WK_fnc_radioMenuRows = {
    private _rows = [];
    (player call WK_fnc_radioRange) params ["_r", "_t", "_why"];
    _rows pushBack [format ["Рация: %1 (бьёт на %2 км)", ["нет", _why] select (_r > 0), (round (_r / 100)) / 10], "none", "", "Дальность падает за рельефом, у края и под РЭБ. Рядом с радистом (до 2,5 км) +2 км."];
    {
        _x params ["_range", "_name", "", "", "", "_price"];
        if (_forEachIndex > (_t max 0)) then {
            _rows pushBack [format ["Купить рацию: %1 — %2 «инженерные машины»", _name, _price], "wk_radio", _forEachIndex, "Рация выдаётся вам сразу."];
            _rows pushBack [format ["Рации всей группе: %1 — %2", _name, _price * ({ alive _x } count units group player)], "wk_radio_grp", _forEachIndex, "Рации получат все бойцы вашей группы, включая ботов."];
        };
    } forEach (WK_radio_cfg get "tiers");
    _rows
};

if (isServer) then {
    // [игрок, тип, вся группа] — покупка рации за очки eng
    WK_fnc_radioBuy = {
        params [["_pl", objNull, [objNull]], ["_t", 0, [0]], ["_grp", false, [false]]];
        if (isNull _pl || {!isPlayer _pl} || {isRemoteExecuted && {owner _pl != remoteExecutedOwner}}) exitWith {};
        private _tiers = WK_radio_cfg get "tiers";
        if (_t < 1 || {_t >= count _tiers}) exitWith {};
        private _who = if (_grp) then { (units group _pl) select { alive _x } } else { [_pl] };
        _who = _who select { (_x getVariable ["WK_radio", 0]) < _t };
        if (_who isEqualTo []) exitWith { ["Рация", "У всех уже есть такая или лучше."] remoteExecCall ["NF_fnc_clientNotify", _pl] };
        private _side = _pl call NF_fnc_sideStr;
        private _price = ((_tiers select _t) select 5) * count _who;
        private _have = [_side, "eng"] call NF_fnc_poolGet;
        if (_have < _price) exitWith { ["Рация", format ["Не хватает очков «инженерные машины»: нужно %1, есть %2.", _price, round _have]] remoteExecCall ["NF_fnc_clientNotify", _pl] };
        [_side, "eng", -_price, "рации WarKit"] call NF_fnc_poolAdd;
        { _x setVariable ["WK_radio", _t, true]; if !(_x call NF_fnc_netHasHand) then { _x linkItem "ItemRadio" } } forEach _who;
        ["Рация", format ["Выдано раций «%1»: %2.", (_tiers select _t) select 1, count _who]] remoteExecCall ["NF_fnc_clientNotify", _pl];
    };

    // всем бойцам сторон — стандартная коротковолновая рация (3 км), если рации нет
    WK_radioGive = [] spawn {
        waitUntil { sleep 2; time > 5 };
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            if (call WK_fnc_radioOn) then {
                {
                    if (alive _x && {side group _x in [west, east, resistance]} && {isNil { _x getVariable "WK_radio" }}) then {
                        if !(_x call NF_fnc_netHasHand) then { _x linkItem "ItemRadio" };
                        _x setVariable ["WK_radio", 0, true];
                    };
                } forEach allUnits;
            };
            sleep (WK_radio_cfg get "giveEvery");
        };
    };
};

// параметр лобби (одинаков на всех машинах)
WK_radioModel = if (isNil "SX_fnc_param") then { 1 } else { ["WK_radio", 1] call SX_fnc_param };

if (hasInterface && {!isNil "SX_menuRows"}) then {
    SX_menuRows pushBack { if (call WK_fnc_radioOn) then { call WK_fnc_radioMenuRows } else { [] } };
    SX_menuDo set ["wk_radio", { params ["", "_t"]; [player, _t, false] remoteExec ["WK_fnc_radioBuy", 2] }];
    SX_menuDo set ["wk_radio_grp", { params ["", "_t"]; [player, _t, true] remoteExec ["WK_fnc_radioBuy", 2] }];
};
