from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
R=ROOT/'missions/Australia_CivilWar_2035_Host.australia'
def write(name, s): (R/name).write_text(s.strip()+'\n',encoding='utf-8')

write('DCW/functions/Spawn/fn_SpawnConvoy.sqf',r'''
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
''')

write('DCW/functions/System/fn_FindNearestMarker.sqf',r'''
params["_pos",["_excludeTheClosest",true],["_compoundState","neutral"]];
if(!isServer)then{MARKERS=[missionNamespace,"MARKERS",[]]call BIS_fnc_getServerVariable;};
private _best=[];private _distance=1e12;
{
 private _d=(_x select 1)distance2D _pos;
 if((_compoundState=="any" || {_x select 12==_compoundState}) && {!_excludeTheClosest || {_d>300}} && {_d<_distance})then{_best=_x;_distance=_d;};
}forEach(missionNamespace getVariable["MARKERS",[]]);
_best
''')

# Bound candidate positions before transferring a supply load. No recursion or double refund.
f=R/'DCW/functions/Supportui/fn_VehicleLift.sqf';s=f.read_text(encoding='utf-8-sig')
a=s.index('_cargoClass =');b=s.index('if (isNil \'_chopperClass\')',a)
s=s[:a]+'''_cargoClass=switch _type do{case "crate":{"CargoNet_01_box_F"};case "ammo":{"B_CargoNet_01_ammo_F"};case "buildingKit":{"B_Slingload_01_Repair_F"};default{_type}};
'''+s[b:]
s=s.replace('_heli_spawn = [_spawnpos, 0, SUPPORT_HEAVY_TRANSPORT_CLASS call BIS_fnc_selectRandom, SIDE_FRIENDLY]','_heli_spawn = [_spawnpos, 0, _chopperClass, SIDE_FRIENDLY]')
s=s.replace('createVehicleCrew (_chopper);','// BIS_fnc_spawnVehicle already creates the crew.')
s=s.replace('[_type,_dist,_type,"B_Heli_Transport_03_F"] call DCW_fnc_vehicleLift;','hint "Не удалось подвесить груз: вертолёт не подходит. Очки возвращены; попробуйте другую машину.";')
s=s.replace('format["% 1 прицеплен !"','format["%1 прицеплен !"')
f.write_text(s,encoding='utf-8')

f=R/'DCW/functions/Spawn/fn_SpawnSnipers.sqf';s=f.read_text(encoding='utf-8-sig');a=s.index('          _unit addMPEventHandler');b=s.index('        }else{',a);s=s[:a]+s[b:]
s=s.replace('        _units pushBack _unit;','''        _unit setVariable["DCW_sniperGroup",_grp];
        _unit addEventHandler["Killed",{
         params["_unit"];private _g=_unit getVariable["DCW_sniperGroup",grpNull];
         if(isServer && {!isNull _g} && {{alive _x}count units _g==0})then{
          private _root=_g getVariable["DCW_sniperTask",objNull];if(!isNull _root)then{_root call DCW_fnc_success;};
         };
        }];
        if(_xc==1)then{_grp setVariable["DCW_sniperTask",_unit];};
        _units pushBack _unit;''')
f.write_text(s,encoding='utf-8')

f=R/'acw/war/fn_warTick.sqf';s=f.read_text(encoding='utf-8').replace('"ACW_warTracked"','"ACW_lossHandler"');f.write_text(s,encoding='utf-8')
f=R/'acw/war/fn_supportRequest.sqf';s=f.read_text(encoding='utf-8').replace('side group driver _x==SIDE_FRIENDLY || {_x getVariable["ACW_owned",false]}','(crew _x findIf{side group _x==SIDE_FRIENDLY})>=0');f.write_text(s,encoding='utf-8')
print('Fixed bounded convoys, selection, sniper completion, lift class and radar ownership')
