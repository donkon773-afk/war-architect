/* ACW Guidance runtime. Works in any mission; every part can be switched off from the debug console
   or a mission init:  ACWG_assist=false;  ACWG_eccm=false;  ACWG_counterArm=false;                       */
if(!isNil "ACWG_started")exitWith{};
ACWG_started=true;
if(isNil "ACWG_assist")then{ACWG_assist=true;};
if(isNil "ACWG_eccm")then{ACWG_eccm=true;};
if(isNil "ACWG_counterArm")then{ACWG_counterArm=true;};
if(isNil "ACWG_cmBoost")then{ACWG_cmBoost=true;};      // more flares for aircraft that carry few
if(isNil "ACWG_cmPause")then{ACWG_cmPause=5;};         // seconds between flare bursts, 0 = off
// Radar crews against anti-radiation missiles: chance to react = base + skillShare * crew skill; they switch
// off after delay..2*delay seconds for offTime seconds; the missile then flies on to where the emitter was,
// with an error of up to memoryError metres. Before 2026-11-14: 0.3 + 0.5 * skill, 2-5 s, and the radar came
// back in "crew decides" mode instead of the mode it had.
if(isNil "ACWG_armReactBase")then{ACWG_armReactBase=0.2;};
if(isNil "ACWG_armReactSkill")then{ACWG_armReactSkill=0.4;};
if(isNil "ACWG_armReactDelay")then{ACWG_armReactDelay=4;};
if(isNil "ACWG_armOffTime")then{ACWG_armOffTime=25;};
if(isNil "ACWG_armMemoryError")then{ACWG_armMemoryError=45;};
ACWG_cmCache=createHashMap;
ACWG_ammoCache=createHashMap;ACWG_radarCache=createHashMap;ACWG_tracked=[];

// [guided, family, airTargets, groundTargets, range, halfCone, cmImmunity, keepCone] for an ammo class
ACWG_fnc_ammoInfo={
 params["_ammo"];
 private _hit=ACWG_ammoCache get _ammo;
 if(!isNil "_hit")exitWith{_hit};
 private _cfg=configFile>>"CfgAmmo">>_ammo;
 private _wls=getNumber(_cfg>>"weaponLockSystem");
 if(isText(_cfg>>"weaponLockSystem"))then{_wls=0;{_wls=_wls+parseNumber _x;}forEach((getText(_cfg>>"weaponLockSystem"))splitString "+ ");};
 private _sensors="true"configClasses(_cfg>>"Components">>"SensorsManagerComponent">>"Components");
 private _types=_sensors apply{toLower getText(_x>>"componentType")};
 private _air=getNumber(_cfg>>"airLock");
 private _guided=getText(_cfg>>"simulation")=="shotMissile" && {_air>0 || {getNumber(_cfg>>"irLock")>0} || {getNumber(_cfg>>"laserLock")>0} || {_wls>0} || {count _sensors>0}};
 private _name=toLower(_ammo+" "+getText(_cfg>>"displayName"));
 private _arm=(["harm","agm88","agm_88","kh58","kh31p","kh25mp","alarm","shrike","antirad","ld10","yj91"]findIf{_name find _x>=0})>=0 || {("passiveradarsensorcomponent" in _types) && {!("activeradarsensorcomponent" in _types)} && {!("irsensorcomponent" in _types)}};
 private _family=if(_arm)then{"arm"}else{if("activeradarsensorcomponent" in _types || {(floor(_wls/8))mod 2==1})then{"radar"}else{if("irsensorcomponent" in _types || {(floor(_wls/2))mod 2==1} || {getNumber(_cfg>>"irLock")>0})then{"ir"}else{"other"}}};
 private _range=getNumber(_cfg>>"missileLockMaxDistance");
 {
  _range=_range max getNumber(_x>>"AirTarget">>"maxRange");
  _range=_range max getNumber(_x>>"GroundTarget">>"maxRange");
 }forEach _sensors;
 if(_range<=0)then{_range=4000;};
 private _cone=getNumber(_cfg>>"missileLockCone");
 {_cone=_cone max getNumber(_x>>"angleRangeHorizontal");}forEach(_sensors select{!(toLower getText(_x>>"componentType") in["lasersensorcomponent","nvsensorcomponent","datalinksensorcomponent"])});
 private _keep=getNumber(_cfg>>"missileKeepLockedCone");if(_keep<=0)then{_keep=_cone max 60;};
 private _info=[_guided,_family,_air>0,_air<2 || {_arm},_range min 40000,((_cone/2)max 12)min 35,getNumber(_cfg>>"cmImmunity"),_keep];
 ACWG_ammoCache set[_ammo,_info];
 _info
};

