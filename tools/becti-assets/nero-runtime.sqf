/* NeroAI BECTI: optional LLM adviser for a side commanded by AI. It only biases
   the native strategic choices (town priority/avoidance, squad role mix) read
   by NeroOP_fnc_bectiNeroObjective/Role, and it may nominate perceived contacts
   for artillery, air or missile support; the owners of those weapons still apply
   their own gates. It never moves, fires, buys or touches VCOM: squads stay with
   the War Architect director and VCOM. Nothing changes without
   bridge/becti-server.js: requests then time out, every directive has its own
   expiry, and a human commander clears them.
   Requests are event-driven: a routine request every WA_NERO_interval seconds (default 120)
   and an early one when a town changes hands, a side loses many units or a new tank,
   static weapon or aircraft contact appears, never closer than WA_NERO_minGap seconds (default 30). */
if (!isServer || {isRemoteExecuted}) exitWith {};
// Opt-in per scenario (DevMode «NeroAI BECTI»); the biases are read only on the coordinated-AI path.
if (getNumber(missionConfigFile >> "CfgNeroOperation" >> "DevMode" >> "neroAIBecti")!=1) exitWith {diag_log "[WA NERO BECTI] DISABLED reason=DEVMODE_OFF";};
if (getNumber(missionConfigFile >> "CfgNeroOperation" >> "DevMode" >> "coordinatedAI")!=1) exitWith {diag_log "[WA NERO BECTI] DISABLED reason=COORDINATED_AI_OFF";};
waitUntil {sleep 1;missionNamespace getVariable ["CTI_Init_Server",false]};
private _deadline=diag_tickTime+60;
waitUntil {sleep 1;!isNil "OO_INIDBI" || {diag_tickTime>_deadline}};
if (isNil "OO_INIDBI") exitWith {diag_log "[WA NERO BECTI] DISABLED reason=INIDBI2_MISSING";};
private _out=["new","NeroBECTI_out"] call OO_INIDBI;private _in=["new","NeroBECTI_in"] call OO_INIDBI;
private _stale=["getKeys","NeroBECTI_in"] call _in;
if (_stale isEqualType []) then {{["deleteKey",["NeroBECTI_in",_x]] call _in;} forEach _stale;};
private _bytes={private _n=0;{_n=_n+(if (_x<128) then {1} else {if (_x<2048) then {2} else {3}});} forEach toArray _this;_n};
WA_NERO_pending=createHashMap;
// Own losses by side index, kind and time: the adviser's loss-reaction input. Only the last 30 minutes are kept.
WA_NERO_losses=[];
addMissionEventHandler ["EntityKilled",{
 params ["_killed"];
 private _kind=if (_killed isKindOf "StaticWeapon") then {"Static"} else {if (_killed isKindOf "Tank") then {"Tank"} else {if (_killed isKindOf "Car") then {"Car"} else {if (_killed isKindOf "Air") then {"Air"} else {if (_killed isKindOf "Man") then {"Man"} else {""}}}}};
 if (_kind=="") exitWith {};
 // A dead unit may already have left its group; the class side is the fallback.
 private _side=if (_killed isKindOf "Man" && {!isNull group _killed}) then {side group _killed} else {[east,west,resistance,civilian] param [getNumber(configFile >> "CfgVehicles" >> typeOf _killed >> "side"),sideUnknown]};
 private _index=[west,east] find _side;
 if (_index<0) exitWith {};
 WA_NERO_losses pushBack [serverTime,_index,_kind];
 WA_NERO_losses=WA_NERO_losses select {serverTime-(_x#0)<1800};
}];
// Events waiting to be reported, per side key: [reason,...]. Reasons are deduplicated and capped at 8.
private _push={
 params ["_key","_reason"];
 private _list=missionNamespace getVariable ["WA_NERO_events_"+_key,[]];
 if (count _list<8) then {_list pushBackUnique _reason;missionNamespace setVariable ["WA_NERO_events_"+_key,_list];};
};
private _detect={
 // Towns that changed hands since the previous pass.
 private _signature=CTI_Towns apply {_x getVariable ["cti_town_sideID",-1]};
 private _previous=missionNamespace getVariable ["WA_NERO_townSig",[]];
 if (count _previous==count _signature) then {
  {
   private _was=_previous#_forEachIndex;
   if (_was!=_x) then {
    private _town=CTI_Towns#_forEachIndex;private _name=_town getVariable ["cti_town_name",vehicleVarName _town];private _now=_x;
    {
     private _id=_x call CTI_CO_FNC_GetSideID;
     if (_now==_id) then {[str _x,"TOWN_CAPTURED:"+_name] call _push;};
     if (_was==_id) then {[str _x,"TOWN_LOST:"+_name] call _push;};
    } forEach [west,east];
   };
  } forEach _signature;
 };
 missionNamespace setVariable ["WA_NERO_townSig",_signature];
 {
  private _side=_x;private _key=str _side;private _index=_forEachIndex;
  // Losses since this side was last asked.
  private _since=missionNamespace getVariable ["WA_NERO_last_"+_key,0];
  private _recent=WA_NERO_losses select {(_x#1)==_index && {(_x#0)>=_since}};
  private _men={(_x#2)=="Man"} count _recent;
  if (_men>=(missionNamespace getVariable ["WA_NERO_lossMen",6]) || {(count _recent-_men)>=(missionNamespace getVariable ["WA_NERO_lossVehicles",2])}) then {[_key,"HEAVY_LOSSES"] call _push;};
  // First sighting of a tank, static weapon or aircraft.
  private _teams=(_side call CTI_CO_FNC_GetSideGroups) select {!isNull _x && {count units _x>0}};
  if (count _teams>0) then {
   private _seen=missionNamespace getVariable ["WA_NERO_seen_"+_key,[]];
   {
    private _object=_x#0;private _kind=if (_object isKindOf "Tank") then {"Tank"} else {if (_object isKindOf "StaticWeapon") then {"Static"} else {if (_object isKindOf "Air") then {"Air"} else {""}}};
    if (_kind!="") then {
     private _netId=netId _object;
     if !(_netId in _seen) then {_seen pushBack _netId;[_key,"NEW_THREAT:"+_kind] call _push;};
    };
   } forEach ([_teams#0] call NeroOP_fnc_bectiAIContacts);
   if (count _seen>60) then {_seen=_seen select [count _seen-60,60];};
   missionNamespace setVariable ["WA_NERO_seen_"+_key,_seen];
  };
 } forEach [west,east];
};
diag_log "[WA NERO BECTI] READY transport=NeroBECTI_out/NeroBECTI_in protocol=2 events=on";
private _tick=0;
while {!(missionNamespace getVariable ["CTI_GameOver",false])} do {
 private _keys=["getKeys","NeroBECTI_in"] call _in;
 if (_keys isEqualType []) then {
  {
   private _entry=["read",["NeroBECTI_in",_x]] call _in;["deleteKey",["NeroBECTI_in",_x]] call _in;
   if (_entry isEqualType [] && {count _entry>=2} && {(_entry#0) isEqualTo "directives"} && {(_entry#1) isEqualType []}) then {
    private _payload=_entry#1;private _key=_payload param [2,""];private _pending=WA_NERO_pending getOrDefault [_key,[]];
    // Only the answer to the request still in flight for that side is applied.
    if (count _pending>0 && {(_pending#0) isEqualTo (_payload param [1,""])}) then {WA_NERO_pending deleteAt _key;[_payload] call NeroOP_fnc_bectiNeroApply;} else {diag_log format ["[WA NERO BECTI] DROPPED_UNEXPECTED id=%1 side=%2",_payload param [1,""],_key];};
   } else {diag_log format ["[WA NERO BECTI] DROPPED_MALFORMED key=%1",_x];};
  } forEach _keys;
 };
 if (_tick mod 2==0) then {call _detect;};
 _tick=_tick+1;
 {
  private _side=_x;private _key=str _side;private _pending=WA_NERO_pending getOrDefault [_key,[]];
  if (count _pending>0 && {serverTime-(_pending#1)>120}) then {
   diag_log format ["[WA NERO BECTI] TIMEOUT side=%1 id=%2",_key,_pending#0];
   ["deleteKey",["NeroBECTI_out",_pending#0]] call _out;WA_NERO_pending deleteAt _key;_pending=[];
  };
  private _commander=_side call CTI_CO_FNC_GetSideCommander;
  private _human=!isNull _commander && {isPlayer leader _commander};
  if (_human && {count _pending>0}) then {[_key,_pending,_out] call NeroOP_fnc_bectiNeroCancelPending;_pending=[];};
  if (_human && {!isNil {missionNamespace getVariable ("WA_NERO_"+_key)}}) then {missionNamespace setVariable ["WA_NERO_"+_key,nil];diag_log format ["[WA NERO BECTI] CLEARED side=%1 reason=HUMAN_COMMANDER",_key];};
  if (_human) then {missionNamespace setVariable ["WA_NERO_events_"+_key,[]];};
  private _decision=[serverTime,missionNamespace getVariable ["WA_NERO_last_"+_key,-1000],missionNamespace getVariable ["WA_NERO_interval",120],missionNamespace getVariable ["WA_NERO_minGap",30],missionNamespace getVariable ["WA_NERO_events_"+_key,[]],count _pending>0] call NeroOP_fnc_bectiNeroTrigger;
  if (!_human && {_decision#0}) then {
   // Counted from now on, whether the request is sent or skipped, so the gap also bounds a failing snapshot.
   missionNamespace setVariable ["WA_NERO_last_"+_key,serverTime];
   missionNamespace setVariable ["WA_NERO_events_"+_key,[]];
   private _trigger=_decision#1;
   private _id=format ["%1_%2_%3",_key,round serverTime,floor random 100000];
   // Shrink towns, then contacts, until the request fits the 8 KB INIDBI2 value.
   private _snapshot=[];private _size=99999;
   {
    _x params ["_towns","_contacts"];
    if (_size>7900) then {_snapshot=[_side,_towns,_contacts,_trigger] call NeroOP_fnc_bectiNeroSnapshot;_size=(str ["request",[2,_id,_key,_snapshot]]) call _bytes;};
   } forEach [[24,10],[16,8],[12,6],[8,4]];
   if (_size>7900) then {diag_log format ["[WA NERO BECTI] SKIPPED side=%1 reason=SNAPSHOT_TOO_LARGE bytes=%2",_key,_size];} else {
    ["write",["NeroBECTI_out",_id,["request",[2,_id,_key,_snapshot]]]] call _out;WA_NERO_pending set [_key,[_id,serverTime]];
    diag_log format ["[WA NERO BECTI] REQUEST side=%1 id=%2 trigger=%3 bytes=%4",_key,_id,_trigger,_size];
   };
  };
 } forEach [west,east];
 sleep 5;
};
