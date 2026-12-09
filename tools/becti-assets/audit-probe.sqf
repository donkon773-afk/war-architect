/* Private acceptance instrumentation. Never included by the production builder. */
private _deadline=diag_tickTime+240;
waitUntil {sleep 1; (missionNamespace getVariable ["CTI_Init_Server",false]) || {diag_tickTime>_deadline}};
diag_log format ["[WA AUDIT] INIT ready=%1 world=%2 version=%3",missionNamespace getVariable ["CTI_Init_Server",false],worldName,productVersion];
sleep 15;
{
 private _side=_x;
 private _logic=_side call CTI_CO_FNC_GetSideLogic;
 private _upgrades=+(_side call CTI_CO_FNC_GetSideUpgrades);
 diag_log format ["[WA AUDIT] GARRISON side=%1 upgrades=%2 size=%3",_side,_upgrades,CTI_AI_TEAMS_GROUPSIZE];
 private _town=CTI_Towns#0;
 private _composed=[_town,_side] call CTI_SE_FNC_SpawnTownOccupation;
 diag_log format ["[WA AUDIT] COMPOSE side=%1 teams=%2 sizes=%3",_side,_composed#0,(_composed#0) apply {count _x}];
 {deleteGroup _x;} forEach (_composed#1);
} forEach [west,east];
for "_cycle" from 0 to 90 do {
 {
  private _side=_x;private _logic=_side call CTI_CO_FNC_GetSideLogic;
  private _commander=_logic getVariable ["cti_ai_commander_group",grpNull];
  diag_log format ["[WA AUDIT] BASE t=%1 side=%2 funds=%3 structures=%4 wip=%5 upgrades=%6 commander=%7 pos=%8 order=%9",time,_side,_side call CTI_CO_FNC_GetFundsCommander,(_side call CTI_CO_FNC_GetSideStructures) apply {[typeOf _x,_x getVariable ["cti_structure_type",""]]},(_logic getVariable ["cti_structures_wip",[]]) apply {[typeOf _x,_x getVariable ["cti_completion",-1]]},_side call CTI_CO_FNC_GetSideUpgrades,str _commander,getPosATL leader _commander,currentCommand leader _commander];
  if (_cycle%6==0) then {diag_log format ["[WA AUDIT] WORKERS side=%1 data=%2",_side,(_logic getVariable ["cti_workers",[]]) apply {private _worker=_x;[alive _x,getPosATL _x,currentCommand _x,simulationEnabled _x,_x checkAIFeature "PATH",_x getVariable ["ACE_isUnconscious",false],(_logic getVariable ["cti_structures_wip",[]]) apply {[_x getVariable ["cti_structure_type",""],_worker distance _x]}]}];};
 } forEach [west,east];
 if (_cycle%6==0) then {diag_log format ["[WA AUDIT] LOAD t=%1 fps=%2 units=%3 scripts=%4 groups=%5",time,diag_fps,count allUnits,count diag_activeSQFScripts,allGroups apply {[str _x,side _x,count units _x,_x getVariable ["cti_role",""],_x getVariable ["WA_BECTI_phase",""]]}];};
 sleep 10;
};
diag_log "[WA AUDIT] COMPLETE";
