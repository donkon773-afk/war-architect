/* Validates a bridge reply again on the server and merges it into the side's
   expiring biases. Unknown towns/roles/contacts, own towns and out-of-range numbers
   are dropped; the bridge is never trusted to have done it.
   Merge, not replace: directives the reply does not mention stay until they
   expire, so an empty reply means "no change". A directive for the same town,
   role or contact replaces the old one (re-send it with ttl 60 to withdraw it
   early); a new priority/avoid for a town cancels the opposite one for that town.
   Stored per side as [receivedAt,[[town,weight,until]],[[town,until]],[[role,share,until]],
   summary,[[kind,netId,until]]] where kind is ARTILLERY, AIR or MISSILE: a nomination
   only raises a contact in the owner's ordering (see nero-nominated.sqf). */
params ["_payload"];
_payload params [["_ok",false],["_id",""],["_key",""],["_summary",""],["_directives",[]]];
private _side=[west,east] param [["WEST","EAST"] find _key,sideUnknown];
if (!(_ok isEqualTo true) || {_side==sideUnknown} || {!(_directives isEqualType [])}) exitWith {diag_log format ["[WA NERO BECTI] REJECTED id=%1 side=%2",_id,_key];false};
private _commander=_side call CTI_CO_FNC_GetSideCommander;
if (!isNull _commander && {isPlayer leader _commander}) exitWith {diag_log format ["[WA NERO BECTI] REJECTED id=%1 side=%2 reason=HUMAN_COMMANDER",_id,_key];false};
if (!(_summary isEqualType "")) then {_summary="";};
private _sideId=_side call CTI_CO_FNC_GetSideID;private _roles=missionNamespace getVariable [format ["CTI_SQUADS_%1",_side],[]];
// What is still alive from earlier replies.
private _old=missionNamespace getVariable ["WA_NERO_"+_key,[]];
private _priorities=[];private _avoid=[];private _mix=[];private _support=[];private _previousSummary="";
if (count _old>=6) then {
 _priorities=(_old#1) select {serverTime<(_x#2)};_avoid=(_old#2) select {serverTime<(_x#1)};
 _mix=(_old#3) select {serverTime<(_x#2)};_support=(_old#5) select {serverTime<(_x#2)};_previousSummary=_old#4;
};
private _kinds=[["FIRE_SUPPORT","ARTILLERY"],["AIR_SUPPORT","AIR"],["MISSILE_STRIKE","MISSILE"]];
// Index of the entry that expires first, to make room when a list is full.
private _earliest={params ["_list","_untilIndex"];private _e=0;{if ((_x#_untilIndex)<((_list#_e)#_untilIndex)) then {_e=_forEachIndex;};} forEach _list;_e};
{
 if (_x isEqualType [] && {count _x>=6}) then {
  _x params [["_type",""],["_name",""],["_weight",0],["_role",""],["_share",0],["_ttl",0]];
  // A malformed row is skipped; exitWith here would end the whole forEach.
  if (!(_name isEqualType "") || {!(_role isEqualType "")} || {!(_weight isEqualType 0)} || {!(_share isEqualType 0)} || {!(_ttl isEqualType 0)}) then {_type="";};
  private _town=objNull;
  if (_type in ["PRIORITY_TOWN","AVOID_TOWN"] && {_name!=""}) then {private _candidate=missionNamespace getVariable [_name,objNull];if (_candidate in CTI_Towns) then {_town=_candidate;};};
  private _until=serverTime+((_ttl max 60) min 900);
  switch (_type) do {
   case "PRIORITY_TOWN": {
    if (!isNull _town && {_town getVariable ["cti_town_sideID",-1]!=_sideId} && {_weight>=1} && {_weight<=3}) then {
     _avoid=_avoid select {!((_x#0) isEqualTo _town)};
     private _row=[_town,round _weight,_until];private _i=_priorities findIf {(_x#0) isEqualTo _town};
     if (_i>=0) then {_priorities set [_i,_row];} else {if (count _priorities>=3) then {_priorities set [[_priorities,2] call _earliest,_row];} else {_priorities pushBack _row;};};
    };
   };
   case "AVOID_TOWN": {
    if (!isNull _town) then {
     _priorities=_priorities select {!((_x#0) isEqualTo _town)};
     private _row=[_town,_until];private _i=_avoid findIf {(_x#0) isEqualTo _town};
     if (_i>=0) then {_avoid set [_i,_row];} else {if (count _avoid>=3) then {_avoid set [[_avoid,1] call _earliest,_row];} else {_avoid pushBack _row;};};
    };
   };
   case "ROLE_MIX": {
    if (_role in _roles && {_share>0} && {_share<=100}) then {
     private _row=[_role,_share,_until];private _i=_mix findIf {(_x#0)==_role};
     if (_i>=0) then {_mix set [_i,_row];} else {_mix pushBack _row;};
    };
   };
   case "FIRE_SUPPORT";
   case "AIR_SUPPORT";
   case "MISSILE_STRIKE": {
    // Support nominations are short-lived (intel ages out quickly) and name a contact by netId.
    private _kind=((_kinds select {(_x#0)==_type})#0)#1;
    private _object=objectFromNetId _name;
    if (_name!="" && {!isNull _object} && {alive _object}) then {
     private _row=[_kind,_name,serverTime+((_ttl max 60) min 300)];
     private _i=_support findIf {(_x#0)==_kind && {(_x#1)==_name}};
     if (_i>=0) then {_support set [_i,_row];} else {
      private _same=_support select {(_x#0)==_kind};
      if (count _same>=2) then {_support=_support-[_same#([_same,2] call _earliest)];};
      _support pushBack _row;
     };
    };
   };
  };
 };
} forEach (_directives select [0,8]);
private _total=0;{_total=_total+(_x#1);} forEach _mix;
if (_total>100) then {{_x set [1,(_x#1)*100/_total];} forEach _mix;};
if (_summary=="") then {_summary=_previousSummary;};
missionNamespace setVariable ["WA_NERO_"+_key,[serverTime,_priorities,_avoid,_mix,_summary select [0,200],_support]];
diag_log format ["[WA NERO BECTI] APPLIED id=%1 side=%2 priority=%3 avoid=%4 mix=%5 support=%6 summary=%7",_id,_key,_priorities apply {[vehicleVarName (_x#0),_x#1]},_avoid apply {vehicleVarName (_x#0)},_mix apply {[_x#0,round (_x#1)]},_support apply {[_x#0,_x#1]},_summary select [0,200]];
true
