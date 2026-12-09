// «Южный крест · Фронт» — корабли из официальных DLC (грузится после sx\naval.sqf на всех машинах; ведёт сервер).
//   Jets: эсминец USS Liberty (Land_Destroyer_01_base_F) и авианосец USS Freedom (Land_Carrier_01_base_F) — неподвижные
//         составные корабли (корпус собирает BIS_fnc_Destroyer01Init / BIS_fnc_Carrier01Init). Своего оружия у них нет: миссия ставит
//         на палубу эсминца артустановку Mk45 Hammer (B_Ship_Gun_01_F) и пусковую Mk41 (B_Ship_MRLS_01_F), точку палубы находит
//         лучом сверху вниз. Флагманы стоят на рейде у своих ВМБ: WEST — авианосец и эсминец, EAST — эсминец.
//   Expeditionary Forces: боевые катера (классы зашифрованного DLC ищутся в конфиге при запуске: DLC "EF", Ship_F, есть оружие).
//   Apex: вооружённые катера B_T_/O_T_Boat_Armed_01. Катера добавляются в начало списков SX_nav_cfg «boatClasses».
// Огневая поддержка: SX_fnc_navalRequest сначала пробует установки флагманов (Mk41 — «ракета», Mk45 — «артиллерия»),
// иначе — прежний флот (SX_fnc_navalRequestFleet). Установки на сервере (SX_fnc_noHC), огонь — doArtilleryFire у владельца.
// Нет DLC Jets — флагманов нет, остальной флот работает как раньше.

if (isNil "SX_dlcShips") then { SX_dlcShips = [] };

// у владельца установки: [установка, позиция, магазин, выстрелов]
SX_fnc_dlcCmdFire = {
    params [["_w", objNull], ["_pos", [0, 0, 0]], ["_mag", ""], ["_n", 1]];
    if (isNull _w || {!local _w} || {!alive _w}) exitWith {};
    _w doArtilleryFire [_pos, _mag, _n];
};

if !("naval" call SX_fnc_on) exitWith {};
if (!isServer) exitWith {};

if (isNil "SX_dlc_cfg") then {
    SX_dlc_cfg = createHashMapFromArray [
        ["fleet", createHashMapFromArray [
            ["WEST", [["Land_Carrier_01_base_F", "авианосец", "Канберра"], ["Land_Destroyer_01_base_F", "эсминец", "Хобарт"]]],
            ["EAST", [["Land_Destroyer_01_base_F", "эсминец", "Нахимов"]]]
        ]],
        ["flags",   createHashMapFromArray [["WEST", "\A3\Data_F\Flags\Flag_NATO_CO.paa"], ["EAST", "\A3\Data_F\Flags\Flag_CSAT_CO.paa"]]],
        ["dist",    [2500, 5000]],  // м от якоря ВМБ: дальше района патруля кораблей
        ["depth",   20],            // м: глубина под корпусом
        ["apart",   900],           // м между флагманами
        ["gunMag",  "magazine_ShipCannon_120mm_HE_shells_x32"],
        ["vlsMag",  "magazine_Missiles_Cruise_01_x18"],
        ["gunShots", 6],
        ["gunCD",   90],            // с между заявками на Mk45 одного корабля
        ["vlsCD",   300],           // с между пусками Mk41 одного корабля
        ["rearm",   1200]           // с: пополнение установок
    ];
};

// ---- катера DLC: Expeditionary Forces (поиск в конфиге) и Apex ----
private _efArmed = {
    params ["_sideNum"];
    ("getText (_x >> 'DLC') == 'EF' && {getNumber (_x >> 'scope') == 2} && {getNumber (_x >> 'side') == " + str _sideNum + "} && {(configName _x) isKindOf 'Ship_F'} && {(""count getArray (_x >> 'weapons') > 0"" configClasses (_x >> 'Turrets')) isNotEqualTo []}"
        configClasses (configFile >> "CfgVehicles")) apply { configName _x }
};
private _boatMap = SX_nav_cfg get "boatClasses";
private _efW = [1] call _efArmed;
private _efE = [0] call _efArmed;
{
    _x params ["_s", "_add"];
    private _old = _boatMap getOrDefault [_s, []];
    _boatMap set [_s, (_add select { isClass (configFile >> "CfgVehicles" >> _x) && {!(_x in _old)} }) + _old];
} forEach [["WEST", _efW + ["B_T_Boat_Armed_01_minigun_F"]], ["EAST", _efE + ["O_T_Boat_Armed_01_hmg_F"]]];
["NAVAL", format ["катера DLC: EF запад %1, EF восток %2; списки катеров: WEST %3, EAST %4", _efW, _efE, _boatMap get "WEST", _boatMap get "EAST"]] call SX_fnc_log;

