/* DCW camp composition, respawn point and rest actions, reached from the HQ. */
params [["_mode","DEPLOY",[""]]];
if(!hasInterface || {!isServer} || {!alive player} || {vehicle player!=player})exitWith{hint "Для лагеря выйдите из техники.";false};
if(missionNamespace getVariable["ACW_campBusy",false])exitWith{false};
private _unit=player;
private _objects=(missionNamespace getVariable["CAMP_OBJS",[]])select{!isNull _x};
if(_mode=="PACK" && {count _objects==0 || {_unit distance2D (_objects select 0)>100}})exitWith{hint "Подойдите к своему лагерю (100 м).";false};
if(_mode=="DEPLOY")then{
 private _enemy=_unit findNearestEnemy _unit;
 if(!isNull _enemy && {_enemy distance2D _unit<150})exitWith{_mode="BLOCKED";hint "Сначала отойдите от противника на 150 м.";};
 if(surfaceIsWater getPosATL _unit)exitWith{_mode="BLOCKED";hint "Выберите сухую площадку для лагеря.";};
};
if(_mode=="BLOCKED" || {!(_mode in["DEPLOY","PACK"])})exitWith{false};
ACW_campBusy=true;
private _respawn=missionNamespace getVariable["CAMP_RESPAWN_POSITION_ID",[]];
if(count _respawn>0)then{_respawn call BIS_fnc_removeRespawnPosition;};
{deleteVehicle _x;}forEach _objects;
CAMP_OBJS=[];CAMP_RESPAWN_POSITION=[];CAMP_RESPAWN_POSITION_ID=[];
if(_mode=="DEPLOY")then{
 _unit playActionNow "medic";
 private _pos=getPosATL _unit;
 CAMP_OBJS=[_pos,getDir _unit,compo_camp]call BIS_fnc_objectsMapper;
 if(count CAMP_OBJS>0)then{
  CAMP_RESPAWN_POSITION=+_pos;
  CAMP_RESPAWN_POSITION_ID=[SIDE_FRIENDLY,_pos,"Лагерь"]call BIS_fnc_addRespawnPosition;
  CAMP_MARKER setMarkerPos _pos;CAMP_MARKER setMarkerSize[70,70];CAMP_MARKER setMarkerShape "ELLIPSE";CAMP_MARKER setMarkerColor "ColorGreen";CAMP_MARKER setMarkerAlpha 0.2;
  {_x allowDamage false;}forEach CAMP_OBJS;
  if(count CAMP_OBJS>18)then{(CAMP_OBJS select 18)call DCW_fnc_actionRest;};
  hint "Лагерь развёрнут. Точка возрождения доступна; отдых — у костра. Свернуть лагерь можно через штаб.";
 }else{hint "На этой площадке не удалось разместить лагерь. Попробуйте другую точку.";};
}else{CAMP_MARKER setMarkerAlpha 0;hint "Лагерь свёрнут, его точка возрождения удалена.";};
{publicVariable _x;}forEach["CAMP_OBJS","CAMP_RESPAWN_POSITION","CAMP_RESPAWN_POSITION_ID"];
ACW_campBusy=false;
true
