/* Builder safety net and telemetry for BECTI.
   Every 15 s per side: a worker that has stood still for 45+ s away from the site the native
   worker FSM is supposed to build (see build-assist-policy.sqf) is placed on a safe spot next to
   that site, and the FSM then builds as usual. It never touches a worker that is moving or already
   within build range, never builds anything itself and never spends funds. Every assist is logged.
   Every 30 s one telemetry line per side shows the sites, their completion and what each worker is
   doing, so a stalled base can be diagnosed from the RPT without debug-console dumps. */
if (!isServer || {isRemoteExecuted}) exitWith {};
waitUntil {sleep 1;missionNamespace getVariable ["CTI_Init_Server",false]};
// BECTI hires its workers and places the first sites only after the first minutes.
sleep 60;
private _assists=[0,0];
private _telemetryAt=0;
diag_log "[WA BECTI BUILD] READY assist=45s stillness, telemetry=30s";
while {!(missionNamespace getVariable ["CTI_GameOver",false])} do {
 {
  private _side=_x;private _index=_forEachIndex;private _logic=_side call CTI_CO_FNC_GetSideLogic;
  private _sites=((_logic getVariable ["cti_structures_wip",[]])-[objNull]) select {alive _x && {(_x getVariable ["cti_completion",1000])<100}};
  private _workers=((_logic getVariable ["cti_workers",[]])-[objNull]) select {alive _x && {local _x}};
  {
   private _worker=_x;
   private _last=_worker getVariable ["WA_BECTI_wLast",[getPosATL _worker,serverTime]];
   private _moved=(getPosATL _worker) distance2D (_last#0);
   if (_moved>5) then {_last=[getPosATL _worker,serverTime];_worker setVariable ["WA_BECTI_wLast",_last];_moved=0;};
   // Match the FSM's first eligible site. It filters against the worker's
   // initial center, so an earlier out-of-range site is not a valid target.
   private _workerCenter=_worker getVariable ["WA_BECTI_workerCenter",getPosATL _worker];
   private _siteIndex=[_workerCenter,_sites apply {getPosATL _x},CTI_BASE_WORKERS_RANGE] call NeroOP_fnc_bectiBuildAssistTarget;
   private _site=if (_siteIndex>=0) then {_sites#_siteIndex} else {objNull};
   private _distance=if (isNull _site) then {-1} else {_worker distance _site};
   private _decision=[serverTime,_last#1,_moved,speed _worker,_distance,missionNamespace getVariable ["CTI_BASE_WORKERS_BUILD_RANGE",20],_worker getVariable ["WA_BECTI_wAssistAt",-1000]] call NeroOP_fnc_bectiBuildAssistPolicy;
   if (_decision=="ASSIST") then {
    private _spot=(getPosATL _site) getPos [9,random 360];
    _spot=[_spot,0,10,2,0,.35,0,[],[_spot,_spot]] call BIS_fnc_findSafePos;
    if (count _spot>=2 && {!surfaceIsWater _spot}) then {
     private _from=getPosATL _worker;
     _worker setPosATL [_spot#0,_spot#1,0];
     _worker setVariable ["WA_BECTI_wAssistAt",serverTime];
     _worker setVariable ["WA_BECTI_wLast",[getPosATL _worker,serverTime]];
     _assists set [_index,(_assists#_index)+1];
     diag_log format ["[WA BECTI BUILD] ASSIST side=%1 worker=%2 from=%3 to=%4 site=%5 siteDistance=%6 stillFor=%7",_side,_worker,_from,getPosATL _worker,_site getVariable ["cti_structure_type","?"],round _distance,round (serverTime-(_last#1))];
    };
   };
  } forEach _workers;
 } forEach [west,east];
 if (serverTime>=_telemetryAt) then {
  _telemetryAt=serverTime+30;
  {
   private _logic=_x call CTI_CO_FNC_GetSideLogic;
   private _sites=((_logic getVariable ["cti_structures_wip",[]])-[objNull]) select {alive _x};
   private _workers=((_logic getVariable ["cti_workers",[]])-[objNull]) select {alive _x};
   diag_log format ["[WA BECTI BUILD] side=%1 structures=%2 sites=%3 workers=%4 assists=%5",_x,count (_x call CTI_CO_FNC_GetSideStructures),_sites apply {[_x getVariable ["cti_structure_type","?"],round (_x getVariable ["cti_completion",-1])]},_workers apply {[mapGridPosition _x,round speed _x,currentCommand _x,animationState _x]},_assists#_forEachIndex];
  } forEach [west,east];
 };
 sleep 15;
};
