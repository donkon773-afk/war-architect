/*
    A38_fnc_sofOpsCorridor — one pass of an SOF_CORRIDOR scene.

    params: ["trucks", 2, "seconds", 480]
    Civilian trucks wait at the operation point until an accepted human is within 350 m (OP_DATA[1] = 1), then
    drive toward the base by points on the nearest roads. Once they move they do not wait for anyone.
    OP_DATA[8] is the time on the road, OP_DATA[2] the place a save restores them to, OP_DATA[10] the ambushes
    already sent. Ambushes of the ORA appear ahead of the trucks, out of sight of the nearest accepted human.
    Success: one truck reached the last point, or the time ran out with one still alive. Failure: none left.
    The drivers are in a West group on purpose: nobody would ever shoot at a civilian one.

    Params and returns: see A38_fnc_sofOpsEvac.
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_op", "_scene", "_cfg", "_players", "_dt", "_nearest", "_range"];
private _data = _op select OP_DATA;
private _id = _op select OP_ID;
private _seconds = _cfg getOrDefault ["seconds", 480];
private _base = getMarkerPos "A38_base";
private _trucks = _scene getOrDefault ["trucks", []];

private _nearestRoad = {
    params ["_point", "_radius"];
    private _roads = _point nearRoads _radius;
    if (count _roads == 0) exitWith { [_point select 0, _point select 1, 0] };
    private _best = _roads select 0;
    { if ((_x distance2D _point) < (_best distance2D _point)) then { _best = _x; }; } forEach _roads;
    private _at = getPosATL _best;
    [_at select 0, _at select 1, 0]
};

if (count _trucks == 0) exitWith {
    private _start = _data select 2;
    if (count _start != 3) then { _start = +(_op select OP_POS); };
    _scene set ["pos", _start];
    if (!isNull _nearest && {_range <= 1200} && {A38_SOFOPS_PASS < 1}) then {
        private _grp = createGroup [west, true];
        if (!isNull _grp) then {
            A38_SOFOPS_PASS = A38_SOFOPS_PASS + 1;
            private _route = [];
            private _from = [_start, 200] call _nearestRoad;
            private _head = _from;
            private _length = (_from distance2D _base) min 4800;
            private _legs = (ceil (_length / 700)) max 1;
            for "_i" from 1 to _legs do {
                _head = [_head getPos [_length / _legs, _head getDir _base], 220] call _nearestRoad;
                _route pushBack _head;
            };
            private _classes = ["C_Truck_02_covered_F", "C_Truck_02_transport_F", "C_Van_01_box_F", "C_Van_01_transport_F", "C_Offroad_01_F"] select { isClass (configFile >> "CfgVehicles" >> _x) };
            private _heading = _from getDir (_route select 0);
            for "_i" from 0 to ((_cfg getOrDefault ["trucks", 2]) - 1) do {
                private _class = selectRandom _classes;
                private _at = _from getPos [_i * 24, _heading + 180];
                private _free = _at findEmptyPosition [0, 45, _class];
                if (count _free == 3) then { _at = _free; };
                private _truck = createVehicle [_class, _at, [], 0, "NONE"];
                if (!isNull _truck) then {
                    _truck setDir _heading;
                    _truck setVariable ["A38_noRoad", true, true];
                    createVehicleCrew _truck;
                    private _old = group effectiveCommander _truck;
                    if (count crew _truck == 0) then {
                        (_grp createUnit ["C_man_1", _at, [], 0, "NONE"]) moveInDriver _truck;
                    };
                    (crew _truck) joinSilent _grp;
                    if (!isNull _old && {_old != _grp}) then { deleteGroup _old; };
                    _trucks pushBack _truck;
                    (_scene get "vehicles") pushBack _truck;
                    (_scene get "crew") append (crew _truck);
                };
            };
            if (count _trucks == 0) then {
                deleteGroup _grp;
            } else {
                _grp setBehaviour "CARELESS";
                _grp setCombatMode "BLUE";
                _grp setFormation "COLUMN";
                _grp setSpeedMode "LIMITED";
                _grp allowFleeing 0;
                (_scene get "groups") pushBack _grp;
                _scene set ["convoy", _grp];
                _scene set ["route", _route];
                _scene set ["trucks", _trucks];
                A38_SOF_OBJECTS set [_id, [_trucks select 0, grpNull, diag_tickTime]];
            };
        };
    };
    ""
};

private _live = _trucks select { alive _x && {alive driver _x} };
if (count _live == 0) exitWith { "FAILED" };
private _lead = _live select 0;
private _leadAt = getPosATL _lead;
_scene set ["pos", _leadAt];

private _phase = _data select 1;
if (_phase == 0 && {(_players findIf { ((_x select 1) distance2D _lead) < 350 }) >= 0}) then {
    _phase = 1;
    _data set [1, 1];
};
if (_phase == 0) exitWith { "" };

private _route = _scene get "route";
private _end = _route select (count _route - 1);
if !(_scene getOrDefault ["moving", false]) then {
    private _grp = _scene get "convoy";
    {
        private _wp = _grp addWaypoint [_x, 0];
        _wp setWaypointType "MOVE";
        _wp setWaypointCompletionRadius 30;
    } forEach _route;
    _scene set ["moving", true];
    _scene set ["sticky", true];
    if ((_data select 8) <= 0) then {
        ["INTEL", "Колонна", "Машины пошли. Держитесь рядом, дорогу мы не знаем.", _players apply { _x select 1 }] call A38_fnc_radioSay;
    };
};

private _elapsed = (_data select 8) + _dt;
_data set [8, _elapsed];
_data set [2, [_leadAt select 0, _leadAt select 1, 0]];
if ((_live findIf { _x distance2D _end < 60 }) >= 0 || {_elapsed >= _seconds}) exitWith { "DONE" };

private _marks = [0.04, 0.33, 0.62];
private _sent = _data param [10, 0];
if (_sent < count _marks && {_elapsed >= (_marks select _sent) * _seconds} && {!isNull _nearest} && {(_nearest distance2D _lead) < 1600}) then {
    private _ahead = _end;
    private _toEnd = _lead distance2D _end;
    {
        if ((_x distance2D _end) < _toEnd && {(_lead distance2D _x) > 500}) exitWith { _ahead = _x; };
    } forEach _route;
    private _at = ["PLACE", getPosATL _nearest, 900, 1200, _nearest getDir _ahead] call A38_fnc_sofOpsSpawn;
    if (count _at == 3) then {
        private _grp = ["GROUP", _scene, SIDE_G, "", 4 + floor random 3, _at, "AWARE"] call A38_fnc_sofOpsSpawn;
        if (!isNull _grp) then {
            (_grp addWaypoint [_at, 25]) setWaypointType "SAD";
            _data set [10, _sent + 1];
        };
    };
};
""
