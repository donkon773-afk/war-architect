#include "a38_macros.hpp"
[] spawn {
    sleep 2;
    private _assert = {params ["_ok", "_label", ["_value", ""]]; diag_log format ["[A38][REVIEW] %1 %2 %3", ["FAIL","PASS"] select _ok, _label, _value];};
    private _g = createGroup [west, true];
    private _lead = _g createUnit ["B_Soldier_SL_F", [6000,18000,0], [], 0, "NONE"];
    private _a = _g createUnit ["B_Soldier_F", [6002,18000,0], [], 0, "NONE"];
    private _b = _g createUnit ["B_medic_F", [6004,18000,0], [], 0, "NONE"];
    private _c = _g createUnit ["B_Soldier_F", [6006,18000,0], [], 0, "NONE"];
    _b setVariable ["A38_sofRole", "Медик"];
    private _members = [_a,_b,_c];
    private _aim = [6000,18000,0];
    private _bound = [_lead, format ["%1, %2, держите позицию",groupId _a,groupId _b], _members, _aim] call A38_fnc_sofRadioResolve;
    [(_bound select 0) isEqualTo [_a,_b] && {(_bound select 2) == ""}, "NUMERIC_RECIPIENTS", _bound] call _assert;
    private _medic = [_lead, "медик, ко мне", _members, _aim] call A38_fnc_sofRadioResolve;
    [(_medic select 0) isEqualTo [_b], "ROLE_RECIPIENT", _medic] call _assert;
    private _unknown = [_lead, "99, стой", _members, _aim] call A38_fnc_sofRadioResolve;
    [(_unknown select 2) != "", "UNKNOWN_NO_BROADCAST"] call _assert;
    private _grid = mapGridPosition [6150,18150,0];
    private _move = [_lead, "идите в квадрат " + _grid, _members, _aim] call A38_fnc_sofRadioResolve;
    [(_move select 4) && {(_move select 1) distance2D [6150,18150,0] < 1}, "MAP_GRID", [_grid,_move]] call _assert;
    private _long = [_lead, "координаты 12345678", _members, _aim] call A38_fnc_sofRadioResolve;
    [(_long select 2) != "", "INVALID_GRID"] call _assert;
    private _bad = [_lead, "медик, идите в квадрат 999999", _members, _aim] call A38_fnc_sofRadioResolve;
    [(_bad select 2) != "", "OUTSIDE_MAP"] call _assert;
    [_lead,"CEASE",_aim,objNull,[_a]] remoteExecCall ["A38_fnc_sofRadioExecute",2];
    sleep 0.2;
    [unitCombatMode _a == "BLUE" && {unitCombatMode _b != "BLUE"}, "SELECTIVE_CEASE"] call _assert;
    [_lead,"FIRE",_aim,objNull,[_a]] remoteExecCall ["A38_fnc_sofRadioExecute",2];
    sleep 0.2;
    [unitCombatMode _a == "YELLOW", "RESUME_FIRE"] call _assert;
    private _id = groupId _c;
    deleteVehicle _a;
    sleep 0.2;
    private _after = [_lead, format ["%1, стой", _id], [_b,_c], _aim] call A38_fnc_sofRadioResolve;
    [(_after select 0) isEqualTo [_c], "NUMBERS_AFTER_CASUALTY"] call _assert;
    private _civil = createGroup [civilian,true];
    private _escort = _civil createUnit ["C_man_1",[6008,18000,0],[],0,"NONE"];
    private _op = ["REVIEW-ESCORT","SOF","SOF_ESCORT","test","test","W_PERTH",[4000,18000,0],[],0,1e9,"ACTIVE",[["","ACCEPTED"]],3,2,"","WCOM",
        [false,1,[6500,18000,0],"",false,"RESCUE"],0];
    A38_SOF_OBJECTS = createHashMapFromArray [["REVIEW-ESCORT",[_escort,_civil,diag_tickTime-120]]];
    A38_OPS = [_op];
    [[_lead]] call A38_fnc_sofSceneTick;
    [!isNull _escort && {alive _escort} && {"REVIEW-ESCORT" in A38_SOF_OBJECTS},"ESCORT_SURVIVES_AWAY_FROM_ORIGIN"] call _assert;
    _escort setPosATL [6500,18000,0];_lead setPosATL [6505,18000,0];
    [[_lead]] call A38_fnc_sofSceneTick;
    [(_op select OP_DATA) select 0,"ESCORT_COMPLETES_AT_DESTINATION"] call _assert;
    // Exercise the production storefront against the actual loaded mod configs.
    A38_EXT = createHashMap; A38_ORIGIN = "AUS"; A38_SKILL = 0.65;
    [] call A38_fnc_factionsResolve;
    [] call A38_fnc_sofLogisticsInit;
    private _catalog = call A38_fnc_buyCatalog;
    private _ids = _catalog apply {_x select 0};
    [count (_ids arrayIntersect _ids) == count _ids,"CATALOG_UNIQUE_IDS",count _ids] call _assert;
    private _missing = [];
    {
        private _fac = toLower getText (_x >> "faction");
        private _class = configName _x;
        if ((getNumber (_x >> "scope") == 2 || {getNumber (_x >> "scopeCurator") == 2}) && {getNumber (_x >> "side") == 1}
            && {_class isKindOf "CAManBase" || {_class isKindOf "LandVehicle"} || {_class isKindOf "Air"} || {_class isKindOf "StaticWeapon"}}
            && {!(_class in _ids)}) then {_missing pushBack _class;};
    } forEach ("true" configClasses (configFile >> "CfgVehicles"));
    [count _missing == 0,"COMPLETE_LOADED_CATALOG",_missing] call _assert;
    [(["LIGHT","test","РСЗО Град",0] call A38_fnc_shopCategory) == "MLRS", "CYRILLIC_MODEL_NAMES"] call _assert;
    private _misplaced = _catalog select {
        (_x select 3) in ["LIGHT","SUPPORT","ARMOR"] && {
            private _class = _x select 6;
            getNumber (configFile >> "CfgVehicles" >> _class >> "artilleryScanner") == 1
        }
    };
    [count _misplaced == 0,"ARTILLERY_NOT_IN_CARS",_misplaced apply {_x select 0}] call _assert;
    // Emit a reviewable inventory to catch actual mod names beyond fixed samples.
    {diag_log format ["[A38][CATALOG] %1",[_x select 0,_x select 1,_x select 3,_x select 7]];} forEach (_catalog select {(_x select 3) != "INF"});
    {
        private _origin = _x select 0;
        private _rows = _catalog select {(_x select 7) == _origin};
        private _kinds = ["INF","LIGHT","SUPPORT","ARMOR","MLRS","ARTILLERY","AA","STATIC","HELI","PLANE","UAV"] apply {
            private _kind = _x; [_kind,{(_x select 3) == _kind} count _rows]
        };
        diag_log format ["[A38][REVIEW] CATALOG %1 %2",_origin,_kinds];
        private _squads = _rows select {(_x select 0) == "INF4:" + _origin};
        if (count _squads > 0) then {
            private _classes = (_squads select 0) select 8;
            private _before = units group _lead;
            private _made = [_lead,_classes,4,"REVIEW",true] call A38_fnc_spawnPlayerSquad;
            private _added = (units group _lead) - _before;
            [_made && {(_added apply {typeOf _x}) isEqualTo _classes},"EXACT_SQUAD_" + _origin,_added apply {typeOf _x}] call _assert;
            {deleteVehicle _x;} forEach _added;
        } else {
            [count (_x select 2) == 0,"FACTION_WITHOUT_LOADED_MODELS_" + _origin] call _assert;
        };
    } forEach A38_SHOP_FACTIONS;
    {deleteVehicle _x;} forEach [_lead,_b,_c,_escort];
    diag_log "[A38][REVIEW] DONE";
};
