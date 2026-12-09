// «Южный крест · Фронт» — обвязка шести новых модов (HAFM, FPV Drones pack, Crocus 1.0, НРТК «Барсук», CV9030, Silent Stealth).
// Грузится на сервере, HC и клиентах. При выключенном параметре SX_newmods объявляет безопасные пустышки и сразу выходит.

SX_mods = createHashMap;
SX_newUnits = createHashMapFromArray [["WEST", []], ["EAST", []]];
if (isNil "SX_jammers") then { SX_jammers = [] };
if (isNil "SX_fpvActive") then { SX_fpvActive = createHashMapFromArray [["WEST", []], ["EAST", []]] };

SX_fnc_modHas = { SX_mods getOrDefault [_this, false] };
SX_fnc_modTagDrone = {};
SX_fnc_jammerPlace = { objNull };
SX_fnc_fpvStrike = { false };
SX_fnc_mavicDrop = { false };
SX_fnc_bulatGive = { false };

if !("newmods" call SX_fnc_on) exitWith {};

// ------------------------------------------------------------------ 1. Проверка реально загруженных модов
private _hasVeh = { isClass (configFile >> "CfgVehicles" >> _this) };
private _hasWep = { isClass (configFile >> "CfgWeapons" >> _this) };

private _crocusNew = ("O_Crocus_AT_TI" call _hasVeh) || {!isNil "DB_fnc_fpv_ppfx_start"};
private _crocusOld = !_crocusNew && {isClass (configFile >> "Extended_PreInit_EventHandlers" >> "my_preInit") || {"O_Crocus_AT" call _hasVeh}};

SX_mods = createHashMapFromArray [
    ["hafm",        ("HAFM_FREMM" call _hasVeh) || {"HAFM_BUYAN" call _hasVeh} || {!isNil "HAFM_fnc_ShipInit"}],
    ["crocus",      _crocusNew],
    ["crocusOld",   _crocusOld],
    ["fpvai",       !isNil "FPV_AI_Drones_fnc_fpvLogic"],
    ["sania",       ("Sania_with_tripod" call _hasVeh) || {"Sania" call _hasVeh} || {!isNil "DB_fnc_jammerInit"}],
    ["ddt",         !isNil "DDT_fnc_GuideToTarget" || {!isNil "ddtDebug"}],
    ["mavic",       ("Mavic_3_BLU" call _hasVeh) || {"Mavic_3_OPF" call _hasVeh} || {!isNil "mavic_drop_fnc_initDrone"}],
    ["orlan",       ("orlan_F_OPF" call _hasVeh) || {!isNil "orlan_fs_fnc_guideProjectile"}],
    ["zala",        ("zala421_uav_O" call _hasVeh) || {"zala421_uav_OPF" call _hasVeh} || {"zala421_uav_B" call _hasVeh}],
    ["shark",       ("shark_uav_B" call _hasVeh) || {"shark_uav_BLU" call _hasVeh} || {"shark_uav_I" call _hasVeh}],
    ["switchblade", ("B_SwitchBlade_300" call _hasVeh) || {"B_SwitchBlade_600" call _hasVeh}],
    ["lancet",      ("lancet_tripod_launcher_o" call _hasVeh) || {"lancet_tripod_launcher_b" call _hasVeh}],
    ["bulat",       ("NER_item_bulatv3" call _hasWep) || {isClass (configFile >> "CfgGlasses" >> "NER_item_bulatv3")} || {!isNil "NER_bulatV3_performScan"}],
    ["barsuk",      ("O_Barsuk_UGV_F" call _hasVeh) || {!isNil "Barsuk_fnc_init"}],
    ["cv9030",      ("BCS_CV9030_F" call _hasVeh) || {!isNil "BCS_fnc_apsInit"}],
    ["silent",      isClass (configFile >> "CfgPatches" >> "Silent_Stealth") || {isClass (configFile >> "CfgPatches" >> "silent_stealth")}]
];

// ------------------------------------------------------------------ 2. Побочные эффекты модов (все машины)
missionNamespace setVariable ["ddtDebug", false];
[] spawn {
    sleep 2;
    missionNamespace setVariable ["ddtDebug", false];
    sleep 8;
    missionNamespace setVariable ["ddtDebug", false];
};

// [дрон] → пометить созданный миссией БПЛА: защита от перехвата DDT, от пленности Crocus и от своих глушилок Sania
SX_fnc_modTagDrone = {
    params [["_uav", objNull, [objNull]]];
    if (isNull _uav) exitWith {};
    _uav setVariable ["ddtReg", true, true];
    _uav setVariable ["SX_modDrone", true, true];
    // Sania убивает ИИ-экипаж любых БПЛА без проверки стороны, если флаг DB_jammer_isUavJamming не поднят заранее;
    // для ИИ-дронов поднимаем его сразу, а подавление от ЧУЖИХ станций проверяем сами в цикле полёта
    if ({ isPlayer _x } count (crew _uav) == 0) then {
        _uav setVariable ["DB_jammer_isUavJamming", true, true];
        [_uav, "setCaptive", false] call NF_fnc_netCall;
    };
    private _grp = group (driver _uav);
    if (!isNull _grp) then {
        _grp setVariable ["ddtExclude", true, true];
    };
};

