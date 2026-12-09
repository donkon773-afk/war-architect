/* One physical convoy at a time; bounded lifetime and no recursive retry stack. */
if(!isServer || {missionNamespace getVariable["DCW_convoyRunning",false]})exitWith{false};
DCW_convoyRunning=true;
private _delay=_this param[0,300];sleep(_delay max 30);
private _destinations=(missionNamespace getVariable["MARKERS",[]])select{_x select 12=="bastion" && {(_x select 1)distance2D player>1500}};
private _objects=[];private _groups=[];private _cars=[];
if(count _destinations>=2)then{
 private _from=selectRandom _destinations;private _to=selectRandom(_destinations-[_from]);
 private _road=[_from select 1,700]call BIS_fnc_nearestRoad;
 if(!isNull _road)then{
  private _dir=(getPosATL _road)getDir(_to select 1);
  private _truck=ENEMY_CONVOY_TRUCK_CLASS;
  if(_truck isEqualType [])then{_truck=_truck param[0,"O_Truck_03_transport_F"];};
  {
   private _at=(getPosATL _road)getPos[_forEachIndex*28,_dir+180];
   private _r=[1,_x,_at,_to select 1,0]call ACW_fnc_warSpawn;
   private _car=(_r select 0)param[0,objNull];
   if(!isNull _car)then{
    _cars pushBack _car;_objects append(_r select 0);_groups append(_r select 1);
    private _g=group driver _car;
    while{count waypoints _g>0}do{deleteWaypoint((waypoints _g)select 0);};
    private _wp=_g addWaypoint[_to select 1,0];_wp setWaypointType "MOVE";_g setBehaviourStrong "SAFE";_g setSpeedMode "LIMITED";
   };
  }forEach[ENEMY_CONVOY_CAR_CLASS,_truck,_truck];
  if(count _cars==3)then{
   private _lead=_cars select 0;_lead setVariable["DCW_Type","convoy"];_lead setVariable["DCW_TaskNotCompleted",true];
   [_lead,true]call DCW_fnc_createTask;
   private _end=time+1200;
   waitUntil{sleep 5;time>_end || {{alive _x}count _cars==0} || {_lead distance2D(_to select 1)<200}};
   if({alive _x}count _cars==0)then{_lead call DCW_fnc_success;}else{_lead call DCW_fnc_failed;};
   waitUntil{sleep 10;(_objects findIf{!isNull _x && {player distance2D _x<1500}})<0};
  };
 };
};
[_objects,_groups]call ACW_fnc_warCleanup;
DCW_convoyRunning=false;[300]spawn DCW_fnc_spawnConvoy;
true
