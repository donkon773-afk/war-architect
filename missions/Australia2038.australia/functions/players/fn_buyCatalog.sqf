/*
    Western Coalition catalog, derived once per machine from loaded faction classes.
    Rows: [id, displayName, price, category, men, description, class, origin, optional exact squad classes].
    Vehicle IDs are exact CfgVehicles class names. The server builds its own allowlist.
*/
private _infantry = [
    ["INF4", "Отделение (4 бойца)", 200, "INF", 4, "Четыре бойца вашей фракции поступят под ваше командование.", "", ""],
    ["INF8", "Усиленное отделение (8 бойцов)", 380, "INF", 8, "Восемь бойцов вашей фракции поступят под ваше командование.", "", ""]
];
if (isNil "A38_SHOP_FACTIONS") exitWith { _infantry };
if (!isNil "A38_SHOP_CATALOG") exitWith { A38_SHOP_CATALOG };

private _origins = createHashMap;
{
    _x params ["_origin", "_label", "_factions"];
    { if !(_x in _origins) then { _origins set [_x, _origin]; }; } forEach _factions;
} forEach A38_SHOP_FACTIONS;
A38_shopCfgFactions = keys _origins;
private _configs = "(getNumber (_x >> 'scope') == 2 || {getNumber (_x >> 'scopeCurator') == 2}) && {getNumber (_x >> 'side') == 1} && {toLower (getText (_x >> 'faction')) in A38_shopCfgFactions}" configClasses (configFile >> "CfgVehicles");
A38_shopCfgFactions = nil;

private _rows = [];
{
    private _class = configName _x;
    if (_class isKindOf "CAManBase" || {_class isKindOf "LandVehicle"} || {_class isKindOf "Air"} || {_class isKindOf "StaticWeapon"}) then {
        private _name = getText (_x >> "displayName");
        private _origin = _origins get (toLower getText (_x >> "faction"));
        private _uav = getNumber (_x >> "isUav") == 1;
        private _kind = switch (true) do {
            case (_class isKindOf "CAManBase"): { "INF" };
            case (_class isKindOf "StaticWeapon"): { "STATIC" };
            case _uav: { "UAV" };
            case (_class isKindOf "Plane"): { "PLANE" };
            case (_class isKindOf "Helicopter"): { "HELI" };
            case (_class isKindOf "Tank" || {_class isKindOf "Wheeled_APC_F"}): { "ARMOR" };
            case (getNumber (_x >> "transportAmmo") > 0 || {getNumber (_x >> "transportFuel") > 0}
                || {getNumber (_x >> "transportRepair") > 0} || {getNumber (_x >> "attendant") == 1}
                || {_class isKindOf "Truck_F" && {getNumber (_x >> "transportSoldier") >= 8}}): { "SUPPORT" };
            default { "LIGHT" };
        };
        _kind = [_kind, _class, _name, getNumber (_x >> "artilleryScanner")] call A38_fnc_shopCategory;
        // Vehicles of the mods only. Of vanilla, stationary air defence and radars stay.
        private _source = configSourceAddonList _x;
        private _vanilla = !(_class isKindOf "CAManBase") && {count _source > 0} && {((toLower (_source select 0)) find "a3_") == 0}
            && {!(_class isKindOf "StaticWeapon" && {_kind == "AA"})};
        if (!_vanilla) then {
        private _price = switch (_kind) do {
            case "INF": {if (getNumber (_x >> "attendant") == 1 || {getNumber (_x >> "engineer") == 1}) then {80} else {60}};
            case "STATIC": { if (_uav) then { 900 } else { 220 } };
            case "UAV": { if (_class isKindOf "Plane") then { 1450 } else { if (getNumber (_x >> "armor") > 80) then { 760 } else { 320 } } };
            case "MLRS": { 1900 };
            case "ARTILLERY": { if (_class isKindOf "StaticWeapon") then {350} else {1500} };
            case "AA": { 1250 };
            case "PLANE": { 2100 };
            case "HELI": { 1450 };
            case "ARMOR": { if (getNumber (_x >> "transportSoldier") > 0) then { 720 } else { 1200 } };
            case "SUPPORT": { 240 };
            default { if (getNumber (_x >> "armor") > 80) then { 360 } else { 170 } };
        };
        private _desc = if (_uav) then { "С расчётом БПЛА. Для управления выдаётся терминал." } else { "Без экипажа." };
        if (_kind == "INF") then {_desc = "Один боец выбранной фракции с указанной специальностью и штатным снаряжением вступит в ваш отряд.";};
        if (_class isKindOf "Air" && {!(_uav && {_class isKindOf "Helicopter"})}) then {
            _desc = _desc + " Поставка на ближайший действующий аэродром НАТО.";
        };
        private _factionName = getText (configFile >> "CfgFactionClasses" >> getText (_x >> "faction") >> "displayName");
        _desc = _factionName + ". " + _desc + " Модель: " + _class;
        _rows pushBack [toLower _name, [_class, [_name, _class] select (_name == ""), _price, _kind, [0,1] select (_kind == "INF"), _desc, _class, _origin]];
        };
    };
} forEach _configs;
_rows sort true;
A38_SHOP_CATALOG = _infantry + (_rows apply { _x select 1 });
{
    _x params ["_origin", "_label"];
    private _fighters = A38_SHOP_CATALOG select {
        (_x select 3) == "INF" && {(_x select 7) == _origin} && {(_x select 6) != ""}
        && {private _lower = toLower (_x select 6); (["pilot","crew","unarmed","survivor","story","_vr","diver"] findIf {(_lower find _x) >= 0}) < 0}
    };
    if (count _fighters > 0) then {
        private _baseClass = (_fighters select 0) select 6;
        private _pick = {
            params ["_property", "_value"];
            private _i = _fighters findIf {getText (configFile >> "CfgVehicles" >> (_x select 6) >> _property) == _value};
            if (_i < 0) then {_baseClass} else {(_fighters select _i) select 6}
        };
        private _rifle = ["role","Rifleman"] call _pick;
        private _gunner = ["role","MachineGunner"] call _pick;
        private _medicIndex = _fighters findIf {getNumber (configFile >> "CfgVehicles" >> (_x select 6) >> "attendant") == 1};
        private _medic = if (_medicIndex < 0) then {_rifle} else {(_fighters select _medicIndex) select 6};
        private _four = [_rifle,_gunner,_rifle,_medic];
        {
            _x params ["_count","_price","_classes"];
            private _names = _classes apply {getText (configFile >> "CfgVehicles" >> _x >> "displayName")};
            A38_SHOP_CATALOG pushBack [format ["INF%1:%2",_count,_origin], format ["Группа: %1 бойцов",_count],_price,"INF",_count,
                format ["%1. Состав: %2. Все бойцы поступят под ваше командование.",_label,_names joinString ", "],"",_origin,_classes];
        } forEach [[4,200,_four],[8,380,_four + [_rifle,_gunner,_rifle,_medic]]];
    };
} forEach A38_SHOP_FACTIONS;
A38_SHOP_CATALOG