// [центр, длина корабля, занятые точки] → место на рейде [x,y,0] и курс или []
SX_fnc_dlcSpot = {
    params ["_anchor", "_len", "_taken"];
    (SX_dlc_cfg get "dist") params ["_d0", "_d1"];
    private _depth = SX_dlc_cfg get "depth";
    private _deep = { params ["_q"]; surfaceIsWater _q && {(getTerrainHeightASL _q) < (0 - _depth)} };
    private _out = [];
    for "_i" from 1 to 120 do {
        if (_out isEqualTo []) then {
            private _p = _anchor getPos [_d0 + random (_d1 - _d0), random 360];
            private _dir = random 360;
            private _half = _len / 2 + 30;
            if ([_p] call _deep
                && {[_p getPos [_half, _dir]] call _deep} && {[_p getPos [_half, _dir + 180]] call _deep}
                && {[_p getPos [60, _dir + 90]] call _deep} && {[_p getPos [60, _dir - 90]] call _deep}
                && {(_taken findIf { (_x distance2D _p) < (SX_dlc_cfg get "apart") }) < 0}
            ) then { _out = [[_p select 0, _p select 1, 0], _dir] };
        };
    };
    _out
};

// [корабль, м от середины к носу] → точка палубы ASL (верхняя поверхность) или []
SX_fnc_dlcDeck = {
    params ["_base", "_y"];
    private _bow = _base getVariable ["SX_bow", 1];
    private _top = _base modelToWorldWorld [0, _y * _bow, 70];
    private _bot = _base modelToWorldWorld [0, _y * _bow, -3];
    private _hits = lineIntersectsSurfaces [_top, _bot, objNull, objNull, true, 1, "GEOM", "FIRE"];
    if (_hits isEqualTo []) exitWith { [] };
    (_hits select 0) select 0
};

// [корабль, класс установки, точка ASL, группа] → установка
SX_fnc_dlcMount = {
    params ["_base", "_cls", "_at", "_grp"];
    if (_at isEqualTo [] || {!isClass (configFile >> "CfgVehicles" >> _cls)}) exitWith { objNull };
    private _w = createVehicle [_cls, [0, 0, 1000], [], 0, "CAN_COLLIDE"];
    _w setDir (getDir _base);
    _w setPosASL _at;
    createVehicleCrew _w;
    (crew _w) joinSilent _grp;
    _w allowCrewInImmobile true;
    _w setVariable ["SX_keep", true, true];
    _w
};

// носовая палуба эсминца: самый низкий участок впереди мостика (там стоит Mk45), Mk41 — на 12 м ближе к мостику
SX_fnc_dlcArm = {
    params ["_base", "_side"];
    private _grp = createGroup [_side call NF_fnc_sideObj, true];
    [_grp] call SX_fnc_noHC;
    _grp setCombatMode "RED";
    _grp setBehaviour "COMBAT";
    private _deck = [];
    for "_y" from 30 to 72 step 3 do {
        private _p = [_base, _y] call SX_fnc_dlcDeck;
        if (_p isNotEqualTo []) then { _deck pushBack [_p select 2, _y, _p] };
    };
    if (_deck isEqualTo []) exitWith { ["NAVAL", format ["%1: палуба не найдена, установки не поставлены", typeOf _base]] call SX_fnc_log; [] };
    _deck sort true;
    private _low = (_deck select 0) select 0;
    // самая дальняя к носу точка на нижней палубе (не на надстройке и не на самом форштевне)
    private _fore = _deck select { ((_x select 0) - _low) < 1.5 };
    private _gunY = selectMax (_fore apply { _x select 1 });
    _gunY = _gunY - 6;
    private _gun = [_base, "B_Ship_Gun_01_F", [_base, _gunY] call SX_fnc_dlcDeck, _grp] call SX_fnc_dlcMount;
    private _vls = [_base, "B_Ship_MRLS_01_F", [_base, _gunY - 12] call SX_fnc_dlcDeck, _grp] call SX_fnc_dlcMount;
    [_gun, _vls] select { !isNull _x }
};

