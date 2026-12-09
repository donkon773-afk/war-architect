/* Side-scoped datalink: native sensors and bounded operational radar sweeps. */
if(!isServer || {missionNamespace getVariable["ACW_persistenceBusy",false]})exitWith{};
private _platforms=vehicles select{alive _x && {local _x} && {count crew _x>0} && {(_x isKindOf "Air") || {_x getVariable["ACW_ship",false]} || {_x isKindOf "LandVehicle" && {(([typeOf _x]call ACW_fnc_defenceProfile)select 0)!=""}}} && {side group effectiveCommander _x in[SIDE_FRIENDLY,SIDE_ENEMY]}};
private _airborne=_platforms select{_x isKindOf "Air"};
// Contacts already passed to a side in this pass: [friendly, enemy]. Each was revealed again for every
// platform that also held it, which multiplied the work by the number of platforms.
private _shared=[[],[]];
// Ground tracks for the data link. The lighter sensor network above left ordinary ground vehicles out, and
// with them went the ground contacts that stand-off missiles on aircraft lock on to. Each crewed ground
// vehicle reports its own sensor contacts again, one report per vehicle every 6 s.
{
 private _v=_x;
 if(alive _v && {local _v} && {_v isKindOf "LandVehicle"} && {count crew _v>0} && {!(_v in _platforms)} && {time>(_v getVariable["ACW_reportAt",0])})then{
  private _side=side group effectiveCommander _v;
  if(_side in[SIDE_FRIENDLY,SIDE_ENEMY])then{
   _v setVariable["ACW_reportAt",time+6+random 2];
   if(!(_v getVariable["ACW_networkReady",false]))then{_v setVehicleReportRemoteTargets true;_v setVehicleReceiveRemoteTargets true;_v setVariable["ACW_networkReady",true];};
   {
    private _target=_x param[0,objNull];
    if(!isNull _target && {alive _target} && {((_x param[3,[]])findIf{_x!="datalink"})>=0} && {(_side getFriend(side group effectiveCommander _target))<0.6})then{
     _side reportRemoteTarget[_target,10];_target confirmSensorTarget[_side,true];
    };
   }forEach getSensorTargets _v;
  };
 };
}forEach vehicles;
{
 private _sensor=_x;private _side=side group effectiveCommander _sensor;
 [_sensor,_airborne]call ACW_fnc_radarSweep;
 if(!(_sensor getVariable["ACW_networkReady",false]))then{
  _sensor setVehicleReportRemoteTargets true;_sensor setVehicleReceiveRemoteTargets true;
  _sensor setVariable["ACW_networkReady",true];
 };
 {
  private _target=_x param[0,objNull];private _sensorTypes=_x param[3,[]];
  // Data-link-only tracks must expire, rather than feed themselves indefinitely.
  if(!isNull _target && {alive _target} && {(_sensorTypes findIf{_x!="datalink"})>=0} && {(_side getFriend(side group effectiveCommander _target))<0.6})then{
   _side reportRemoteTarget[_target,6];_target confirmSensorTarget[_side,true];
   private _sideIndex=[SIDE_FRIENDLY,SIDE_ENEMY]find _side;
   if(_sideIndex>=0 && {!(_target in(_shared select _sideIndex))})then{
    (_shared select _sideIndex)pushBack _target;
    {if(side group effectiveCommander _x==_side && {_x distance2D _sensor<40000})then{_x reveal[_target,2.5];};}forEach _platforms;
   };
  };
 }forEach getSensorTargets _sensor;
}forEach _platforms;

// Ground escorts keep a standoff behind their formation; no extra infinite scripts.
{private _lead=_x getVariable["ACW_escort",objNull];
 if(!isNull _lead && {alive _lead} && {local _x} && {time>(_x getVariable["ACW_escortUpdate",0])})then{
  _x setVariable["ACW_escortUpdate",time+20];
  private _pos=_lead getPos[220,getDir _lead+180];
  if(leader _x distance2D _pos>120)then{[_x,1]setWaypointPosition[_pos,40];_x setCurrentWaypoint[_x,1];};
 };
}forEach allGroups;

// Immediate native engagement for AI AA; observations still come from engine sensors.
{
 private _v=_x;private _profile=[typeOf _v]call ACW_fnc_defenceProfile;
 if((_profile select 2)==34000 && {{isPlayer _x}count crew _v==0})then{
  // Not the player's own soldiers: they would keep the restriction after leaving the launcher.
  {if(group _x!=group player)then{_x disableAI "AUTOTARGET";_x disableAI "TARGET";};}forEach crew _v;
 };
 if(_profile select 0=="sam" && {{isPlayer _x}count crew _v==0} && {time>(_v getVariable["ACW_aaOrderAt",0])})then{
  _v setVariable["ACW_aaOrderAt",time+3];
  private _side=side group effectiveCommander _v;
  private _patriotSystem=(_profile select 2)==34000;
  private _contacts=(getSensorTargets _v)select{private _t=_x select 0;alive _t && {_t isKindOf "Air"} && {_v distance _t<(if(_patriotSystem && {(sizeOf typeOf _t)<=28})then{18000}else{_profile select 2})} && {!_patriotSystem || {[_v,_t]call ACW_fnc_radarSupport}} && {(_side getFriend(side group effectiveCommander _t))<0.6}};
  if(count _contacts>0)then{
   private _target=(_contacts select 0)select 0;
   private _patriot=(_profile select 2)==34000;
   private _supported=[_v,_target]call ACW_fnc_radarSupport;
   private _large=(sizeOf typeOf _target)>28;
   private _key=str _target;private _track=_v getVariable["ACW_track",["",time]];
   if(_track select 0!=_key)then{_track=[_key,time];_v setVariable["ACW_track",_track];};
   private _ready=!_patriot || {_supported && {_v distance _target<([18000,34000]select _large)} && {time-(_track select 1)>([8,3]select _large)}};
   if(!_ready && {_patriot})then{{_x doTarget objNull;}forEach crew _v;};
   if(_ready)then{
   { _x setSkill["spotDistance",0.95];_x setSkill["spotTime",0.95];_x reveal[_target,4];_x doTarget _target;_x doFire _target;}forEach crew _v;
   };
  }else{if(_patriotSystem)then{_v setVariable["ACW_track",["",time]];{_x doTarget objNull;}forEach crew _v;};};
 };
}forEach _platforms;

// CAS uses the native weapon AI with its loaded cannon, bombs and guided missiles.
{if(_x getVariable["ACW_cas",false] && {{isPlayer _x}count crew _x==0})then{
 private _v=_x;private _side=side group driver _v;
 // The vehicle the sortie was sent for; another ground track only when that one is gone.
 private _t=_v getVariable["ACW_airTarget",objNull];
 if(!alive _t)then{
  private _ground=(getSensorTargets _v)select{private _c=_x select 0;alive _c && {_c isKindOf "LandVehicle"} && {(_side getFriend(side group effectiveCommander _c))<0.6}};
  _t=if(count _ground>0)then{(_ground select 0)select 0}else{objNull};
 };
 if(alive _t)then{driver _v reveal[_t,4];driver _v doTarget _t;driver _v doFire _t;};
};}forEach _platforms;

{if(_x isKindOf "Plane" && {_x getVariable["ACW_directorEntity",false]})then{[_x]call ACW_fnc_airWeapons;};}forEach _platforms;
