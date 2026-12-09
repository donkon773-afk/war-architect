if (!isServer || {LF_setupError != ""}) exitWith {};
private _enabled = ["LF_LLM",1] call BIS_fnc_getParamValue;
if (_enabled isEqualTo 0 || {isNil "OO_INIDBI"}) exitWith {LF_llmStatus = "Штаб противника: штатный ИИ"; publicVariable "LF_llmStatus";};
private _out = ["new","WA_Darwin_out"] call OO_INIDBI;
private _in = ["new","WA_Darwin_in"] call OO_INIDBI;
private _pending = ""; private _sentAt = -100; private _seq = 0; private _pendingStage = 0; private _offlineSpoken = false;
while {!LF_ended} do {
 if (missionNamespace getVariable ["LF_resetTransport",false]) then {
  if (_pending != "") then {["deleteKey",["Requests",_pending]] call _out; ["deleteKey",["Replies",_pending]] call _in;};
  LF_session = format ["LF_%1_%2",floor (diag_tickTime*1000),floor random 1000000]; publicVariable "LF_session";
  _pending = ""; _sentAt = time-90; _seq = 0; LF_resetTransport = false;
  diag_log "[LF LLM RESET] New request epoch after saved-game load";
 };
 if (_pending != "") then {
  private _response = ["read",["Replies",_pending,[]]] call _in;
  if (!(_response isEqualTo [])) then {
   ["deleteKey",["Replies",_pending]] call _in;
   ["deleteKey",["Requests",_pending]] call _out;
   if ([_response,LF_session,_pending,LF_stage,_sentAt,time] call LF_fnc_planGate) then {
    _response params ["_version","_session","_id","_epoch","_orders","_radio","_source"];
    if (_source isEqualTo "LLM") then {
     private _accepted = 0;
     {
      if (_x isEqualType [] && {count _x isEqualTo 3}) then {
       if ([_x # 0,_x # 1,_x # 2,"LLM"] call LF_fnc_order) then {_accepted = _accepted+1;};
      };
     } forEach _orders;
     if (_radio != "") then {["dynamic",_radio] call LF_fnc_radio;};
     LF_llmStatus = "Штаб противника: радиосвязь активна";
     diag_log format ["[LF LLM APPLIED] request=%1 stage=%2 orders=%3 radio=%4",_id,_epoch,_accepted,_radio];
    } else {
     LF_llmStatus = "Штаб противника: действует по последним приказам";
     if (!_offlineSpoken) then {_offlineSpoken = true; ["offline"] call LF_fnc_radio;};
    };
    publicVariable "LF_llmStatus";
   } else {diag_log format ["[LF LLM REJECT] stale or malformed response request=%1",_pending];};
   _pending = "";
  };
  if (_pending != "" && {time-_sentAt > 80}) then {
   ["deleteKey",["Requests",_pending]] call _out;
   _pending = "";
   LF_llmStatus = "Штаб противника: действует по последним приказам"; publicVariable "LF_llmStatus";
   diag_log "[LF LLM TIMEOUT] Original group orders retained";
  };
 };
 if (_pending isEqualTo "" && {time-_sentAt >= 90}) then {
  _seq = _seq+1;
  private _groups = [];
  {
   private _g = LF_enemyGroups get _x;
   private _alive = {alive _x} count units _g;
   if (_alive > 0) then {
    private _stageAllowed = switch _x do {case "ambush":{true};case "port1":{LF_stage>=2};case "port2":{LF_stage>=2};case "road":{LF_stage>=3};case "observer":{LF_stage>=4};case "mortar":{LF_stage>=4};default {LF_stage>=5};};
    private _canOrder = _stageAllowed && {!(_g getVariable ["LF_locked",false])};
    _groups pushBack [_x,_alive,getPosATL leader _g,_canOrder];
   };
  } forEach keys LF_enemyGroups;
  private _contacts = [];
  private _friendlies = allUnits select {alive _x && {side group _x isEqualTo west}};
  {
   private _g = LF_enemyGroups get _x;
   private _observer = leader _g;
   if (alive _observer) then {
    {
     if ((_observer knowsAbout _x)>1.5) then {
      private _knowledge = _observer targetKnowledge _x;
      if (count _knowledge > 2 && {time-(_knowledge # 2) < 60}) then {
       private _p = _observer getHideFrom _x;
       if ((_p # 0) != 0 || {(_p # 1) != 0}) then {_contacts pushBack [typeOf vehicle _x,_p,round (time-(_knowledge # 2))];};
      };
     };
     if (count _contacts >= 12) exitWith {};
    } forEach _friendlies;
   };
   if (count _contacts >= 12) exitWith {};
  } forEach keys LF_enemyGroups;
  private _targets = ["CONVOY","PORT","ROAD","OBSERVER","MORTAR","AIRFIELD_WEST","AIRFIELD_EAST","RALLY"] apply {[_x,LF_points get _x]};
  _pending = format ["%1_%2",LF_session,_seq]; _pendingStage = LF_stage;
  private _request = [1,LF_session,_pending,LF_stage,round time,_groups,_contacts,_targets];
  private _ok = ["write",["Requests",_pending,_request]] call _out;
  _sentAt = time;
  if (_ok isEqualTo false) then {_pending = ""; diag_log "[LF LLM ERROR] Outbox write failed";} else {diag_log format ["[LF LLM REQUEST] %1 stage=%2 contacts=%3",_pending,_pendingStage,count _contacts];};
 };
 sleep 2;
};