/* ---------- 1. Lock assist for the player ----------
   Targets that the selected missile could really see (range, seeker cone, line of sight, emitter on for
   anti-radiation) are made known and confirmed at once, so the first press of the lock key takes them. */
ACWG_fnc_assist={
 private _unit=player;
 if(!alive _unit)exitWith{};
 private _veh=vehicle _unit;private _mag="";private _weapon="";
 if(_veh==_unit)then{
  _weapon=currentWeapon _unit;
  if(_weapon!="" && {_weapon==secondaryWeapon _unit})then{_mag=(secondaryWeaponMagazine _unit)param[0,""];};
 }else{
  private _path=_veh unitTurret _unit;
  if(_path isEqualTo [])exitWith{};
  _weapon=_veh currentWeaponTurret _path;_mag=_veh currentMagazineTurret _path;
 };
 if(_mag=="" || {_weapon==""})exitWith{};
 private _info=[getText(configFile>>"CfgMagazines">>_mag>>"ammo")]call ACWG_fnc_ammoInfo;
 _info params["_guided","_family","_airOk","_groundOk","_range","_half"];
 if(!_guided || {_family=="other"})exitWith{};
 private _dir=if(_veh==_unit)then{_unit weaponDirection _weapon}else{_veh weaponDirection _weapon};
 if(vectorMagnitude _dir<0.5)then{_dir=vectorDir _veh;};
 private _from=if(_veh==_unit)then{eyePos _unit}else{(getPosASL _veh)vectorAdd[0,0,2]};
 private _side=side group _unit;
 private _kinds=[];if(_airOk)then{_kinds pushBack "Air";};if(_groundOk)then{_kinds append["LandVehicle","Ship"];};
 private _found=[];
 {
  private _t=_x;
  if(alive _t && {_t!=_veh} && {count crew _t>0} && {(_side getFriend(side group effectiveCommander _t))<0.6})then{
   private _to=getPosASL _t;_to set[2,(_to select 2)+1.5];
   private _angle=acos((((vectorNormalized(_to vectorDiff _from))vectorDotProduct(vectorNormalized _dir))max -1)min 1);
   if(_angle<=_half && {_family!="arm" || {isVehicleRadarOn _t}} && {_family!="ir" || {isEngineOn _t} || {_t isKindOf "Air"}} && {!terrainIntersectASL[_from,_to]})then{_found pushBack[_angle,_t];};
  };
 }forEach(_veh nearEntities[_kinds,_range]);
 if(count _found==0)exitWith{};
 _found sort true;
 {
  private _t=_x select 1;
  if(_forEachIndex<4)then{
   {_x reveal[_t,4];}forEach(if(_veh==_unit)then{[_unit]}else{crew _veh});
   _t confirmSensorTarget[_side,true];
   _side reportRemoteTarget[_t,4];
  };
 }forEach _found;
};

/* ---------- Flares: stock and rhythm ----------
   Aircraft with a small stock get more (the fewer they had, the more they gain); after each burst the
   dispenser is unavailable for ACWG_cmPause seconds, for players and AI alike. */
