/* Load persistent field sites and prepare the coalition equipment allowlist. */
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};

A38_BUILDINGS = [];
A38_BUILT_PUBLIC = [];
A38_BUILD_NEXT = 1;
A38_TRAVEL_READY = createHashMap;
A38_PURCHASED = [];
A38_PURCHASES_PENDING = [];

A38_SHOP_FACTIONS = [["NATO", "Общий склад НАТО", ["blu_f", "blu_w_f", "blu_ctrg_f", "blu_w_emp_f"]]];
// Storefront aliases are broader than the tactical spawning pool: include every
// service, camouflage and climate variant, without changing campaign formations.
private _extra = createHashMapFromArray [
    ["US", ["CUP_B_US_Army", "CFP_B_USRANGERS_WDL", "rhs_faction_usaf", "rhs_faction_usn"]],
    ["UK", ["B_UKMBAgreen", "B_UKRN", "B_UKUN"]]
];
private _allFactions = ("true" configClasses (configFile >> "CfgFactionClasses")) apply {configName _x};
{
    _x params ["_id", "_name", "_side", "_preferred"];
    if (_side == SIDE_W) then {
        private _wanted = _preferred + (_extra getOrDefault [_id, []]);
        if (_id == "UK") then {_wanted append (_allFactions select {(toLower _x find "uk3cb_baf_faction_") == 0});};
        if (_id == "UA") then {_wanted append (_allFactions select {(toLower _x find "b_afou") == 0});};
        private _loaded = _wanted select { isClass (configFile >> "CfgFactionClasses" >> _x) };
        private _pool = A38_POOLS findIf { (_x select 0) == _id };
        if (_pool >= 0) then {
            private _used = (A38_POOLS select _pool) select 2;
            if (_used != "" && {toLower _used != "blu_f"}) then { _loaded pushBackUnique _used; };
        };
        A38_SHOP_FACTIONS pushBack [_id, _name, (_loaded apply { toLower _x }) arrayIntersect (_loaded apply { toLower _x })];
    };
} forEach (call compile preprocessFileLineNumbers "data\factions.sqf");
private _mapped = [];
{_mapped append (_x select 2);} forEach A38_SHOP_FACTIONS;
private _other = [];
{
    private _fac = toLower getText (_x >> "faction");
    if !(_fac in _mapped) then {_other pushBackUnique _fac;};
} forEach ("getNumber (_x >> 'side') == 1 && {getNumber (_x >> 'scope') == 2 || {getNumber (_x >> 'scopeCurator') == 2}}" configClasses (configFile >> "CfgVehicles"));
_other sort true;
{
    private _label = getText (configFile >> "CfgFactionClasses" >> _x >> "displayName");
    if (_label == "") then {_label = ["Без обозначения", _x] select (_x != "");};
    A38_SHOP_FACTIONS pushBack ["EXTRA_" + _x, "Союзники: " + _label, [_x]];
} forEach _other;
private _catalog = call A38_fnc_buyCatalog;
publicVariable "A38_SHOP_FACTIONS";

private _saved = A38_EXT getOrDefault ["BASES", []];
if (_saved isEqualType []) then {
    { [objNull, "", _x] call A38_fnc_sofLogisticsBuild; } forEach (_saved select [0, 48]);
};

private _savedVehicles = A38_EXT getOrDefault ["PURCHASES", []];
if (_savedVehicles isEqualType []) then {
    {
        if (_x isEqualType [] && {count _x == 6}) then {
            _x params ["_class", "_pos", "_dir", "_fuel", "_damage", "_uid"];
            if (_class isEqualType "" && {_uid isEqualType ""} && {_uid != ""}
                && {_pos isEqualType []} && {count _pos == 3} && {(_pos findIf { !(_x isEqualType 0) }) < 0}
                && {(_pos select 0) > 0} && {(_pos select 1) > 0}
                && {(_pos select 0) < worldSize} && {(_pos select 1) < worldSize}
                && {_dir isEqualType 0} && {_fuel isEqualType 0} && {_fuel >= 0} && {_fuel <= 1}
                && {_damage isEqualType 0} && {_damage >= 0} && {_damage < 1}) then {
                private _index = _catalog findIf { (_x select 6) == _class && {_class != ""} && {(_x select 3) != "INF"} };
                private _veh = objNull;
                if (_index >= 0) then {
                    private _parking = _pos findEmptyPosition [0, 50, _class];
                    if !(_parking isEqualTo [] || {surfaceIsWater _parking}) then {
                        isNil {
                            _veh = createVehicle [_class, _parking, [], 0, "NONE"];
                            if (!isNull _veh) then {
                                _veh setVariable ["BIS_enableRandomization", false];
                                _veh setDir _dir;
                                _veh setFuel _fuel;
                                _veh setDamage _damage;
                                if (getNumber (configFile >> "CfgVehicles" >> _class >> "isUav") == 1) then {
                                    createVehicleCrew _veh;
                                    if ((crew _veh findIf { alive _x }) < 0) then { deleteVehicle _veh; _veh = objNull; };
                                };
                                if (!isNull _veh) then {
                                    _veh setVariable ["A38_buyer", _uid, true];
                                    _veh setVariable ["A38_assetPark", [getPosATL _veh, getDir _veh]];
                                };
                            };
                        };
                    };
                };
                if (isNull _veh) then { A38_PURCHASES_PENDING pushBack _x; } else { A38_PURCHASED pushBack _veh; };
            };
        };
    } forEach (_savedVehicles select [0, 48]);
};
[] call A38_fnc_sofLogisticsTick;
["LOGISTICS", ["catalog=%1 fieldSites=%2 purchases=%3 waiting=%4", count _catalog, count A38_BUILDINGS,
    count A38_PURCHASED, count A38_PURCHASES_PENDING]] call A38_fnc_log;
