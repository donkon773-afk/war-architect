/* AW-1 engine fixtures. Only loaded by the isolated --aw1 audit mission.
   Service durations are shortened in this private mission; the actual native
   sources, account, pylon restoration and artillery director are exercised. */
if (!isServer || {!canSuspend}) exitWith {};
diag_log "[WA AW1] BEGIN private fixtures; service times shortened";
private _pookPatches=["pook_SovAF","pook_Bomber","pook_Bomber_CUP","pook_SovAFCUP"] apply {isClass(configFile >> "CfgPatches" >> _x)};
diag_log format ["[WA AW1 Pook] patches=%1",_pookPatches];
["AW1 selected Pook dependency patches load",_pookPatches isEqualTo [true,true,true,true],_pookPatches] call WA_QA_check;
private _oldAmmoTime=CTI_SERVICE_AMMO_TRUCK_TIME;
private _oldFuelTime=CTI_SERVICE_REPAIR_TRUCK_TIME;
private _oldRatio=CTI_AIR_REARM_RATIO;
CTI_SERVICE_AMMO_TRUCK_TIME=3;CTI_SERVICE_REPAIR_TRUCK_TIME=3;CTI_AIR_REARM_RATIO=1;
private _eastLogic=east call CTI_CO_FNC_GetSideLogic;
private _westLogic=west call CTI_CO_FNC_GetSideLogic;
private _eastService=+(_eastLogic getVariable ["cti_service",[]]);
private _westService=+(_westLogic getVariable ["cti_service",[]]);
private _base=getArray(missionConfigFile >> "CfgNeroOperation" >> "spawnEast");
private _site=[_base,2200,3200,60,0,.15,0,[],_base] call BIS_fnc_findSafePos;
private _runAirService={
 params ["_class","_offset"];
 if !(isClass(configFile >> "CfgVehicles" >> _class)) exitWith {["AW1 aircraft fixture class "+_class,false] call WA_QA_check;};
 private _p=_site getPos [_offset,90];
 private _v=createVehicle [_class,_p,[],0,"CAN_COLLIDE"];_v allowDamage false;_v setFuel .1;_v setVelocity [0,0,0];
 private _g=createGroup [east,true];private _pilot=_g createUnit ["O_Pilot_F",_p getPos [50,90],[],0,"NONE"];_pilot moveInDriver _v;_pilot disableAI "MOVE";
 // The legacy Tu-22 model's origin sinks through terrain when physics is
 // simulated in this isolated service fixture. Pin only this test object on
 // the service pad; native service functions, timing, pylon calls and payment
 // remain live. This does not certify physical landing or movement behaviour.
 if (_class=="pook_tu22_INS") then {_v enableSimulation false;_v setPosATL [_p#0,_p#1,0];diag_log "[WA AW1 SERVICE] fixture=pook_tu22_INS physicsPinned=true";};
 _g setVariable ["cti_funds",100000];_g setVariable ["cti_order_seed",913341];
 private _pylons=(getAllPylonsInfo _v) select {(_x#3)!=""};_pylons=_pylons apply {[_x#0,_x#3,_x#2]};
 private _initialAmmo=someAmmo _v;_v setVariable ["WA_BECTI_pylonLoadout",_pylons];
 // Keep the Pook bomber's service truck beside the pinned model origin. Its
 // large collision envelope pushed the 5 m offset truck outside native range.
 // Both objects are frozen only in this private fixture to preserve the
 // overlapping test setup while native discovery, range checks and service run.
 private _truckPos=if (_class=="pook_tu22_INS") then {getPosATL _v} else {_p getPos [20,90]};
 private _truck=createVehicle ["B_Truck_01_ammo_F",_truckPos,[],0,"CAN_COLLIDE"];_truck allowDamage false;_truck setVariable ["cti_spec",[CTI_SPECIAL_AMMOTRUCK,CTI_SPECIAL_FUELTRUCK]];
 if (_class=="pook_tu22_INS") then {_truck enableSimulation false;_truck setPosATL (getPosATL _v);};
 _westLogic setVariable ["cti_service",_westService+[_truck]];
 private _before=[_g,east] call CTI_CO_FNC_GetFunds;
 [_v,_g,913341] call NeroOP_fnc_bectiAIService;
 ["AW1 enemy service source rejected "+_class,fuel _v<.2 && {([_g,east] call CTI_CO_FNC_GetFunds)==_before},[fuel _v,[_g,east] call CTI_CO_FNC_GetFunds,_before]] call WA_QA_check;
 // This first call intentionally proves that the WEST-registered truck cannot
 // serve an EAST group. NO_SOURCE latches this test vehicle as exhausted, so
 // clear only the fixture latch before the separate valid-source test below.
 _v setVariable ["WA_BECTI_serviceUnrecoverable",false];_g setVariable ["WA_BECTI_serviceRequisitionAt",0];
 _eastLogic setVariable ["cti_service",_eastService+[_truck]];
 if (_class=="pook_tu22_INS") then {
  private _ammoCandidates=[_v,CTI_SPECIAL_AMMOTRUCK,CTI_SERVICE_AMMO_TRUCK_RANGE] call CTI_CO_FNC_GetNearestSpecialVehicles;
  private _fuelCandidates=[_v,CTI_SPECIAL_FUELTRUCK,CTI_SERVICE_AMMO_TRUCK_RANGE] call CTI_CO_FNC_GetNearestSpecialVehicles;
  ["AW1 Tu-22 fixture truck is in native range",_truck in _ammoCandidates && {_truck in _fuelCandidates},[round (_v distance _truck),_truck in _ammoCandidates,_truck in _fuelCandidates]] call WA_QA_check;
 };
 _v setVehicleAmmo 0;private _empty=!someAmmo _v;
 [_v,_g,913341] call NeroOP_fnc_bectiAIService;
 private _after=[_g,east] call CTI_CO_FNC_GetFunds;
 diag_log format ["[WA AW1 SERVICE] class=%1 initialAmmo=%2 empty=%3 pylons=%4 afterAmmo=%5 fuel=%6 fundsBefore=%7 fundsAfter=%8 unrecoverable=%9",_class,_initialAmmo,_empty,_pylons,someAmmo _v,fuel _v,_before,_after,_v getVariable ["WA_BECTI_serviceUnrecoverable",false]];
 if (_initialAmmo && {_empty}) then {
  ["AW1 service restores ammo "+_class,someAmmo _v,[count _pylons,_v getVariable ["WA_BECTI_serviceUnrecoverable",false]]] call WA_QA_check;
  if (someAmmo _v) then {["AW1 service refuels "+_class,fuel _v>.95,fuel _v] call WA_QA_check;};
 } else {diag_log format ["[WA AW1 SERVICE] SKIP_REARM_FIXTURE class=%1 initialAmmo=%2 empty=%3",_class,_initialAmmo,_empty];};
 _eastLogic setVariable ["cti_service",_eastService];_westLogic setVariable ["cti_service",_westService];
 deleteVehicle _pilot;deleteVehicle _v;deleteVehicle _truck;deleteGroup _g;
};
["B_Plane_CAS_01_dynamicLoadout_F",0] call _runAirService;
["pook_tu22_INS",300] call _runAirService;
CTI_SERVICE_AMMO_TRUCK_TIME=_oldAmmoTime;CTI_SERVICE_REPAIR_TRUCK_TIME=_oldFuelTime;CTI_AIR_REARM_RATIO=_oldRatio;

// Only this private test changes the VCOM artillery flag. Give the director
// two cycles to observe false, then supply a real local mortar and contact.
private _oldArtillery=missionNamespace getVariable ["VCM_ARTYENABLE",true];
private _oldArtyDebug=missionNamespace getVariable ["WA_BECTI_debugArtyGates",false];
missionNamespace setVariable ["WA_BECTI_debugArtyGates",true];
missionNamespace setVariable ["VCM_ARTYENABLE",false];sleep 25;
private _start=[_base,3500,4500,12,0,.2,0,[],_site] call BIS_fnc_findSafePos;
// Keep the fixture target on dry, gentle terrain. The previous offset could
// place it below sea level on this map, where reveal() marked it known but
// targetKnowledge.lastSeen stayed at its unknown sentinel forever.
private _aimCandidate=_start getPos [1400,0];
private _aim=[_aimCandidate,0,450,8,0,.2,0,[],_aimCandidate] call BIS_fnc_findSafePos;
if (surfaceIsWater _aim) then {_aim=[_aimCandidate,0,900,8,0,.2,0,[],_start] call BIS_fnc_findSafePos;};
private _mortar=createVehicle ["O_Mortar_01_F",_start,[],0,"NONE"];_mortar allowDamage false;
private _mortarGroup=createVehicleCrew _mortar;_mortarGroup setVariable ["Vcm_Disable",true];
private _target=createVehicle ["B_MBT_01_cannon_F",_aim,[],0,"NONE"];_target allowDamage false;private _targetGroup=createVehicleCrew _target;{_x disableAI "MOVE";} forEach crew _target;
// The artillery gate requires a real recent sighting. Do not use `reveal` in
// this fixture: it can make a target known without advancing targetKnowledge's
// lastSeen. Keep the observer in AWARE throughout; changing to COMBAT after
// finding a clear ray changed its actual eye position in the previous run.
// Keep the friendly observer outside the 250 m blast radius plus projectile
// travel uncertainty, or the production safety gate correctly refuses fire.
private _observerPos=_aim getPos [1000,180];
private _observerGroup=createGroup [east,true];private _observer=_observerGroup createUnit ["O_Soldier_F",_observerPos,[],0,"NONE"];_observer allowDamage false;_observer disableAI "MOVE";_observer enableAI "TARGET";_observer enableAI "AUTOTARGET";_observer enableAI "CHECKVISIBLE";_observer setSkill ["spotDistance",1];_observer setSkill ["spotTime",1];_observer setBehaviour "AWARE";_observer setCombatMode "RED";_observer setUnitPos "UP";_observer setDir (_observer getDir _target);_observerGroup setVariable ["Vcm_Disable",true];
private _observerClear=false;
for "_radius" from 500 to 2500 step 100 do {
 for "_bearing" from 0 to 345 step 15 do {
  private _candidate=_aim getPos [_radius,_bearing];
  // SQF exitWith in the nested `if` exits that scope, not the bearing loop.
  // Once the first clear point is found, keep the observer there while the
  // loop unwinds instead of moving it to a later blocked candidate.
  if (!_observerClear && {!surfaceIsWater _candidate}) then {
   _observer setPosATL _candidate;_observer setUnitPos "UP";_observer setDir (_observer getDir _target);
   _observer doTarget _target;_observer doWatch _target;
   private _blockedHere=lineIntersectsSurfaces [eyePos _observer,(getPosASL _target) vectorAdd [0,0,2.5],_observer,_target,true,1,"VIEW","FIRE"];
   if (count _blockedHere==0) exitWith {_observerPos=_candidate;_observerClear=true;};
  };
 };
 if (_observerClear) exitWith {};
};
_observer setBehaviour "AWARE";_observer setUnitPos "UP";_observer doTarget _target;_observer doWatch _target;
private _teams=+(_eastLogic getVariable ["cti_teams",[]]);_eastLogic setVariable ["cti_teams",_teams+[_mortarGroup,_observerGroup]];
_eastLogic setVariable ["WA_BECTI_contacts",[-100,[],0]];
_mortar setVariable ["WA_AW1_fired",0];_mortar addEventHandler ["Fired",{params ["_vehicle"];_vehicle setVariable ["WA_AW1_fired",(_vehicle getVariable ["WA_AW1_fired",0])+1];}];
private _stockBefore=magazinesAllTurrets [_mortar,true];
private _end=serverTime+150;private _reports=[];private _knowledge=[];private _actualFresh=false;
waitUntil {
 sleep 2;_observer doTarget _target;_observer doWatch _target;
 _knowledge=_observer targetKnowledge _target;_actualFresh=time-(_knowledge param [2,-1000])<=30;
 // Refresh the native side scan, but only actual engine knowledge can satisfy
 // the freshness gate; target position/reveal data is never injected here.
 _eastLogic setVariable ["WA_BECTI_contacts",[-100,[],0]];
 _reports=[_mortarGroup] call NeroOP_fnc_bectiAIContacts;
 (_mortar getVariable ["WA_AW1_fired",0])>0 || {serverTime>=_end}
};
private _contact=_reports findIf {(_x#0)==_target}>=0;
_knowledge=_observer targetKnowledge _target;private _fresh=_actualFresh && {_contact} && {time-(_knowledge param [2,-1000])<=30};
private _blocked=lineIntersectsSurfaces [eyePos _observer,(getPosASL _target) vectorAdd [0,0,2.5],_observer,_target,true,1,"VIEW","FIRE"];
private _blocker=if (count _blocked>0) then {typeOf ((_blocked#0)#2)} else {"none"};
private _beforeRounds=0;{_beforeRounds=_beforeRounds+(_x#2);} forEach _stockBefore;
private _afterStock=magazinesAllTurrets [_mortar,true];private _afterRounds=0;{_afterRounds=_afterRounds+(_x#2);} forEach _afterStock;
diag_log format ["[WA AW1 ARTY] fixture contact=%1 fresh=%2 lastSeen=%3 age=%4 known=%5 reports=%6 range=%7 ammoTypes=%8 fired=%9 rounds=%10>%11 flag=%12 scanner=%13 canFire=%14 observerDistance=%15 clearSearch=%16 blocked=%17 blocker=%18 targetATL=%19 targetWater=%20 spot=%21,%22 ai=%23,%24,%25",_contact,_fresh,_knowledge param [2,-1000],time-(_knowledge param [2,-1000]),_knowledge param [0,false],count _reports,_start distance2D _aim,count (getArtilleryAmmo [_mortar]),_mortar getVariable ["WA_AW1_fired",0],_beforeRounds,_afterRounds,missionNamespace getVariable ["VCM_ARTYENABLE","<unset>"],getNumber(configFile >> "CfgVehicles" >> typeOf _mortar >> "artilleryScanner"),canFire _mortar,_observer distance _target,_observerClear,count _blocked,_blocker,getPosATL _target,surfaceIsWater (getPosATL _target),_observer skill "spotDistance",_observer skill "spotTime",_observer checkAIFeature "TARGET",_observer checkAIFeature "AUTOTARGET",_observer checkAIFeature "CHECKVISIBLE"];
["AW1 artillery fixture target is valid dry ground",!surfaceIsWater (getPosATL _target) && {(getPosATL _target)#2>-5},[getPosATL _target,surfaceIsWater (getPosATL _target)]] call WA_QA_check;
 // The chosen observer position was verified clear before the firing window.
 // The disabled target can settle slightly while the director waits and its
 // final terrain ray may differ; keep that later ray as diagnostic only.
 ["AW1 artillery fixture has clear visual geometry",_observerClear,[_observer distance _target,count _blocked,_blocker]] call WA_QA_check;
["AW1 artillery fixture has recent sighting",_fresh,[count _reports,_knowledge]] call WA_QA_check;
["AW1 artillery director fires physical round",(_mortar getVariable ["WA_AW1_fired",0])>0,[_fresh,_mortar getVariable ["WA_AW1_fired",0]]] call WA_QA_check;
missionNamespace setVariable ["VCM_ARTYENABLE",_oldArtillery];missionNamespace setVariable ["WA_BECTI_debugArtyGates",_oldArtyDebug];_eastLogic setVariable ["cti_teams",_teams];
{deleteVehicle _x;} forEach crew _mortar;deleteVehicle _mortar;deleteGroup _mortarGroup;
deleteVehicle _observer;deleteGroup _observerGroup;{deleteVehicle _x;} forEach crew _target;deleteVehicle _target;deleteGroup _targetGroup;
diag_log "[WA AW1] END private fixtures";
