/* Share perceived reports; never read live positions of unseen enemies. Preserve the freshest
   `targetKnowledge.lastSeen` when multiple groups report the same object. */
params ["_group"];
private _side=side _group;private _logic=_side call CTI_CO_FNC_GetSideLogic;
private _range=if (_group getVariable ["cti_role",""]=="AirBomber") then {40000} else {16000};
private _cached=_logic getVariable ["WA_BECTI_contacts",[-100,[],0]];
if (serverTime-(_cached#0)<5 && {(_cached param [2,0])>=_range}) exitWith {_cached#1};
private _reports=[];
{
 private _observer=leader _x;
 if (alive _observer) then {
  {
   _x params ["_p","_type","_perceivedSide","_value","_object"];
   if (_perceivedSide in [west,east,resistance] && {_side getFriend _perceivedSide<.6} && {_value>1} && {!isNull _object} && {alive _object}) then {
    private _knowledge=_observer targetKnowledge _object;private _seenAt=_knowledge param [2,-1000];
    private _existing=_reports findIf {(_x#0) isEqualTo _object};
    if (_existing<0) then {_reports pushBack [_object,+_p,_type,_seenAt];} else {
     if (_seenAt>((_reports#_existing)#3)) then {_reports set [_existing,[_object,+_p,_type,_seenAt]];};
    };
   };
  } forEach (_observer nearTargets _range);
 };
} forEach (_side call CTI_CO_FNC_GetSideGroups);
_logic setVariable ["WA_BECTI_contacts",[serverTime,_reports,_range]];
_reports
