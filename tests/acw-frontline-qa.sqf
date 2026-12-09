/* Engine-only integration assertions in an isolated hosted QA profile. */
disableSerialization;
params[["_phase","frontline"]];
ACW_frontlineQAFailed=0;
private _assert={params["_name","_ok",["_detail",""]];if(!_ok)then{ACW_frontlineQAFailed=ACW_frontlineQAFailed+1;};diag_log format["[ACW][QA] %1 FR_%2 %3",["FAIL","PASS"]select _ok,_name,_detail];};
private _until=diag_tickTime+30;
waitUntil{uiSleep 0.2;diag_tickTime>_until || {missionNamespace getVariable["ACW_persistenceReady",false]}};
if(_phase=="frontload")exitWith{
 private _saved=profileNamespace getVariable[ACW_persistenceKey,[]];
 ["PROFILE_FOUND",count _saved==17]call _assert;
 if(count _saved==17)then{
  private _beforeAssets=+ACW_assets;private _bad=+_saved;_bad set[16,[]];
  ["BAD_SAVE_REJECTED",!(([_bad]call ACW_fnc_persistValidate)select 0) && {ACW_assets isEqualTo _beforeAssets}]call _assert;
  SIDE_FRIENDLY=east;SIDE_ENEMY=west;
  FACTION_PLAYER="OPF_F";FACTION_FRIENDLY="OPF_F";FACTION_ENEMY="BLU_F";
  START_POSITION=START_POSITION vectorAdd[1000,0,0];
  ["OTHER_FACTIONS_ACCEPTED",([_saved]call ACW_fnc_persistValidate)select 0]call _assert;
  closeDialog 0;[]call ACW_fnc_hostSaveMenu;uiSleep 0.2;
  ["LOAD_UI",ctrlEnabled((findDisplay 8890)displayCtrl 8892)]call _assert;
  ((findDisplay 8890)displayCtrl 8892)ctrlActivate true;
  _until=diag_tickTime+90;
  waitUntil{uiSleep 0.2;diag_tickTime>_until || {ACW_persistenceLoadEpoch>0} || {ACW_persistenceLastError!=""}};
  ["LOAD_COMMIT",ACW_persistenceLoadEpoch==1,ACW_persistenceLastError]call _assert;
  private _restored=["SIDE_FRIENDLY","SIDE_ENEMY","SIDE_CIV","FACTION_PLAYER","FACTION_ENEMY","FACTION_CIV","FACTION_FRIENDLY"]apply{[_x,str(missionNamespace getVariable[_x,""])]};
  ["FACTIONS_RESTORED",_restored isEqualTo(_saved select 14) && {side group player==SIDE_FRIENDLY} && {START_POSITION isEqualTo(_saved select 15 select 2)}]call _assert;
  private _expected=_saved select 16;
  ["FRONT_RESTORED",(ACW_war get "strength")isEqualTo(_expected select 0) && {(ACW_war get "hq")isEqualTo(_expected select 1)}]call _assert;
  ["OWNERSHIP_RESTORED",((ACW_war get "sectors")apply{[_x get "id",_x get "owner",_x get "stock",_x get "capture"]})isEqualTo(_expected select 5)]call _assert;
  ["KEYS_RESTORED",((ACW_war get "targets")apply{[_x get "id",_x get "done",+(_x get "killed"),_x get "revealed",+(_x get "pos")]})isEqualTo(_expected select 6)]call _assert;
  private _bases=(ACW_war get "bases")+(ACW_war get "camps");
  ["BASES_RESTORED",count _bases==count(_expected select 7) && {(_bases findIf{private _base=_x;private _r=(_expected select 7)select{_x select 0==_base get "id"};count _r!=1 || {_base get "stock"!=(_r select 0 select 4)} || {(_base get "pos")distance(_r select 0 select 3)>0.1}})<0}]call _assert;
  ["HC_RESTORED",count ACW_groups>0 && {(ACW_groups findIf{!(_x in hcAllGroups player)})<0}]call _assert;
  private _fixture=(ACW_assets+ACW_persistenceTouched)select{_x getVariable["ACW_persistZeus",false] && {typeOf _x=="Land_CanisterFuel_F"}};
  ["ZEUS_PROP_RESTORED",count _fixture==1 && {!simulationEnabled(_fixture select 0)} && {abs(getDir(_fixture select 0)-123)<0.1}]call _assert;
  ["PLAYER_KIT_RESTORED",(getUnitLoadout player)isEqualTo((_saved select 7 select (_saved select 9))select 3 select 9)]call _assert;
  ["LOAD_ONCE",!ACW_loadAvailable && {ACW_persistenceAutosave} && {count ACW_active==0} && {count ACW_logistics==0}]call _assert;
  ["ZEUS_AFTER_LOAD",getAssignedCuratorLogic player==ACW_curator]call _assert;
  ["INTELLIGENCE_RESTORED",(([]call ACW_fnc_warCapture)select 10)isEqualTo(_expected select 10)]call _assert;
  ["REPUTATION_RESTORED",ACW_war get "reputation"==24]call _assert;
  private _defence=ACW_war get "friendlyDefence";
  ["DEFENCE_STATE_RESTORED",(_defence findIf{alive _x && {_x getVariable["ACW_siteReadiness",0]==20} && {([typeOf _x]call ACW_fnc_defenceProfile)select 0=="sam"} && {!isVehicleRadarOn _x}})>=0 && {(_defence findIf{alive _x && {([typeOf _x]call ACW_fnc_defenceProfile)select 0=="radar"} && {!isVehicleRadarOn _x}})>=0}]call _assert;
  private _savedBattery=(_saved select 7)select{(((_x select 3)select 15)findIf{_x isEqualTo["ACW_siteReadiness",20]})>=0};
  private _loadedBattery=_defence select{_x getVariable["ACW_siteReadiness",0]==20};
  ["DEFENCE_AMMO_RESTORED",count _savedBattery==1 && {count _loadedBattery==1} && {((magazinesAllTurrets(_loadedBattery select 0))apply{_x select[0,3]})isEqualTo(((_savedBattery select 0)select 3)select 11)}]call _assert;
 };
 if(ACW_frontlineQAFailed==0)then{
  closeDialog 0;player allowDamage false;
  // Destructible primary structures and a two-vehicle MLRS objective use real Killed events.
  {
   private _kind=_x;private _t=((ACW_war get "targets")select{_x get "kind"==_kind && {!(_x get "done")}})select 0;
   [_t]call ACW_fnc_warTargetSpawn;
   private _object=(_t get "objects")param[0,objNull];
   if(!isNull _object)then{_object setDamage 1;};uiSleep 0.3;
   ["STRUCTURE_"+toUpper _kind,_t get "done"]call _assert;
  }forEach["depot","hq"];
  private _mlrs=((ACW_war get "targets")select{_x get "kind"=="mlrs" && {!(_x get "done")}})select 0;
  _mlrs set["pinned",true];_mlrs set["nextSpawn",0];
  [_mlrs]call ACW_fnc_warTargetSpawn;
  private _guns=_mlrs get "objects";
  if(count _guns==2)then{
   (_guns select 0)setDamage 1;_until=diag_tickTime+8;
   waitUntil{uiSleep 0.1;diag_tickTime>_until || {count(_mlrs get "killed")>=1}};
   ["MLRS_TWO_REQUIRED",!(_mlrs get "done") && {count(_mlrs get "killed")==1},[+(_mlrs get "killed"),_guns apply{[typeOf _x,isNull _x,damage _x]}]]call _assert;
   (_guns select 1)setDamage 1;_until=diag_tickTime+8;
   waitUntil{uiSleep 0.1;diag_tickTime>_until || {_mlrs get "done"}};
   ["MLRS_COMPLETED",_mlrs get "done" && {count(_mlrs get "killed")==2},[+(_mlrs get "killed"),_guns apply{[typeOf _x,isNull _x,damage _x]}]]call _assert;
  }else{["MLRS_TWO_REQUIRED",false]call _assert;};
  private _front=(ACW_war get "sectors")select{private _s=_x;_s get "owner"==1 && {((ACW_war get "sectors")findIf{_x get "owner"==0 && {_x get "id"in(_s get "neighbors")}})>=0}};
  if(count _front>0)then{private _at=((_front select 0)get "pos")getPos[1800,260];_at set[2,0];player setPosATL _at;};
  ACW_war set["nextStrategic",time+10];ACW_war set["nextAir",time+20];ACW_war set["nextIncome",time+30];
  private _start=diag_tickTime;private _sim=time;private _maxUnits=0;private _maxDirector=0;private _healthy=true;
  while{diag_tickTime-_start<600}do{
   uiSleep 30;
   private _director={alive _x && {_x getVariable["ACW_directorEntity",false]}}count allUnits;
   _maxUnits=_maxUnits max count allUnits;_maxDirector=_maxDirector max _director;
   _healthy=_healthy && {(ACW_war get "nextTick")>=time-15};
   diag_log format["[ACW][QA] SOAK elapsed=%1 sim=%2 units=%3 director=%4 vehicles=%5 groups=%6 fps=%7",round(diag_tickTime-_start),round(time-_sim),count allUnits,_director,count vehicles,count allGroups,round diag_fps];
  };
  ["SOAK_COMPLETE",diag_tickTime-_start>=600 && {time-_sim>=570},[diag_tickTime-_start,time-_sim]]call _assert;
  ["SOAK_DIRECTOR_BOUNDED",_maxDirector<=160 && {_healthy},[_maxUnits,_maxDirector]]call _assert;
  ["SOAK_STATE_VALID",count(ACW_war get "targets")==14 && {count(ACW_war get "sectors")==31} && {((ACW_war get "strength")findIf{!finite _x || {_x<0} || {_x>100}})<0}]call _assert;
 };
 ACW_frontlineQADone=true;
};
closeDialog 0;
player allowDamage false;
// Freeze autonomous scheduling only during deterministic fixtures, never in the shipping mission.
ACW_war set["nextStrategic",time+10000];ACW_war set["nextAir",time+10000];ACW_war set["nextIncome",time+10000];
["INITIAL_FRONT",count(ACW_war get "sectors")>=25 && {((ACW_war get "sectors")findIf{((_x get "pos")select 0)<11000 && {_x get "owner"!=0}})<0} && {{_x get "owner"==1}count(ACW_war get "sectors")>0}]call _assert;
["KEYS",count(ACW_war get "targets")==14 && {{_x get "kind"in["officer","general"]}count(ACW_war get "targets")==3}]call _assert;
["OPERATIONS",count ACW_contracts==52 && {{_x select 5=="NIGHT"}count ACW_contracts==3} && {(ACW_contracts findIf{count _x<6})<0} && {(ACW_contracts findIf{_x select 2=="warSam" && {_x select 5=="GROUND"}})>=0}]call _assert;
// Real occupied seats must be removed with deleteVehicleCrew, while Zeus adoption keeps the crew.
private _cleanupSpawn=[0,"B_MRAP_01_hmg_F",ACW_basePos getPos[350,240],[],0]call ACW_fnc_warSpawn;
private _cleanupObjects=+(_cleanupSpawn select 0);private _cleanupVehicle=_cleanupObjects param[0,objNull];
private _cleanupCrew=crew _cleanupVehicle;
_cleanupVehicle setVariable["ACW_persistZeus",true];
[_cleanupObjects,_cleanupSpawn select 1]call ACW_fnc_warCleanup;uiSleep 0.2;
["CLEANUP_ADOPTED_CREW",!isNull _cleanupVehicle && {count _cleanupCrew>0} && {{alive _x && {vehicle _x==_cleanupVehicle}}count _cleanupCrew==count _cleanupCrew}]call _assert;
_cleanupVehicle setVariable["ACW_persistZeus",false];
[_cleanupObjects,_cleanupSpawn select 1]call ACW_fnc_warCleanup;
_until=diag_tickTime+5;waitUntil{uiSleep 0.1;diag_tickTime>_until || {(_cleanupObjects findIf{!isNull _x})<0}};
["CLEANUP_OCCUPIED",count _cleanupObjects>1 && {(_cleanupObjects findIf{!isNull _x})<0}]call _assert;
// Native task success participates once, including tasks never discovered beforehand.
private _taskObj=createVehicle["Land_CanisterFuel_F",ACW_basePos getPos[100,0],[],0,"NONE"];
_taskObj setVariable["DCW_Type","cache"];_taskObj setVariable["DCW_TaskNotCompleted",true];
private _ops=ACW_war get "completedOps";
_taskObj call DCW_fnc_success;_taskObj call DCW_fnc_success;
["NATIVE_TASK_ONCE",ACW_war get "completedOps"==_ops+1]call _assert;deleteVehicle _taskObj;
// Use the actual key death handler, not a direct assignment of progress.
private _hvt=(ACW_war get "targets")select 0;
[_hvt]call ACW_fnc_warTargetSpawn;
private _officer=(_hvt get "objects")param[0,objNull];
private _strength=+(ACW_war get "strength");private _score=DCW_SCORE;
if(!isNull _officer)then{_officer setDamage 1;};uiSleep 0.2;
["HVT_DEATH",_hvt get "done" && {(ACW_war get "strength"select 1)<=(_strength select 1)-8}]call _assert;
private _after=DCW_SCORE;[_hvt get "id",0]call ACW_fnc_warObjectiveResult;
["HVT_ONCE",DCW_SCORE==_after && {_after==_score+600}]call _assert;
["HVT_SUPPRESSION",ACW_war get "suppressedUntil">time+800]call _assert;
// A remote Zeus deletion is not destruction and must not advance victory.
private _sam=((ACW_war get "targets")select{_x get "kind"=="sam"})select 0;
[_sam]call ACW_fnc_warTargetSpawn;
private _weapon=(_sam get "objects")param[0,objNull];
["SAM_PHYSICAL",!isNull _weapon && {count crew _weapon>0} && {{side group _x==SIDE_ENEMY}count crew _weapon==count crew _weapon}]call _assert;
if(!isNull _weapon)then{deleteVehicle _weapon;};
_until=diag_tickTime+5;waitUntil{uiSleep 0.05;isNull _weapon || {diag_tickTime>_until}};
["DELETE_NOT_KILL",!(_sam get "done")]call _assert;
_sam set["pinned",true];_sam set["nextSpawn",0];_until=diag_tickTime+10;
waitUntil{uiSleep 0.2;ACW_war set["nextTick",0];[]call ACW_fnc_warTick;!isNull((_sam get "objects")param[0,objNull]) || {diag_tickTime>_until}};
["DELETED_KEY_RECREATED",!isNull((_sam get "objects")param[0,objNull]) && {!(_sam get "done")}]call _assert;_sam set["pinned",false];
private _hq=(ACW_war get "bases")select 0;
DCW_SCORE=30000;ACW_war set["hq",[2500,1600]];
// Build using the production command and then traverse the same service dispatch as the HQ.
private _built=false;
for "_bearing" from 0 to 330 step 30 do{
 if(!_built)then{private _at=[ACW_basePos getPos[550,_bearing],0,100,6]call ACW_fnc_safePos;if(count _at==3)then{player setPosATL _at;_built=["FOB"]call ACW_fnc_baseAction;};};
};
private _fobs=(ACW_war get "bases")select{_x get "kind"=="FOB"};
["FOB_BUILD",_built && {count _fobs==1} && {(_fobs select 0)get "stock"==300}]call _assert;
private _campOK=false;
for "_bearing" from 0 to 330 step 30 do{
 private _campAt=[ACW_basePos getPos[1250,_bearing],0,100,4]call ACW_fnc_safePos;
 if(count _campAt==3)then{player setPosATL _campAt;_campOK=["CAMP"]call ACW_fnc_baseAction;};
 if(_campOK)exitWith{};
};
["CAMP_BUILD",_campOK && {count(ACW_war get "camps")==1}]call _assert;
if(_campOK)then{
 private _camp=(ACW_war get "camps")select 0;player setPosATL((_hq get "pos")getPos[15,180]);
 ["TRAVEL_"+(_camp get "id")]call ACW_fnc_baseServices;uiSleep 1;
 ["CAMP_TRAVEL",player distance2D(_camp get "pos")<100]call _assert;
};
// Real 20-second service must reserve finite stock and fully repair/fuel the vehicle.
private _car=createVehicle["B_MRAP_01_F",(_hq get "pos")getPos[45,180],[],0,"NONE"];
_car setVariable["ACW_owned",true];_car setVariable["DCW_disable_cache",true];ACW_assets pushBack _car;
_car setDamage 0.3;_car setFuel 0.2;player moveInDriver _car;uiSleep 1;
private _stock=_hq get "stock";private _service=[]call ACW_fnc_baseService;
["FINITE_SERVICE",_service && {damage _car<0.01} && {fuel _car>0.99} && {_hq get "stock"<_stock},[_hq get "stock",damage _car,fuel _car]]call _assert;
private _fullStock=_hq get "stock";private _again=[]call ACW_fnc_baseService;
["FULL_SERVICE_NO_CHARGE",!_again && {_hq get "stock"==_fullStock}]call _assert;
moveOut player;uiSleep 0.3;
// Stock leaves the nearest qualifying controlled point. A teleported truck cannot unload.
_hq set["stock",100];private _start=[_hq get "id"]call ACW_fnc_logisticsStart;
["LOGISTICS_TRUCK",_start && {count ACW_logistics>0} && {alive(ACW_logistics get "truck")}]call _assert;
if(_start)then{
 private _log=ACW_logistics;private _truck=_log get "truck";
 private _source=((ACW_war get "sectors")select{_x get "id"==_log get "source"})select 0;
 private _candidates=(ACW_war get "sectors")select{_x get "owner"==0 && {!(_x get "contested")} && {(_x get "pos")distance2D(_hq get "pos")>600} && {(_x get "stock")+(if(_x get "id"==_source get "id")then{250}else{0})>=250}};
 ["LOGISTICS_NEAREST",(_candidates findIf{(_x get "pos")distance2D(_hq get "pos")<((_source get "pos")distance2D(_hq get "pos"))-1})<0]call _assert;
 _truck setPosATL((_hq get "pos")getPos[40,100]);_truck setVelocity[0,0,0];player moveInDriver _truck;
 for "_i" from 1 to 4 do{[]call ACW_fnc_logisticsTick;};
 ["NO_TELEPORT_DELIVERY",count ACW_logistics>0 && {_hq get "stock"==100}]call _assert;
 // Controlled positions model measured driving increments through the real distance accumulator.
 for "_i" from 1 to 4 do{_truck setPosATL((_hq get "pos")getPos[450,90+_i*15]);_truck setVelocity[0,0,0];[]call ACW_fnc_logisticsTick;};
 _truck setPosATL((_hq get "pos")getPos[40,100]);_truck setVelocity[0,0,0];uiSleep 0.5;
 for "_i" from 1 to 4 do{[]call ACW_fnc_logisticsTick;};
 ["LOGISTICS_DELIVERY",count ACW_logistics==0 && {_hq get "stock"==350},[_hq get "stock",_log get "driven"]]call _assert;
 private _scoreAfter=DCW_SCORE;[true,"repeat QA"]call ACW_fnc_logisticsFinish;
 ["LOGISTICS_ONCE",DCW_SCORE==_scoreAfter && {_hq get "stock"==350}]call _assert;
 moveOut player;
};
player setPosATL((_hq get "pos")getPos[15,180]);uiSleep 0.3;
// Verify ordinary CAS availability depends on a real crewed radar, plus HQ and safety gates.
private _radars=(ACW_war get "friendlyDefence")select{alive _x && {toLower(typeOf _x)find "radar">=0}};
["ALLIED_RADAR",count _radars>0 && {count crew(_radars select 0)>0}]call _assert;
private _oldHQ=+(ACW_war get "hq");ACW_war set["hq",[0,1600]];
private _blocked=["mortar",ACW_basePos getPos[1800,60]]call ACW_fnc_supportRequest;
["SUPPORT_NO_FUNDS",!_blocked && {(ACW_war get "hq"select 0)==0}]call _assert;ACW_war set["hq",_oldHQ];
private _danger=["mortar",getPosATL player]call ACW_fnc_supportRequest;
["SUPPORT_FRIENDLY_GUARD",!_danger]call _assert;
// Native arsenal for a specific AI after mission start, without replacing the player.
// The previous fast-travel fixture leaves the squad at its destination; bring one existing
// eligible soldier back before testing the documented nearby-at-HQ arsenal condition.
private _nearbyAI=(units group player)select{alive _x && {!isPlayer _x} && {vehicle _x==_x}};
if(count _nearbyAI>0)then{(_nearbyAI select 0)setPosATL((getPosATL player)getPos[5,90]);};
private _actor=player;["ARSENAL"]call ACW_fnc_baseServices;uiSleep 0.3;
private _gear=ACW_baseServices;private _idx=ACW_gearUnits findIf{_x!=player};
if(_idx>=0)then{[(_gear select _idx)select 0]call ACW_fnc_baseServices;_until=diag_tickTime+20;waitUntil{uiSleep 0.2;diag_tickTime>_until || {!isNull (uiNamespace getVariable ["BIS_fnc_arsenal_display",displayNull])}};};
["SQUAD_ARSENAL",_idx>=0 && {!isNull (uiNamespace getVariable ["BIS_fnc_arsenal_display",displayNull])} && {missionNamespace getVariable["BIS_fnc_arsenal_center",objNull]==ACW_gearUnits select _idx} && {player==_actor},[_idx,ACW_gearUnits apply{[_x,player distance2D _x]},missionNamespace getVariable["DCW_LOADOUT",false]]]call _assert;
if(!isNull (uiNamespace getVariable ["BIS_fnc_arsenal_display",displayNull]))then{((uiNamespace getVariable ["BIS_fnc_arsenal_display",displayNull]))closeDisplay 2;};uiSleep 0.5;
// Named bomber resolver reports exactly what is loaded, never a re-labelled jet.
{
 private _role=_x;private _class=[1,_role]call ACW_fnc_warAssetClass;
 private _name=toLower(_class+getText(configFile>>"CfgVehicles">>_class>>"displayName"));private _compact=(_name splitString " -_")joinString "";
 ["BOMBER_"+toUpper _role,_class=="" || {(_compact find _role)>=0} || {(_compact find(if(_role=="tu22")then{"ту22"}else{"ту95"}))>=0},_class]call _assert;
}forEach["tu22","tu95"];
// Purchase an aircraft through the production catalog, then exercise real opposing flight spawns.
private _planeIndex=ACW_catalog findIf{_x select 3=="B_Plane_Fighter_01_F"};
private _assetsBefore=+ACW_assets;DCW_SCORE=50000;
private _planeBought=if(_planeIndex>=0)then{[player,_planeIndex]call ACW_fnc_buy}else{false};
private _planes=(ACW_assets-_assetsBefore)select{_x isKindOf "Plane"};
["AIRCRAFT_PURCHASE",_planeBought && {count _planes==1}]call _assert;
if(count _planes==1)then{
 private _plane=_planes select 0;_plane enableSimulationGlobal false;_plane allowDamage false;
 private _pos=ACW_basePos getPos[1000,70];_pos set[2,1200];_plane setPosATL _pos;player moveInDriver _plane;
 {
  private _kind=_x;private _class=if(_kind=="superiority")then{[1,"fighter"]call ACW_fnc_warAssetClass}else{[1,_kind]call ACW_fnc_warAssetClass};
  private _index=ACW_contracts findIf{_x select 2==_kind};
  private _accepted=[player,_index]call ACW_fnc_accept;
  if(_class=="")then{["FLIGHT_"+toUpper _kind,!_accepted && {count ACW_active==0},"missing-mod guard"]call _assert;}else{
   private _enemies=ACW_active getOrDefault["targets",[]];
   private _all=ACW_active getOrDefault["objects",[]];
   private _allyCount={_x isKindOf "Plane" && {side group driver _x==SIDE_FRIENDLY}}count _all;
   ["FLIGHT_"+toUpper _kind,_accepted && {count _enemies==(if(_kind=="superiority")then{2}else{3})} && {_allyCount==2} && {(_enemies findIf{!alive _x || {side group driver _x!=SIDE_ENEMY}})<0} && {_kind=="superiority" || {typeOf(_enemies select 0)==_class}},[_class,count _enemies,_allyCount]]call _assert;
   if(_accepted)then{
    private _before=DCW_SCORE;
    {_x setDamage 1;}forEach _enemies;
    []call ACW_fnc_tick;uiSleep 0.3;
    ["FLIGHT_RESULT_"+toUpper _kind,count ACW_active==0 && {DCW_SCORE==_before+((ACW_contracts select _index)select 3)}]call _assert;
   };
  };
  uiSleep 6;
 }forEach["superiority","tu22","tu95"];
 moveOut player;player setPosATL(ACW_basePos getPos[10,60]);_plane setPosATL ACW_airPos;_plane enableSimulationGlobal true;
};
// A mod bomber must also be purchasable as its actual class, not just spawned as a target.
private _modPlaneClass=[1,"tu22"]call ACW_fnc_warAssetClass;
if(_modPlaneClass!="")then{
 {if(_x isKindOf "Plane" && {_x distance2D ACW_airPos<120})then{_x setPosATL(ACW_airPos getPos[450,90]);};}forEach ACW_assets;
 player setPosATL(ACW_basePos getPos[10,30]);uiSleep 1;
 private _modIndex=ACW_catalog findIf{(_x select 3)==_modPlaneClass && {(_x select 5)=="vehicle"}};
 private _before=+ACW_assets;DCW_SCORE=50000;
 private _bought=if(_modIndex>=0)then{[player,_modIndex]call ACW_fnc_buy}else{false};
 private _new=ACW_assets-_before;
 ["MOD_BOMBER_PURCHASE",_bought && {(_new findIf{typeOf _x==_modPlaneClass && {alive _x}})>=0},_modPlaneClass]call _assert;
};
// Actual near-front formations have opposing tank crews and movement orders.
private _front=(ACW_war get "sectors")select{private _s=_x;_s get "owner"==1 && {((ACW_war get "sectors")findIf{_x get "owner"==0 && {_x get "id"in(_s get "neighbors")}})>=0}};
if(count _front>0)then{
 private _sector=_front select 0;player setPosATL((_sector get "pos")getPos[1500,270]);
 ACW_war set["hq",[3000,3000]];
 for "_i" from 1 to 8 do{if(count(ACW_war get "battles")==0)then{[]call ACW_fnc_warBattle;uiSleep 0.3;};};
};
private _battles=ACW_war get "battles";
private _physical=false;
if(count _battles>0)then{
 private _b=_battles select 0;private _tanks=[(_b get "attack")select 0,(_b get "defence")select 0];
 _physical=count _tanks==2 && {(_tanks findIf{getNumber(configOf _x>>"isUav")!=0 || {getNumber(configOf _x>>"armor")<150}})<0} && {(side group driver(_tanks select 0))!=(side group driver(_tanks select 1))} && {((_b get "groups")findIf{count waypoints _x<2})<0};
 ["GROUND_BATTLE_PHYSICAL",_physical,_tanks apply{typeOf _x}]call _assert;
 if(count _tanks>0)then{
  private _tank=_tanks select 0;private _owner=_b get "attacker";private _before=(ACW_war get "strength")select _owner;
  _tank setDamage 1;uiSleep 0.2;
  ["GROUND_BATTLE_LOSS",((ACW_war get "strength")select _owner)<=_before-0.8]call _assert;
 };
 {private _b=_x;[(_b get "attack")+(_b get "defence"),_b get "groups"]call ACW_fnc_warCleanup;private _sid=_b get "sector";{if(_x get "id"==_sid)then{_x set["contested",false];};}forEach(ACW_war get "sectors");}forEach _battles;
 ACW_war set["battles",[]];
}else{["GROUND_BATTLE_PHYSICAL",false,"No physical formation"]call _assert;};
player setPosATL(ACW_basePos getPos[10,30]);
// Region capture needs a full occupation sequence and changes the native control ledger.
private _home=[ACW_basePos]call ACW_fnc_warNearest;
[_home,1,"QA capture fixture"]call ACW_fnc_warSectorOwner;
player setPosATL(_home get "pos");_home set["garrisonReady",true];_home set["nextGarrison",time+10000];
for "_i" from 1 to 11 do{ACW_war set["nextTick",0];[]call ACW_fnc_warTick;};
["CAPTURE_NOT_EARLY",_home get "owner"==1]call _assert;
ACW_war set["nextTick",0];[]call ACW_fnc_warTick;
["CAPTURE_COMPLETE",_home get "owner"==0 && {_home get "capture"==0}]call _assert;
player setPosATL(ACW_basePos getPos[10,60]);
// Actual artillery/CAS execution is measured by Fired handlers, not request acceptance.
{
 private _kind=_x;ACW_war set["supportUntil",0];ACW_war set["hq",[3000,1600]];
 private _targetPos=ACW_basePos getPos[2300,70];
 private _ok=[_kind,_targetPos]call ACW_fnc_supportRequest;
 private _record=ACW_war getOrDefault["lastSupport",createHashMap];
 _until=diag_tickTime+85;
 if(_ok)then{waitUntil{uiSleep 0.5;diag_tickTime>_until || {(_record getOrDefault["fired",0])>0} || {_record getOrDefault["status",""]=="REFUNDED"}};};
 ["SUPPORT_"+toUpper _kind+"_FIRED",_ok && {(_record getOrDefault["fired",0])>0},str _record]call _assert;
}forEach["mortar","artillery","mlrs","bombs","rockets"];
// Refused player assistance must still permit the physical convoy's unloading transaction.
private _batteries=(ACW_war get "friendlyDefence")select{alive _x && {([typeOf _x]call ACW_fnc_defenceProfile)select 0=="sam"}};
if(count _batteries>0)then{
 private _battery=_batteries select 0;_battery setVehicleAmmo 0.1;ACW_war set["hq",[3000,2000]];
 []call ACW_fnc_samSupplyStart;private _supply=ACW_samConvoy;
 if(count _supply>0)then{
  private _truck=_supply get "truck";private _rep=ACW_war get "reputation";private _score=DCW_SCORE;
  ["SAM_DECLINE"]call ACW_fnc_baseAction;
  { _x disableAI "PATH"; }forEach units group driver _truck;
  _truck setVelocity[0,0,0];_truck setPosATL((getPosATL(_supply get "target"))getPos[50,150]);
  _supply set["travel",350];_supply set["lastPos",getPosATL _truck];_supply set["unloadSince",time-20];
  []call ACW_fnc_samSupplyTick;
  private _full=(magazinesAllTurrets(_supply get "target"))findIf{(_x select 2)<getNumber(configFile>>"CfgMagazines">>(_x select 0)>>"count")};
  ["SAM_DECLINED_RESUPPLY",count ACW_samConvoy==0 && {_full<0} && {ACW_war get "reputation"==_rep} && {DCW_SCORE==_score}]call _assert;
  [_supply get "objects",_supply get "groups"]call ACW_fnc_warCleanup;
 }else{["SAM_DECLINED_RESUPPLY",false,"No convoy"]call _assert;};
}else{["SAM_DECLINED_RESUPPLY",false,"No battery"]call _assert;};
// Serializable save includes key progress, base stock, owned vehicles/groups and Zeus props.
private _prop=createVehicle["Land_CanisterFuel_F",ACW_basePos getPos[80,250],[],0,"NONE"];
_prop setVariable["ACW_persistZeus",true];_prop setVariable["DCW_disable_cache",true];_prop setDir 123;_prop enableSimulationGlobal false;ACW_persistenceTouched pushBack _prop;
player setPosATL(ACW_basePos getPos[10,30]);closeDialog 0;
ACW_war set["reputation",24];
ACW_war set["nextExposure",0];[]call ACW_fnc_cruiseTick;
private _exposure=(ACW_war get "exposure")select 0;_exposure set["risk",72];_exposure set["detected",true];_exposure set["intel",83];
{private _kind=([typeOf _x]call ACW_fnc_defenceProfile)select 0;if(_kind in["sam","radar"])then{_x setVehicleRadar 2;};if(_kind=="sam")then{_x setVariable["ACW_siteReadiness",20];_x setVehicleAmmo 0.5;};}forEach(ACW_war get "friendlyDefence");
private _savedOK=[false]call ACW_fnc_hostSave;
private _snapshot=profileNamespace getVariable[ACW_persistenceKey,[]];
["SAVE_COMMIT",_savedOK && {count _snapshot==17},ACW_persistenceLastError]call _assert;
["SAVE_VALID",([_snapshot]call ACW_fnc_persistValidate)select 0]call _assert;
["NO_EARLY_VICTORY",!ACW_victory]call _assert;
ACW_frontlineQADone=true;