ACWG_fnc_isCM={
 params["_ammo"];
 private _hit=ACWG_cmCache get _ammo;
 if(!isNil "_hit")exitWith{_hit};
 private _result=toLower getText(configFile>>"CfgAmmo">>_ammo>>"simulation")=="shotcm";
 ACWG_cmCache set[_ammo,_result];
 _result
};
ACWG_fnc_cmTopUp={
 params["_veh"];
 if(!ACWG_cmBoost || {!local _veh})exitWith{};
 private _rows=(magazinesAllTurrets _veh)select{[getText(configFile>>"CfgMagazines">>(_x select 0)>>"ammo")]call ACWG_fnc_isCM};
 if(count _rows==0)exitWith{};
 private _total=0;{_total=_total+(_x select 2);}forEach _rows;
 private _goal=if(_total<60)then{120}else{if(_total<120)then{180}else{if(_total<240)then{240}else{0}}};
 private _first=_rows select 0;
 private _per=getNumber(configFile>>"CfgMagazines">>(_first select 0)>>"count")max 1;
 private _added=0;
 while{_goal>0 && {_total<_goal} && {_added<8}}do{_veh addMagazineTurret[_first select 0,_first select 1];_total=_total+_per;_added=_added+1;};
};
ACWG_fnc_cmFired={
 params["_veh","_weapon"];
 if(ACWG_cmPause<=0 || {!(_veh isKindOf "Air")} || {_veh getVariable["ACWG_cmBusy",false]})exitWith{};
 _veh setVariable["ACWG_cmBusy",true];
 [_veh,_weapon]spawn{
  params["_veh","_weapon"];
  sleep 1.5;                                             // let the current burst finish
  private _paths=[[-1]]+allTurrets _veh;
  private _i=_paths findIf{_weapon in(_veh weaponsTurret _x)};
  if(_i>=0 && {alive _veh} && {_veh turretLocal(_paths select _i)})then{
   private _path=_paths select _i;
   _veh removeWeaponTurret[_weapon,_path];               // magazines stay aboard; only the dispenser is locked
   sleep ACWG_cmPause;
   if(!isNull _veh)then{_veh addWeaponTurret[_weapon,_path];};
  };
  if(!isNull _veh)then{_veh setVariable["ACWG_cmBusy",false];};
 };
};

/* ---------- 2. Counter-countermeasures ----------
   A modern seeker that was pulled off by a flare or chaff gets one or two chances to return to its
   real target, if that target is still inside the seeker's field of view and not behind terrain. */
ACWG_fnc_fired={
 params["_shooter","_weapon","","","_ammo","","_projectile"];
 if([_ammo]call ACWG_fnc_isCM)exitWith{[_shooter,_weapon]call ACWG_fnc_cmFired;};
 if(isNull _projectile || {!local _projectile})exitWith{};
 private _info=[_ammo]call ACWG_fnc_ammoInfo;
 // ACE missile guidance takes an AI shooter's target from this variable. A script-ordered shot can leave it
 // empty, and ACE then logs an error every frame of the missile's flight (seen live: FPS down to 3).
 if((_info select 0) && {!isPlayer _shooter})then{
  private _aim=missileTarget _projectile;
  if(isNull _aim)then{_aim=assignedTarget(effectiveCommander _shooter);};
  if(!isNull _aim)then{_shooter setVariable["ace_missileguidance_vanilla_target",_aim];};
 };
 // Every guided missile is watched for a broken (non-numeric) position; only modern seekers get the ECCM logic.
 private _eccm=ACWG_eccm && {!((_info select 1)in["arm","other"])} && {(_info select 6)>=0.85};
 if(!(_info select 0))exitWith{};
 ACWG_tracked pushBack[_projectile,objNull,time+0.6,_info select 6,((_info select 7)/2)min 60,0,if(_eccm)then{0}else{50}];
 if(count ACWG_tracked==1)then{[]spawn ACWG_fnc_eccmLoop;};
};
ACWG_fnc_eccmLoop={
 while{count ACWG_tracked>0}do{
  private _keepList=[];
  {
   _x params["_m","_orig","_ready","_imm","_half","_lostAt","_tries"];
   // Seen live: a missile reached a NaN position and its explosion made effect scripts throw thousands of errors.
   if(alive _m && {((getPosASL _m)+(velocity _m))findIf{!finite _x}>=0})then{deleteVehicle _m;diag_log format["[ACWG] removed a missile with a non-numeric position: %1",typeOf _m];};
   if(alive _m && {_tries<2 || {_tries==50}})then{
    if(_tries==50)exitWith{_keepList pushBack _x;};
    if(isNull _orig)then{
     if(time>=_ready)then{_orig=missileTarget _m;_x set[1,_orig];};
     if(isNull _orig && {time>_ready+3})then{_x set[6,99];};
    }else{
     private _cur=missileTarget _m;
     if(_cur isEqualTo _orig || {!alive _orig})then{_x set[5,0];}else{
      // only a decoy or a dropped track counts; a deliberate switch to another vehicle is left alone
      if(isNull _cur || {!(_cur isKindOf "AllVehicles")})then{
       if(_lostAt==0)then{_x set[5,time];}else{
        if(time-_lostAt>0.4+(1-_imm)*3)then{
         private _from=getPosASL _m;private _to=getPosASL _orig;
         private _angle=acos((((vectorNormalized(_to vectorDiff _from))vectorDotProduct(vectorDir _m))max -1)min 1);
         if(_angle<_half && {!terrainIntersectASL[_from,_to]} && {random 1<_imm*0.85})then{_m setMissileTarget _orig;};
         _x set[5,0];_x set[6,_tries+1];
        };
       };
      };
     };
    };
    _keepList pushBack _x;
   };
  }forEach ACWG_tracked;
  ACWG_tracked=_keepList;
  sleep 0.25;
 };
};