// ------------------------------------------------------------------ 3. Каталог техники новых модов по сторонам
private _rawUnits = createHashMapFromArray [
    ["WEST", [
        ["cv9030",    "BCS_CV9030_F",      "ifv",    "heavy",  280, "cv9030"],
        ["crocus_at", "B_Crocus_AT",       "fpv_at", "air",     35, "crocus"],
        ["crocus_ap", "B_Crocus_AP",       "fpv_ap", "air",     30, "crocus"],
        ["mavic",     "Mavic_3_BLU",       "uav",    "air",     45, "mavic"],
        ["sania",     "Sania_with_tripod", "ew",     "static", 120, "sania"],
        ["volnorez",  "Volnorez_1",        "ew",     "static", 140, "sania"]
    ]],
    ["EAST", [
        ["barsuk",    "O_Barsuk_UGV_F",    "ugv",    "light",  110, "barsuk"],
        ["crocus_at", "O_Crocus_AT",       "fpv_at", "air",     35, "crocus"],
        ["crocus_ap", "O_Crocus_AP",       "fpv_ap", "air",     30, "crocus"],
        ["mavic",     "Mavic_3_OPF",       "uav",    "air",     45, "mavic"],
        ["orlan",     "orlan_F_OPF",       "recon",  "air",     70, "orlan"],
        ["sania",     "Sania_with_tripod", "ew",     "static", 120, "sania"],
        ["volnorez",  "Volnorez_1",        "ew",     "static", 140, "sania"]
    ]]
];

{
    private _sideKey = _x;
    private _avail = [];
    {
        _x params ["_key", "_cls", "_role", "_pool", "_cost", "_modKey"];
        if (isClass (configFile >> "CfgVehicles" >> _cls)) then {
            _avail pushBack [_key, _cls, _role, _pool, _cost, _modKey];
        };
    } forEach (_rawUnits get _sideKey);
    SX_newUnits set [_sideKey, _avail];
} forEach ["WEST", "EAST"];

// ------------------------------------------------------------------ 4. Локальные исполнители (зовутся через SX_fnc_ownerDo)
SX_fnc_modLocalStep = {
    params [["_uav", objNull, [objNull]], ["_pos", [0, 0, 0], [[]]], ["_alt", 40, [0]]];
    if (isNull _uav || {!local _uav} || {!alive _uav}) exitWith {};
    _uav engineOn true;
    _uav flyInHeight _alt;
    (driver _uav) doMove _pos;
};

SX_fnc_modLocalCrewPrep = {
    params [["_uav", objNull, [objNull]]];
    if (isNull _uav || {!local _uav}) exitWith {};
    _uav setCaptive false;
    private _g = group (driver _uav);
    if (!isNull _g) then {
        _g setBehaviour "CARELESS";
        _g setCombatMode "BLUE";
        _g setSpeedMode "FULL";
    };
    {
        _x disableAI "AUTOTARGET";
        _x disableAI "TARGET";
        _x disableAI "FSM";
        _x allowFleeing 0;
    } forEach (crew _uav);
};

SX_fnc_modLocalDetonate = {
    params [["_uav", objNull, [objNull]], ["_ammo", "R_PG32V_F", [""]]];
    if (isNull _uav) exitWith {};
    if (!isNil "DB_fnc_fpv_onDestroy") exitWith {
        [_uav] call DB_fnc_fpv_onDestroy;
        if (alive _uav) then { _uav setDamage 1 };
    };
    private _p = getPosATL _uav;
    private _m = createVehicle [_ammo, [_p select 0, _p select 1, (_p select 2) max 0.4], [], 0, "CAN_COLLIDE"];
    if (!isNull _m) then { _m setVelocity [0, 0, -30] };
    _uav setDamage 1;
};

SX_fnc_modLocalMavicInit = {
    params [["_uav", objNull, [objNull]]];
    if (isNull _uav || {!local _uav}) exitWith {};
    if (!isNil "mavic_drop_fnc_initDrone") then {
        [_uav, "Mavic_VOG25"] call mavic_drop_fnc_initDrone;
    };
};

SX_fnc_modLocalMavicDrop = {
    params [["_uav", objNull, [objNull]]];
    if (isNull _uav || {!local _uav} || {!alive _uav}) exitWith {};
    if (!isNil "mavic_drop_fnc_dropGrenade") then {
        [_uav, true] call mavic_drop_fnc_dropGrenade;
    } else {
        private _p = getPosATL _uav;
        private _g = createVehicle ["G_40mm_HE", [_p select 0, _p select 1, ((_p select 2) - 1.2) max 0.5], [], 0, "CAN_COLLIDE"];
        if (!isNull _g) then { _g setVelocity [0, 0, -12] };
    };
};

