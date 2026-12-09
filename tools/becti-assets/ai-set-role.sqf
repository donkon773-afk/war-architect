params ["_category","_group","_side","_teams"];
if (!isServer || {isRemoteExecuted}) exitWith {};
if ([_group] call NeroOP_fnc_campaignPlayerControl) exitWith {};
if (_group getVariable ["WA_BECTI_fixedRole",false]) exitWith {};
// A ready squad executing an automatic task must not become an empty vehicle
// squad during commander balancing. Initial registration has no director seed.
if (_group getVariable ["WA_BECTI_directorSeed",-1]>=0 && {
    (_group getVariable ["WA_BECTI_phase",""]) in ["ASSEMBLE","ADVANCE","ASSAULT","WAIT_SUPPORT"] ||
    {([_group] call NeroOP_fnc_bectiAIState)#0}
}) exitWith {};
private _held=_group getVariable ["WA_BECTI_vehicle",objNull];
if (!isNull _held && {alive _held}) exitWith {};
private _structures=_side call CTI_CO_FNC_GetSideStructures;
if (_structures findIf {(_x getVariable ["cti_queue_processing",[]]) findIf {count _x>4 && {(_x#4) isEqualTo _group}}>=0}>=0) exitWith {};
private _rank=[];
{
 private _name=_x#0;private _template=missionNamespace getVariable [format ["CTI_SQUAD_%1_%2",_side,_name],[]];
 if (count _template>3) then {
  private _pool=_template#2;
  private _usable=_pool findIf {private _class=_x#0;private _c=configFile >> "CfgVehicles" >> _class;isClass _c && {_class isKindOf "Man" || {getNumber(_c >> "maxSpeed")>10 && {getNumber(_c >> "hasDriver")==1 || {_class isKindOf "Air"}}}}}>=0;
  if (_usable) then {_rank pushBack [{_x getVariable ["cti_role",""]==_name} count _teams,_forEachIndex];};
 };
} forEach _category;
_rank sort true;
private _role=if (count _rank>0) then {(_category#((_rank#0)#1))#0} else {"Infantry"};
_group setVariable ["cti_role",_role,true];
if (_role!=(_group getVariable ["WA_BECTI_lastRole",""])) then {_group setVariable ["WA_BECTI_lastRole",_role];diag_log format ["[WA BECTI ROLE] side=%1 group=%2 role=%3",_side,_group,_role];};
