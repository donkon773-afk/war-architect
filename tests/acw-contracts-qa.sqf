/* Isolated ACW_QA profile only. [true] execVM runs all nine contracts (~4.5 min).
   [false] explicitly skips the real 180-second defend timer. No reward/flag fabrication:
   accept/interact/tick are production functions; fixtures are moved/boarded/destroyed physically.
   Run after the core suite has completed cache/CAS and before save QA.
   Focused rerun: [false,["airlift"]] execVM "acw-contracts-qa.sqf". */
params [["_includeDefend",true,[true]],["_requestedCases",[],[[]]]];
ACW_contractsQADone=false;
ACW_contractsQAResults=[];
private _assert={params["_label","_ok",["_detail",""]];_label=toUpper _label;ACW_contractsQAResults pushBack[_label,_ok,_detail];diag_log format["[ACW][QA] %1 CONTRACT_%2 %3",["FAIL","PASS"]select _ok,_label,_detail];};
private _finish={ACW_contractsQADone=true;diag_log format["[ACW][QA] CONTRACTS_DONE checks=%1 failed=%2",count ACW_contractsQAResults,{!(_x select 1)}count ACW_contractsQAResults];};
private _safe=profileName=="ACW_QA" && {isServer} && {hasInterface} && {!isMultiplayer} && {!isNull player} && {missionNamespace getVariable["ACW_ready",false]} && {count(missionNamespace getVariable["ACW_active",createHashMap])==0};
["ISOLATED_READY",_safe]call _assert;
if(!_safe)exitWith{call _finish;};
private _knownCases=["rescue","supply","eod","recon","defend","sead","intercept","csar","airlift"];
private _validSelection=(_requestedCases findIf {!(_x isEqualType "") || {!(_x in _knownCases)}})<0;
["VALID_SELECTION",_validSelection,_requestedCases]call _assert;
if(!_validSelection)exitWith{call _finish;};
private _oldPosition=getPosATL player;
private _oldDirection=getDir player;
private _oldAllowed=isDamageAllowed player;
private _oldCaptive=captive player;
if(vehicle player!=player)then{moveOut player;};
player allowDamage false;player setCaptive true;
private _heli=createVehicle["B_Heli_Transport_01_F",ACW_basePos getPos[180,90],[],0,"NONE"];
private _plane=createVehicle["B_Plane_CAS_01_dynamicLoadout_F",ACW_basePos getPos[220,90],[],0,"NONE"];
{_x allowDamage false;_x enableSimulation false;}forEach[_heli,_plane];
private _delivered=[];
private _isCurrent={params["_id"];(missionNamespace getVariable["ACW_active",createHashMap])getOrDefault["id",""]==_id};
private _clearGuards={params["_operation"];{if(alive _x && {side group _x==east} && {vehicle _x==_x})then{_x setDamage 1;};}forEach(_operation getOrDefault["units",[]]);};
private _cases=if(count _requestedCases>0)then{+_requestedCases}else{+_knownCases};
{
 private _key=_x;
 if(_key=="defend" && {!_includeDefend})then{
  diag_log "[ACW][QA] SKIP CONTRACT_DEFEND 180-second live timer disabled by explicit argument";
 }else{
  if(vehicle player!=player)then{moveOut player;};player setPosATL ACW_basePos;
  if(_key in["csar","airlift"])then{_heli setPosATL(ACW_basePos getPos[180,90]);player moveInDriver _heli;};
  if(_key in["sead","intercept"])then{_plane setPosATL(ACW_basePos getPos[220,90]);player moveInDriver _plane;};
  private _money=DCW_SCORE;private _intel=ACW_intel;
  private _accepted=[player,ACW_contracts findIf{(_x select 0)==_key}]call ACW_fnc_accept;
  [_key+"_ACCEPT",_accepted]call _assert;
  if(_accepted)then{
   private _operation=ACW_active;
   private _id=_operation get"id";
   private _reward=_operation get"reward";
   private _targets=+(_operation get"targets");
   private _payload=+(_operation get"payload");
   private _pos=+(_operation get"pos");
   if(_key in["csar","airlift"])then{
    // Observe production spawn before the test protects or teleports anybody.
    [_key+"_PAYLOAD_ALIVE_ON_ACCEPT",count _payload==2 && {{alive _x}count _payload==2},_payload apply {[typeOf _x,alive _x,damage _x,getPosATL _x]}]call _assert;
    {_x addEventHandler["Killed",{params["_unit","_killer","_instigator"];diag_log format["[ACW][QA] PAYLOAD_DEATH contract=%1 class=%2 pos=%3 killer=%4 instigator=%5",_unit getVariable["ACW_contractId",""],typeOf _unit,getPosATL _unit,_killer,_instigator];}];}forEach _payload;
    uiSleep 2;
    [_key+"_PAYLOAD_SPAWN_SETTLED",{alive _x}count _payload==2,_payload apply {[alive _x,damage _x,getPosATL _x]}]call _assert;
    // Teleports below are test stimuli, not real flight. Protect their occupants against
    // collisions/ambient combat; do not resurrect deaths or alter the mission's alive checks.
    {_x allowDamage false;_x setVelocity[0,0,0];}forEach _payload;
   };
   [_operation]call _clearGuards;
   switch _key do{
    case "rescue":{
     {doStop _x;_x setPosATL(ACW_basePos getPos[10+_forEachIndex*3,40]);}forEach _payload;
     player setPosATL ACW_basePos;[]call ACW_fnc_tick;
     ["rescue_UNRELEASED_BLOCKED",[_id]call _isCurrent && {ACW_intel==_intel}]call _assert;
     {
      player setPosATL(_x getPos[1.5,0]);[_x,player,"rescue"]call ACW_fnc_interact;
      doStop _x;_x disableAI"PATH";[]call ACW_fnc_tick;
      if(_forEachIndex==0)then{["rescue_REQUIRES_BOTH",[_id]call _isCurrent]call _assert;};
     }forEach _payload;
    };
    case "supply":{
     private _truck=_targets select 0;_truck enableSimulation false;_truck setPosATL(ACW_basePos getPos[35,190]);
     player setPosATL(_truck getPos[3,90]);[]call ACW_fnc_tick;
     ["supply_UNDRIVEN_BLOCKED",[_id]call _isCurrent]call _assert;
     player moveInDriver _truck;[]call ACW_fnc_tick;
     ["supply_PHYSICAL_DRIVER",driver _truck==player]call _assert;
     moveOut player;_delivered pushBack _truck;
    };
    case "eod";
    case "recon":{
     private _target=_targets select 0;player setPosATL(_target getPos[1.5,0]);
     private _action=[_target,player,_key]spawn ACW_fnc_interact;
     uiSleep 1;player setPosATL(_target getPos[20,0]);
     private _until=diag_tickTime+3;waitUntil{uiSleep 0.1;scriptDone _action || {diag_tickTime>_until}};
     private _untouched=if(_key=="eod")then{count(_operation get"disarmed")==0 && {mineActive _target}}else{!(_operation get"reconDone")};
     [_key+"_INTERRUPTION",scriptDone _action && {_untouched} && {[_id]call _isCurrent}]call _assert;
     {
      player setPosATL(_x getPos[1.5,0]);[_x,player,_key]call ACW_fnc_interact;[]call ACW_fnc_tick;
      if(_key=="eod" && {_forEachIndex<2})then{[format["eod_PARTIAL_%1",_forEachIndex+1],[_id]call _isCurrent && {count(_operation get"disarmed")==_forEachIndex+1}]call _assert;};
     }forEach _targets;
    };
    case "defend":{
     // Observe the real timer, including blocked periods outside the zone and with a hostile inside.
     player setPosATL(_pos getPos[250,0]);private _before=_operation get"progress";uiSleep 3;[]call ACW_fnc_tick;
     ["defend_OUTSIDE_BLOCKED",(_operation get"progress")==_before]call _assert;
     private _g=createGroup[east,true];private _hostile=_g createUnit["O_Soldier_F",_pos,[],0,"NONE"];
     _hostile disableAI"ALL";player setPosATL _pos;uiSleep 3;[]call ACW_fnc_tick;
     ["defend_ENEMY_BLOCKED",(_operation get"progress")==_before]call _assert;
     deleteVehicle _hostile;deleteGroup _g;
     private _began=time;private _until=diag_tickTime+225;
     waitUntil{
      uiSleep 1;
      // Physical enemy elimination represents the defender's combat; the timer is never altered.
      {if(alive _x && {side group _x==east} && {_x distance2D _pos<100})then{_x setDamage 1;};}forEach allUnits;
      []call ACW_fnc_tick;!([_id]call _isCurrent) || {diag_tickTime>_until}
     };
     ["defend_REAL_DURATION",time-_began>=175,[time-_began,_operation get"progress"]]call _assert;
    };
    case "sead";
    case "intercept":{
     [_key+"_LIVE_TARGETS",count _targets==([1,2]select(_key=="sead")) && {{alive _x}count _targets==count _targets}]call _assert;
     if(_key=="sead")then{(_targets select 0)setDamage 1;[]call ACW_fnc_tick;["sead_REQUIRES_BOTH",[_id]call _isCurrent]call _assert;};
     {_x setDamage 1;}forEach _targets;[]call ACW_fnc_tick;
    };
    case "csar";
    case "airlift":{
     if(vehicle player!=player)then{moveOut player;};
     if(_key=="csar")then{{player setPosATL(_x getPos[1.5,0]);[_x,player,"rescue"]call ACW_fnc_interact;}forEach _payload;};
     {_x disableAI"PATH";doStop _x;}forEach _payload;
     private _destination=if(_key=="airlift")then{_pos}else{ACW_basePos};
     {_x setVelocity[0,0,0];_x setPosATL(_destination getPos[10+_forEachIndex*3,45]);}forEach _payload;
     player setPosATL _destination;[]call ACW_fnc_tick;
     [_key+"_FOOT_DELIVERY_BLOCKED",[_id]call _isCurrent]call _assert;
     _heli setPosATL(_destination getPos[350,180]);player moveInDriver _heli;
     {_x moveInCargo _heli;}forEach _payload;[]call ACW_fnc_tick;
     [_key+"_BOARDING_REGISTERED",count(_operation get"boarded")==2 && {count(_operation getOrDefault["airArrived",[]])==0}]call _assert;
     _heli setPosATL[_destination select 0,_destination select 1,100];[]call ACW_fnc_tick;
     [_key+"_HIGH_ALTITUDE_BLOCKED",[_id]call _isCurrent && {count(_operation getOrDefault["airArrived",[]])==0}]call _assert;
     _heli setPosATL[_destination select 0,_destination select 1,0.5];[]call ACW_fnc_tick;
     [_key+"_LANDING_REGISTERED",count(_operation getOrDefault["airArrived",[]])==2 && {[_id]call _isCurrent}]call _assert;
     {moveOut _x;uiSleep 0.1;_x setVelocity[0,0,0];_x setPosATL(_destination getPos[10+_forEachIndex*3,45]);if(_forEachIndex==0)then{[]call ACW_fnc_tick;[_key+"_DISEMBARK_BOTH",[_id]call _isCurrent]call _assert;};}forEach _payload;
     moveOut player;player setPosATL _destination;[]call ACW_fnc_tick;
    };
   };
   private _success=!([_id]call _isCurrent) && {([_id]call BIS_fnc_taskState)=="SUCCEEDED"};
   [_key+"_PHYSICAL_COMPLETE",_success,[_id]call BIS_fnc_taskState]call _assert;
   [_key+"_REWARD",_success && {ACW_intel==_intel+1} && {DCW_SCORE==_money+_reward},[DCW_SCORE,_money,_reward,ACW_intel,_intel]]call _assert;
   []call ACW_fnc_tick;
   [_key+"_NO_DUPLICATE_REWARD",DCW_SCORE==_money+_reward && {ACW_intel==_intel+1}]call _assert;
   if([_id]call _isCurrent)then{[false,"Isolated QA cleanup after a failed condition"]call ACW_fnc_finish;};
  };
 };
}forEach _cases;
if(vehicle player!=player)then{moveOut player;};
{if(!isNull _x)then{deleteVehicle _x;};}forEach([_heli,_plane]+_delivered);
player setPosATL _oldPosition;player setDir _oldDirection;player allowDamage _oldAllowed;player setCaptive _oldCaptive;
// Never steal another crew member's seat during restoration; preserve the recorded position instead.
call _finish;
