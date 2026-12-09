/* Smallest predicted clearance between friendly units and the impact point.
   Rows are [position, speed m/s]. Every friendly is assumed to close on the
   impact point at its current speed for the whole exposure (flight plus salvo),
   so a moving column cannot drive into a sector that is still under fire. */
params ["_impact","_friendlies","_safeRadius","_exposure"];
private _margin=1e9;
{
 _x params ["_position","_speed"];
 _margin=_margin min ((_position distance2D _impact)-_safeRadius-(abs _speed)*_exposure);
} forEach _friendlies;
_margin
