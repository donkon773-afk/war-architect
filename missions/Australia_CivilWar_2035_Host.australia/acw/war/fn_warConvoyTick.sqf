/* Physical supply movements. One event at a time; no off-map teleports or free replenishment. */
params[["_forceOwner",-1]];
if(!isServer || {isNil "ACW_war"} || {missionNamespace getVariable["ACW_persistenceBusy",false]})exitWith{};
private _event=ACW_war getOrDefault["convoyEvent",createHashMap];
if(count _event>0)exitWith{
 private _truck=_event get "truck";private _destination=_event get "destination";
 private _done=_event getOrDefault["done",false];
 if(!_done)then{
  private _arrived=alive _truck && {_truck distance2D(_destination get "pos")<180} && {(_destination get "owner")==(_event get "owner")};
  if(_arrived || {!alive _truck} || {time>(_event get "deadline")})then{
   _event set["done",true];_event set["cleanupAt",time+90];
   if(_arrived)then{_destination set["stock",((_destination get "stock")+80)min 750];[_event get "owner",0.5,30]call ACW_fnc_warChange;};
   [format["Колонна %1: %2.",if(_event get "owner"==0)then{"союзников"}else{"противника"},if(_arrived)then{"снабжение доставлено"}else{"доставка сорвана"}],true]call ACW_fnc_warLog;
   deleteMarker "ACW_convoyEvent";
  }else{"ACW_convoyEvent"setMarkerPos getPosATL _truck;};
 }else{
  if(time>(_event get "cleanupAt") && {player distance2D _truck>2000 || {isNull _truck}})then{
   [_event get "objects",_event get "groups"]call ACW_fnc_warCleanup;ACW_war set["convoyEvent",createHashMap];
  };
 };
};
if(_forceOwner<0 && {time<(ACW_war getOrDefault["nextConvoy",240])})exitWith{};
ACW_war set["nextConvoy",time+420+random 180];
if({alive _x && {_x getVariable["ACW_directorEntity",false]}}count allUnits>65)exitWith{};
private _owner=if(_forceOwner in[0,1])then{_forceOwner}else{selectRandom[0,1]};
private _sectors=(ACW_war get "sectors")select{_x get "owner"==_owner && {(_x get "stock")>=80} && {!(_x get "contested")} && {player distance2D(_x get "pos")<10000}};
if(count _sectors<2)exitWith{};
private _source=selectRandom _sectors;
private _routes=(_sectors-[_source])select{private _d=(_x get "pos")distance2D(_source get "pos");_d>1200 && {_d<12000}};
if(count _routes==0)exitWith{};
private _destination=selectRandom _routes;
private _road=[_source get "pos",800]call BIS_fnc_nearestRoad;
if(isNull _road)exitWith{};
private _start=getPosATL _road;
if(player distance2D _start<700)exitWith{};
private _spawn=[_owner,[_owner,"truck"]call ACW_fnc_warAssetClass,_start,[],0]call ACW_fnc_warSpawn;
private _objects=_spawn select 0;private _groups=_spawn select 1;
private _truck=_objects param[0,objNull];
if(isNull _truck || {isNull driver _truck})exitWith{[_objects,_groups]call ACW_fnc_warCleanup;};
_truck setPosATL _start;_truck limitSpeed 40;
private _g=group driver _truck;_g setFormation "COLUMN";_g setBehaviourStrong "SAFE";_g setSpeedMode "LIMITED";
private _wp=_g addWaypoint[_destination get "pos",0];_wp setWaypointType "MOVE";_wp setWaypointCompletionRadius 120;
private _escort=[_owner,[_owner,"mobileAA"]call ACW_fnc_warAssetClass,_start getPos[70,180],[],0]call ACW_fnc_warSpawn;
_objects append(_escort select 0);_groups append(_escort select 1);
{_x setVariable["ACW_escort",_truck];private _w=_x addWaypoint[_start,0];_w setWaypointType "MOVE";}forEach(_escort select 1);
// An opposing squad takes an ambush position along the road corridor.
private _middle=_start vectorAdd(((_destination get "pos")vectorDiff _start)vectorMultiply 0.5);
private _ambushRoad=[_middle,1000]call BIS_fnc_nearestRoad;
if(!isNull _ambushRoad)then{
 private _ambush=[1-_owner,"",(getPosATL _ambushRoad)getPos[80,random 360],getPosATL _ambushRoad,4]call ACW_fnc_warSpawn;
 _objects append(_ambush select 0);_groups append(_ambush select 1);
};
_source set["stock",(_source get "stock")-80];
ACW_war set["convoyEvent",createHashMapFromArray[["truck",_truck],["owner",_owner],["objects",_objects],["groups",_groups],["destination",_destination],["deadline",time+900],["done",false]]];
private _marker=createMarker["ACW_convoyEvent",_start];_marker setMarkerType "mil_arrow";_marker setMarkerColor(if(_owner==0)then{"ColorWEST"}else{"ColorEAST"});_marker setMarkerText "Колонна снабжения";
[format["%1 движется из %2 в %3. Возможна засада. Доставка влияет на запасы и боеспособность.",if(_owner==0)then{"Союзная колонна"}else{"Обнаруженная вражеская колонна"},_source get "title",_destination get "title"],true]call ACW_fnc_warLog;
