if(!isServer || {missionNamespace getVariable["ACW_warInitialized",false]})exitWith{};
ACW_warInitialized=true;
call compile preprocessFileLineNumbers "acw\war\config.sqf";
ACW_warClassCache=createHashMap;
ACW_war=createHashMapFromArray[
 ["schema",2],["strength",[100,100]],["hq",[1200,1600]],["sectors",[]],["targets",[]],
 ["bases",[]],["camps",[]],["events",[]],["battles",[]],["airFlights",[]],
 ["suppressedUntil",0],["nextStrategic",time+90],["nextAir",time+180],["nextIncome",time+60],
 ["nextTick",0],["supportUntil",0],["completedOps",0],["control",0]
];
ACW_war set["exposure",[]];ACW_war set["cruiseUntil",time+600];ACW_war set["cruiseBusy",false];
ACW_war set["airNextSortie",[time+300,time+420]];
// Missile defence reacts from its own half-second loop while any cruise missile is in the air.
if(isNil "ACW_defenceLoop")then{
 ACW_defenceLoop=[]spawn{
  while{true}do{
   sleep 0.5;
   if(!isNil "ACW_war" && {!(missionNamespace getVariable["ACW_persistenceBusy",false])} && {count(missionNamespace getVariable["ACW_cruiseMissiles",[]])>0})then{[]call ACW_fnc_defenceIntercept;};
  };
 };
};
ACW_war set["reputation",0];ACW_samConvoy=createHashMap;
private _sectors=[];
{
 _x params["_id","_title","_pos","_type"];
 if(!(_type in["prison","camp"]) && {!(_id in["HOBART","TASMANIA_DOCKS"])})then{
  private _owner=if((_pos select 0)<11000)then{0}else{1};
  private _marker="ACW_front_"+_id;
  createMarker[_marker,_pos];_marker setMarkerShape "ELLIPSE";_marker setMarkerSize[450,450];_marker setMarkerAlpha 0.22;
  _marker setMarkerBrush "SolidBorder";_marker setMarkerColor(if(_owner==0)then{"ColorWEST"}else{"ColorEAST"});
  private _icon=_marker+"_icon";createMarker[_icon,_pos];_icon setMarkerType(if(_type in["airport","airstrip"])then{"mil_triangle"}else{"mil_flag"});
  _icon setMarkerText _title;_icon setMarkerColor(if(_owner==0)then{"ColorWEST"}else{"ColorEAST"});
  _sectors pushBack(createHashMapFromArray[
   ["id",_id],["title",_title],["pos",+_pos],["type",_type],["owner",_owner],
   ["stock",500],["capture",0],["contested",false],["marker",_marker],["units",[]],["groups",[]],
   ["neighbors",[]],["garrisonReady",false],["nextGarrison",0],["lastChange",0]
  ]);
 };
}forEach ACW_worldLocations;
{
 private _s=_x;private _sorted=(_sectors-[_s])apply{[(_s get "pos")distance2D(_x get "pos"),_x get "id"]};
 _sorted sort true;_s set["neighbors",(_sorted select[0,3])apply{_x select 1}];
}forEach _sectors;
// Undirected graph: changing the nearest three must not isolate an airport/city pair.
{private _s=_x;{private _id=_x;private _n=_sectors select{_x get "id"==_id};if(count _n>0)then{((_n select 0)get "neighbors")pushBackUnique(_s get "id");};}forEach(_s get "neighbors");}forEach _sectors;
ACW_war set["sectors",_sectors];
private _home=[ACW_basePos]call ACW_fnc_warNearest;
_home set["owner",0];(_home get "marker")setMarkerColor "ColorWEST";((_home get "marker")+"_icon")setMarkerColor "ColorWEST";
private _definitions=[
 ["HVT_WEST","Бригадный командир западного фронта","officer","NULLARBOR",8],
 ["HVT_AIR","Командующий авиационной группировкой","general","ALICE_AIR",12],
 ["HVT_ARMY","Генерал командования сухопутных сил","general","ARMY_BASE",15],
 ["SAM_ALICE","ЗРК центрального фронта","sam","ALICE_AIR",3],
 ["RADAR_ALICE","РЛС центрального фронта","radar","ALICE_AIR",3],
 ["SAM_ADELAIDE","ЗРК южного фронта","sam","ADELAIDE_AIR",3],
 ["RADAR_ADELAIDE","РЛС южного фронта","radar","ADELAIDE_AIR",3],
 ["SAM_EAST","ЗРК восточного командования","sam","ARMY_BASE",3],
 ["RADAR_EAST","РЛС восточного командования","radar","ARMY_BASE",3],
 ["MLRS_CENTRAL","Дивизион РСЗО центрального фронта","mlrs","PINE_GAP",5],
 ["MLRS_EAST","Дивизион РСЗО восточного фронта","mlrs","SUPPORT_BASE",5],
 ["DEPOT_CENTRAL","Ключевой склад центральной армии","depot","COOBER",4],
 ["DEPOT_EAST","Главный склад боеприпасов","depot","SUPPORT_BASE",4],
 ["HQ_EAST","Узел управления армией","hq","ARMY_BASE",5]
];
private _targets=[];
{
 _x params["_id","_title","_kind","_sectorId","_loss"];
 private _sector=(_sectors select{_x get "id"==_sectorId})select 0;
 private _anchor=(_sector get "pos")getPos[120+(_forEachIndex mod 3)*80,(_forEachIndex*137)mod 360];
 _targets pushBack(createHashMapFromArray[
  ["id",_id],["title",_title],["kind",_kind],["sector",_sectorId],["pos",_anchor],
  ["loss",_loss],["done",false],["spawned",false],["objects",[]],["groups",[]],["killed",[]],
  ["revealed",!(_kind in["officer","general"])],["nextSpawn",0],["task","ACW_key_"+_id]
 ]);
}forEach _definitions;
ACW_war set["targets",_targets];
ACW_targets=[];ACW_mainNodes=[];ACW_supplyTruck=objNull;
ACW_finalActive=false;ACW_finalHeld=0;ACW_finalPos=+ACW_basePos;
["HQ",ACW_basePos,"Штаб западного побережья",1000]call ACW_fnc_baseCreate;
// A physical shared radar / SAM pair provides allied air defence from the start.
private _defence=[0,[0,"radar"]call ACW_fnc_warAssetClass,ACW_basePos getPos[150,20],[],0]call ACW_fnc_warSpawn;
private _sam=[0,[0,"sam"]call ACW_fnc_warAssetClass,ACW_basePos getPos[210,80],[],0]call ACW_fnc_warSpawn;
ACW_war set["friendlyDefence",(_defence select 0)+(_sam select 0)];
{_x setVariable["ACW_defence",true];}forEach(ACW_war get "friendlyDefence");
ACW_war set["nativeDirty",true];
["Союзники удерживают западное побережье. Уничтожайте командование и ключевые объекты, продвигайте фронт и снабжайте базы.",true]call ACW_fnc_warLog;
[]call ACW_fnc_warRefresh;
[]call ACW_fnc_cruiseTick;
[]spawn ACW_fnc_navalInit;
// Resolve the vehicle classes of every role in a thread of their own, before the first battle and the first
// air sortie ask for them inside the campaign loop.
[]spawn{
 {_x call ACW_fnc_warAssetClass;sleep 0.05;}forEach[[0,"armor"],[1,"armor"],[0,"mobileAA"],[1,"mobileAA"],[0,"fighter"],[1,"fighter"],[0,"cas"],[1,"cas"],[0,"sead"],[1,"sead"],[0,"truck"],[1,"truck"],[0,"radar"],[1,"radar"],[0,"sam"],[1,"sam"],[1,"mlrs"],[1,"officer"],[1,"tu95"],[1,"tu22"],[1,"artillery"],[1,"mortar"]];
 diag_log "[ACW][WAR] asset classes prewarmed";
};
diag_log format["[ACW][WAR] INIT sectors=%1 keys=%2",count _sectors,count _targets];
