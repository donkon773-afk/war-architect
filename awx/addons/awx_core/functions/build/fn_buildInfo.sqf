/*
    AWX_fnc_buildInfo  (any machine)
    Collects the facts about placing a structure at a point and runs AWX_fnc_buildGate.
    The client uses it to colour the placement hint (budget skipped: A3U keeps enemy
    resources on the server), the server repeats it with the real budget.

    Arguments: 0 <STRING> structure id, 1 <ARRAY> position, 2 <SIDE>, 3 <BOOL> check the budget
    Return: [<BOOL> allowed, <STRING> reason code, <NUMBER> cost, <STRING> area kind or ""]
*/
params [["_type", "", [""]], ["_pos", [0, 0, 0], [[]]], ["_side", sideUnknown, [sideUnknown]], ["_budget", false, [false]]];
private _types = call AWX_fnc_buildTypes;
private _i = _types findIf { (_x select 0) == _type };
private _known = _i >= 0;
private _rule = if (_known) then { (_types select _i) select 2 } else { "" };
private _enabled = _known && {([["Build", "enabled"], 0] call AWX_fnc_cfg) == 1} && {([_type, "enabled"] call AWX_fnc_buildTypeCfg) == 1};
private _cost = [_type, "cost"] call AWX_fnc_buildTypeCfg;
_pos = [_pos select 0, _pos select 1, 0];

private _areas = [_side] call AWX_fnc_buildAreas;
private _ai = _areas findIf { (_pos distance2D (_x select 0)) <= (_x select 1) };
private _airports = (missionNamespace getVariable ["airportsX", []]) select {
    (sidesX getVariable [_x, sideUnknown]) == _side && {(_pos inArea _x) || {(_pos distance2D getMarkerPos _x) <= (selectMax getMarkerSize _x)}}
};
private _minDist = call {
    if (_rule == "fob") exitWith { [["Build", "fobMinEnemyDistance"], 800] call AWX_fnc_cfg };
    if (_rule in ["field", "road"]) exitWith { [["Build", "fieldMinEnemyDistance"], 400] call AWX_fnc_cfg };
    0
};
private _enemyNear = ((_pos nearEntities [["CAManBase", "LandVehicle"], 150]) findIf {
    alive _x && {private _s = side group _x; _s != civilian && {_s != sideUnknown} && {(_side getFriend _s) < 0.6}} && {lifeState _x != "INCAPACITATED"}
}) >= 0;
private _count = { (_x select 1) == _type && {(_x select 4) in ["site", "done"]} } count (missionNamespace getVariable ["AWX_buildPublic", []]);
private _minTier = call {
    if (_type == "heavyDepot") exitWith { [["Build", "heavyMinTier"], 3] call AWX_fnc_cfg };
    if (_type == "hangar") exitWith { [["Build", "airMinTier"], 4] call AWX_fnc_cfg };
    1
};
private _slope = [0.9, 0.8] select (_rule in ["field", "road"]);
private _terrain = !(surfaceIsWater _pos) && {((surfaceNormal _pos) select 2) >= _slope};
private _pool = if (_budget) then { ([_side, "build"] call AWX_fnc_buildPool) select 1 } else { 1e12 };

private _gate = [_known, _enabled, _rule, _ai >= 0, _airports isNotEqualTo [], (_pos nearRoads 25) isNotEqualTo [],
    [_side, _pos] call AWX_fnc_buildHostileDist, _minDist, _enemyNear,
    _count, [_type, "limit"] call AWX_fnc_buildTypeCfg, _pool, _cost,
    missionNamespace getVariable ["tierWar", 1], _minTier, _terrain] call AWX_fnc_buildGate;
[_gate select 0, _gate select 1, _cost, if (_ai >= 0) then { (_areas select _ai) select 2 } else { "" }]
