params ["_success",["_reason",""]];
private _log=missionNamespace getVariable["ACW_logistics",createHashMap];
if(count _log==0)exitWith{false};
ACW_logistics=createHashMap;
private _truck=_log get "truck";private _delivered=0;
if(_success)then{
 private _bases=(ACW_war get "bases")select{_x get "id"==_log get "base" && {alive(_x get "object")}};
 if(count _bases==1 && {alive _truck})then{
  private _base=_bases select 0;private _r=["supply",[_base get "stock",_log get "cargo",_base get "capacity"]]call ACW_fnc_warRules;
  _base set["stock",_r select 0];_delivered=_r select 2;
  [_base get "pos",10,"Разгрузка военного снабжения"]call ACW_fnc_warActivity;
  // Excess is returned to the issuing depot; no silent deletion or money-printing repeat.
  private _source=(ACW_war get "sectors")select{_x get "id"==_log get "source"};
  if(count _source==1 && {(_source select 0)get "owner"==0})then{(_source select 0)set["stock",(((_source select 0)get "stock")+(_r select 1))min 750];};
  DCW_SCORE=DCW_SCORE+300;ACW_intel=ACW_intel+1;[0,1.5,40]call ACW_fnc_warChange;
 }else{_success=false;};
};
[_log get "task",if(_success)then{"SUCCEEDED"}else{"FAILED"},true]call BIS_fnc_taskSetState;
deleteMarker(_log get "task");deleteMarker((_log get "task")+"_destination");
if(!isNull _truck)then{
 _truck setVariable["ACW_logisticsCargo",0,true];
 if(_success || {{isPlayer _x}count crew _truck>0})then{_truck setVariable["ACW_owned",true,true];ACW_assets pushBackUnique _truck;}else{deleteVehicle _truck;};
};
[format["%1 Пополнение базы: %2.",_reason,_delivered],true]call ACW_fnc_warLog;
[]call ACW_fnc_baseRefresh;_success
