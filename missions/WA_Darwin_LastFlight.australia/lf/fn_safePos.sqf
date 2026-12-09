params ["_center", ["_radius",35], ["_clearance",2]];
private _p = [_center, 0, _radius, _clearance, 0, 0.5, 0, [], [_center,_center]] call BIS_fnc_findSafePos;
if (surfaceIsWater _p) then {
 for "_i" from 1 to 40 do {
  private _candidate = _center getPos [15 + random (_radius + 120), random 360];
  if (!surfaceIsWater _candidate) exitWith {_p = _candidate;};
 };
};
[_p # 0, _p # 1, 0]