SX_fnc_modLocalBulat = {
    params [["_unit", objNull, [objNull]]];
    if (isNull _unit || {!local _unit} || {!alive _unit}) exitWith {};
    private _cls = "NER_item_bulatv3";
    if (isClass (configFile >> "CfgWeapons" >> _cls)) then {
        if !(_cls in (items _unit + assignedItems _unit)) then {
            if (_unit canAdd _cls) then {
                _unit addItem _cls;
            } else {
                private _bp = backpack _unit;
                if (_bp != "") then { _unit addItemToBackpack _cls };
            };
        };
    } else {
        if (isClass (configFile >> "CfgGlasses" >> _cls) && {goggles _unit == ""}) then {
            _unit addGoggles _cls;
        };
    };
    _unit setVariable ["NER_bulatV3_enabled", true, true];
};

SX_fnc_modLocalService = {
    params [["_veh", objNull, [objNull]]];
    if (isNull _veh || {!local _veh} || {!alive _veh}) exitWith {};
    _veh setFuel 1;
    _veh setVehicleAmmo 1;
};

// ------------------------------------------------------------------ 5. Вспомогательные серверные проверки
SX_fnc_modWitnessCount = {
    params [["_pos", [0, 0, 0], [[]]], ["_r", 400, [0]]];
    private _p2 = [_pos select 0, _pos select 1, 0];
    { alive _x && {(_x distance2D _p2) <= _r} } count allUnits
};

// [дрон, sideStr, fromPos] → подавлен ли дрон чужой глушилкой Sania/SX_jammers или станциями РЭБ War Kit
SX_fnc_modIsJammed = {
    params [["_uav", objNull, [objNull]], ["_sideStr", "WEST", [""]], ["_fromPos", [0, 0, 0], [[]]]];
    if (isNull _uav) exitWith { false };
    private _p = getPosATL _uav;

    // 1) Наши глушилки в SX_jammers: чужая сторона в 600 м
    SX_jammers = SX_jammers select { !isNull (_x select 0) && {alive (_x select 0)} };
    private _hit = SX_jammers findIf {
        private _j = _x select 0;
        (_x select 1) != _sideStr && {(_j distance2D _p) <= 600} && {_j getVariable ["DB_jammer_isActive", true]}
    };
    if (_hit >= 0) exitWith { true };

    // 2) Сторонние объекты класса Sania (поставленные Зевсом/скриптом без SX_jammers) в 600 м
    private _nearSania = (_p nearEntities ["Sania", 600]) + (_p nearObjects ["Sania", 600]);
    private _foreignSania = _nearSania findIf {
        private _j = _x;
        alive _j
        && {_j getVariable ["DB_jammer_isActive", false]}
        && {(_j getVariable ["SX_side", ""]) != _sideStr}
    };
    if (_foreignSania >= 0) exitWith { true };

    // 3) Радиоэлектронная борьба War Kit (запас радиолинии минус уровень помех < 0)
    if (!isNil "BFW_fnc_ewMargin") then {
        private _dist = (_p distance2D _fromPos) max 50;
        private _margin = [_dist] call BFW_fnc_ewMargin;
        if (_margin < 0) exitWith { _hit = 1 };
        if (!isNil "BFW_fnc_ewJam") then {
            private _sideObj = _sideStr call NF_fnc_sideObj;
            private _jam = [getPosASL _uav, "SUB1G", _sideObj, true] call BFW_fnc_ewJam;
            if ((_margin - _jam) < 0) then { _hit = 1 };
        };
    };
    (_hit >= 0)
};

// ------------------------------------------------------------------ 6. Публичные серверные функции применения средств
// [sideStr, pos] → объект глушилки или objNull
SX_fnc_jammerPlace = {
    params [["_sideStr", "WEST", [""]], ["_pos", [0, 0, 0], [[]]]];
    if (!isServer) exitWith { objNull };
    _sideStr = toUpper _sideStr;
    if !(_sideStr in ["WEST", "EAST"]) exitWith { objNull };

    SX_jammers = SX_jammers select { !isNull (_x select 0) && {alive (_x select 0)} };
    private _own = SX_jammers select { (_x select 1) == _sideStr };
    if (count _own >= 3) exitWith { objNull };
    if ((_own findIf { ((_x select 0) distance2D _pos) < 700 }) >= 0) exitWith { objNull };

    private _cls = [["Sania_with_tripod", "Volnorez_1", "Sania", "Land_PortableLongRangeRadio_F"]] call NF_fnc_firstClass;
    if (_cls == "") exitWith { objNull };

    private _spot = [_pos, 180, 4, 0.3] call SX_fnc_landPos;
    if (_spot isEqualTo []) exitWith { objNull };

    private _obj = createVehicle [_cls, _spot, [], 0, "NONE"];
    if (isNull _obj) exitWith { objNull };
    _obj setPosATL _spot;
    _obj setDir (random 360);
    _obj setVariable ["DB_jammer_isActive", true, true];
    _obj setVariable ["SX_side", _sideStr, true];

    SX_jammers pushBack [_obj, _sideStr, serverTime];
    ["MODS", format ["%1: поставлена глушилка %2 (%3)", _sideStr, _cls, [_spot] call SX_fnc_placeText]] call SX_fnc_log;
    _obj
};

