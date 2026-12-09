params ["_player","_template"];
_template params["_templateId","_title","_kind","_reward","_briefing","_required"];
if(count ACW_active>0 || {isNil "ACW_war"})exitWith{false};
private _air=_kind in["superiority","tu22","tu95"];
private _objects=[];private _groups=[];private _targets=[];private _pos=[];
private _keyId="";
if(!_air)then{
 private _wanted=switch _kind do{case "warHvt":{["officer","general"]};case "warRadar":{["radar"]};case "warMlrs":{["mlrs"]};default{["sam"]}};
 private _available=(ACW_war get "targets")select{!(_x get "done") && {_x get "kind"in _wanted} && {_x get "revealed"}};
 private _sorted=_available apply{[_player distance2D(_x get "pos"),_x get "id"]};_sorted sort true;
 if(count _sorted>0)then{
  private _target=(_available select{_x get "id"==(_sorted select 0 select 1)})select 0;
  _target set["pinned",true];[_target]call ACW_fnc_warTargetSpawn;
  _keyId=_target get "id";_pos=_target get "pos";_targets=+(_target get "objects");
  _title=_title+": "+(_target get "title");
 };
}else{
 private _class=if(_kind=="superiority")then{[1,"fighter"]call ACW_fnc_warAssetClass}else{[1,_kind]call ACW_fnc_warAssetClass};
 if(_class=="")exitWith{};
 private _count=0;{if(_x getOrDefault["operation",false] || {_x getOrDefault["cruise",false]})then{_count=_count+({alive _x && {_x isKindOf "Air"}}count(_x get "objects"));};}forEach(ACW_war get "airFlights");
 private _needed=if(_kind=="superiority")then{4}else{5};
 if(_count+_needed>(ACW_warConfig get "aircraftLimit"))exitWith{};
 private _front=[getPosATL _player,1]call ACW_fnc_warNearest;
 _pos=if(count _front>0 && {_player distance2D(_front get "pos")<12000})then{_front get "pos"}else{_player getPos[4500,getDir vehicle _player]};
 private _spawnFlight={
  params["_owner","_class","_bearing","_distance",["_priority",false]];
  private _at=_pos getPos[_distance,_bearing];_at set[2,1500];
  private _spawn=[_owner,_class,_at,_pos,0]call ACW_fnc_warSpawn;
  _objects append(_spawn select 0);_groups append(_spawn select 1);
  private _plane=(_spawn select 0)param[0,objNull];
  if(_priority && {!isNull _plane})then{_targets pushBack _plane;};
  _plane
 };
 if(_kind=="superiority")then{
  [1,_class,70,5000,true]call _spawnFlight;[1,_class,90,5500,true]call _spawnFlight;
 }else{
  private _bomber=[1,_class,80,7000,true]call _spawnFlight;
  [1,[1,"fighter"]call ACW_fnc_warAssetClass,75,6400,true]call _spawnFlight;
  [1,[1,"fighter"]call ACW_fnc_warAssetClass,85,6700,true]call _spawnFlight;
  if(!isNull _bomber)then{
   private _bg=group driver _bomber;while{count waypoints _bg>0}do{deleteWaypoint((waypoints _bg)select 0);};
   private _wp=_bg addWaypoint[_pos getPos[4500,260],0];_wp setWaypointType "MOVE";_wp setWaypointSpeed "LIMITED";
   private _wp2=_bg addWaypoint[_pos,0];_wp2 setWaypointType "CYCLE";_bomber flyInHeight 1600;
  };
 };
 private _ally=[0,"fighter"]call ACW_fnc_warAssetClass;
 [0,_ally,250,4500]call _spawnFlight;[0,_ally,275,5000]call _spawnFlight;
 private _blue=_objects select{_x isKindOf "Air" && {side group driver _x==SIDE_FRIENDLY}};
 private _red=_objects select{_x isKindOf "Air" && {side group driver _x==SIDE_ENEMY}};
 if(count _blue!=2 || {count _red!=(if(_kind=="superiority")then{2}else{3})})then{_targets=[];};
 {private _v=_x;{_v reveal[_x,4];}forEach _red;}forEach _blue;
 {private _v=_x;{_v reveal[_x,4];}forEach _blue;}forEach _red;
};
if(count _pos<2 || {count _targets==0})exitWith{
 [_objects,_groups]call ACW_fnc_warCleanup;
 if(_keyId!="")exitWith{
  {if((_x get "id")==_keyId)then{_x set["pinned",false];};}forEach(ACW_war get "targets");
  hint "Цель раскрыта, но её не удалось разместить на местности. Повторите через 30 секунд.";
  false
 };
 hint(if(_kind in["tu22","tu95"] && {([1,_kind]call ACW_fnc_warAssetClass)==""})then{"Этот Ту не найден в загруженных модах. Подключите мод с нужным самолётом; название цели не подменяется."}else{if(_air)then{"Воздушное пространство занято действующими группами. Дождитесь завершения патруля."}else{"Нет раскрытой незавершённой цели этого типа. Получите разведданные или выберите другую операцию."}});
 false
};
ACW_serial=ACW_serial+1;private _id=format["ACW_operation_%1",ACW_serial];
{_x setVariable["ACW_contractId",_id];}forEach _objects;
if(_air)then{(ACW_war get "airFlights")pushBack(createHashMapFromArray[["objects",_objects],["groups",_groups],["until",time+1800],["operation",true],["id",_id]]);};
ACW_active=createHashMapFromArray[
 ["id",_id],["title",_title],["kind",_kind],["reward",_reward],["pos",_pos],["targets",_targets],
 ["objects",_objects select{!(_x isKindOf "CAManBase")}],["units",_objects select{_x isKindOf "CAManBase"}],
 ["groups",_groups],["payload",[]],["keyId",_keyId],["progress",0],["started",time],["lastTick",time],
 ["task",_id],["marker",_id],["expires",time+1800]
];
createMarker[_id,_pos];_id setMarkerType "mil_destroy";_id setMarkerColor "ColorEAST";_id setMarkerText _title;
[GROUP_PLAYERS,_id,[_briefing,_title,""],_pos,"ASSIGNED",2,true,if(_air)then{"plane"}else{"destroy"}]call BIS_fnc_taskCreate;
[]call ACW_fnc_zeusSync;true
