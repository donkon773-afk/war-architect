/*
    AWX_fnc_buildSpawn  (server, scheduled)
    Spawns the composition of a structure. Buildings are vanilla classes; flags, crews,
    static weapons and garrisons come from the side's A3U faction template and are
    initialised the A3U way (A3A_fnc_createVehicleCrew, A3A_fnc_spawnGroup,
    A3A_fnc_NATOinit, A3A_fnc_AIVEHinit), so the radar and the air defence are crewed
    vehicles of the side and the AWX air-defence loop (AWX_fnc_adLoop) picks them up.

    fob          HQ building, faction flag, supply crate
    barracks, lightDepot, heavyDepot, hangar   the building only (orders: AWX_fnc_buildProduce)
    helipad      square helipad and a windsock
    radar        faction radar (vehicleRadar), crewed
    airDefense   faction SAM / AA vehicle / AA static, crewed
    observation  patrol tower with a sniper team inside (reports enemies, AWX_fnc_buildLoop)
    checkpoint   bunker, bar gate, sandbags, crewed static MG and a fire team defending it

    Arguments: 0 <STRING> structure id, 1 <ARRAY> position, 2 <NUMBER> direction, 3 <SIDE>
    Return: [<OBJECT> key object (objNull on failure), <ARRAY> objects, <ARRAY> groups]
*/
params [["_type", "", [""]], ["_pos", [0, 0, 0], [[]]], ["_dir", 0, [0]], ["_side", sideUnknown, [sideUnknown]]];
private _faction = missionNamespace getVariable [["A3A_faction_occ", "A3A_faction_inv"] select (_side == Invaders), createHashMap];
private _objects = [];
private _groups = [];
_pos = [_pos select 0, _pos select 1, 0];

// offset right (_dx) and forward (_dy) of the structure direction
private _at = {
    params ["_dx", "_dy"];
    [(_pos select 0) + _dx * cos _dir + _dy * sin _dir, (_pos select 1) - _dx * sin _dir + _dy * cos _dir, 0]
};
private _make = {
    params ["_class", ["_dx", 0], ["_dy", 0], ["_rd", 0]];
    if !(_class isEqualType "" && {isClass (configFile >> "CfgVehicles" >> _class)}) exitWith { objNull };
    private _p = [_dx, _dy] call _at;
    private _o = createVehicle [_class, _p, [], 0, "CAN_COLLIDE"];
    _o setDir (_dir + _rd);
    _o setPosATL _p;
    if (_o isKindOf "AllVehicles") then { _o setVectorUp (surfaceNormal _p) };
    _objects pushBack _o;
    _o
};
private _tiered = {
    params ["_key"];
    private _value = _faction getOrDefault [_key, []];
    if (_value isEqualType [] && {_value isNotEqualTo []}) then { [_value] call SCRT_fnc_unit_getTiered } else { [] }
};
private _crew = {
    params ["_veh"];
    if (isNull _veh) exitWith { grpNull };
    private _unitType = if (_veh isKindOf "StaticWeapon") then { ["unitTierStaticCrew"] call _tiered } else { _faction getOrDefault ["unitCrew", ""] };
    if !(_unitType isEqualType "" && {_unitType != ""}) exitWith { grpNull };
    private _g = [_side, _veh, _unitType] call A3A_fnc_createVehicleCrew;
    { [_x, "", false, "defence"] call A3A_fnc_NATOinit } forEach units _g;
    [_veh, _side, "defence"] call A3A_fnc_AIVEHinit;
    _g setBehaviour "AWARE";
    _g setCombatMode "RED";
    _veh setVehicleRadar 1;
    _groups pushBack _g;
    _g
};
private _garrison = {
    params ["_groupKey", "_p"];
    private _types = [_groupKey] call _tiered;
    if !(_types isEqualType [] && {_types isNotEqualTo []}) exitWith { grpNull };
    private _g = [_p, _side, _types] call A3A_fnc_spawnGroup;
    { [_x, "", false, "defence"] call A3A_fnc_NATOinit } forEach units _g;
    _groups pushBack _g;
    _g
};

private _key = objNull;
switch (_type) do {
    case "fob": {
        _key = ["Land_Cargo_HQ_V1_F"] call _make;
        [_faction getOrDefault ["flag", "Flag_NATO_F"], 10, 7] call _make;
        ["B_supplyCrate_F", -9, 6, 90] call _make;
    };
    case "helipad": {
        _key = ["Land_HelipadSquare_F"] call _make;
        ["Windsock_01_F", 13, 13] call _make;
    };
    case "radar";
    case "airDefense": {
        _key = [[_type, _side] call AWX_fnc_buildKeyClass] call _make;
        [_key] call _crew;
    };
    case "observation": {
        _key = ["Land_Cargo_Patrol_V1_F"] call _make;
        private _g = ["groupTierSniper", [-6, -6] call _at] call _garrison;
        if (!isNull _g) then {
            private _spots = _key buildingPos -1;
            {
                if (_spots isNotEqualTo []) then { _x setPosATL (_spots select (_forEachIndex mod count _spots)) };
                _x setUnitPos "UP";
                doStop _x;
            } forEach units _g;
            _g setBehaviour "AWARE";
        };
    };
    case "checkpoint": {
        _key = ["Land_BagBunker_Small_F", -7, 0] call _make;
        ["Land_BarGate_F", 4, 0] call _make;
        ["Land_BagFence_Round_F", 9, -3, 180] call _make;
        ["Land_BagFence_Round_F", -1, -4, 180] call _make;
        private _statics = (_faction getOrDefault ["staticMGs", []]) select { isClass (configFile >> "CfgVehicles" >> _x) };
        if (_statics isNotEqualTo []) then { [[_statics select 0, -3, -2] call _make] call _crew };
        private _g = ["groupTierFireteam", [-6, -8] call _at] call _garrison;
        if (!isNull _g) then { [_g, _pos] call BIS_fnc_taskDefend };
    };
    default {
        private _class = [_type, _side] call AWX_fnc_buildKeyClass;
        if (_class != "") then { _key = [_class] call _make };
    };
};
if (isNull _key) then {
    { deleteVehicle _x } forEach _objects;
    { { deleteVehicle _x } forEach units _x; deleteGroup _x } forEach _groups;
    _objects = [];
    _groups = [];
};
[_key, _objects, _groups]