// [sideStr, fromPos, target] → bool (запущен ли ударный FPV-дрон)
SX_fnc_fpvStrike = {
    params [["_sideStr", "WEST", [""]], ["_fromPos", [0, 0, 0], [[]]], ["_target", objNull, [objNull]]];
    if (!isServer || {call SX_fnc_held}) exitWith { false };     // на стартовой паузе ударов нет
    _sideStr = toUpper _sideStr;
    if (!(_sideStr in ["WEST", "EAST"]) || {isNull _target} || {!alive _target}) exitWith { false };
    // бить только по настоящему бойцу или технике (не по логике, слотам HC и пустым объектам)
    if (!(_target isKindOf "CAManBase" || {_target isKindOf "LandVehicle"} || {_target isKindOf "StaticWeapon"} || {_target isKindOf "Ship"}) || {_target isKindOf "Logic"}) exitWith { false };

    private _active = (SX_fpvActive getOrDefault [_sideStr, []]) select { !isNull _x && {alive _x} };
    SX_fpvActive set [_sideStr, _active];
    if (count _active >= ("fpv" call SX_fnc_budget)) exitWith { false };

    private _isInf = _target isKindOf "CAManBase";
    private _candidates = if (_sideStr == "WEST") then {
        if (_isInf) then { ["B_Crocus_AP", "B_Crocus_AT", "B_UAV_01_F"] } else { ["B_Crocus_AT", "B_Crocus_AP", "B_UAV_01_F"] }
    } else {
        if (_isInf) then { ["O_Crocus_AP", "O_Crocus_AT", "O_UAV_01_F"] } else { ["O_Crocus_AT", "O_Crocus_AP", "O_UAV_01_F"] }
    };
    private _cls = [_candidates] call NF_fnc_firstClass;
    if (_cls == "") exitWith { false };

    private _spawnPos = [_fromPos select 0, _fromPos select 1, 40];
    private _uav = createVehicle [_cls, _spawnPos, [], 0, "FLY"];
    if (isNull _uav) exitWith { false };
    private _hASL = (getTerrainHeightASL _spawnPos) max 0;
    _uav setPosASL [_spawnPos select 0, _spawnPos select 1, _hASL + 40];
    _uav setDir (_fromPos getDir (getPosATL _target));

    createVehicleCrew _uav;
    private _sideObj = _sideStr call NF_fnc_sideObj;
    private _grp = group (driver _uav);
    if (!isNull _grp && {side _grp != _sideObj}) then {
        private _newGrp = createGroup [_sideObj, true];
        (crew _uav) joinSilent _newGrp;
        _grp = _newGrp;
    };
    if (!isNull _grp) then { [_grp] call SX_fnc_noHC };
    [_uav] call SX_fnc_modTagDrone;
    [_uav, "SX_fnc_modLocalCrewPrep", [_uav]] call SX_fnc_ownerDo;

    // Не позволяем собственным глушилкам Sania сразу убить дрон на старте; чужие проверяются в цикле полёта
    if ([_uav, _sideStr, _fromPos] call SX_fnc_modIsJammed) exitWith {
        { _uav deleteVehicleCrew _x } forEach (crew _uav);
        deleteVehicle _uav;
        false
    };

    _active pushBack _uav;
    SX_fpvActive set [_sideStr, _active];
    _uav setVariable ["SX_side", _sideStr, true];

    private _ammo = if (_isInf) then { "R_TBG32V_F" } else { "R_PG32V_F" };
    ["MODS", format ["%1: пуск FPV %2 по %3 (%4 м)", _sideStr, _cls, typeOf _target, round (_fromPos distance2D _target)]] call SX_fnc_log;

    [_uav, _sideStr, _fromPos, _target, _ammo] spawn {
        params ["_uav", "_sideStr", "_fromPos", "_target", "_ammo"];
        private _deadline = serverTime + 240;
        private _lastPos = getPosATL _target;
        private _jammed = false;
        private _hit = false;

        while { !isNull _uav && {alive _uav} && {serverTime < _deadline} && {!_jammed} && {!_hit} } do {
            if (!isNull _target && {alive _target}) then {
                _lastPos = getPosATL _target;
            };
            if ([_uav, _sideStr, _fromPos] call SX_fnc_modIsJammed) then {
                _jammed = true;
            } else {
                private _d3 = (getPosATL _uav) distance _lastPos;
                private _d2 = _uav distance2D _lastPos;
                if (_d3 <= 25 || {_d2 <= 18 && {((getPosATL _uav) select 2) < 30}}) then {
                    _hit = true;
                } else {
                    private _alt = if (_d2 < 160) then { 12 } else { 40 };
                    [_uav, "SX_fnc_modLocalStep", [_uav, [_lastPos select 0, _lastPos select 1, 0], _alt]] call SX_fnc_ownerDo;
                };
            };
            if (!_jammed && {!_hit}) then { sleep 2 };
        };

        if (!isNull _uav) then {
            if (_hit && {alive _uav}) then {
                [_uav, "SX_fnc_modLocalDetonate", [_uav, _ammo]] call SX_fnc_ownerDo;
                sleep 1;
            };
            if (_jammed && {alive _uav}) then {
                ["MODS", format ["%1: FPV %2 подавлен помехами у %3", _sideStr, typeOf _uav, [getPosATL _uav] call SX_fnc_placeText]] call SX_fnc_log;
                [_uav, "setFuel", 0] call NF_fnc_netCall;
                sleep 4;
                if (!isNull _uav && {alive _uav}) then { [_uav, "setDamage", 1] call NF_fnc_netCall };
            };
            if (!isNull _uav && {serverTime >= _deadline} && {alive _uav}) then {
                { _uav deleteVehicleCrew _x } forEach (crew _uav);
                deleteVehicle _uav;
            };
        };

        private _cur = (SX_fpvActive getOrDefault [_sideStr, []]) select { !isNull _x && {alive _x} && {_x != _uav} };
        SX_fpvActive set [_sideStr, _cur];
    };
    true
};