/* ---------- 3. Radar discipline against anti-radiation missiles ----------
   An AI-crewed ground radar or SAM that is fired upon by an anti-radiation missile may shut its
   emitter down for a while (better crews react more often). The battery is blind while it hides. */
ACWG_fnc_hasRadar={
 params["_class"];
 private _hit=ACWG_radarCache get _class;
 if(!isNil "_hit")exitWith{_hit};
 private _result=("toLower getText(_x>>'componentType')=='activeradarsensorcomponent'"configClasses(configFile>>"CfgVehicles">>_class>>"Components">>"SensorsManagerComponent">>"Components"))isNotEqualTo [];
 ACWG_radarCache set[_class,_result];
 _result
};
ACWG_fnc_incoming={
 params["_target","_ammo",["_shooter",objNull],["_instigator",objNull],["_missile",objNull]];
 if(!ACWG_counterArm || {!local _target} || {(crew _target findIf{isPlayer _x})>=0} || {time<(_target getVariable["ACWG_armUntil",0])})exitWith{};
 if((([_ammo]call ACWG_fnc_ammoInfo)select 1)!="arm" || {!isVehicleRadarOn _target})exitWith{};
 _target setVariable["ACWG_armUntil",time+50];
 private _skill=(effectiveCommander _target)skill "general";
 if(random 1>ACWG_armReactBase+ACWG_armReactSkill*_skill)exitWith{};
 if(isNil "_missile")then{_missile=objNull;};
 if(isNull _missile && {!isNull _shooter})then{_missile=(nearestObjects[_shooter,[_ammo],400])param[0,objNull];};
 [_target,_missile]spawn{
  params["_target","_missile"];
  sleep(ACWG_armReactDelay+random ACWG_armReactDelay);
  if(!alive _target)exitWith{};
  // The mode to come back to: the mission sets ACWG_radarRestore on radars it switched on itself.
  private _restore=_target getVariable["ACWG_radarRestore",0];
  _target setVehicleRadar 2;
  // The missile keeps the last position it had, with an error, instead of losing the target altogether.
  private _error=ACWG_armMemoryError*sqrt random 1;private _bearing=random 360;
  private _aim=(getPosASL _target)vectorAdd[_error*sin _bearing,_error*cos _bearing,1.5];
  private _end=time+ACWG_armOffTime;
  while{time<_end && {alive _target}}do{
   if(!isNull _missile)then{_missile setMissileTargetPos _aim;};
   sleep 0.5;
  };
  if(alive _target)then{_target setVehicleRadar _restore;};
 };
};

if(hasInterface)then{
 []spawn{
  waitUntil{sleep 1;!isNull player};
  while{true}do{
   sleep 0.5;
   if(ACWG_assist)then{[]call ACWG_fnc_assist;};
  };
 };
};
// Every missile launch on this machine goes through one handler (CBA is part of the mod set).
if(isClass(configFile>>"CfgPatches">>"cba_xeh"))then{
 ["All","fired",{_this call ACWG_fnc_fired}]call CBA_fnc_addClassEventHandler;
};
if(isServer)then{
 []spawn{
  while{true}do{
   sleep 6;
   {
    if(local _x && {alive _x} && {!(_x getVariable["ACWG_hooked",false])} && {_x isKindOf "Air"})then{
     _x setVariable["ACWG_hooked",true];[_x]call ACWG_fnc_cmTopUp;
    };
    if(local _x && {alive _x} && {!(_x getVariable["ACWG_hooked",false])} && {_x isKindOf "LandVehicle" || {_x isKindOf "Ship"}})then{
     _x setVariable["ACWG_hooked",true];
     if([typeOf _x]call ACWG_fnc_hasRadar)then{_x addEventHandler["IncomingMissile",{_this call ACWG_fnc_incoming}];};
    };
   }forEach vehicles;
  };
 };
};
diag_log format["[ACWG] Guidance runtime ready assist=%1 eccm=%2 counterArm=%3 cmBoost=%4 cmPause=%5",ACWG_assist,ACWG_eccm,ACWG_counterArm,ACWG_cmBoost,ACWG_cmPause];
