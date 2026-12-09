private _log=missionNamespace getVariable["ACW_logistics",createHashMap];
if(count _log==0)exitWith{};
private _truck=_log get "truck";
if(isNull _truck || {!alive _truck})exitWith{[false,"Грузовик уничтожен, снабжение потеряно."]call ACW_fnc_logisticsFinish;};
private _bases=(ACW_war get "bases")select{_x get "id"==_log get "base" && {alive(_x get "object")}};
if(count _bases!=1)exitWith{[false,"База назначения уничтожена."]call ACW_fnc_logisticsFinish;};
private _base=_bases select 0;
private _delta=_truck distance2D(_log get "lastPos");
if(driver _truck==player && {_delta<500})then{_log set["driven",(_log get "driven")+_delta];};
_log set["lastPos",getPosATL _truck];(_log get "task")setMarkerPos getPosATL _truck;
private _sector=[_base get "pos"]call ACW_fnc_warNearest;
private _safe=_sector get "owner"==0 && {!(_sector get "contested")} && {(allUnits findIf{alive _x && {side group _x==SIDE_ENEMY} && {_x distance2D _truck<250}})<0};
if((_log get "driven")>=300 && {_truck distance2D(_base get "pos")<65} && {abs speed _truck<2} && {player distance _truck<25} && {_safe})then{
 _log set["unload",(_log get "unload")+(ACW_warConfig get "tick")];
 if((_log get "unload")>=15)then{[true,"Военный груз доставлен и разгружен."]call ACW_fnc_logisticsFinish;};
}else{_log set["unload",0];};