// построить флагман: [сторона, класс, вид, имя, занятые точки] → запись или []
SX_fnc_dlcBuild = {
    params ["_side", "_cls", "_kind", "_name", "_taken"];
    if !(isClass (configFile >> "CfgVehicles" >> _cls)) exitWith { [] };
    ([_side] call SX_fnc_navBaseInfo) params ["_bName", "", "_anchor"];
    private _len = getNumber (configFile >> "CfgVehicles" >> _cls >> "mapsize") max 150;
    private _spot = [_anchor, _len, _taken] call SX_fnc_dlcSpot;
    if (_spot isEqualTo []) exitWith {
        ["NAVAL", format ["%1 «%2»: у %3 нет глубокой воды для стоянки", _kind, _name, _bName]] call SX_fnc_log;
        []
    };
    _spot params ["_pos", "_dir"];
    // корпус собирает init-обработчик класса; после поворота части выравниваются функцией PosUpdate
    private _base = createVehicle [_cls, _pos, [], 0, "CAN_COLLIDE"];
    _base setDir _dir;
    _base setPosASL [_pos select 0, _pos select 1, 0];
    if (_cls == "Land_Carrier_01_base_F") then { [_base] call BIS_fnc_Carrier01PosUpdate } else { [_base] call BIS_fnc_Destroyer01PosUpdate };
    _base allowDamage false;
    _base setVariable ["SX_keep", true, true];
    _base setVariable ["SX_navName", _name, true];
    _base setVariable ["SX_navSide", _side, true];
    _base setVariable ["SX_bow", [-1, 1] select (((_base selectionPosition "pos_hull_1") select 1) >= 0)];
    { (_x select 0) setVariable ["SX_keep", true, true] } forEach (_base getVariable ["bis_carrierParts", []]);
    sleep 1;
    private _arms = [];
    if (_cls == "Land_Destroyer_01_base_F") then {
        private _flag = [_base, "ShipFlag_US_F"] call BIS_fnc_destroyer01GetShipPart;
        if (!isNull _flag) then { _flag setFlagTexture ((SX_dlc_cfg get "flags") get _side) };
        _arms = [_base, _side] call SX_fnc_dlcArm;
    };
    private _m = format ["sx_dlc_%1_%2", _side, count SX_dlcShips];
    createMarker [_m, _pos];
    _m setMarkerType "n_naval";
    _m setMarkerColor (["ColorOPFOR", "ColorBLUFOR"] select (_side == "WEST"));
    _m setMarkerText format ["%1 «%2»", _kind, _name];
    _m setMarkerAlpha ([0, 1] select (_side == "WEST"));
    ["NAVAL", format ["на рейде у %1: %2 «%3» (%4), установок %5", _bName, _kind, _name, _cls, count _arms]] call SX_fnc_log;
    private _rec = createHashMapFromArray [
        ["side", _side], ["cls", _cls], ["kind", _kind], ["name", _name], ["obj", _base], ["arms", _arms],
        ["gunT", -999], ["vlsT", -999], ["rearmT", serverTime]
    ];
    SX_dlcShips pushBack _rec;
    _rec
};

// [сторона, цель, режим] → ["ok"|"error", текст] или [] (флагманы не могут — дальше решает обычный флот)
SX_fnc_dlcFire = {
    params ["_side", "_tPos", "_mode"];
    private _t = [_tPos select 0, _tPos select 1, 0];
    private _ships = SX_dlcShips select { (_x get "side") == _side && {alive (_x get "obj")} };
    private _res = [];
    {
        if (_res isEqualTo []) then {
            private _rec = _x;
            private _arms = (_rec get "arms") select { alive _x && {!isNull (gunner _x)} && {alive (gunner _x)} };
            private _vls = _arms select { _x isKindOf "B_Ship_MRLS_01_base_F" };
            private _gun = _arms select { _x isKindOf "B_Ship_Gun_01_base_F" };
            private _km = (round ((((_rec get "obj") distance2D _t)) / 100)) / 10;
            if (_mode in ["cruise", "auto"] && {_vls isNotEqualTo []} && {serverTime - (_rec get "vlsT") > (SX_dlc_cfg get "vlsCD")}) then {
                private _w = _vls select 0;
                private _mag = SX_dlc_cfg get "vlsMag";
                if ((_mag in magazines _w) && {_t inRangeOfArtillery [[_w], _mag]}) then {
                    _rec set ["vlsT", serverTime];
                    [_w, "SX_fnc_dlcCmdFire", [_w, _t, _mag, 1]] call SX_fnc_ownerDo;
                    _res = ["ok", format ["%1 «%2» (%3 км от цели): пуск крылатой ракеты из установки Mk41, подлёт около минуты.", _rec get "kind", _rec get "name", _km]];
                };
            };
            if (_res isEqualTo [] && {_mode in ["gun", "auto"]} && {_gun isNotEqualTo []} && {serverTime - (_rec get "gunT") > (SX_dlc_cfg get "gunCD")}) then {
                private _w = _gun select 0;
                private _mag = SX_dlc_cfg get "gunMag";
                if ((_mag in magazines _w) && {_t inRangeOfArtillery [[_w], _mag]}) then {
                    _rec set ["gunT", serverTime];
                    [_w, "SX_fnc_dlcCmdFire", [_w, _t, _mag, SX_dlc_cfg get "gunShots"]] call SX_fnc_ownerDo;
                    _res = ["ok", format ["%1 «%2» (%3 км от цели): артустановка Mk45 открывает огонь, %4 выстрелов.", _rec get "kind", _rec get "name", _km, SX_dlc_cfg get "gunShots"]];
                };
            };
        };
    } forEach ([_ships, [], { (_x get "obj") distance2D _t }, "ASCEND"] call BIS_fnc_sortBy);
    if (_res isNotEqualTo []) then {
        ["naval", _t, format ["Огонь с рейда: %1", _res select 1], [["side", _side], ["scale", 2]]] call SX_fnc_event;
    };
    _res
};

