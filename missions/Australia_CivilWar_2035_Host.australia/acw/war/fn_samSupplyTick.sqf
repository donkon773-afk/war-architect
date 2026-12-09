private _c=missionNamespace getVariable["ACW_samConvoy",createHashMap];
if(count _c==0)exitWith{
 if(time>=(ACW_war getOrDefault["nextSamSupply",360]) && {!ACW_victory})then{ACW_war set["nextSamSupply",time+360];[]call ACW_fnc_samSupplyStart;};
};
private _truck=_c get "truck";private _target=_c get "target";
if(!alive _truck || {!alive _target} || {time-(_c get "started")>2400})exitWith{[false,"Колонна или ЗРК потеряны, либо время доставки истекло."]call ACW_fnc_samSupplyFinish;};
private _dt=((time-(_c get "lastTick"))max 0)min 10;_c set["lastTick",time];
private _distance=_truck distance2D(_c get "lastPos");_c set["lastPos",getPosATL _truck];
if(_distance<300 && {_distance>1})then{
 _c set["travel",(_c get "travel")+_distance];
 if(_c get "accepted")then{
  if(driver _truck==player)then{_c set["driven",(_c get "driven")+_distance];};
  if(player distance2D _truck<1000 && {alive player})then{_c set["participation",(_c get "participation")+_dt];};
 };
};
if(!(_c get "accepted") && {isNull driver _truck} && {alive(_c get "driver")})then{
 private _driver=_c get "driver";_driver enableAI "PATH";_driver moveInDriver _truck;
 private _g=group _driver;private _wp=_g addWaypoint[_c get "pos",0];_wp setWaypointType "MOVE";_wp setWaypointSpeed "LIMITED";_g setCurrentWaypoint _wp;
};
if(_c get "accepted")then{
 (_c get "id")setMarkerPos getPosATL _truck;
 ((_c get "id")+"_destination")setMarkerPos getPosATL _target;
 if(_c get "mode"=="delivery" && {driver _truck==player} && {!(_c getOrDefault["taskAtBattery",false])})then{
  [_c get "id",_target]call BIS_fnc_taskSetDestination;_c set["taskAtBattery",true];
 };
};
private _safe=([getPosATL _target]call ACW_fnc_warNearest)get "owner"==0 && {(allUnits findIf{alive _x && {side group _x==SIDE_ENEMY} && {_x distance2D _target<250}})<0};
if(_truck distance2D _target<180 && {abs speed _truck<3} && {_safe} && {_c get "travel">=300})then{
 if(_c get "unloadSince"<0)then{_c set["unloadSince",time];};
 if(time-(_c get "unloadSince")>=15)then{[true,"Боекомплект доставлен союзному ЗРК."]call ACW_fnc_samSupplyFinish;};
}else{_c set["unloadSince",-1];};
