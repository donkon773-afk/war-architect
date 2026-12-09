/*
    A38_fnc_knownEnemies — the enemy groups a unit's side knows about near it (server).
    Only what the side has seen (side knowsAbout >= 1.5), nearest first, at most six.
    Params: 0 OBJECT unit, 1 NUMBER range (m)
    Returns: [[kind, [x, y], distance m, direction from the unit], ...]
*/
params ["_unit", ["_range", 3000]];
private _side = side group _unit;
private _compass = ["к северу", "к северо-востоку", "к востоку", "к юго-востоку", "к югу", "к юго-западу", "к западу", "к северо-западу"];
private _out = [];
{
    private _leader = leader _x;
    if (alive _leader && {(side _x) != civilian} && {((side _x) getFriend _side) < 0.6} && {(_leader distance2D _unit) < _range} && {(_side knowsAbout _leader) >= 1.5}) then {
        private _veh = vehicle _leader;
        private _kind = switch (true) do {
            case (_veh isKindOf "Tank"): { "бронетехника" };
            case (_veh isKindOf "Air"): { "авиация" };
            case (_veh isKindOf "LandVehicle"): { "техника" };
            default { format ["пехота, %1 чел.", { alive _x } count units _x] };
        };
        _out pushBack [_leader distance2D _unit, _kind, getPosATL _leader, _compass select ((round ((_unit getDir _leader) / 45)) mod 8)];
    };
} forEach allGroups;
_out sort true;
(_out select [0, 6]) apply { [_x select 1, [round ((_x select 2) select 0), round ((_x select 2) select 1)], round (_x select 0), _x select 3] }
