/* Town choice with the NeroAI BECTI bias. Same contract as
   NeroOP_fnc_bectiAIObjective, which stays the owner of every rule: an
   unexpired PRIORITY_TOWN is returned only if that function's own filters
   would accept it, and with no directive the call is passed through. */
params ["_group","_side"];
private _state=missionNamespace getVariable ["WA_NERO_"+str _side,[]];
if (count _state<5 || {[_group] call NeroOP_fnc_campaignPlayerControl}) exitWith {_this call NeroOP_fnc_bectiAIObjective};
private _id=_side call CTI_CO_FNC_GetSideID;private _logic=_side call CTI_CO_FNC_GetSideLogic;
private _reachable=if (missionNamespace getVariable ["CTI_SM_STRATEGIC",0]==1) then {(_logic getVariable ["CTI_ACTIVE",[]])+(_logic getVariable ["CTI_AVAILLABLE",[]])} else {+CTI_Towns};
private _own=_group getVariable ["WA_BECTI_avoidTown",[objNull,0]];
private _avoid=((_state#2) select {serverTime<(_x#1)}) apply {_x#0};
if (serverTime<(_own#1)) then {_avoid pushBack (_own#0);};
private _teams=_side call CTI_CO_FNC_GetSideGroups;
private _rank=[];
{
 _x params ["_town","_weight","_until"];
 if (serverTime<_until && {!isNull _town} && {_town in _reachable} && {_town getVariable ["cti_town_sideID",-1]!=_id} && {!surfaceIsWater getPosATL _town} && {!(_town in _avoid)}) then {
  private _assigned={_x!=_group && {_x getVariable ["cti_order_pos",objNull] isEqualTo _town}} count _teams;
  // Same three-squad saturation as the native ranking: a priority never drains every squad into one town.
  if (_assigned<3) then {_rank pushBack [(leader _group distance2D _town)-4000*_weight,_forEachIndex];};
 };
} forEach (_state#1);
if (count _rank>0) exitWith {_rank sort true;((_state#1)#((_rank#0)#1))#0};
private _choice=_this call NeroOP_fnc_bectiAIObjective;
// Native fallback picked a town the adviser asked to avoid: retry once with that town held off
// for this group, unless the director already holds its own avoid for this group.
if (!isNull _choice && {_choice in _avoid} && {serverTime>=(_own#1)}) then {
 _group setVariable ["WA_BECTI_avoidTown",[_choice,serverTime+120]];
 private _other=_this call NeroOP_fnc_bectiAIObjective;
 if (!isNull _other) then {_choice=_other;};
};
_choice
