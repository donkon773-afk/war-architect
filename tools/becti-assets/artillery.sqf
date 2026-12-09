/* Server-owned indirect fire for automatic BECTI tube and rocket artillery.
   Real loaded magazines only, fired by the crew through doArtilleryFire at
   targets the side currently reports; cruise/ballistic missile profiles stay
   with NeroOP_fnc_bectiStrategic and movement stays with the town director.
   A mission is one bounded salvo. Every further salvo is a fresh decision, so
   intel age, friendly clearance, ammunition and the per-target budget are
   re-checked before each one. Player-controlled or player-owned pieces are
   never used. Exactly one artillery owner by configuration, failing closed:
   with VCOM loaded this director orders only after VCM_ARTYENABLE has been an
   explicit false for two cycles; true, unset or any other value means STANDBY.
   It never changes VCOM settings. A piece that fires without an open
   War Architect request is still yielded for CTI_ARTILLERY_TIMEOUT. */
if (!isServer || {isRemoteExecuted}) exitWith {};
waitUntil {sleep 1;missionNamespace getVariable ["CTI_Init_Server",false]};
if ((missionNamespace getVariable ["CTI_ARTILLERY_SETUP",-1])==-2) exitWith {diag_log "[WA BECTI ARTY] DISABLED reason=CTI_ARTILLERY_SETUP";};
// Command nothing unless the VCOM policy is confirmed (or VCOM is absent).
waitUntil {sleep 1;!isNil {missionNamespace getVariable "WA_BECTI_vcomPolicyReady"}};
if !((missionNamespace getVariable ["WA_BECTI_vcomPolicyReady",false]) isEqualTo true) exitWith {diag_log "[WA BECTI ARTY] DISABLED reason=VCOM_POLICY_NOT_READY";};
// Native BECTI delay between fire missions applies per piece. The remaining
// values are explicit War Architect tuning awaiting live calibration:
// salvo tube/rocket, safe radius tube/rocket (m), missions per target per
// window, window (s), pause between missions on one target (s), minimum score
// tube/rocket, support radius (m).
private _pieceInterval=missionNamespace getVariable ["CTI_ARTILLERY_TIMEOUT",180];
private _tuning=missionNamespace getVariable ["WA_BECTI_artyTuning",[2,4,250,500,2,600,90,3,4,1500]];
_tuning params ["_salvoTube","_salvoRocket","_safeTube","_safeRocket","_maximumMissions","_window","_targetInterval","_minimumTube","_minimumRocket","_supportRadius"];
private _base=[getArray(missionConfigFile >> "CfgNeroOperation" >> "spawnWest"),getArray(missionConfigFile >> "CfgNeroOperation" >> "spawnEast")];
WA_BECTI_artyMissions=[];private _lastOwner="";private _previousArtillery="<unset>";
diag_log format ["[WA BECTI ARTY] READY pieceInterval=%1 tuning=%2",_pieceInterval,_tuning];
while {!(missionNamespace getVariable ["CTI_GameOver",false])} do {
 {
  _x params ["_target","_sideIndex","_source","_assessAt"];
  if (serverTime>=_assessAt) then {
   diag_log format ["[WA BECTI ARTY] RESULT side=%1 source=%2 targetClass=%3 alive=%4 damage=%5 missions=%6",_sideIndex,_source,typeOf _target,alive _target,damage _target,count ((_target getVariable ["WA_BECTI_artyAt_"+str _sideIndex,[]]) select {serverTime-_x<_window})];
   WA_BECTI_artyMissions set [_forEachIndex,-1];
  };
 } forEach WA_BECTI_artyMissions;
 WA_BECTI_artyMissions=WA_BECTI_artyMissions-[-1];
 // Re-read every cycle: an admin may switch VCOM artillery during the match.
 // Fail closed: an unset or non-boolean VCOM artillery flag means no WA order.
 private _artilleryFlag=missionNamespace getVariable ["VCM_ARTYENABLE","<unset>"];
 private _owner=[true,isClass(configFile >> "CfgPatches" >> "VCOM_AI"),_artilleryFlag,_previousArtillery] call NeroOP_fnc_bectiArtilleryOwner;
 _previousArtillery=_artilleryFlag;
 missionNamespace setVariable ["WA_BECTI_vcomArtilleryPrevious",_previousArtillery];
 if (_owner!=_lastOwner) then {_lastOwner=_owner;diag_log format ["[WA BECTI ARTY] %1 flag=%2",switch (_owner) do {case "VCOM": {"STANDBY owner=VCOM reason=VCM_ARTYENABLE"};case "WA": {"ACTIVE owner=WA"};default {"STANDBY owner=NONE reason=VCOM_ARTILLERY_UNCONFIRMED"};},_artilleryFlag];};
 // Drop pending WA request leases as soon as ownership is handed off. Already
 // fired projectiles remain tracked for outcome logging, but new controller
 // shots can no longer be attributed to the old request or block strike tasking.
 if (_owner!="WA") then {{private _request=_x getVariable ["WA_BECTI_artyRequest",[]];if (count _request>=5) then {_x setVariable ["WA_BECTI_artyRequest",[]];diag_log format ["[WA BECTI ARTY] REQUEST_CANCEL source=%1 reason=OWNER_%2",typeOf _x,_owner];};} forEach vehicles;};
 // Per side: friendly units with speed, and support anchors ranked by need.
 private _sides=[[],[]];
 {
  private _side=_x;private _index=_forEachIndex;private _id=_side call CTI_CO_FNC_GetSideID;
  private _friends=(allUnits select {alive _x && {_side getFriend side group _x>=.6}}) apply {[getPosATL _x,(speed vehicle _x)/3.6]};
  private _anchors=[];
  {
   private _rank=["ASSEMBLE","ADVANCE","COVER","WAIT_SUPPORT","ASSAULT","WITHDRAW"] find (_x getVariable ["WA_BECTI_phase",""]);
   if (_rank>=0 && {alive leader _x}) then {_anchors pushBack [getPosATL leader _x,[1,1,1,2,2,3]#_rank];};
  } forEach (_side call CTI_CO_FNC_GetSideGroups);
  {if (_x getVariable ["cti_town_sideID",-1]==_id) then {_anchors pushBack [getPosATL _x,2];};} forEach (missionNamespace getVariable ["CTI_Towns",[]]);
  if (count (_base#_index)>=2) then {_anchors pushBack [_base#_index,2];};
  _sides set [_index,[_friends,_anchors]];
 } forEach [west,east];
 {
  private _v=_x;
  if (getNumber(configFile >> "CfgVehicles" >> typeOf _v >> "artilleryScanner")==1 && {alive _v} && {local _v} && {!(_v isKindOf "Air")}) then {
   private _group=group effectiveCommander _v;private _side=side _group;private _sideIndex=[west,east] find _side;
   // Watch every side piece, even while it is not ours to command, so a shot
   // ordered by VCOM or anyone else is seen before this director acts.
   if (_sideIndex>=0 && {!(_v getVariable ["WA_BECTI_artyEH",false])}) then {
     _v setVariable ["WA_BECTI_artyEH",true];
     _v addEventHandler ["Fired",{
      params ["_v","_weapon","_muzzle","_mode","_ammo","_mag","_p"];
      private _request=_v getVariable ["WA_BECTI_artyRequest",[]];
      private _flag=missionNamespace getVariable ["VCM_ARTYENABLE","<unset>"];
      private _previous=missionNamespace getVariable ["WA_BECTI_vcomArtilleryPrevious","<unset>"];
      private _fireOwner=[missionNamespace getVariable ["WA_BECTI_vcomPolicyReady",false],isClass(configFile >> "CfgPatches" >> "VCOM_AI"),_flag,_previous] call NeroOP_fnc_bectiArtilleryOwner;
      private _owner=[_request,_mag,serverTime,isClass(configFile >> "CfgNeroMissileProfiles" >> _ammo) || {_ammo=="Flamingo_CruiseMissile"},_fireOwner] call NeroOP_fnc_bectiArtilleryShot;
      if (_owner!="WA") exitWith {
       if (_owner=="FOREIGN") then {
        if (serverTime-(_v getVariable ["WA_BECTI_artyForeignAt",-1000])>30) then {diag_log format ["[WA BECTI ARTY] FOREIGN_FIRE source=%1 ammo=%2 player=%3",typeOf _v,_ammo,[_v] call NeroOP_fnc_campaignPlayerControl];};
        _v setVariable ["WA_BECTI_artyForeignAt",serverTime];
       };
      };
      private _left=(_request#1)-1;_request set [1,_left];if (_left<=0) then {_v setVariable ["WA_BECTI_artyRequest",[]];};
      private _stock=0;{if ((_x#0)==_mag) then {_stock=_stock+(_x#2);};} forEach magazinesAllTurrets _v;
      diag_log format ["[WA BECTI ARTY] SHOT source=%1 ammo=%2 side=%3 salvoLeft=%4 stock=%5 aim=%6",typeOf _v,_ammo,_request#4,_left,_stock,_request#3];
      if (!isNull _p) then {
       _p setVariable ["WA_BECTI_artyAim",_request#3];
       _p addEventHandler ["Explode",{params ["_p","_position"];diag_log format ["[WA BECTI ARTY] IMPACT ammo=%1 miss=%2",typeOf _p,round (_position distance2D (_p getVariable ["WA_BECTI_artyAim",_position]))];}];
      };
     }];
   };
   private _allowed=_owner=="WA" && {_sideIndex>=0} && {local _group} && {alive gunner _v} && {!([_v] call NeroOP_fnc_campaignPlayerControl)} && {!([_group] call NeroOP_fnc_campaignPlayerControl)} && {_group getVariable ["WA_BECTI_ownerUID",""]==""} && {simulationEnabled _v} && {canFire _v} && {abs speed _v<1} && {serverTime-(_v getVariable ["WA_BECTI_strikeAttempt",-1000])>=60} && {serverTime-(_v getVariable ["WA_BECTI_artyAt",-1000])>=_pieceInterval} && {serverTime-(_v getVariable ["WA_BECTI_artyForeignAt",-1000])>=_pieceInterval};
   if (_allowed) then {
    private _artillery=getArtilleryAmmo [_v];private _mags=[];private _stock=[];private _paths=[];
    {
     _x params ["_mag","_path","_rounds"];
     private _ammo=getText(configFile >> "CfgMagazines" >> _mag >> "ammo");private _cfg=configFile >> "CfgAmmo" >> _ammo;private _sub=configFile >> "CfgAmmo" >> getText(_cfg >> "submunitionAmmo");private _name=toLower (_mag+" "+_ammo);
     if (_rounds>0 && {_mag in _artillery} && {!isClass(configFile >> "CfgNeroMissileProfiles" >> _ammo)} && {_ammo!="Flamingo_CruiseMissile"} && {getNumber(_cfg >> "indirectHit")>0 || {isClass _sub && {getNumber(_sub >> "indirectHit")>0}}} && {["smoke","illum","flare","mine","laser","guided","cluster"] findIf {_name find _x>=0}<0}) then {
      private _i=_mags find _mag;if (_i<0) then {_mags pushBack _mag;_stock pushBack _rounds;_paths pushBack _path;} else {_stock set [_i,(_stock#_i)+_rounds];};
     };
    } forEach magazinesAllTurrets [_v,true];
    if (count _mags>0) then {
     private _mag=_mags#0;private _rounds=_stock#0;private _path=_paths#0;
     private _rocket=getText(configFile >> "CfgAmmo" >> getText(configFile >> "CfgMagazines" >> _mag >> "ammo") >> "simulation")!="shotShell";
     private _salvo=(if (_rocket) then {_salvoRocket} else {_salvoTube}) min _rounds;
     private _weapon=configFile >> "CfgWeapons" >> (((_v weaponsTurret _path) select {_mag in getArray(configFile >> "CfgWeapons" >> _x >> "magazines")}) param [0,""]);
     private _reload=getNumber(_weapon >> "reloadTime") max getNumber(_weapon >> (getArray(_weapon >> "modes") param [0,""]) >> "reloadTime");
     // Unknown reload: assume a slow 10 s cycle so the exposure is not understated.
     if (_reload<=0) then {_reload=10;};
     (_sides#_sideIndex) params ["_friends","_anchors"];
     private _contacts=[_group] call NeroOP_fnc_bectiAIContacts;
     private _men=_contacts select {(_x#0) isKindOf "Man"};
     private _best=[];private _bestScore=-1;
     {
      _x params ["_object","_position","_type",["_seen",-1000]];
      private _age=time-_seen;
      if (alive _object && {!(_object isKindOf "Air")} && {abs speed _object<15} && {_age<=30}) then {
       private _value=if (_object isKindOf "StaticWeapon" || {isVehicleRadarOn _object}) then {4} else {if (_object isKindOf "Tank") then {3} else {if (_object isKindOf "Car") then {2} else {if (_object isKindOf "Man" && {({((_x#1) distance2D _position)<60} count _men)>=3}) then {2} else {0}}}};
       private _support=0;{if (((_x#0) distance2D _position)<_supportRadius) then {_support=_support max (_x#1);};} forEach _anchors;
       private _score=if (_value>=2) then {_value+_support+(if ([_side,netId _object,"ARTILLERY"] call NeroOP_fnc_bectiNeroNominated) then {1} else {0})} else {0};
       if (_score>_bestScore) then {
        private _eta=_v getArtilleryETA [_position,_mag];
        private _margin=[_position,_friends,if (_rocket) then {_safeRocket} else {_safeTube},(_eta max 0)+_reload*(_salvo-1)+10] call NeroOP_fnc_bectiArtillerySafety;
        private _history=(_object getVariable ["WA_BECTI_artyAt_"+str _sideIndex,[]]) select {serverTime-_x<_window};
        private _last=if (count _history>0) then {_history#(count _history-1)} else {-1000};
        private _inRange=_eta>0 && {_position inRangeOfArtillery [[_v],_mag]};
        private _sincePiece=serverTime-(_v getVariable ["WA_BECTI_artyAt",-1000]);
        private _minimum=if (_rocket) then {_minimumRocket} else {_minimumTube};
        private _sinceTarget=serverTime-_last;
        private _gate=[_allowed,_rounds,_salvo,_age,_inRange,_score,_minimum,_margin,_sincePiece,_pieceInterval,count _history,_maximumMissions,_sinceTarget,_targetInterval] call NeroOP_fnc_bectiArtilleryGate;
        if (missionNamespace getVariable ["WA_BECTI_debugArtyGates",false]) then {
         diag_log format ["[WA BECTI ARTY GATE] source=%1 target=%2 owner=%3 allowed=%4 rounds=%5 salvo=%6 age=%7 inRange=%8 score=%9 minimum=%10 friendlyMargin=%11 sincePiece=%12 pieceInterval=%13 targetMissions=%14 maximumMissions=%15 sinceTarget=%16 targetInterval=%17 result=%18",typeOf _v,typeOf _object,_owner,_allowed,_rounds,_salvo,round (_age*10)/10,_inRange,_score,_minimum,round _margin,_sincePiece,_pieceInterval,count _history,_maximumMissions,_sinceTarget,_targetInterval,_gate];
        };
        if (_gate) then {
         _best=[_object,+_position,_score,_support,_eta,_margin,count _history];_bestScore=_score;
        };
       };
      };
     } forEach _contacts;
     if (count _best>0) then {
      _best params ["_target","_position","_score","_support","_eta","_margin","_previous"];
      _target setVariable ["WA_BECTI_artyAt_"+str _sideIndex,((_target getVariable ["WA_BECTI_artyAt_"+str _sideIndex,[]]) select {serverTime-_x<_window})+[serverTime]];
      _v setVariable ["WA_BECTI_artyAt",serverTime];
      _v setVariable ["WA_BECTI_artyRequest",[_mag,_salvo,serverTime+_eta+_reload*_salvo+60,_position,_sideIndex]];
      _v doArtilleryFire [_position,_mag,_salvo];
      WA_BECTI_artyMissions pushBack [_target,_sideIndex,typeOf _v,serverTime+_eta+_reload*_salvo+30];
      diag_log format ["[WA BECTI ARTY] ORDER source=%1 group=%2 side=%3 mag=%4 salvo=%5 stock=%6 targetClass=%7 reported=%8 range=%9 eta=%10 score=%11 support=%12 margin=%13 mission=%14",typeOf _v,_group,_sideIndex,_mag,_salvo,_rounds,typeOf _target,_position,round (_v distance2D _position),round _eta,_score,_support,round _margin,_previous+1];
     };
    };
   };
  };
 } forEach vehicles;
 sleep 10;
};
