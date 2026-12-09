/* [owner, class, position, destination, infantry count] -> [objects, groups]. */
params ["_owner","_class","_pos",["_destination",[]],["_infantry",0],["_role",""]];
if(!isServer)exitWith{[[],[]]};
private _side=[SIDE_FRIENDLY,SIDE_ENEMY]select _owner;
private _group=createGroup[_side,true];private _objects=[];private _groups=[_group];
private _pool=if(_owner==0)then{ALLIED_LIST_UNITS select{[_x]call ACW_fnc_unitClassAllowed}}else{+ACW_enemyInfantry};
if(count _pool==0)then{_pool=+ACW_friendlyInfantry;};
if(_class!="" && {isClass(configFile>>"CfgVehicles">>_class)})then{
 private _air=_class isKindOf "Air";
 private _at=if(_air)then{+_pos}else{[_pos,5,90,7]call ACW_fnc_safePos};
 if(count _at==3)then{
  private _v=createVehicle[_class,_at,[],0,if(_air)then{"FLY"}else{"NONE"}];
  if(!isNull _v)then{
   _v setDir(if(count _destination>=2)then{_pos getDir _destination}else{random 360});
   createVehicleCrew _v;
   private _oldGroups=[];{_oldGroups pushBackUnique group _x;}forEach crew _v;
   (crew _v)joinSilent _group;
   {if(!isNull _x && {count units _x==0} && {_x!=_group})then{deleteGroup _x;};}forEach _oldGroups;
   _objects pushBack _v;_objects append crew _v;
   [_v,_owner,if(_air)then{1.2}else{0.8}]call ACW_fnc_warTrack;
   {[_x,_owner,0.08]call ACW_fnc_warTrack;_x setSkill 0.65;}forEach crew _v;
   if(_air)then{
    if(_v isKindOf "Plane")then{[_v,_role]call ACW_fnc_airLoadout;};
    _v setPosATL _at;_v flyInHeight 650;_v setVelocityModelSpace[0,170,0];_v engineOn true;
   }else{_v setVectorUp surfaceNormal _at;};
   _v setVehicleReportRemoteTargets true;_v setVehicleReceiveRemoteTargets true;_v setVehicleRadar 1;
   // Read by the guidance addon: the radar mode to return to after hiding from an anti-radiation missile.
   _v setVariable["ACWG_radarRestore",1];
  };
};
};
for "_i" from 1 to _infantry do{
 private _u=_group createUnit[selectRandom _pool,_pos,[],12,"NONE"];
 if(!isNull _u)then{_objects pushBack _u;[_u,_owner,0.12]call ACW_fnc_warTrack;_u setSkill 0.55;};
};
_group setCombatMode "RED";_group setBehaviourStrong "AWARE";
if(count _destination>=2)then{
 private _wp=_group addWaypoint[_destination,0];_wp setWaypointType "SAD";_wp setWaypointCompletionRadius 120;
};
if(count _objects==0)then{deleteGroup _group;_groups=[];};
{_x setVariable["ACW_directorEntity",true];}forEach _objects;
[_objects,_groups]
