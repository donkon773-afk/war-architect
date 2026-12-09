params ["_pos",["_count",6],["_attack",false]];
private _grp=createGroup [east,true];
for "_i" from 1 to _count do {
 private _p=[_pos,5,80,1] call ACW_fnc_safePos;
 if (count _p==3) then {
  private _u=_grp createUnit [selectRandom ["O_G_Soldier_F","O_G_Soldier_AR_F","O_G_Soldier_GL_F"],_p,[],0,"NONE"];
  _u setSkill 0.4; _u setVariable ["DCW_disable_cache",true];
 };
};
if (_attack) then {private _w=_grp addWaypoint [_pos,0];_w setWaypointType "SAD";} else {[_grp,_pos,120] call BIS_fnc_taskPatrol;};
_grp