// [sideStr, pos] → bool (вылетел ли квадрокоптер Mavic на сброс двух гранат)
SX_fnc_mavicDrop = {
    params [["_sideStr", "WEST", [""]], ["_pos", [0, 0, 0], [[]]]];
    if (!isServer || {call SX_fnc_held}) exitWith { false };     // на стартовой паузе ударов нет
    _sideStr = toUpper _sideStr;
    if !(_sideStr in ["WEST", "EAST"]) exitWith { false };

    private _active = (SX_fpvActive getOrDefault [_sideStr, []]) select { !isNull _x && {alive _x} };
    SX_fpvActive set [_sideStr, _active];
    if (count _active >= ("fpv" call SX_fnc_budget)) exitWith { false };

    private _candidates = if (_sideStr == "WEST") then {
        ["Mavic_3_BLU", "Mavic_3T_BLU", "B_UAV_01_F"]
    } else {
        ["Mavic_3_OPF", "Mavic_3T_OPF", "O_UAV_01_F"]
    };
    private _cls = [_candidates] call NF_fnc_firstClass;
    if (_cls == "") exitWith { false };

    private _base = _sideStr call SX_fnc_basePos;
    private _dirToBase = _pos getDir _base;
    private _home = _pos getPos [900 + random 400, _dirToBase + (random 40 - 20)];
    private _hASL = (getTerrainHeightASL _home) max 0;

    private _uav = createVehicle [_cls, [_home select 0, _home select 1, 55], [], 0, "FLY"];
    if (isNull _uav) exitWith { false };
    _uav setPosASL [_home select 0, _home select 1, _hASL + 55];
    _uav setDir (_home getDir _pos);

    createVehicleCrew _uav;
    private _sideObj = _sideStr call NF_fnc_sideObj;
    private _grp = group (driver _uav);
    if (!isNull _grp && {side _grp != _sideObj}) then {
        private _newGrp = createGroup [_sideObj, true];
        (crew _uav) joinSilent _newGrp;
        _grp = _newGrp;
    };
    if (!isNull _grp) then { [_grp] call SX_fnc_noHC };
    [_uav] call SX_fnc_modTagDrone;
    [_uav, "SX_fnc_modLocalCrewPrep", [_uav]] call SX_fnc_ownerDo;
    [_uav, "SX_fnc_modLocalMavicInit", [_uav]] call SX_fnc_ownerDo;

    _active pushBack _uav;
    SX_fpvActive set [_sideStr, _active];
    _uav setVariable ["SX_side", _sideStr, true];
    ["MODS", format ["%1: вылет %2 на сброс у %3", _sideStr, _cls, [_pos] call SX_fnc_placeText]] call SX_fnc_log;

    [_uav, _sideStr, _home, [_pos select 0, _pos select 1, 0]] spawn {
        params ["_uav", "_sideStr", "_home", "_dropPos"];
        private _deadline = serverTime + 260;
        private _reached = false;
        private _jammed = false;

        while { !isNull _uav && {alive _uav} && {serverTime < _deadline} && {!_reached} && {!_jammed} } do {
            if ([_uav, _sideStr, _home] call SX_fnc_modIsJammed) then {
                _jammed = true;
            } else {
                if ((_uav distance2D _dropPos) <= 22) then {
                    _reached = true;
                } else {
                    [_uav, "SX_fnc_modLocalStep", [_uav, _dropPos, 45]] call SX_fnc_ownerDo;
                };
            };
            if (!_reached && {!_jammed}) then { sleep 2 };
        };

        if (_reached && {!isNull _uav} && {alive _uav}) then {
            [_uav, "SX_fnc_modLocalStep", [_uav, _dropPos, 35]] call SX_fnc_ownerDo;
            sleep 1.5;
            if (!isNull _uav && {alive _uav}) then {
                [_uav, "SX_fnc_modLocalMavicDrop", [_uav]] call SX_fnc_ownerDo;
            };
            sleep 3;
            if (!isNull _uav && {alive _uav}) then {
                [_uav, "SX_fnc_modLocalMavicDrop", [_uav]] call SX_fnc_ownerDo;
            };
            sleep 1.5;

            private _backEnd = serverTime + 120;
            while { !isNull _uav && {alive _uav} && {serverTime < _backEnd} && {(_uav distance2D _home) > 60} } do {
                if ([_uav, _sideStr, _home] call SX_fnc_modIsJammed) exitWith { _jammed = true };
                [_uav, "SX_fnc_modLocalStep", [_uav, _home, 55]] call SX_fnc_ownerDo;
                sleep 3;
            };
        };

        if (!isNull _uav) then {
            if (_jammed && {alive _uav}) then {
                [_uav, "setDamage", 1] call NF_fnc_netCall;
            } else {
                { _uav deleteVehicleCrew _x } forEach (crew _uav);
                deleteVehicle _uav;
            };
        };

        private _cur = (SX_fpvActive getOrDefault [_sideStr, []]) select { !isNull _x && {alive _x} && {_x != _uav} };
        SX_fpvActive set [_sideStr, _cur];
    };
    true
};

