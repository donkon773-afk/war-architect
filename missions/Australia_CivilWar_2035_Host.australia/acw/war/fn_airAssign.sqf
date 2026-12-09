/* Give a sortie its target: the crew knows it, the route leads to it, the rules of fire fit the role. */
params["_plane","_target","_role"];
private _g=group driver _plane;private _side=side _g;
_plane setVariable["ACW_airTarget",_target];
_plane setVariable["ACW_airRole",_role,true];
_plane setVariable["ACW_cas",_role=="cas"];
{_x reveal[_target,4];}forEach crew _plane;
_side reportRemoteTarget[_target,60];_target confirmSensorTarget[_side,true];
while{count waypoints _g>0}do{deleteWaypoint((waypoints _g)select 0);};
private _wp=_g addWaypoint[getPosATL _target,0];
if(_role=="sead")then{
 // Straight at the emitter, weapons held: the anti-radiation missiles are released by fn_airWeapons
 // at their own range, not spent earlier on something else.
 _wp setWaypointType "MOVE";_g setCombatMode "GREEN";_plane flyInHeight 1500;
 if(!(_plane getVariable["ACW_seadHandler",false]))then{
  _plane setVariable["ACW_seadHandler",true];
  _plane addEventHandler["Fired",{
   params["_v","","","","_ammo","","_projectile"];
   private _pending=_v getVariable["ACW_seadPending",[]];
   if(count _pending==2 && {time<=(_pending select 1)} && {([_ammo]call ACW_fnc_ammoKind)=="arm"})then{
    _v setVariable["ACW_seadPending",[]];
    _v setVariable["ACW_seadShots",(_v getVariable["ACW_seadShots",0])+1];
    private _emitter=_pending select 0;
    private _native=!isNull(missileTarget _projectile);
    // The seeker is handed the emitter only while it really radiates; a silent radar is not a target.
    if(!_native && {isVehicleRadarOn _emitter})then{_projectile setMissileTarget[_emitter,true];};
    diag_log format["[ACW][SEAD] LAUNCH carrier=%1 ammo=%2 target=%3 range=%4 nativeLock=%5 radarOn=%6",typeOf _v,_ammo,typeOf _emitter,round(_v distance _emitter),_native,isVehicleRadarOn _emitter];
   };
  }];
 };
}else{
 _wp setWaypointType "DESTROY";_wp waypointAttachVehicle _target;
 _g setCombatMode "RED";_plane flyInHeight(if(_role=="cas")then{450}else{900});
};
