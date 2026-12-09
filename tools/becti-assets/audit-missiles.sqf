/* Native carrier compatibility and physical launches. Private test mission only. */
private _cases=[
 ["kinzhal","TT_kh47m2","WA_PylonRack_1Rnd_kh47m2","WA_MiG31K_OPFOR",true],
 ["tomahawk","ammo_Missile_Cruise_01","magazine_Missiles_Cruise_01_x18","B_Ship_MRLS_01_F",false],
 ["kh555","rhs_ammo_kh55sh","rhs_mag_kh55sh","RHS_TU95MS_vvs_tambov",true],
 ["atacmsM39","rhs_ammo_mgm140a_rocket","rhs_mag_mgm140a_1","WA_M142_ATACMS_M39",false],
 ["atacmsM39A1","rhs_ammo_mgm140b_rocket","rhs_mag_mgm140b_1","WA_M142_ATACMS_M39A1",false],
 ["tochkaU","RHS_9M79_1_F","1_Rnd_RHS_9M79_1_F","rhs_9k79",false]
];
private _selected=missionNamespace getVariable ["WA_QA_missileCases",[]];
if (count _selected>0) then {_cases=_cases select {(_x#0) in _selected};};
{
  [_x,_forEachIndex] call {
  params ["_case","_index"];_case params ["_profile","_ammo","_mag","_class","_air"];
  if (!isClass(configFile >> "CfgVehicles" >> _class) || {!isClass(configFile >> "CfgAmmo" >> _ammo)}) exitWith {["missile carrier loaded "+_profile,false,_class] call WA_QA_check;};
  private _base=getArray(missionConfigFile >> "CfgNeroOperation" >> "spawnEast");
  private _launch=_base getPos [3000+_index*250,280];
  if (_class isKindOf "Ship") then {private _water=[];for "_distance" from 500 to 15000 step 500 do {for "_bearing" from 0 to 355 step 5 do {private _p=_base getPos [_distance,_bearing];if (surfaceIsWater _p) exitWith {_water=_p;};};if (count _water>=2) exitWith {};};if (count _water>=2) then {_launch=_water;}else{diag_log format ["[WA QA MISSILE] no water berth base=%1",_base];};};
  // The vanilla VLS cruiser is tested inside the weapon's practical engagement
  // envelope; other carrier tests retain the longer profile distance.
  private _testRange=if (_profile=="tomahawk") then {8000} else {if (_profile in ["atacmsM39","atacmsM39A1"]) then {12000} else {14000};};
  private _targetPosition=_launch getPos [_testRange,280];
  private _v=createVehicle [_class,_launch,[],0,if (_air) then {"FLY"} else {"NONE"}];
  _v allowDamage false;_v setDir 280;private _g=createVehicleCrew _v;if (isNull _g) then {_g=group effectiveCommander _v;};
  private _sideId=getNumber(configFile >> "CfgVehicles" >> typeOf _v >> "side");private _sourceSide=[east,west,resistance,civilian] param [_sideId,civilian];private _targetClass=if (_sourceSide==west) then {"O_MBT_02_cannon_F"} else {"B_MBT_01_cannon_F"};
  private _targetObject=createVehicle [_targetClass,_targetPosition,[],0,"NONE"];
  _targetObject allowDamage false;_targetObject setVehicleLock "LOCKED";private _targetGroup=createVehicleCrew _targetObject;
  { _x disableAI "MOVE";_x disableAI "AUTOTARGET";} forEach crew _targetObject;
  if (_air) then {_v setPosATL [_launch#0,_launch#1,3000];_v setVelocity [sin 280*200,cos 280*200,0];_v flyInHeight 3000;_g move _targetPosition;};
  sleep 3;private _path=[];private _weapon="";private _compatible=false;private _primary=false;
  if (_air) then {
   {private _pylon=_x#0;private _mags=_v getCompatiblePylonMagazines _pylon;if (!_compatible && {toLower _mag in (_mags apply {toLower _x})}) then {_path=_x#2;_v setPylonLoadOut [_pylon,_mag,false,_path];_compatible=true;_weapon=getText(configFile >> "CfgMagazines" >> _mag >> "pylonWeapon");};} forEach getAllPylonsInfo _v;
  } else {
   if (_v isKindOf "OTR21_Base") then {_compatible=true;_weapon="RHS_9M79_1Launcher";_path=[0];_primary=true;};
   {private _p=_x;{if (!_compatible && {toLower _mag in (getArray(configFile >> "CfgWeapons" >> _x >> "magazines") apply {toLower _x})}) then {_path=_p;_weapon=_x;_compatible=true;};} forEach (_v weaponsTurret _p);} forEach ([[-1]]+allTurrets _v);
   if (!_compatible) then {private _rootWeapons=(weapons _v) select {toLower _mag in (getArray(configFile >> "CfgWeapons" >> _x >> "magazines") apply {toLower _x})};if(count _rootWeapons>0)then{_primary=true;_compatible=true;_weapon=_rootWeapons#0;};};
   if (_compatible && {!_primary}) then {
    // Keep a correctly loaded native magazine. Removing and re-adding a large
    // missile magazine starts a long reload cycle and makes the test fire too
    // early, which looks like a weapon failure even though the carrier is valid.
    private _hasMagazine=(toLower _mag) in ((_v magazinesTurret _path) apply {toLower _x});
    if (!_hasMagazine) then {{if (_x in getArray(configFile >> "CfgWeapons" >> _weapon >> "magazines")) then {_v removeMagazinesTurret [_x,_path];};} forEach (_v magazinesTurret _path);_v addMagazineTurret [_mag,_path,1];};
   };
  };
  if (_compatible && {!_air} && {_path isNotEqualTo [-1]} && {isNull (_v turretUnit _path)}) then {
   private _crewClass=if (_sourceSide==west) then {"B_Soldier_F"} else {if (_sourceSide==east) then {"O_Soldier_F"} else {"I_Soldier_F";};};
   _g=createGroup [_sourceSide,true];private _qaGunner=_g createUnit [_crewClass,_launch,[],0,"NONE"];
   if (!isNull _qaGunner) then {_qaGunner moveInTurret [_v,_path];_qaGunner enableAI "AUTOTARGET";_qaGunner enableAI "TARGET";_qaGunner disableAI "MOVE";};
   sleep .5;
   diag_log format ["[WA QA MISSILE CREW] class=%1 side=%2 unit=%3 unitNull=%4 seat=%5 occupant=%6 water=%7",_class,_sourceSide,_crewClass,isNull _qaGunner,_path,_v turretUnit _path,surfaceIsWater _launch];
  };
  ["native carrier magazine compatibility "+_profile,_compatible,[_class,_mag,_path,_weapon,getAllPylonsInfo _v,magazinesAllTurrets [_v,true],([[-1]]+allTurrets _v) apply {[_x,_v weaponsTurret _x]},crew _v,fullCrew [_v,"",true]]] call WA_QA_check;
  if (_profile in ["atacmsM39","atacmsM39A1"]) then {private _expectedWeapon=if (_profile=="atacmsM39A1") then {"WA_rhs_weap_atacms_guided"} else {"rhs_weap_atacms"};["ATACMS variant loadout applied "+_profile,_weapon==_expectedWeapon,[_expectedWeapon,_weapon,_v weaponsTurret _path,_v magazinesTurret _path]] call WA_QA_check;};
  if (_compatible) then {
   private _trajectory=getText(configFile >> "CfgNeroMissileProfiles" >> _ammo >> "trajectory");
   _v setVariable ["NeroMS_launchTarget",[ATLToASL _targetPosition,serverTime+180,clientOwner]];_v setVariable ["WA_QA_target",_targetPosition];_v setVariable ["WA_QA_targetObject",_targetObject];_v setVariable ["WA_QA_ammo",_ammo];_v setVariable ["WA_QA_trajectory",_trajectory];
   _v addEventHandler ["Fired",{params ["_v","_weapon","_muzzle","_mode","_ammo","_mag","_p"];diag_log format ["[WA QA FIRE EVENT] expected=%1 actual=%2 weapon=%3 muzzle=%4 mode=%5 magazine=%6",_v getVariable ["WA_QA_ammo",""],_ammo,_weapon,_muzzle,_mode,_mag];if (_ammo!=_v getVariable ["WA_QA_ammo",""]) exitWith {};_v setVariable ["WA_QA_projectile",_p];_v setVariable ["WA_QA_fired",true];if ((_v getVariable ["WA_QA_trajectory",""])=="nativeCruise") then {[_v,_p,_v getVariable ["WA_QA_targetObject",objNull],_ammo] spawn {params ["_v","_p","_target","_ammo"];sleep .1;private _manual=getNumber(configFile >> "CfgAmmo" >> _ammo >> "manualControl");private _targetSet=if (isNull _target) then {false} else {_p setMissileTarget [_target,true]};if (!_targetSet && {_manual>0} && {!isNull _target}) then {_p setMissileTargetPos (getPosATL _target);};diag_log format ["[WA QA MISSILE TARGET] ammo=%1 manualControl=%2 setTarget=%3 target=%4 missileTarget=%5 targetPos=%6",_ammo,_manual,_targetSet,_target,missileTarget _p,missileTargetPos _p];};};diag_log format ["[WA QA MISSILE FIRED] carrier=%1 ammo=%2 mag=%3 pos=%4 velocity=%5 trajectory=%6",typeOf _v,_ammo,_mag,getPosASL _p,velocity _p,_v getVariable ["WA_QA_trajectory",""]];}];
   private _readAmmo={params ["_vehicle","_magazine"];private _rounds=0;{if (toLower (_x#0)==toLower _magazine) then {_rounds=_rounds+(_x#2);};} forEach (magazinesAllTurrets [_vehicle,true]);{if (count _x>4 && {toLower (_x#3)==toLower _magazine}) then {_rounds=_rounds+(_x#4);};} forEach (getAllPylonsInfo _vehicle);_rounds};
   private _ammoBefore=0;
   sleep 3;_v selectWeaponTurret [_weapon,_path];sleep 1;
   if (_v isKindOf "OTR21_Base") then {_ammoBefore=[_v,_mag] call _readAmmo;[_v,ATLToASL _targetPosition] spawn rhs_fnc_ss21_AI_launch;} else {
    private _operator=if (_path isEqualTo [-1]) then {driver _v} else {_v turretUnit _path};if (isNull _operator) then {_operator=gunner _v;};if (isNull _operator) then {_operator=effectiveCommander _v;};
    private _state=weaponState [_v,_path];
    private _loadDeadline=diag_tickTime+180;
    waitUntil {sleep .5;_state=weaponState [_v,_path];(count _state<7) || {(_state#6)<=0.001} || {diag_tickTime>_loadDeadline}};
    _state=weaponState [_v,_path];
    private _weaponReady=count _state>=7 && {(_state#4)>0} && {(_state#6)<=0.001};
    diag_log format ["[WA QA MISSILE READY] profile=%1 loaded=%2 ammo=%3 roundPhase=%4 magazinePhase=%5",_profile,_weaponReady,_state#4,_state#5,_state#6];
    ["missile magazine loaded before firing "+_profile,_weaponReady,_state] call WA_QA_check;
    _ammoBefore=[_v,_mag] call _readAmmo;
    private _distance=_launch distance2D _targetPosition;private _fireMode=_state param [2,""];
    private _modes=getArray(configFile >> "CfgWeapons" >> _weapon >> "modes");
    private _rangeMode=_modes findIf {private _mode=configFile >> "CfgWeapons" >> _weapon >> _x;getNumber(_mode >> "minRange")<=_distance && {_distance<=getNumber(_mode >> "maxRange")}};
    if (_rangeMode>=0) then {_fireMode=_modes#_rangeMode;};
    if (!isNull _operator && {local _operator} && {_fireMode!=""}) then {_operator selectWeapon [_state#0,_state#1,_fireMode];sleep .25;_state=weaponState [_v,_path];};
    private _artilleryRange=_targetPosition inRangeOfArtillery [[_operator],_mag];
    diag_log format ["[WA QA MISSILE STATE] profile=%1 artilleryAmmo=%2 artilleryRange=%3 distance=%4 mode=%5 operator=%6 local=%7 vcomDisabled=%8 crew=%9 state=%10",_profile,_mag in getArtilleryAmmo [_v],_artilleryRange,_distance,_fireMode,_operator,local _operator,(group _operator) getVariable ["Vcm_Disable",false],crew _v,_state];
    if (!isNull _operator) then {_operator reveal [_targetObject,4];_operator doTarget _targetObject;_operator doWatch _targetObject;_v doWatch _targetObject;};
    if (_mag in getArtilleryAmmo [_v] && {_artilleryRange}) then {_operator doArtilleryFire [_targetPosition,_mag,1];private _fireDeadline=diag_tickTime+15;waitUntil {sleep .25;_v getVariable ["WA_QA_fired",false] || {diag_tickTime>_fireDeadline}};};
    if (!(_v getVariable ["WA_QA_fired",false]) && {!isNull _operator} && {count _state>=5}) then {
     if !(_mag in getArtilleryAmmo [_v]) then {private _aimDeadline=diag_tickTime+20;waitUntil {sleep .25;_v aimedAtTarget [_targetObject,_weapon]>0 || {diag_tickTime>_aimDeadline}};};
     diag_log format ["[WA QA MISSILE AIM] profile=%1 quality=%2 direction=%3 targetBearing=%4",_profile,_v aimedAtTarget [_targetObject,_weapon],getDir _v,_v getDir _targetObject];
     private _accepted=_v fireAtTarget [_targetObject,_weapon];diag_log format ["[WA QA VEHICLE FIRE] profile=%1 accepted=%2 operator=%3 target=%4",_profile,_accepted,_operator,_targetObject];
     private _fireDeadline=diag_tickTime+5;waitUntil {sleep .25;_v getVariable ["WA_QA_fired",false] || {diag_tickTime>_fireDeadline}};
    if !(_v getVariable ["WA_QA_fired",false]) then {_operator forceWeaponFire [_state#1,_state#2];diag_log format ["[WA QA FORCE FIRE] profile=%1 operator=%2 state=%3 modes=%4 muzzles=%5 ammo=%6",_profile,_operator,_state,getArray(configFile >> "CfgWeapons" >> _state#0 >> "modes"),getArray(configFile >> "CfgWeapons" >> _state#0 >> "muzzles"),_v ammo _state#0];};
    private _forceDeadline=diag_tickTime+4;waitUntil {sleep .25;_v getVariable ["WA_QA_fired",false] || {diag_tickTime>_forceDeadline}};
    if !(_v getVariable ["WA_QA_fired",false]) then {private _ok=[_v,_state#1,_path] call BIS_fnc_fire;diag_log format ["[WA QA BIS FIRE] profile=%1 operator=%2 result=%3 muzzle=%4 turret=%5",_profile,_operator,_ok,_state#1,_path];};
    private _directDeadline=diag_tickTime+4;waitUntil {sleep .25;_v getVariable ["WA_QA_fired",false] || {diag_tickTime>_directDeadline}};
    if !(_v getVariable ["WA_QA_fired",false]) then {_operator fire [_state#1,_state#2,_mag];diag_log format ["[WA QA DIRECT FIRE] profile=%1 operator=%2 state=%3 mag=%4",_profile,_operator,_state,_mag];};
    if !(_v getVariable ["WA_QA_fired",false]) then {_v action ["UseWeapon",_v,_operator,0];diag_log format ["[WA QA USE WEAPON] profile=%1 operator=%2 turret=%3",_profile,_operator,_path];};
    };
   };
    private _until=diag_tickTime+60;waitUntil {sleep .25;_v getVariable ["WA_QA_fired",false] || {diag_tickTime>_until}};
   ["physical carrier launch "+_profile,_v getVariable ["WA_QA_fired",false],[_class,_mag]] call WA_QA_check;
   if (_v getVariable ["WA_QA_fired",false]) then {
    private _p=_v getVariable ["WA_QA_projectile",objNull];private _nearest=1e9;private _peak=0;private _sampleUntil=diag_tickTime+90;
    while {!isNull _p && {diag_tickTime<_sampleUntil}} do {_nearest=_nearest min (_p distance2D _targetPosition);_peak=_peak max vectorMagnitude velocity _p;sleep .5;};
    private _flightTargetOK=if (_trajectory=="nativeCruise") then {_nearest<=500} else {if (_trajectory=="nativeBallistic") then {_nearest<=1000} else {_nearest<=500 && {isNull _p}}};
    private _flightOK=_peak>100 && {_flightTargetOK};["physical flight reaches target "+_profile,_flightOK,[_trajectory,_peak,_nearest,if (isNull _p) then {[]} else {getPosASL _p},isNull _p]] call WA_QA_check;
    private _ammoAfter=[_v,_mag] call _readAmmo;
    ["launch spent real ammunition "+_profile,_ammoAfter<_ammoBefore,[_ammoBefore,_ammoAfter,magazinesAllTurrets [_v,true],getAllPylonsInfo _v]] call WA_QA_check;
    if (!isNull _p) then {deleteVehicle _p;};
   };
  };
  {deleteVehicle _x;} forEach crew _v;deleteVehicle _v;deleteGroup _g;
  {deleteVehicle _x;} forEach crew _targetObject;deleteVehicle _targetObject;deleteGroup _targetGroup;
  };
} forEach _cases;