// [группа] → выдать детектор дронов «Булат» одному бойцу группы (если мод загружен)
SX_fnc_bulatGive = {
    params [["_grp", grpNull, [grpNull]]];
    if (isNull _grp || {!("bulat" call SX_fnc_modHas)}) exitWith { false };
    private _men = (units _grp) select { alive _x && {!isPlayer _x} };
    if (_men isEqualTo []) then { _men = (units _grp) select { alive _x } };
    if (_men isEqualTo []) exitWith { false };
    private _u = _men select 0;
    [_u, "SX_fnc_modLocalBulat", [_u]] call SX_fnc_ownerDo;
    true
};

// ------------------------------------------------------------------ 7. Серверная сводка, обслуживание и тактическая автоматика
if (!isServer) exitWith {};

private _loadedKeys = (keys SX_mods) select { SX_mods get _x };
_loadedKeys sort true;
["MODS", format ["активные моды (%1): %2; каталоги WEST=%3, EAST=%4", count _loadedKeys, _loadedKeys joinString ", ", count (SX_newUnits get "WEST"), count (SX_newUnits get "EAST")]] call SX_fnc_log;
if ("crocusOld" call SX_fnc_modHas) then {
    ["MODS", "ВНИМАНИЕ: загружена старая ArmaFPV из пака (3457658452) вместо новой Crocus 1.0 (3045129955) — лишние циклы на сервере/HC и обрыв сигнала! Проверьте порядок модов в пресете."] call SX_fnc_log;
};

// Выбор переднего сектора своей стороны (ближайшего к любому сектору противника)
SX_fnc_modFrontSector = {
    params [["_sideStr", "WEST", [""]]];
    private _foeStr = _sideStr call NF_fnc_enemyOf;
    private _owners = missionNamespace getVariable ["NF_townOwner", createHashMap];
    private _ownPts = [];
    private _foePts = [];
    {
        _x params ["_name", "_pos", "_initSide", "_isCore"];
        if (_isCore) then {
            private _cur = _owners getOrDefault [_name, _initSide];
            if (_cur == _sideStr) then { _ownPts pushBack [_name, _pos] };
            if (_cur == _foeStr) then { _foePts pushBack _pos };
        };
    } forEach NF_towns;

    if (_ownPts isEqualTo []) exitWith { ["база", _sideStr call SX_fnc_basePos] };
    if (_foePts isEqualTo []) exitWith { selectRandom _ownPts };

    private _best = _ownPts select 0;
    private _bestDist = 1e9;
    {
        _x params ["_nm", "_pt"];
        private _minD = 1e9;
        {
            private _d = _pt distance2D _x;
            if (_d < _minD) then { _minD = _d };
        } forEach _foePts;
        if (_minD < _bestDist) then {
            _bestDist = _minD;
            _best = [_nm, _pt];
        };
    } forEach _ownPts;
    _best
};

