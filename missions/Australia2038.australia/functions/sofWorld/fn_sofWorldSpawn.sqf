/* Creates one temporary world asset inside the director's budget. Returns [vehicle, group]. */
#include "..\..\a38_macros.hpp"
params ["_kind", "_coalition", "_centre", ["_heading", random 360], ["_class", ""]];
if (!isServer || {isRemoteExecuted} || {isNil "A38_WORLD_ASSETS"}) exitWith { [objNull, grpNull] };
private _air = _kind in ["FLIGHT", "DOGFIGHT", "CAS", "CRUISE"];
private _isAirAsset = { (_x select 0) in ["FLIGHT", "DOGFIGHT", "CAS", "CRUISE"] };
private _airCount = _isAirAsset count A38_WORLD_ASSETS;
private _airCap = [2, 3, 4] select ((["A38_Profile", 1] call BIS_fnc_getParamValue) min 2);
private _groundCap = [2, 4, 5] select ((["A38_Profile", 1] call BIS_fnc_getParamValue) min 2);
if ((_air && {_airCount >= _airCap}) || {!_air && {count A38_WORLD_ASSETS - _airCount >= _groundCap}}) exitWith { [objNull, grpNull] };

private _pools = A38_POOLS select { (_x select 1) == _coalition };
private _classes = [];
switch (_kind) do {
    case "BREAKDOWN": { _classes = ["C_Offroad_01_F", "C_Van_01_transport_F"]; };
    case "RELIEF": { _classes = ["Box_NATO_Equip_F"]; };
    case "PATROL": { { _classes append (_x select 3); } forEach _pools; };
    case "ARMOR": {
        { _classes append ((_x select 5) + (_x select 6)); } forEach _pools;
    };
    case "FLIGHT";
    case "DOGFIGHT": { _classes = A38_WORLD_AIR select _coalition; };
};
if (_kind == "DOGFIGHT") then { _classes = A38_WORLD_FIGHTERS select _coalition; };
if (_class == "" && {count _classes > 0}) then { _class = selectRandom _classes; };
if (_class == "" || {!isClass (configFile >> "CfgVehicles" >> _class)}) exitWith { [objNull, grpNull] };
private _side = [west, east, independent, civilian] select _coalition;
private _players = allPlayers select {alive _x && {!(_x isKindOf "HeadlessClient_F")}};
private _inMap = {
    params ["_pos"];
    (_pos select 0) > 100 && {(_pos select 1) > 100}
        && {(_pos select 0) < worldSize - 100} && {(_pos select 1) < worldSize - 100}
};
private _pos = [];
if (_air) then {
    private _range = if (_kind == "CRUISE") then { 5600 } else { 3600 };
    for "_offset" from 0 to 330 step 30 do {
        private _candidate = _centre getPos [_range, (_heading + _offset + 180) mod 360];
        if ([_candidate] call _inMap && {_players findIf { _x distance2D _candidate < 2200 } < 0}) exitWith { _pos = _candidate; };
    };
} else {
    private _minDist = if (_kind in ["BREAKDOWN", "RELIEF"]) then { 260 } else { 580 };
    private _roadList = (_centre nearRoads 900) select {
        private _r = _x;
        _r distance2D _centre > _minDist && {_players findIf { _x distance2D _r < _minDist } < 0}
    };
    if (count _roadList > 0) then {
        private _road = selectRandom _roadList;
        _pos = (getPosATL _road) findEmptyPosition [3, 22, _class];
    } else {
        _pos = [_centre, _minDist, 980, 6, 0, 0.3, 0, [], [_centre, _centre]] call BIS_fnc_findSafePos;
    };
    if (count _pos < 2 || {!([_pos] call _inMap)} || {surfaceIsWater _pos}
        || {_players findIf { _x distance2D _pos < _minDist } >= 0}) then { _pos = []; };
};
if (count _pos < 2) exitWith { [objNull, grpNull] };
_pos = [_pos select 0, _pos select 1, 0];

