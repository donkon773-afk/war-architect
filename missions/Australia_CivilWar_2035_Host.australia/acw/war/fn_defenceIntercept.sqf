/* Missile defence against cruise missiles in flight. Runs from its own half-second loop (fn_warInit) while
   any cruise missile is in the air, so the reaction no longer waits for the five-second campaign pass,
   which under load came much later (the raid of 2026-11-14: five missiles, not one launch against them).

   Rules as before: a battery in range with a loaded anti-aircraft missile is asked to fire a real missile;
   the kill is decided only when that interceptor closes with the target (fn_defenceGuide). */
private _friendly=vehicles select{alive _x && {_x isKindOf "LandVehicle"} && {(crew _x findIf{alive _x && {side group _x==SIDE_FRIENDLY}})>=0}};
private _radars=_friendly select{([typeOf _x]call ACW_fnc_defenceProfile)select 0=="radar" && {damage _x<0.8} && {isVehicleRadarOn _x}};
private _systems=_friendly select{([typeOf _x]call ACW_fnc_defenceProfile)select 0=="sam"};
ACW_cruiseMissiles=(missionNamespace getVariable["ACW_cruiseMissiles",[]])select{!isNull _x};
{
 private _incoming=_x;
 if(time>=(_incoming getVariable["ACW_interceptUntil",0]))then{
  private _candidates=[];
  // A long-range early-warning radar that already holds the raid lets batteries open fire sooner and better prepared.
  private _early=(_radars findIf{private _role=[typeOf _x]call ACW_fnc_radarRole;(_role select 0)=="ew" && {_x distance2D _incoming<(_role select 1)}})>=0;
  {
   private _sam=_x;private _profile=[typeOf _sam]call ACW_fnc_defenceProfile;
   private _radar=[_sam,_incoming]call ACW_fnc_radarSupport;
   private _range=(_profile select 2)*(if(_radar)then{1}else{if((_profile select 2)>30000)then{0}else{if(_early)then{0.8}else{0.45}}});
   if(_sam distance2D _incoming<_range && {time>=(_sam getVariable["ACW_interceptNext",0])})then{
    private _found=[];
    {
     _x params["_mag","_turret","_ammoCount"];
     private _ammo=configFile>>"CfgAmmo">>getText(configFile>>"CfgMagazines">>_mag>>"ammo");
     if(_ammoCount>0 && {getText(_ammo>>"simulation")=="shotMissile"} && {getNumber(_ammo>>"airLock")>0})then{
      private _weapons=(_sam weaponsTurret _turret)select{_mag in getArray(configFile>>"CfgWeapons">>_x>>"magazines")};
      if(count _weapons>0)exitWith{_found=[_weapons select 0,_profile select 1,_radar];};
     };
    }forEach magazinesAllTurrets _sam;
    if(count _found>0)then{_candidates pushBack[_sam distance2D _incoming,_sam,_found];};
   };
  }forEach _systems;
  if(count _candidates>0)then{
   // Nearest battery first. The distances are numbers, so sorting the pairs never has to compare the vehicles.
   private _best=_candidates select 0;
   {if((_x select 0)<(_best select 0))then{_best=_x;};}forEach _candidates;
   _best params["_distance","_sam","_weapon"];
   private _chance=(["interceptChance",[_weapon select 1,_weapon select 2,vectorMagnitude velocity _incoming]]call ACW_fnc_warRules)+0.001*(_sam getVariable["ACW_siteReadiness",0])+(if(_early)then{0.12}else{0});_chance=_chance min 0.95;
   // One battery engages a raid missile every six seconds (was fifteen: five missiles arrive eight seconds apart).
   _sam setVariable["ACW_interceptPending",[_incoming,_chance,time+12]];_sam setVariable["ACW_interceptNext",time+6];
   if(!(_sam getVariable["ACW_interceptHandler",false]))then{
    _sam setVariable["ACW_interceptHandler",true];
    _sam addEventHandler["Fired",{
     params["_sam","_weapon","_muzzle","_mode","_ammo","_mag","_round"];
     private _pending=_sam getVariable["ACW_interceptPending",[]];
     if(count _pending==3 && {time<=(_pending select 2)} && {getText(configFile>>"CfgAmmo">>_ammo>>"simulation")=="shotMissile"})then{
      _sam setVariable["ACW_interceptPending",[]];private _incoming=_pending select 0;
      if(!isNull _incoming)then{_incoming setVariable["ACW_interceptUntil",time+50];[_round,_incoming,_pending select 1,_sam]spawn ACW_fnc_defenceGuide;ACW_war set["interceptorLaunches",(ACW_war getOrDefault["interceptorLaunches",0])+1];};
     };
    }];
   };
   {_x doWatch _incoming;}forEach crew _sam;
   private _fired=_sam fireAtTarget[_incoming,_weapon select 0];
   _incoming setVariable["ACW_interceptUntil",time+12];
   diag_log format["[ACW][DEFENCE] request=%1 class=%2 distance=%3 radar=%4 tier=%5 chance=%6",_fired,typeOf _sam,round _distance,_weapon select 2,_weapon select 1,_chance];
  }else{
   // Said once per missile, so a raid that nothing engaged is visible in the log with the reason.
   if(!(_incoming getVariable["ACW_noShooterLogged",false]))then{
    _incoming setVariable["ACW_noShooterLogged",true];
    private _nearest=1e9;{_nearest=_nearest min(_x distance2D _incoming);}forEach _systems;
    diag_log format["[ACW][DEFENCE] NO_SHOOTER batteries=%1 nearest=%2 radars=%3 (out of range, reloading, or no anti-aircraft missile loaded)",count _systems,if(_nearest<1e9)then{round _nearest}else{-1},count _radars];
   };
  };
 };
}forEach ACW_cruiseMissiles;