// Поиск известной группе стороны техники противника (knowsAbout > 1.5), ближе к фронту
SX_fnc_modFindKnownVehicle = {
    params [["_sideStr", "WEST", [""]]];
    private _sideObj = _sideStr call NF_fnc_sideObj;
    private _foeObj = (_sideStr call NF_fnc_enemyOf) call NF_fnc_sideObj;
    private _ownGrps = allGroups select { side _x == _sideObj && {count (units _x) > 0} };
    if (_ownGrps isEqualTo []) exitWith { objNull };

    ([_sideStr] call SX_fnc_modFrontSector) params ["", "_frontPt"];
    private _candidates = [];
    {
        private _v = _x;
        if (alive _v
            && {(_v isKindOf "LandVehicle") && {!(_v isKindOf "StaticWeapon")}}
            && {count (crew _v) > 0}
            && {side (group (effectiveCommander _v)) == _foeObj}
            && {(_v distance2D _frontPt) < 12000}
        ) then {
            if ((_ownGrps findIf { (_x knowsAbout _v) > 1.5 }) >= 0) then {
                _candidates pushBack [_v distance2D _frontPt, _v];
            };
        };
    } forEach vehicles;

    if (_candidates isEqualTo []) exitWith { objNull };
    _candidates sort true;
    (_candidates select 0) select 1
};

// Поиск известной группе стороны пехоты противника на земле (knowsAbout > 1.5)
SX_fnc_modFindKnownInfantry = {
    params [["_sideStr", "WEST", [""]]];
    private _sideObj = _sideStr call NF_fnc_sideObj;
    private _foeObj = (_sideStr call NF_fnc_enemyOf) call NF_fnc_sideObj;
    private _ownGrps = allGroups select { side _x == _sideObj && {count (units _x) > 0} };
    if (_ownGrps isEqualTo []) exitWith { objNull };

    ([_sideStr] call SX_fnc_modFrontSector) params ["", "_frontPt"];
    private _candidates = [];
    {
        private _g = _x;
        if (side _g == _foeObj) then {
            private _ldr = leader _g;
            if (!isNull _ldr && {alive _ldr} && {vehicle _ldr == _ldr} && {(_ldr distance2D _frontPt) < 10000}) then {
                if ((_ownGrps findIf { (_x knowsAbout _ldr) > 1.5 }) >= 0) then {
                    _candidates pushBack [_ldr distance2D _frontPt, _ldr];
                };
            };
        };
    } forEach allGroups;

    if (_candidates isEqualTo []) exitWith { objNull };
    _candidates sort true;
    (_candidates select 0) select 1
};

// Сервисный цикл (60 с): обслуживание Барсуков и CV9030 у базы + защита наших и WarKit групп от перехвата DDT
if (isNil "SX_modMaintLoop") then {
    SX_modMaintLoop = [] spawn {
        waitUntil { sleep 5; time > 15 };
        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            // Защита групп миссии и War Kit от самовольного пуска дронов модом DDT
            if ("ddt" call SX_fnc_modHas) then {
                missionNamespace setVariable ["ddtDebug", false];
                {
                    if (!(_x getVariable ["ddtExclude", false]) && {
                        (_x getVariable ["BFW_own", false])
                        || {(_x getVariable ["NF_noHC", false])}
                        || {(_x getVariable ["A3W_group", false])}
                    }) then {
                        _x setVariable ["ddtExclude", true, true];
                    };
                } forEach allGroups;

                if (!isNil "BFW_uasFlying") then {
                    {
                        private _d = _x getOrDefault ["drone", objNull];
                        if (!isNull _d && {!(_d getVariable ["ddtReg", false])}) then {
                            [_d] call SX_fnc_modTagDrone;
                        };
                    } forEach BFW_uasFlying;
                };
            };

            // Пополнение топлива, БК и КАЗ у Барсуков и CV9030 в 300 м от главной базы своей стороны
            private _baseW = "WEST" call SX_fnc_basePos;
            private _baseE = "EAST" call SX_fnc_basePos;
            {
                private _v = _x;
                if (alive _v && {(speed _v) < 5}) then {
                    private _tp = typeOf _v;
                    if (_tp == "BCS_CV9030_F" && {(_v distance2D _baseW) <= 300}) then {
                        [_v, "SX_fnc_modLocalService", [_v]] call SX_fnc_ownerDo;
                        if (!isNil "BCS_fnc_apsRearm") then { [_v] call BCS_fnc_apsRearm };
                    };
                    if (_tp == "O_Barsuk_UGV_F" && {(_v distance2D _baseE) <= 300}) then {
                        [_v, "SX_fnc_modLocalService", [_v]] call SX_fnc_ownerDo;
                    };
                };
            } forEach vehicles;

            sleep 60;
        };
    };
};

