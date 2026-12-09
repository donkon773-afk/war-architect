/*
    A38_fnc_groupOrders — waypoints for one group, executed where the group is local.
    Params: 0 GROUP, 1 "MOVE" | "HOLD", 2 position, 3 formation type, 4 vehicles with cargo seats, 5 formation order
*/
params ["_grp", "_mode", "_pos", "_type", "_vehicles", "_order"];
if (isNull _grp) exitWith {};

for "_w" from (count waypoints _grp - 1) to 0 step -1 do { deleteWaypoint [_grp, _w]; };
private _members = units _grp;
private _isCrew = (_members findIf { private _v = vehicle _x; _v != _x && {_x in [driver _v, gunner _v, commander _v]} }) >= 0;

if (_mode == "MOVE") then {
    if (!_isCrew && {_type in ["MOT", "MECH"]}) then { { _grp addVehicle _x; } forEach _vehicles; };
    private _wp = _grp addWaypoint [_pos, 150];
    _wp setWaypointType "MOVE";
    // Vehicles travel in a column, on the roads (A38_fnc_roadMarch). Men on foot and aircraft do not.
    private _column = _type != "AIR" && {_isCrew || {_type in ["MOT", "MECH"]}};
    _wp setWaypointBehaviour (["AWARE", "SAFE"] select _column);
    if (_column) then { _wp setWaypointFormation "COLUMN"; };
    _wp setWaypointSpeed (["NORMAL", "FULL"] select (_order == "WITHDRAW"));
    _wp setWaypointCombatMode (["RED", "YELLOW"] select (_order == "WITHDRAW"));
} else {
    if (!_isCrew) then { { _grp leaveVehicle _x; } forEach _vehicles; };
    switch (true) do {
        case (_type == "GAR" && {!isNil "lambs_wp_fnc_taskGarrison"}): { [_grp, _pos, 200] call lambs_wp_fnc_taskGarrison; };
        case (_isCrew || {_type == "AIR"}): {
            private _wp = _grp addWaypoint [_pos, 200];
            _wp setWaypointType (["MOVE", "LOITER"] select (_type == "AIR"));
            _wp setWaypointBehaviour "AWARE";
        };
        default { [_grp, _pos, 250] call BIS_fnc_taskPatrol; };
    };
};
