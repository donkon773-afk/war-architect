/* Ambient air war. A sortie is flown only against a target the side has located (fn_airTask), with a
   loadout for that job, one automatic sortie per side at a time and not more often than "airInterval".
   Before 2026-11-14 a pair of fighters and often an attack aircraft went to a random sector every 270 s,
   with random weapons and no target, and were deleted in mid-air when their time ran out. */
private _flights=[];
{
 private _flight=_x;private _objects=_flight get "objects";
 private _air=_objects select{alive _x && {_x isKindOf "Air"}};
 private _operation=_flight getOrDefault["operation",false];
 // Time is up, the target is gone or the weapons are spent: turn for home instead of vanishing where it flies.
 if(!_operation && {!(_flight getOrDefault["rtb",false])} && {count _air>0} && {
  time>(_flight get "until")
  || {(_flight getOrDefault["role",""])!="" && {!alive(_flight getOrDefault["target",objNull])}}
  || {(_air findIf{_x getVariable["ACW_airDone",false]})>=0}
 })then{
  _flight set["rtb",true];_flight set["until",time+240];
  {
   private _g=group driver _x;
   while{count waypoints _g>0}do{deleteWaypoint((waypoints _g)select 0);};
   _g setCombatMode "GREEN";
   private _wp=_g addWaypoint[_flight getOrDefault["origin",_x getPos[12000,getDir _x]],0];_wp setWaypointType "MOVE";
   _x setVariable["ACW_airTarget",objNull];_x setVariable["ACW_cas",false];
  }forEach _air;
 };
 private _gone=count _air==0 && {!(_flight getOrDefault["cruise",false]) || {!_operation}};
 // A flight on its way home is removed once it is out of the player's sight, or after four minutes at the latest.
 private _left=_flight getOrDefault["rtb",false] && {time>(_flight get "until") || {(_air findIf{player distance2D _x<8000})<0}};
 if(_gone || {_left})then{
  if((_objects findIf{isPlayer _x || {{isPlayer _x}count crew _x>0}})<0)then{[_objects,_flight get "groups"]call ACW_fnc_warCleanup;};
 }else{_flights pushBack _flight;};
}forEach(ACW_war get "airFlights");
ACW_war set["airFlights",_flights];
if(time<(ACW_war get "nextAir") || {ACW_victory})exitWith{};
ACW_war set["nextAir",time+45];
private _ambient=_flights select{!(_x getOrDefault["operation",false])};
private _count=0;{_count=_count+({alive _x && {_x isKindOf "Air"}}count(_x get "objects"));}forEach _ambient;
private _next=ACW_war getOrDefault["airNextSortie",[0,0]];
{
 private _owner=_x;
 if(_count<(ACW_warConfig get "ambientAircraftLimit") && {time>=(_next select _owner)} && {(_ambient findIf{(_x getOrDefault["owner",-1])==_owner && {!(_x getOrDefault["rtb",false])}})<0})then{
  private _task=[_owner]call ACW_fnc_airTask;
  if(count _task==2)then{
   _task params["_role","_target"];
   private _class=[_owner,if(_role=="intercept")then{"fighter"}else{_role}]call ACW_fnc_warAssetClass;
   if(_class!="")then{
    private _origin=_target getPos[9000,if(_owner==0)then{260}else{80}];_origin set[2,1200];
    private _spawn=[_owner,_class,_origin,getPosATL _target,0,_role]call ACW_fnc_warSpawn;
    private _plane=(_spawn select 0)param[0,objNull];
    if(isNull _plane || {_role=="sead" && {!(_plane getVariable["ACW_armMounted",false])}})then{
     // No aircraft, or none of its pylons took an anti-radiation missile: no sortie, try again in two minutes.
     [_spawn select 0,_spawn select 1]call ACW_fnc_warCleanup;
     _next set[_owner,time+120];
     diag_log format["[ACW][AIR] NO_SORTIE owner=%1 role=%2 class=%3",_owner,_role,_class];
    }else{
     [_plane,_target,_role]call ACW_fnc_airAssign;
     _flights pushBack(createHashMapFromArray[["objects",_spawn select 0],["groups",_spawn select 1],["until",time+(ACW_warConfig get "airSortieSeconds")],["operation",false],["owner",_owner],["role",_role],["target",_target],["origin",_origin]]);
     _count=_count+1;_next set[_owner,time+(ACW_warConfig get "airInterval")];
     diag_log format["[ACW][AIR] SORTIE owner=%1 role=%2 class=%3 target=%4 distance=%5 pylons=%6",_owner,_role,_class,typeOf _target,round(_plane distance _target),getPylonMagazines _plane];
     private _what=switch _role do{case "sead":{"на подавление ПВО"};case "intercept":{"на перехват воздушной цели"};default{"на поддержку наземного боя"}};
     [format["%1 поднимает самолёт %2: %3.",if(_owner==0)then{"Союзная авиация"}else{"Авиация противника"},_what,getText(configOf _target>>"displayName")],_owner==0]call ACW_fnc_warLog;
    };
   };
  };
 };
}forEach[0,1];
ACW_war set["airNextSortie",_next];
ACW_war set["airFlights",_flights];