// Тактическая автоматика (раз в 30 с; применение 1 средства раз в 4–7 минут на каждую сторону)
if (isNil "SX_modAutoLoop") then {
    SX_modAutoLoop = [] spawn {
        waitUntil { sleep 5; time > 30 };
        private _nextUse = createHashMapFromArray [
            ["WEST", serverTime + 240 + random 180],
            ["EAST", serverTime + 240 + random 180]
        ];

        while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
            // стартовая пауза (sx\hold.sqf): ждать её конца, отсчёт первого применения — заново от снятия паузы
            if (call SX_fnc_held) then {
                waitUntil { sleep 5; !(call SX_fnc_held) };
                { _nextUse set [_x, serverTime + 240 + random 180] } forEach ["WEST", "EAST"];
            };
            if (call NF_fnc_warOn) then {
                {
                    private _sideStr = _x;
                    if (serverTime >= (_nextUse get _sideStr)) then {
                        _nextUse set [_sideStr, serverTime + 240 + random 180];
                        private _done = false;
                        private _basePos = _sideStr call SX_fnc_basePos;

                        // Порядок попыток перемешиваем с приоритетом ударных средств, чтобы работали все три ветки
                        private _order = ["fpv", "mavic", "jammer"];
                        if (random 1 < 0.35) then { _order = ["mavic", "fpv", "jammer"] };
                        if (random 1 < 0.20) then { _order = ["jammer", "fpv", "mavic"] };

                        {
                            if (!_done) then {
                                switch (_x) do {
                                    case "fpv": {
                                        private _veh = [_sideStr] call SX_fnc_modFindKnownVehicle;
                                        if (!isNull _veh) then {
                                            private _tPos = getPosATL _veh;
                                            private _backDir = (_tPos getDir _basePos) + (random 40 - 20);
                                            private _fromPos = _tPos getPos [1000 + random 1000, _backDir];
                                            if ([_sideStr, _fromPos, _veh] call SX_fnc_fpvStrike) then {
                                                _done = true;
                                                private _place = [_tPos] call SX_fnc_placeText;
                                                private _wit = [_tPos, 400] call SX_fnc_modWitnessCount;
                                                private _drones = SX_fpvActive getOrDefault [_sideStr, []];
                                                private _uavObj = if (_drones isNotEqualTo []) then { _drones select ((count _drones) - 1) } else { objNull };
                                                private _objs = [_veh] + ([_uavObj] select { !isNull _x });
                                                private _txt = format ["Ударный FPV-дрон направлен по технике противника (%1)", _place];
                                                ["strike", _tPos, _txt, [["side", _sideStr], ["objs", _objs], ["witnesses", _wit], ["scale", 1]]] call SX_fnc_event;
                                                [_sideStr, format ["БПЛА: пуск ударного FPV-дрона по технике противника (%1)", _place]] call NF_fnc_eventSide;
                                            };
                                        };
                                    };
                                    case "mavic": {
                                        private _inf = [_sideStr] call SX_fnc_modFindKnownInfantry;
                                        if (!isNull _inf) then {
                                            private _iPos = getPosATL _inf;
                                            if ([_sideStr, _iPos] call SX_fnc_mavicDrop) then {
                                                _done = true;
                                                private _place = [_iPos] call SX_fnc_placeText;
                                                private _wit = [_iPos, 400] call SX_fnc_modWitnessCount;
                                                private _drones = SX_fpvActive getOrDefault [_sideStr, []];
                                                private _uavObj = if (_drones isNotEqualTo []) then { _drones select ((count _drones) - 1) } else { objNull };
                                                private _objs = [_inf] + ([_uavObj] select { !isNull _x });
                                                private _txt = format ["Квадрокоптер со сбросом гранат работает по пехоте (%1)", _place];
                                                ["strike", _iPos, _txt, [["side", _sideStr], ["objs", _objs], ["witnesses", _wit], ["scale", 1]]] call SX_fnc_event;
                                                [_sideStr, format ["БПЛА: квадрокоптер вышел на сброс гранат по пехоте противника (%1)", _place]] call NF_fnc_eventSide;
                                            };
                                        };
                                    };
                                    case "jammer": {
                                        ([_sideStr] call SX_fnc_modFrontSector) params ["_secName", "_secPos"];
                                        private _jPos = _secPos getPos [80 + random 180, random 360];
                                        private _jObj = [_sideStr, _jPos] call SX_fnc_jammerPlace;
                                        if (!isNull _jObj) then {
                                            _done = true;
                                            private _realPos = getPosATL _jObj;
                                            private _place = [_realPos] call SX_fnc_placeText;
                                            private _wit = [_realPos, 400] call SX_fnc_modWitnessCount;
                                            private _txt = format ["Развёрнута станция подавления дронов (%1)", _place];
                                            ["ew", _realPos, _txt, [["side", _sideStr], ["objs", [_jObj]], ["witnesses", _wit], ["scale", 1]]] call SX_fnc_event;
                                            [_sideStr, format ["РЭБ: у сектора «%1» развёрнута глушилка малых БПЛА (%2)", _secName, _place]] call NF_fnc_eventSide;
                                        };
                                    };
                                };
                            };
                        } forEach _order;
                    };
                } forEach ["WEST", "EAST"];
            };
            sleep 30;
        };
    };
};
