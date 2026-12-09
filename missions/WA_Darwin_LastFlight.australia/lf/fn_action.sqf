params ["_kind","_target","_actor"];
if (!isServer || {isNull _actor} || {!alive _actor} || {!(side group _actor isEqualTo west)}) exitWith {};
if (isRemoteExecuted && {remoteExecutedOwner != owner _actor}) exitWith {};
if (!(_kind in ["RESCUE","INTEL","ROUTE_SHORT","ROUTE_LONG","MORTAR","REPAIR"])) exitWith {};
if (isNull _target || {_actor distance _target > 7}) exitWith {};
switch _kind do {
 case "RESCUE": {
  if (!(_target in LF_wounded) || {!alive _target} || {_target getVariable ["LF_rescued",false]}) exitWith {};
  _target setVariable ["LF_rescued",true,true];
  _target setDamage 0.15;
  _target setUnitPos "AUTO";
  _target enableAI "PATH";
  if (alive LF_medical && {_target distance LF_medical < 25} && {LF_medical emptyPositions "cargo" > 0}) then {
   _target assignAsCargo LF_medical; _target moveInCargo LF_medical;
  } else {[_target] joinSilent group _actor;};
  if (_target isEqualTo LF_sergeant) then {LF_sergeantRescued = true; ["sergeant"] call LF_fnc_radio;};
 };
 case "INTEL": {
  if (_target isEqualTo LF_intel && {LF_stage isEqualTo 2} && {!LF_intelRead}) then {
   LF_intelRead = true; publicVariable "LF_intelRead"; ["intel"] call LF_fnc_radio;
  };
 };
 case "ROUTE_SHORT";
 case "ROUTE_LONG": {
  if (!(_target isEqualTo LF_medical) || {LF_stage != 3} || {!alive LF_medical}) exitWith {};
  LF_route = _kind; publicVariable "LF_route";
  if (!alive driver LF_medical) then {
   private _medics = units LF_medGroup select {alive _x && {!(_x in LF_wounded)}};
   if (count _medics > 0) then {(_medics # 0) moveInDriver LF_medical;};
  };
  if (!alive driver LF_medical) exitWith {diag_log "[LF MEDICAL] No driver: transport survivors with the player squad";};
  while {count waypoints LF_medGroup > 0} do {deleteWaypoint ((waypoints LF_medGroup) # 0);};
  (driver LF_medical) enableAI "PATH";
  LF_medical limitSpeed 28;
  private _route = if (_kind isEqualTo "ROUTE_SHORT") then {[LF_points get "ROAD",LF_loadingPos]} else {[LF_points get "DETOUR",(LF_points get "AIRFIELD_EAST"),LF_loadingPos]};
  {
   private _wp = LF_medGroup addWaypoint [_x,0]; _wp setWaypointType "MOVE"; _wp setWaypointCompletionRadius 35; _wp setWaypointSpeed "NORMAL";
  } forEach _route;
  [if (_kind isEqualTo "ROUTE_SHORT") then {"routefast"} else {"routesafe"}] call LF_fnc_radio;
 };
 case "MORTAR": {
  if (_target isEqualTo LF_mortar && {LF_stage >= 4}) then {LF_mortar setDamage 1;};
 };
 case "REPAIR": {
  if (!(_target getVariable ["LF_service",false]) || {!alive _target}) exitWith {};
  private _last = _target getVariable ["LF_repairedAt",-300];
  if (time - _last < 90) exitWith {};
  _target setDamage 0; _target setFuel 1;
  _target setVariable ["LF_repairedAt",time];
 };
};