// обёртки публичных функций флота (sx\naval.sqf): флагманы — первыми
if (isNil "SX_fnc_navalRequestFleet") then {
    SX_fnc_navalRequestFleet = SX_fnc_navalRequest;
    SX_fnc_navalStatusFleet = SX_fnc_navalStatus;
};
SX_fnc_navalRequest = {
    params [["_sideStr", "WEST", [""]], ["_targetPos", [0, 0, 0], [[]]], ["_mode", "auto", [""]], ["_by", "", [""]]];
    if (!isServer) exitWith { ["error", "запрос огневой поддержки флота обрабатывается на сервере"] };
    if (call SX_fnc_held) exitWith { ["error", "игра на паузе: ведущий подбирает снаряжение"] };
    if (count _targetPos >= 2 && {(toUpper _sideStr) in ["WEST", "EAST"]}) then {
        private _r = [toUpper _sideStr, _targetPos, toLower _mode] call SX_fnc_dlcFire;
        if (_r isNotEqualTo []) exitWith { _r };
        [_sideStr, _targetPos, _mode, _by] call SX_fnc_navalRequestFleet
    } else {
        [_sideStr, _targetPos, _mode, _by] call SX_fnc_navalRequestFleet
    };
};
SX_fnc_navalStatus = {
    private _txt = _this call SX_fnc_navalStatusFleet;
    private _side = toUpper (_this param [0, "WEST"]);
    private _f = (SX_dlcShips select { (_x get "side") == _side && {alive (_x get "obj")} }) apply {
        private _arms = (_x get "arms") select { alive _x };
        format ["%1 «%2» на рейде (установок в строю: %3)", _x get "kind", _x get "name", count _arms]
    };
    if (_f isEqualTo []) then { _txt } else { format ["%1; %2", _txt, _f joinString ", "] };
};

// ---- постройка флагманов и пополнение установок ----
if (isNil "SX_dlcLoop") then {
    SX_dlcLoop = [] spawn {
        waitUntil { sleep 1; time > 3 };
        if !(isClass (configFile >> "CfgVehicles" >> "Land_Destroyer_01_base_F")) exitWith {
            ["NAVAL", "DLC Jets не найден: эсминцев и авианосца не будет"] call SX_fnc_log;
        };
        private _taken = [];
        {
            private _side = _x;
            {
                _x params ["_cls", "_kind", "_name"];
                private _rec = [_side, _cls, _kind, _name, _taken] call SX_fnc_dlcBuild;
                if (_rec isNotEqualTo []) then { _taken pushBack (getPosATL (_rec get "obj")) };
                sleep 1;
            } forEach ((SX_dlc_cfg get "fleet") getOrDefault [_side, []]);
        } forEach ["WEST", "EAST"];
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            sleep 60;
            {
                if (serverTime - (_x get "rearmT") > (SX_dlc_cfg get "rearm")) then {
                    _x set ["rearmT", serverTime];
                    { if (alive _x) then { [_x, "setVehicleAmmo", 1] call NF_fnc_netCall } } forEach (_x get "arms");
                };
            } forEach SX_dlcShips;
        };
    };
};
