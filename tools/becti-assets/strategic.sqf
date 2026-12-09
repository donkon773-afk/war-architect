/* No virtual shots, free reloads or hidden target positions. Native artillery
   and the missile profile addon retain control of the physical round. */
if (!isServer || {isRemoteExecuted}) exitWith {};
waitUntil {sleep 1;missionNamespace getVariable ["CTI_Init_Server",false]};
WA_BECTI_strikeHistory=[[],[]];WA_BECTI_strikeFlights=[];
while {!(missionNamespace getVariable ["CTI_GameOver",false])} do {
 WA_BECTI_strikeFlights=WA_BECTI_strikeFlights select {!isNull (_x#0) && {alive (_x#0)}};
 {
  private _v=_x;private _group=group effectiveCommander _v;private _side=side _group;private _sideIndex=[west,east] find _side;
  private _allowed=local _v && {alive _v} && {_sideIndex>=0} && {local _group} && {!([_v] call NeroOP_fnc_campaignPlayerControl)} && {!([_group] call NeroOP_fnc_campaignPlayerControl)} && {_group getVariable ["WA_BECTI_ownerUID",""]==""} && {simulationEnabled _v} && {canFire _v};
  if (_allowed) then {
   if !(_v getVariable ["WA_BECTI_strikeEH",false]) then {
    _v setVariable ["WA_BECTI_strikeEH",true];
    _v addEventHandler ["Fired",{
     params ["_v","_weapon","_muzzle","_mode","_ammo","_mag","_p"];
     if (!isServer || {!local _p} || {!isClass(configFile >> "CfgNeroMissileProfiles" >> _ammo) && {_ammo!="Flamingo_CruiseMissile"}}) exitWith {};
     private _request=_v getVariable ["WA_BECTI_strikeRequest",[]];
     if (count _request<5 || {serverTime-(_request#3)>15} || {_weapon!=(_request#2)} || {[_v] call NeroOP_fnc_campaignPlayerControl}) exitWith {};
     _request params ["_sideIndex","_position","_weapon","_time","_target"];
     if (getText(configFile >> "CfgAmmo" >> _ammo >> "simulation")=="shotMissile") then {_p setMissileTargetPos _position;};
     _v setVariable ["WA_BECTI_strikeLast",serverTime];_target setVariable ["WA_BECTI_struckAt_"+str _sideIndex,serverTime];
     (WA_BECTI_strikeHistory#_sideIndex) pushBack serverTime;WA_BECTI_strikeFlights pushBack [_p,_sideIndex];
     _v setVariable ["WA_BECTI_strikeRequest",[]];
     diag_log format ["[WA BECTI STRIKE] FIRED source=%1 ammo=%2 side=%3 reported=%4",typeOf _v,_ammo,_sideIndex,_position];
    }];
   };
   private _history=(WA_BECTI_strikeHistory#_sideIndex) select {serverTime-_x<600};WA_BECTI_strikeHistory set [_sideIndex,_history];
   private _contacts=[_group] call NeroOP_fnc_bectiAIContacts;
   private _nominated=_contacts select {[_side,netId (_x#0),"MISSILE"] call NeroOP_fnc_bectiNeroNominated};
   if (count _nominated>0) then {_contacts=_nominated+(_contacts-_nominated);};
   private _choice=[];private _profileRounds=0;
   {
    private _mag=_x#0;private _path=_x#1;private _rounds=_x#2;private _ammo=getText(configFile >> "CfgMagazines" >> _mag >> "ammo");private _cfg=configFile >> "CfgNeroMissileProfiles" >> _ammo;
    if (_rounds>0 && {isClass _cfg || {_ammo=="Flamingo_CruiseMissile"}}) then {_profileRounds=_profileRounds+_rounds;};
    if (count _choice==0 && {_rounds>0} && {_v turretLocal _path} && {isClass _cfg || {_ammo=="Flamingo_CruiseMissile"}} && {getText(_cfg >> "profile")!="kh55sm"}) then {
     private _weapons=(_v weaponsTurret _path) select {_mag in getArray(configFile >> "CfgWeapons" >> _x >> "magazines")};
     if (count _weapons>0) then {_choice=[_mag,_path,_weapons#0,_cfg,_rounds];};
    };
   } forEach magazinesAllTurrets [_v,true];
   // Distinguish an aircraft with no physically loaded supported round from
   // an ordered shot that failed to leave the launcher (reported as NO_LAUNCH).
   if (_v isKindOf "Air" && {_profileRounds==0} && {serverTime>(_v getVariable ["WA_BECTI_noSourceLogAt",0])}) then {
    _v setVariable ["WA_BECTI_noSourceLogAt",serverTime+60];
    diag_log format ["[WA BECTI STRIKE] NO_SOURCE source=%1 role=%2 loadedProfiles=%3",typeOf _v,_group getVariable ["cti_role",""],_profileRounds];
   };
   // Artillery owns this piece until its request deadline. Do not issue a
   // strategic strike while its native salvo is still in flight/reloading.
   private _artyRequest=_v getVariable ["WA_BECTI_artyRequest",[]];
   private _artyBusy=count _artyRequest>=3 && {serverTime<(_artyRequest#2)};
   if (count _choice>0 && {!_artyBusy} && {serverTime-(_v getVariable ["WA_BECTI_strikeAttempt",-1000])>=20}) then {
    _choice params ["_mag","_path","_weapon","_cfg","_rounds"];
    private _maximum=if (isClass _cfg) then {getNumber(_cfg >> "range")} else {200000};if (_maximum<=0) then {_maximum=200000;};
    private _minimum=if (_v isKindOf "Air") then {10000} else {5000};private _target=objNull;private _reported=[];
    {
     _x params ["_object","_position"];
     private _value=if (_object isKindOf "StaticWeapon" || {isVehicleRadarOn _object}) then {4} else {if (_object isKindOf "Tank" || {_object isKindOf "Building"}) then {3} else {0}};
     private _friendly=1e9;{if (alive _x && {_side getFriend side group _x>=.6}) then {_friendly=_friendly min (_x distance2D _position);};} forEach allUnits;
     private _lastSide=if (count _history>0) then {_history#(count _history-1)} else {-1000};
     if (isNull _target && {alive _object} && {!(_object isKindOf "Air")} && {abs speed _object<10} && {[_allowed,_rounds,time-(_x param [3,-1000]),_v distance2D _position,_minimum,_maximum,_value,_friendly,600,serverTime-(_v getVariable ["WA_BECTI_strikeLast",-1000]),serverTime-_lastSide,count _history,{(_x#1)==_sideIndex} count WA_BECTI_strikeFlights,serverTime-(_object getVariable ["WA_BECTI_struckAt_"+str _sideIndex,-1000])] call NeroOP_fnc_bectiStrikeGate}) then {_target=_object;_reported=+_position;};
    } forEach _contacts;
    if (!isNull _target) then {
     _v setVariable ["NeroMS_launchTarget",[ATLToASL _reported,serverTime+15,clientOwner]];_v setVariable ["WA_BECTI_strikeAttempt",serverTime];_v setVariable ["WA_BECTI_strikeRequest",[_sideIndex,_reported,_weapon,serverTime,_target]];
     // An order is not a launch: the Fired handler clears the request; anything
     // still pending after its 15 s acceptance window is reported as NO_LAUNCH.
     diag_log format ["[WA BECTI STRIKE] ORDER source=%1 mag=%2 side=%3 targetClass=%4 reported=%5 range=%6 rounds=%7 mode=%8",typeOf _v,_mag,_sideIndex,typeOf _target,_reported,round (_v distance2D _reported),_rounds,if (_mag in getArtilleryAmmo [_v]) then {"ARTILLERY"} else {"DIRECT"}];
     [_v,serverTime,_mag] spawn {params ["_v","_at","_mag"];sleep 20;private _request=_v getVariable ["WA_BECTI_strikeRequest",[]];if (count _request>=5 && {(_request#3)==_at}) then {_v setVariable ["WA_BECTI_strikeRequest",[]];diag_log format ["[WA BECTI STRIKE] NO_LAUNCH source=%1 mag=%2 alive=%3 canFire=%4 artillery=%5 bearing=%6",typeOf _v,_mag,alive _v,canFire _v,_mag in getArtilleryAmmo [_v],round abs ((((getDir _v)-(_v getDir (_request#1)))+540) mod 360-180)];};};
     if (_mag in getArtilleryAmmo [_v]) then {if (_reported inRangeOfArtillery [[_v],_mag]) then {_v doArtilleryFire [_reported,_mag,1];};} else {
      private _bearing=abs (((getDir _v-(_v getDir _reported)+540) mod 360)-180);private _operator=if (_path isEqualTo [-1]) then {driver _v} else {_v turretUnit _path};
      if (_bearing<25 && {alive _operator} && {local _operator}) then {_v selectWeaponTurret [_weapon,_path];private _state=weaponState [_v,_path];if (count _state>=5 && {(_state#3)==_mag} && {(_state#4)>0}) then {_operator forceWeaponFire [_state#1,_state#2];};};
     };
    };
   };
  };
 } forEach vehicles;
 sleep 5;
};
