/* Native BECTI rearm/refuel for an automatic AI vehicle under the player
   service-menu rules (Events_UI_ServiceMenu / Functions_UI_ServiceMenu):
   rearm from an own ammo depot (CTI_AMMO) or a CTI_SPECIAL_AMMOTRUCK, refuel
   from an own repair depot (CTI_REPAIR) or a CTI_SPECIAL_FUELTRUCK; source and
   vehicle must stay within range and below 5 m for the native service time
   (aircraft rearm x CTI_AIR_REARM_RATIO); the native price is paid up front
   from the group's funds; mobile sources must belong to this side's cti_service
   registry. A dedicated server skips the native client-only mounted-loadout
   branch, so the pylon loadout recorded when the aircraft was first ready is
   remounted before CTI_CO_FNC_RearmVehicle sanitizes it. If the vehicle is
   still empty afterwards it is flagged: it is never charged again and the
   director releases it so the group can buy a replacement. */
params ["_v","_group","_seed"];
if (!isServer || {isRemoteExecuted} || {!local _v} || {_v getVariable ["WA_BECTI_serviceBusy",false]}) exitWith {};
_v setVariable ["WA_BECTI_serviceBusy",true];
private _side=side _group;
private _structures=_side call CTI_CO_FNC_GetSideStructures;
private _class=_v getVariable ["WA_BECTI_originalClass",typeOf _v];
private _price=(missionNamespace getVariable [_class,[]]) param [CTI_UNIT_PRICE,0];
private _valid={alive _v && {local _v} && {local _group} && {_group getVariable ["cti_order_seed",-1]==_seed} && {!([_group] call NeroOP_fnc_campaignPlayerControl)} && {!(_v getVariable ["WA_BECTI_serviceUnrecoverable",false])}};
private _low={((getPos _this) select 2)<5};
// One job; the outcome tells NeroOP_fnc_bectiServiceRun whether paid service may continue.
private _execute={
 params ["_job","_needed","_depotType","_truckType","_depotRange","_listRange","_truckRange","_depotTime","_truckTime","_base","_coef"];
 if (!_needed) exitWith {"SKIPPED"};
 if (!call _valid) exitWith {"INVALID"};
  private _depots=([_depotType,_structures,_v,_depotRange] call CTI_CO_FNC_GetSideStructuresByType) select {alive _x && {_x call _low}};
  // The native search checks only cti_spec and height; a truck must also be in
  // this side's native service registry (cti_service), never the enemy's.
  private _owned=(_side call CTI_CO_FNC_GetSideLogic) getVariable ["cti_service",[]];
  private _trucks=([_v,_truckType,_listRange] call CTI_CO_FNC_GetNearestSpecialVehicles) select {alive _x && {_x!=_v}};
  private _choice=[_depots,_trucks,_owned] call NeroOP_fnc_bectiServiceSource;
  private _source=_choice param [0,objNull];private _mobile=_choice param [1,false];
  if (isNull _source || {!(_v call _low)}) exitWith {
   private _nearest=[_depotType,_structures,_v] call CTI_CO_FNC_GetSideStructuresByType;
   diag_log format ["[WA BECTI SERVICE] NO_SOURCE group=%1 class=%2 job=%3 pos=%4 height=%5 nearestDepot=%6",_group,typeOf _v,_job,getPosATL _v,round ((getPos _v) select 2),if (count _nearest>0) then {round (_v distance (_nearest#0))} else {-1}];
   // This airframe/vehicle has reached its paid service attempt without a
   // valid native source. Release it to the normal factory requisition path;
   // never synthesize ammunition or keep a parked unit retrying forever.
   _group setVariable ["WA_BECTI_serviceRequisitionAt",serverTime+600];
   _v setVariable ["WA_BECTI_serviceUnrecoverable",true];
   "NO_SOURCE"
  };
  private _cost=round (_base+_price*_coef);
  if (([_group,_side] call CTI_CO_FNC_GetFunds)<_cost) exitWith {diag_log format ["[WA BECTI SERVICE] NO_FUNDS group=%1 class=%2 job=%3 cost=%4",_group,typeOf _v,_job,_cost];"NO_FUNDS"};
  [_group,_side,-_cost] call CTI_CO_FNC_ChangeFunds;
  private _range=if (_mobile) then {_truckRange} else {_depotRange};
  private _time=if (_mobile) then {_truckTime} else {_depotTime};
  if (_job=="REARM" && {_v isKindOf "Air"}) then {_time=_time*CTI_AIR_REARM_RATIO;};
  diag_log format ["[WA BECTI SERVICE] START group=%1 class=%2 job=%3 source=%4 cost=%5 time=%6 fuel=%7 ammo=%8",_group,typeOf _v,_job,typeOf _source,_cost,_time,fuel _v,someAmmo _v];
  private _inRange={alive _source && {[_source distance _v,_range,(getPos _source) select 2,(getPos _v) select 2] call NeroOP_fnc_bectiServiceRange}};
  private _end=serverTime+_time;
  waitUntil {sleep 1;serverTime>=_end || {!call _valid} || {!call _inRange}};
  private _outcome="ABORT";
  if (serverTime>=_end && {call _valid} && {call _inRange}) then {
   _outcome="DONE";
   if (_job=="REARM") then {
    {_x params ["_index","_magazine","_turret"];_v setPylonLoadout [_index,_magazine,true,_turret];} forEach (_v getVariable ["WA_BECTI_pylonLoadout",[]]);
    [_v,_side] call CTI_CO_FNC_RearmVehicle;
    if (!someAmmo _v) then {_outcome="INEFFECTIVE";_v setVariable ["WA_BECTI_serviceUnrecoverable",true];diag_log format ["[WA BECTI SERVICE] REARM_INEFFECTIVE group=%1 class=%2 pylons=%3",_group,typeOf _v,count (_v getVariable ["WA_BECTI_pylonLoadout",[]])];};
   } else {_v setFuel 1;};
   diag_log format ["[WA BECTI SERVICE] DONE group=%1 class=%2 job=%3 fuel=%4 ammo=%5 pylons=%6",_group,typeOf _v,_job,fuel _v,someAmmo _v,(getAllPylonsInfo _v) apply {[_x#3,_x#4]}];
  } else {
   // The charge is reserved before the timed service. If the vehicle leaves
   // native range/height or the order becomes invalid, no service was applied;
   // return the exact charge to the same still-existing BECTI group account.
   private _refunded=!isNull _group;
   if (_refunded) then {[_group,_side,_cost] call CTI_CO_FNC_ChangeFunds;};
   diag_log format ["[WA BECTI SERVICE] ABORT group=%1 class=%2 job=%3 alive=%4 range=%5 height=%6 refunded=%7 cost=%8",_group,typeOf _v,_job,alive _v,if (alive _source) then {round (_source distance _v)} else {-1},round ((getPos _v) select 2),_refunded,_cost];
  };
 _outcome
};
private _log=[[
 ["REARM",!someAmmo _v,CTI_AMMO,CTI_SPECIAL_AMMOTRUCK,CTI_SERVICE_AMMO_DEPOT_RANGE,CTI_SERVICE_AMMO_TRUCK_RANGE,CTI_SERVICE_AMMO_TRUCK_RANGE,CTI_SERVICE_AMMO_DEPOT_TIME,CTI_SERVICE_AMMO_TRUCK_TIME,CTI_SERVICE_PRICE_REAMMO,CTI_SERVICE_PRICE_REAMMO_COEF],
 // Native refuel lists fuel trucks within the ammo-truck range and keeps them within the repair-truck range.
 ["REFUEL",fuel _v<.95,CTI_REPAIR,CTI_SPECIAL_FUELTRUCK,CTI_SERVICE_REPAIR_DEPOT_RANGE,CTI_SERVICE_AMMO_TRUCK_RANGE,CTI_SERVICE_REPAIR_TRUCK_RANGE,CTI_SERVICE_REPAIR_DEPOT_TIME,CTI_SERVICE_REPAIR_TRUCK_TIME,CTI_SERVICE_PRICE_REFUEL,CTI_SERVICE_PRICE_REFUEL_COEF]
],_execute] call NeroOP_fnc_bectiServiceRun;
diag_log format ["[WA BECTI SERVICE] RUN group=%1 class=%2 log=%3",_group,typeOf _v,_log];
_v setVariable ["WA_BECTI_serviceBusy",false];
