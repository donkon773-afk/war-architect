/* One finite physical convoy. Refusing the player task does not cancel allied logistics. */
if(!isServer || {missionNamespace getVariable["ACW_samSupplySpawning",false]} || {count(missionNamespace getVariable["ACW_samConvoy",createHashMap])>0})exitWith{false};
ACW_samSupplySpawning=true;
private _systems=vehicles select{alive _x && {([typeOf _x]call ACW_fnc_defenceProfile)select 0=="sam"} && {(crew _x findIf{side group _x==SIDE_FRIENDLY})>=0} && {([getPosATL _x]call ACW_fnc_warNearest)get "owner"==0}};
private _rank=[];
{
 private _rounds=0;private _capacity=0;
 {private _cfg=configFile>>"CfgMagazines">>(_x select 0);if(getNumber(configFile>>"CfgAmmo">>getText(_cfg>>"ammo")>>"airLock")>0)then{_rounds=_rounds+(_x select 2);_capacity=_capacity+getNumber(_cfg>>"count");};}forEach magazinesAllTurrets _x;
 if(_capacity>0 && {_rounds/_capacity<0.75})then{_rank pushBack[_rounds/_capacity,_forEachIndex];};
}forEach _systems;
if(count _rank==0 || {((ACW_war get "hq")select 0)<40})exitWith{ACW_samSupplySpawning=false;false};
_rank sort true;private _target=_systems select((_rank select 0)select 1);private _pos=getPosATL _target;
private _sources=(ACW_war get "sectors")select{_x get "owner"==0 && {!(_x get "contested")} && {_x get "stock">=150} && {(_x get "pos")distance2D _pos>600}};
if(count _sources==0)exitWith{ACW_samSupplySpawning=false;false};
private _sorted=[];{_sorted pushBack[(_x get "pos")distance2D _pos,_forEachIndex];}forEach _sources;_sorted sort true;
private _source=_sources select((_sorted select 0)select 1);private _start=_source get "pos";
private _roads=_start nearRoads 500;if(count _roads>0)then{private _rs=_roads apply{[_x distance2D _start,_x]};_rs sort true;_start=getPosATL((_rs select 0)select 1);};
private _spawn=[0,[0,"truck"]call ACW_fnc_warAssetClass,_start,[],0]call ACW_fnc_warSpawn;
private _truck=(_spawn select 0)param[0,objNull];if(isNull _truck)exitWith{ACW_samSupplySpawning=false;false};
_truck setAmmoCargo 0;_truck setFuelCargo 0;_truck setRepairCargo 0;_truck setVariable["ACW_samCargo",150,true];
private _objects=+(_spawn select 0);private _groups=+(_spawn select 1);private _convoyGroup=group driver _truck;
private _escortClass=switch SIDE_FRIENDLY do{case east:{"O_MRAP_02_hmg_F"};case independent:{"I_MRAP_03_hmg_F"};default{"B_MRAP_01_hmg_F"}};
for "_i" from 1 to 2 do{
 private _escort=[0,_escortClass,_start getPos[45*_i,180],[],0]call ACW_fnc_warSpawn;
 _objects append(_escort select 0);{units _x joinSilent _convoyGroup;if(count units _x==0)then{deleteGroup _x;};}forEach(_escort select 1);
};
private _destination=+_pos;private _nearRoads=_pos nearRoads 140;
if(count _nearRoads>0)then{_destination=getPosATL(_nearRoads select 0);};
private _wp=_convoyGroup addWaypoint[_destination,0];_wp setWaypointType "MOVE";_wp setWaypointSpeed "LIMITED";_wp setWaypointCompletionRadius 35;
_convoyGroup setFormation "COLUMN";_convoyGroup setCombatMode "YELLOW";_convoyGroup setBehaviourStrong "SAFE";
{if(_x isKindOf "LandVehicle")then{_x limitSpeed 40;};}forEach _objects;
_source set["stock",(_source get "stock")-150];[0,0,-40]call ACW_fnc_warChange;
ACW_serial=ACW_serial+1;private _id=format["ACW_samSupply_%1",ACW_serial];
ACW_samConvoy=createHashMapFromArray[["id",_id],["truck",_truck],["target",_target],["source",_source get "id"],["objects",_objects],["groups",_groups],["driver",driver _truck],["pos",_destination],["accepted",false],["declined",false],["mode","escort"],["travel",0],["driven",0],["participation",0],["lastPos",getPosATL _truck],["lastTick",time],["unloadSince",-1],["started",time]];
ACW_samSupplySpawning=false;
[format["ЗРК %1 запросил боекомплект. Союзники отправили грузовик и две машины охраны из %2. В «Операциях» можно добровольно принять доставку или сопровождение; отказ не останавливает колонну.",getText(configOf _target>>"displayName"),_source get "title"],true]call ACW_fnc_warLog;
true
