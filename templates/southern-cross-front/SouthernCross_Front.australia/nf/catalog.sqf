// Индексы каталога принадлежат машине, которая показывает меню или проводит покупку.
NF_catalogReady = false;
NF_catalogTabs = createHashMap;
NF_catalogItems = createHashMap;
NF_catalogSearchText = createHashMap;
NF_fnc_catalogPut = {
    params ["_item"];
    _item params ["_key","_tab"];
    NF_catalogItems set [_key,_item];
    if (hasInterface) then {NF_catalogSearchText set [_key,toLower (_key + " " + (_item select 2))]};
    if !(_tab in NF_catalogTabs) then {NF_catalogTabs set [_tab,[]]};
    (NF_catalogTabs get _tab) pushBack _item;
};
{
    private _item = +_x;
    _item params ["_key","","","","","_kind","_types"];
    if (_kind == "air") then {
        private _cls = [(_types select 0)] call NF_fnc_firstClass;
        if (_cls isKindOf "Helicopter") then {_item set [1,"heli"]};
    };
    if ((_item select 3) == "mlrs") then {_item set [1,"mlrs"]};
    if ((_item select 3) == "arty") then {_item set [1,"arty"]};
    if ([_item] call NF_fnc_shopCanBuy) then {[_item] call NF_fnc_catalogPut};
} forEach NF_shop;
{
    _x params ["_nation","_title","_classes"];
    if (_classes findIf {!isClass (configFile >> "CfgVehicles" >> _x)} < 0) then {
        [["s_nat_" + _nation,"inf",_title + " · отделение (7)","man",235,"squad",_classes]] call NF_fnc_catalogPut;
    };
} forEach NF_nations;

NF_fnc_catalogEntry = {
    params ["_cfg"];
    if (!isClass _cfg || {getNumber (_cfg >> "scope") != 2} || {getNumber (_cfg >> "side") != 1}) exitWith {[]};
    private _cls = configName _cfg;
    private _title = getText (_cfg >> "displayName");
    if (_title == "" || {_cls isKindOf "ParachuteBase"}) exitWith {[]};
    private _name = toLower (_cls + " " + getText (_cfg >> "editorSubcategory") + " " + _title);
    private _spec = switch (true) do {
        case (_cls isKindOf "CAManBase"): {["inf","man",40,"man"]};
        case (_cls isKindOf "Plane"): {["air","air",1450,"air"]};
        case (_cls isKindOf "Helicopter"): {["heli","air",860,"air"]};
        case (_cls isKindOf "Ship"): {if (getNumber (_cfg >> "hasDriver") == 1) then {["sea","light",280,"veh"]} else {[]}};
        case (!(_cls isKindOf "LandVehicle")): {[]};
        case (["mlrs","m270","himars","mlrs_system","rm70","rm_70","mrls","rszo","рсзо","lars2"] findIf {_name find _x >= 0} >= 0): {["mlrs","mlrs",1350,"crew"]};
        case (getNumber (_cfg >> "artilleryScanner") > 0): {["arty","arty",950,["crew","static"] select (_cls isKindOf "StaticWeapon")]};
        case (_cls isKindOf "StaticWeapon"): {["sta","static",550,"static"]};
        case (_cls isKindOf "Tank"): {["veh","heavy",850,"crew"]};
        case (_cls isKindOf "Wheeled_APC_F"): {["veh","heavy",590,"crew"]};
        case (_cls isKindOf "Car" || {_cls isKindOf "Motorcycle"}): {["veh","light",210,"veh"]};
        default {[]};
    };
    if (_spec isEqualTo []) exitWith {[]};
    _spec params ["_tab","_pool","_cost","_kind"];
    private _faction = getText (configFile >> "CfgFactionClasses" >> getText (_cfg >> "faction") >> "displayName");
    if (_faction != "") then {_title = _title + " · " + _faction};
    ["cfg_" + toLower _cls,_tab,_title,_pool,_cost,_kind,[[_cls]]]
};
NF_fnc_catalogWater = {
    params ["_origin","_class"];
    private _pos = [];
    private _depth = 2 max ((sizeOf _class) / 10);
    {
        private _distance = _x;
        for "_angle" from 0 to 330 step 30 do {
            private _test = _origin getPos [_distance,_angle];
            if (surfaceIsWater _test && {getTerrainHeightASL _test < -_depth} && {(_test nearEntities ["Ship",25]) isEqualTo []}) exitWith {_pos = [_test select 0,_test select 1,0]};
        };
        if (_pos isNotEqualTo []) exitWith {};
    } forEach [35,90,180,360,650,1000,1600,2400];
    _pos
};
[] spawn {
    private _root = configFile >> "CfgVehicles";
    private _eligible = createHashMap;
    private _until = diag_tickTime + 0.002;
    for "_i" from 0 to (count _root - 1) do {
        private _cfg = _root select _i;
        private _item = [_cfg] call NF_fnc_catalogEntry;
        if (_item isNotEqualTo []) then {
            private _tab = _item select 1;
            if !(_tab in _eligible) then {_eligible set [_tab,[]]};
            (_eligible get _tab) pushBack [toLower (_item select 2),_item select 0,_item];
        };
        if (diag_tickTime >= _until) then {uiSleep 0.01; _until = diag_tickTime + 0.002};
    };
    {
        private _bucket = _eligible get _x;
        _bucket sort true;
        {
            [_x select 2] call NF_fnc_catalogPut;
            if (diag_tickTime >= _until) then {uiSleep 0.01; _until = diag_tickTime + 0.002};
        } forEach _bucket;
        uiSleep 0.01;
    } forEach keys _eligible;
    NF_catalogReady = true;
    ["CATALOG",format ["Готово: %1; %2",count NF_catalogItems,(keys NF_catalogTabs) apply {[_x,count (NF_catalogTabs get _x)]}]] call NF_fnc_log;
};
