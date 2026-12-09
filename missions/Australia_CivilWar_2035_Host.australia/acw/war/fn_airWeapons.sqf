/* Bounded weapon selection for AI aircraft. Never aim a laser, infrared or anti-radiation weapon at a
   track its seeker cannot hold, and never spend an air-to-air missile on a vehicle. */
params["_plane"];
if(!local _plane || {{isPlayer _x}count crew _plane>0} || {time<(_plane getVariable["ACW_weaponNext",0])})exitWith{};

/* --- Suppression of air defence. The aircraft flies at the emitter (fn_airAssign) and releases its
   anti-radiation missiles from a range that suits the missile: 60 % of the seeker range, kept between
   "seadLaunchMin" and "seadLaunchMax". The radar must be radiating and in line of sight, the nose on it,
   and the crew gets the lock time of the weapon before the shot. After "seadSalvo" shots it goes home. */
if((_plane getVariable["ACW_airRole",""])=="sead")exitWith{
 _plane setVariable["ACW_weaponNext",time+2];
 private _emitter=_plane getVariable["ACW_airTarget",objNull];
 if(!alive _emitter)exitWith{};
 private _arms=(magazinesAllTurrets _plane)select{(_x select 2)>0 && {([getText(configFile>>"CfgMagazines">>(_x select 0)>>"ammo")]call ACW_fnc_ammoKind)=="arm"}};
 if(count _arms==0 || {(_plane getVariable["ACW_seadShots",0])>=(ACW_warConfig getOrDefault["seadSalvo",2])})exitWith{_plane setVariable["ACW_airDone",true];};
 (_arms select 0)params["_mag","_turret"];
 private _ammo=configFile>>"CfgAmmo">>getText(configFile>>"CfgMagazines">>_mag>>"ammo");
 private _seek=0;
 {_seek=_seek max getNumber(_x>>"GroundTarget">>"maxRange");}forEach("true"configClasses(_ammo>>"Components">>"SensorsManagerComponent">>"Components"));
 if(_seek<=0)then{_seek=getNumber(_ammo>>"missileLockMaxDistance");};
 if(_seek<=0)then{_seek=8000;};
 private _launch=((0.6*_seek)min(ACW_warConfig getOrDefault["seadLaunchMax",18000]))max(ACW_warConfig getOrDefault["seadLaunchMin",5000]);
 private _distance=_plane distance _emitter;
 private _radiating=isVehicleRadarOn _emitter;
 private _sight=!terrainIntersectASL[getPosASL _plane,(getPosASL _emitter)vectorAdd[0,0,3]];
 private _nose=(vectorDir _plane)vectorDotProduct((getPosASL _plane)vectorFromTo(getPosASL _emitter));
 private _weapon=getText(configFile>>"CfgMagazines">>_mag>>"pylonWeapon");
 private _gunner=_plane turretUnit _turret;if(isNull _gunner)then{_gunner=driver _plane;};
 if(_radiating && {_sight} && {_distance<_launch*1.3})then{
  (side group _gunner)reportRemoteTarget[_emitter,10];_emitter confirmSensorTarget[side group _gunner,true];
  {_x reveal[_emitter,4];}forEach crew _plane;
  _gunner doTarget _emitter;_plane selectWeaponTurret[_weapon,_turret];
  if((_plane getVariable["ACW_seadLockAt",0])==0)then{_plane setVariable["ACW_seadLockAt",time+2+getNumber(configFile>>"CfgWeapons">>_weapon>>"weaponLockDelay")];};
 }else{_plane setVariable["ACW_seadLockAt",0];};
 private _lockAt=_plane getVariable["ACW_seadLockAt",0];
 if(_radiating && {_sight} && {_distance<_launch} && {_distance>3000} && {_nose>0.87} && {_lockAt>0} && {time>=_lockAt} && {time>=(_plane getVariable["ACW_seadNextShot",0])})then{
  {_x setVariable["ace_missileguidance_vanilla_target",_emitter];}forEach[_plane,_gunner];
  _plane setVariable["ACW_seadPending",[_emitter,time+3]];
  if(_plane fireAtTarget[_emitter,_weapon])then{_plane setVariable["ACW_seadNextShot",time+4];_plane setVariable["ACW_lastWeapon",_weapon];};
 };
};

_plane setVariable["ACW_weaponNext",time+6];
private _side=side group driver _plane;
private _tracks=(getSensorTargets _plane)select{private _t=_x select 0;alive _t && {count crew _t>0} && {(_side getFriend(side group effectiveCommander _t))<0.6}};
// The target the sortie was sent for comes first: when the sensors hold it, or when it is within visual range.
private _assigned=_plane getVariable["ACW_airTarget",objNull];
if(alive _assigned)then{
 private _held=_tracks select{(_x select 0)==_assigned};
 if(count _held>0)then{_tracks=_held+(_tracks select{(_x select 0)!=_assigned});}else{if(_plane distance _assigned<4000)then{_tracks=[[_assigned]]+_tracks;};};
};
private _done=false;
{
 private _target=_x select 0;private _air=_target isKindOf "Air";
 {
  _x params["_mag","_turret","_count"];
  private _a=configFile>>"CfgAmmo">>getText(configFile>>"CfgMagazines">>_mag>>"ammo");
  private _sim=getText(_a>>"simulation");
  private _isARM=([configName _a]call ACW_fnc_ammoKind)=="arm";
  private _laser=getNumber(_a>>"laserLock")>0 && {getNumber(_a>>"irLock")==0} && {getNumber(_a>>"airLock")==0};
  private _range=getNumber(_a>>"missileLockMaxDistance");if(_range<=0)then{_range=2500;};
  private _dist=_plane distance _target;
  private _spot=laserTarget _plane;
  private _aim=if(_laser)then{_spot}else{_target};
  private _laserReady=!_laser || {!isNull _spot && {_spot distance _target<30}};
  // Air targets take only weapons that lock aircraft; ground targets never take an air-only missile.
  private _fits=if(_air)then{getNumber(_a>>"airLock")>0}else{getNumber(_a>>"airLock")<2};
  if(_count>0 && {_sim in["shotMissile","shotRocket"]} && {_laserReady} && {!_isARM || {isVehicleRadarOn _target}} && {_fits} && {_dist<_range} && {_dist>getNumber(_a>>"missileLockMinDistance")} && {((vectorNormalized velocity _plane)vectorDotProduct((getPosASL _plane) vectorFromTo (getPosASL _target)))>0.7})then{
   private _pylonWeapon=getText(configFile>>"CfgMagazines">>_mag>>"pylonWeapon");
   private _weapons=(_plane weaponsTurret _turret)select{_x==_pylonWeapon || {_mag in getArray(configFile>>"CfgWeapons">>_x>>"magazines")}};
   if(count _weapons>0)then{
    private _gunner=_plane turretUnit _turret;if(isNull _gunner)then{_gunner=driver _plane;};
    _gunner reveal[_target,4];_gunner doTarget _target;
    {_x setVariable["ace_missileguidance_vanilla_target",_target];}forEach[_plane,_gunner];
    if(_plane fireAtTarget[_aim,_weapons select 0])then{_done=true;_plane setVariable["ACW_lastWeapon",_weapons select 0];};
   };
  };
  if(_done)exitWith{};
 }forEach magazinesAllTurrets _plane;
 if(_done)exitWith{};
}forEach _tracks;
