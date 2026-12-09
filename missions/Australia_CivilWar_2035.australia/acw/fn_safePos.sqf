params ["_center",["_min",10],["_max",100],["_clear",5]];
private _p = [_center,_min,_max,_clear,0,0.35,0,[],[_center,_center]] call BIS_fnc_findSafePos;
if (surfaceIsWater _p) exitWith {[]};
_p resize 3; _p set [2,0]; _p
