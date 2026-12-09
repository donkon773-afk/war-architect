/* Engine acceptance actors: private mission only, never a production startup. */
waitUntil {sleep 1;missionNamespace getVariable ["CTI_Init_Server",false]};
sleep 20;
WA_auditFailures=[];WA_auditPass=0;WA_auditThreads=[];
WA_auditCheck={params ["_name","_ok"];diag_log format ["[WA MECHANICS ASSERT] %1=%2",_name,_ok];if (_ok) then {WA_auditPass=WA_auditPass+1;} else {WA_auditFailures pushBack _name;};};
["ACE repair API loaded",!isNil "ace_repair_fnc_setDamage"] call WA_auditCheck;
["missile profile loaded",isClass(configFile >> "CfgNeroMissileProfiles" >> "TT_kh47m2")] call WA_auditCheck;
["Patriot ballistic mode",getNumber(configFile >> "CfgNeroAirDefense" >> "patriotBMD")==1] call WA_auditCheck;
private _proxy=createVehicle ["NeroMS_Track_W_kinzhal",[15000,15000,2500],[],0,"FLY"];
_proxy setVariable ["NeroOP_side",0];
["friendly cruise rejected",!([0,_proxy] call NeroOP_fnc_campaignIFF)] call WA_auditCheck;
["enemy cruise accepted",[1,_proxy] call NeroOP_fnc_campaignIFF] call WA_auditCheck;
deleteVehicle _proxy;
// Compose both sides at initial upgrade, also a roster larger than native pool.
{
 private _side=_x;private _town=CTI_Towns#0;
 private _normal=[_town,_side] call CTI_SE_FNC_SpawnTownOccupation;
 [format ["basic occupation %1",_side],count (_normal#0)>0 && {(_normal#0) findIf {count _x<CTI_AI_TEAMS_GROUPSIZE}<0}] call WA_auditCheck;
 {deleteGroup _x;} forEach (_normal#1);
 private _saved=CTI_AI_TEAMS_GROUPSIZE;CTI_AI_TEAMS_GROUPSIZE=32;
 private _large=[_town,_side] call CTI_SE_FNC_SpawnTownOccupation;
 CTI_AI_TEAMS_GROUPSIZE=_saved;
 [format ["large occupation %1",_side],count (_large#0)>0 && {(_large#0) findIf {count _x!=32}<0}] call WA_auditCheck;
 {deleteGroup _x;} forEach (_large#1);
} forEach [west,east];
WA_auditThreads pushBack ([] spawn {
 private _base=getArray(missionConfigFile >> "CfgNeroOperation" >> "spawnWest");
 private _safe=[_base getPos [1800,210],0,500,10,0,.35,0,[],[_base,_base]] call BIS_fnc_findSafePos;
 NeroOP_campPositions=[_base,_safe,_safe getPos [7000,210]];NeroOP_campOwners=[0,0,1];NeroOP_campLinks=[[0,1],[1,2]];NeroOP_campRoots=[0,2];NeroOP_campIntel=[[],[]];NeroOP_deliveryFlights=[];
 private _initial=count vehicles;
 private _ground=[0,0,3] call NeroOP_fnc_campaignDropPlan;
 ["base delivery creates no aircraft",count vehicles==_initial && {count _ground==3} && {isNull (_ground#0)}] call WA_auditCheck;
 private _plan=[0,1,3] call NeroOP_fnc_campaignDropPlan;
 ["transport and escort physically created",count _plan==3 && {!isNull (_plan#0)} && {!isNull (_plan#1)}] call WA_auditCheck;
 if (count _plan==3) then {
  private _g=createGroup [west,true];private _payload=[];
  for "_i" from 1 to 3 do {private _u=_g createUnit ["B_Soldier_F",_base,[],0,"NONE"];_u moveInCargo (_plan#0);_payload pushBack _u;};
  private _flight=[_plan,_payload,_g,false,objNull] spawn NeroOP_fnc_campaignDropFlight;
  private _until=serverTime+240;
  waitUntil {sleep 1;_payload findIf {alive _x && {vehicle _x==(_plan#0)}}<0 || {serverTime>_until}};
  ["airborne payload leaves aircraft",_payload findIf {vehicle _x==(_plan#0)}<0 && {_payload findIf {alive _x}>=0}] call WA_auditCheck;
  // Match campaignDropFlight's 600s landing window; a shorter audit timeout
  // marked the live drop as failed even though all three units later landed.
  private _landing=serverTime+600;waitUntil {sleep 1;_payload findIf {alive _x && {(getPosATL _x)#2>3}}<0 || {serverTime>_landing}};
  ["airborne survivors land",{alive _x && {(getPosATL _x)#2<3}} count _payload>0] call WA_auditCheck;
  diag_log format ["[WA MECHANICS DROP] alive=%1 transportAlive=%2 escortAlive=%3",{alive _x} count _payload,alive (_plan#0),alive (_plan#1)];
 };
});
WA_auditThreads pushBack ([] spawn {
 private _base=getArray(missionConfigFile >> "CfgNeroOperation" >> "spawnEast");
 private _g=createGroup [west,true];
 private _v=["RHS_TU95MS_vvs_tambov",_base,45,east,true,true,true,"FLY"] call CTI_CO_FNC_CreateVehicle;
 if (!isNull _v) then {
  createVehicleCrew _v;(crew _v) joinSilent _g;
  _v addEventHandler ["Killed",{params ["_v","_killer"];diag_log format ["[WA MECHANICS AIR] KILLED killer=%1 class=%2",_killer,typeOf _killer];}];private _initial=getPosATL _v;private _wp=_g addWaypoint [_initial getPos [8000,45],0];_v flyInHeight 1400;
  sleep 40;private _leg=_v distance2D _initial;
  private _turn=_g addWaypoint [(getPosATL _v) getPos [6000,110],0];_g setCurrentWaypoint _turn;
  sleep 40;
  ["Tu95 launch and turn survives",alive _v && {alive driver _v} && {(getPosATL _v)#2>300} && {_leg>1500}] call WA_auditCheck;
  diag_log format ["[WA MECHANICS AIR] Tu95 alive=%1 speed=%2 AGL=%3 firstLeg=%4",alive _v,speed _v,(getPosATL _v)#2,_leg];
  {deleteVehicle _x;} forEach crew _v;deleteVehicle _v;deleteGroup _g;
 } else {["Tu95 exists",false] call WA_auditCheck;};
});
WA_auditThreads pushBack ([] spawn {
 private _base=getArray(missionConfigFile >> "CfgNeroOperation" >> "spawnWest");
 private _p=[_base,200,600,8,0,.35,0,[],[_base,_base]] call BIS_fnc_findSafePos;
 private _g=createGroup [west,true];private _e=_g createUnit ["B_engineer_F",_p,[],0,"NONE"];
 _e addBackpack "B_Kitbag_mcamo";_e addItemToBackpack "ToolKit";_e setUnitTrait ["engineer",false];_e setVariable ["ACE_IsEngineer",1];
 _g setVariable ["cti_order_seed",918100];_g setVariable ["cti_funds",100];
 private _v=createVehicle ["B_MRAP_01_F",_p getPos [3,90],[],0,"NONE"];
 _v setDamage .6;private _fuel=fuel _v;
 [_v,_g,918100] call NeroOP_fnc_bectiAIRepair;
 ["ACE field repair damage reduced",damage _v<.4] call WA_auditCheck;
 ["field repair charged once",_g getVariable ["cti_funds",-1]==80] call WA_auditCheck;
 ["field repair preserves fuel",abs(fuel _v-_fuel)<.01] call WA_auditCheck;
 _v setDamage .6;_g setVariable ["cti_funds",100];_e setVariable ["ACE_isUnconscious",true];
 [_v,_g,918100] call NeroOP_fnc_bectiAIRepair;
 ["unconscious engineer cannot repair",damage _v>.5 && {_g getVariable ["cti_funds",-1]==100}] call WA_auditCheck;
 _e setVariable ["ACE_isUnconscious",false];
 {deleteVehicle _x;} forEach units _g;deleteVehicle _v;deleteGroup _g;
});
WA_auditThreads pushBack ([] spawn {
 private _base=getArray(missionConfigFile >> "CfgNeroOperation" >> "spawnWest");
 private _world=configFile >> "CfgWorlds" >> worldName;private _airport=getArray(_world >> "ilsPosition");
 if (count _airport>=2) then {
  private _g=createGroup [west,true];private _v=createVehicle ["B_Plane_CAS_01_F",_base vectorAdd [0,0,2000],[],0,"FLY"];
  createVehicleCrew _v;(crew _v) joinSilent _g;
  private _logicGroup=createGroup sideLogic;private _town=_logicGroup createUnit ["Logic",_airport,[],0,"NONE"];_town setVariable ["cti_town_sideID",CTI_WEST_ID];
  private _old=CTI_Towns;CTI_Towns=[_town];
  private _oldBase=getArray(missionConfigFile >> "CfgNeroOperation" >> "spawnEast");
  private _friendly=[_g,_town,[false,"AirCAS",_v],[],0,_airport] call NeroOP_fnc_bectiAIAir;
  ["friendly airport retained",_v getVariable ["WA_BECTI_landingAirport",-1]>=0] call WA_auditCheck;
  _town setVariable ["cti_town_sideID",CTI_EAST_ID];
  private _hostile=[_g,_town,[false,"AirCAS",_v],[],0,_airport] call NeroOP_fnc_bectiAIAir;
  diag_log format ["[WA MECHANICS AIRPORT] groupSide=%1 townPos=%2 airport=%3 townSide=%4 enemyID=%5 result=%6 id=%7",side _g,getPosATL _town,_airport,_town getVariable ["cti_town_sideID",-1],CTI_EAST_ID,_hostile,_v getVariable ["WA_BECTI_landingAirport",-1]];
  ["hostile airport excluded",_v getVariable ["WA_BECTI_landingAirport",-1]!=0] call WA_auditCheck;
  CTI_Towns=_old;{deleteVehicle _x;} forEach crew _v;deleteVehicle _v;deleteVehicle _town;deleteGroup _logicGroup;deleteGroup _g;
 };
});
WA_auditThreads pushBack ([] spawn {
 private _base=getArray(missionConfigFile >> "CfgNeroOperation" >> "spawnWest");
 private _sam=createVehicle ["NeroAD_V_B_SAM_System_03_F",_base getPos [500,210],[],0,"NONE"];
 private _radar=createVehicle ["NeroAD_V_B_Radar_System_01_F",getPosATL _sam getPos [150,90],[],0,"NONE"];
 {createVehicleCrew _x;_x setVariable ["NeroOP_campaignVehicle",true];_x setVariable ["NeroOP_side",0,true];_x setVehicleRadar 1;} forEach [_sam,_radar];
 ["Patriot physical crew",count crew _sam>0] call WA_auditCheck;
 ["SAM local range 4500",getNumber(configFile >> "CfgNeroAirDefense" >> "B_SAM_System_03_F" >> "localRange")==4500] call WA_auditCheck;
 ["radar network range 16000",getNumber(configFile >> "CfgNeroAirDefense" >> "B_Radar_System_01_F" >> "radarRange")==16000] call WA_auditCheck;
 private _launch=(getPosATL _sam) getPos [12000,210];_launch set [2,2000];
 private _launcher=createVehicle ["O_Plane_CAS_02_dynamicLoadout_F",_launch,[],0,"FLY"];
 _launcher setVelocity [150,150,0];_launcher setVariable ["NeroOP_side",1,true];
 sleep 10;
 WA_auditSAMFired=0;
 for "_shot" from 0 to 10 do {
  if (_shot>0) then {
   private _samPos=getPosATL _sam;private _radarPos=getPosATL _radar;
   {private _g=group effectiveCommander _x;{deleteVehicle _x;} forEach crew _x;deleteVehicle _x;deleteGroup _g;} forEach [_sam,_radar];
   _sam=createVehicle ["NeroAD_V_B_SAM_System_03_F",_samPos,[],0,"NONE"];
   _radar=createVehicle ["NeroAD_V_B_Radar_System_01_F",_radarPos,[],0,"NONE"];
   {createVehicleCrew _x;_x setVariable ["NeroOP_campaignVehicle",true];_x setVariable ["NeroOP_side",0,true];_x setVehicleRadar 1;} forEach [_sam,_radar];sleep 12;
  };
  _sam addEventHandler ["Fired",{WA_auditSAMFired=WA_auditSAMFired+1;diag_log format ["[WA MECHANICS SAMFIRED] weapon=%1 ammo=%2",_this#1,_this#4];}];
  _sam setVehicleAmmo 1;
  private _p=createVehicle ["TT_kh47m2",_launch,[],0,"FLY"];
  _p disableCollisionWith _launcher;_launcher disableCollisionWith _p;_p setShotParents [_launcher,objNull];
  _p setPosASL ((ATLToASL _launch) vectorAdd [100,100,0]);private _targetDir=vectorNormalized ((getPosASL _sam) vectorDiff getPosASL _p);_p setVectorDir _targetDir;_p setVelocity (_targetDir vectorMultiply 212);_p setMissileTargetPos getPosASL _sam;
  diag_log format ["[WA MECHANICS LAUNCH] n=%1 velocity=%2 ttl=%3",_shot,velocity _p,getNumber(configFile >> "CfgAmmo" >> "TT_kh47m2" >> "timeToLive")];
  if (_shot==0) then {_p setVariable ["NeroOP_tracked",true];};
  private _thread=[_launcher,"probe","probe","probe","TT_kh47m2","probe",_p] spawn NeroMS_fnc_fired;
  private _until=serverTime+65;private _last=getPosASL _p;private _maxSpeed=0;private _maxAlt=0;private _minimumRange=1e9;private _minimum3D=1e9;
  waitUntil {sleep .1;if (!isNull _p) then {_last=getPosASL _p;_maxSpeed=_maxSpeed max vectorMagnitude velocity _p;_maxAlt=_maxAlt max (_last#2);_minimumRange=_minimumRange min (_p distance2D _sam);_minimum3D=_minimum3D min (_p distance _sam);};isNull _p || {!alive _p} || {serverTime>_until}};
  diag_log format ["[WA MECHANICS SHOT] n=%1 peakMS=%2 peakASL=%3 lastRange=%4 samDamage=%5 minimumRange=%6 minimum3D=%7",_shot,_maxSpeed,_maxAlt,_last distance2D getPosASL _sam,damage _sam,_minimumRange,_minimum3D];
  if (_shot==0) then {["Kh47 unopposed reaches target area",(_minimum3D<100 || {damage _sam>.1})] call WA_auditCheck;};
  [format ["Kh47 physical flight %1",_shot],_maxSpeed>300 && {_maxAlt>2200}] call WA_auditCheck;
  if (!isNull _p) then {deleteVehicle _p;};
  sleep 3;
 };
 ["Patriot actually launched interceptors",WA_auditSAMFired>0] call WA_auditCheck;
 {private _g=group effectiveCommander _x;{deleteVehicle _x;} forEach crew _x;deleteVehicle _x;deleteGroup _g;} forEach [_sam,_radar,_launcher];

});

WA_auditThreads pushBack ([] execVM "warArchitect\auditWorker.sqf");
WA_auditThreads pushBack ([] execVM "warArchitect\auditMobility.sqf");
WA_auditThreads pushBack ([] execVM "warArchitect\auditArmor.sqf");
private _deadline=serverTime+900;waitUntil {sleep 1;WA_auditThreads findIf {!scriptDone _x}<0 || {serverTime>_deadline}};
diag_log format ["[WA MECHANICS] COMPLETE passed=%1 failures=%2 active=%3",WA_auditPass,WA_auditFailures,{!scriptDone _x} count WA_auditThreads];