private _vehicle = objNull;
private _group = grpNull;
private _units = [];
if (_kind == "PATROL") then {
    _group = createGroup [_side, true];
    if (!isNull _group) then {
        for "_i" from 1 to 4 do {
            private _soldier = _group createUnit [selectRandom _classes, _pos, [], 8, "FORM"];
            if (!isNull _soldier) then { _soldier setSkill A38_SKILL; _units pushBack _soldier; };
        };
    };
} else {
    _vehicle = createVehicle [_class, _pos, [], 0, ["NONE", "FLY"] select _air];
    if (!isNull _vehicle) then {
        private _dir = _vehicle getDir _centre;
        _vehicle setDir _dir;
        if (_air) then {
            private _height = [320, 1250] select (_kind == "CRUISE");
            _vehicle setPosATL [_pos select 0, _pos select 1, _height];
            _vehicle setVelocity [sin _dir * 170, cos _dir * 170, 0];
            _vehicle flyInHeight _height;
        };
        if (_kind in ["BREAKDOWN", "RELIEF"]) then {
            if (_kind == "BREAKDOWN") then {
                _vehicle setDamage 0.5;
                _vehicle setFuel 0.18;
            } else {
                clearWeaponCargoGlobal _vehicle;
                clearMagazineCargoGlobal _vehicle;
                clearBackpackCargoGlobal _vehicle;
                clearItemCargoGlobal _vehicle;
                _vehicle addItemCargoGlobal ["FirstAidKit", 8];
            };
        } else {
            _group = createVehicleCrew _vehicle;
            _units = crew _vehicle;
            if (isNull _group && {count _units > 0}) then { _group = group (_units select 0); };
            if (!isNull _group && {side _group != _side}) then {
                private _newGroup = createGroup [_side, true];
                if (!isNull _newGroup) then {
                    _units joinSilent _newGroup;
                    _group = _newGroup;
                };
            };
            { _x setSkill A38_SKILL; } forEach _units;
        };
    };
};
private _ok = if (_kind in ["BREAKDOWN", "RELIEF"]) then { !isNull _vehicle } else {
    !isNull _group && {count _units > 0} && {side _group == _side}
    && {_kind == "PATROL" || {!isNull driver _vehicle}}
};
if (!_ok) exitWith {
    { if (!isNull _x && {!isPlayer _x}) then { deleteVehicle _x; }; } forEach _units;
    if (!isNull _vehicle) then { deleteVehicle _vehicle; };
    if (!isNull _group && {count units _group == 0}) then { deleteGroup _group; };
    [objNull, grpNull]
};
if (!isNull _group) then {
    _group setBehaviour (["AWARE", "COMBAT"] select (_kind in ["DOGFIGHT", "ARMOR"]));
    _group setCombatMode (["RED", "BLUE"] select (_kind in ["FLIGHT", "CAS", "CRUISE"]));
    if (_kind == "CRUISE") then {
        // Native RHS AI also monitors assignedTarget. Only the scheduled strike may designate it.
        { _x disableAI "TARGET"; _x disableAI "AUTOTARGET"; } forEach _units;
    };
    private _wp = _group addWaypoint [_centre, 0];
    _wp setWaypointType (["MOVE", "SAD"] select (_kind in ["PATROL", "DOGFIGHT", "ARMOR"]));
    _wp setWaypointCompletionRadius ([45, 350] select _air);
    if (_kind == "FLIGHT") then {
        private _out = _centre getPos [7500, _vehicle getDir _centre];
        (_group addWaypoint [_out, 0]) setWaypointType "MOVE";
    };
};
private _ttl = if (_air) then { 280 } else { 400 };
A38_WORLD_ASSETS pushBack [_kind, _vehicle, _group, _units, diag_tickTime, diag_tickTime + _ttl, _centre];
["WORLD", ["spawn %1 side=%2 class=%3 pos=%4", _kind, _coalition, _class, _pos]] call A38_fnc_log;
[_vehicle, _group]
