/* Real mod bomber, finite compatible magazines, actual Fired projectiles and native cruise guidance. */
params["_site","_class"];
if(!isServer || {ACW_war getOrDefault["cruiseBusy",false]} || {missionNamespace getVariable["ACW_persistenceBusy",false]})exitWith{false};
private _count=0;{_count=_count+({alive _x && {_x isKindOf "Air"}}count(_x get "objects"));}forEach(ACW_war get "airFlights");
// Front-line air battles kept the shared aircraft budget full, so raids were silently never flown.
// A raid (bomber + two escorts) now has its own allowance on top of that budget.
if(_count>(ACW_warConfig get "aircraftLimit")+2)exitWith{diag_log format["[ACW][CRUISE] SKIP aircraft in the air=%1",_count];false};
if((ACW_war get "hq")select 1<180 || {!(_site get "detected")})exitWith{diag_log format["[ACW][CRUISE] SKIP enemy hq=%1 detected=%2",(ACW_war get "hq")select 1,_site get "detected"];false};
ACW_war set["cruiseBusy",true];
private _pos=+(_site get "pos");_pos resize 3;_pos set[2,0];
private _bearing=random 360;private _origin=_pos getPos[26000,_bearing];_origin set[2,2000];
private _spawn=[1,_class,_origin,[],0]call ACW_fnc_warSpawn;
private _bomber=(_spawn select 0)param[0,objNull];
if(isNull _bomber)exitWith{ACW_war set["cruiseBusy",false];false};
private _payload=[_bomber,["cruiseQuota",[_site get "risk"]]call ACW_fnc_warRules]call ACW_fnc_cruisePayload;
if((_payload select 0)==0)exitWith{
 [_spawn select 0,_spawn select 1]call ACW_fnc_warCleanup;ACW_war set["cruiseBusy",false];ACW_war set["cruiseUntil",time+180];
 ["Ракетоносец не получил совместимые обычные крылатые ракеты. Вылет отменён без расхода ресурсов.",false]call ACW_fnc_warLog;false
};
[1,0,-180]call ACW_fnc_warChange;ACW_war set["cruiseUntil",time+720];
private _objects=+(_spawn select 0);private _groups=+(_spawn select 1);
// A distant allied depot has a physical supply object for damage, too. No abstract hit on an empty marker.
if((_site get "id")select[0,7]=="SECTOR_")then{
 private _sectorId=(_site get "id")select[7];
 private _at=[_pos,0,80,4]call ACW_fnc_safePos;
 if(count _at==3)then{
  private _depot=createVehicle["Box_NATO_AmmoVeh_F",_at,[],0,"NONE"];
  _depot setVariable["DCW_disable_cache",true];_depot setVariable["ACW_cruiseSector",_sectorId];_depot setAmmoCargo 0;
  _depot addEventHandler["Killed",{params["_depot"];private _id=_depot getVariable["ACW_cruiseSector",""];private _found=(ACW_war get "sectors")select{_x get "id"==_id && {_x get "owner"==0}};if(count _found>0 && {!(missionNamespace getVariable["ACW_persistenceBusy",false])})then{private _s=_found select 0;_s set["stock",((_s get "stock")-250)max 0];[0,-2,-80,format["Уничтожен склад союзной базы «%1»: потеря снабжения и боеспособности.",_s get "title"]]call ACW_fnc_warChange;};}];
  _objects pushBack _depot;_pos=getPosATL _depot;
 };
};
private _group=group driver _bomber;
_group setCombatMode "BLUE";_group setBehaviourStrong "CARELESS";
{_x disableAI "AUTOCOMBAT";_x disableAI "TARGET";_x disableAI "AUTOTARGET";}forEach crew _bomber;
_bomber setDir(_origin getDir _pos);_bomber flyInHeight 1800;_bomber setVelocityModelSpace[0,180,0];
private _wp=_group addWaypoint[_pos getPos[12000,_bearing],0];_wp setWaypointType "MOVE";_wp setWaypointSpeed "NORMAL";
for "_i" from 1 to 2 do{
 private _at=_origin getPos[600,(_bearing+90*_i)mod 360];_at set[2,2200];
 private _escort=[1,[1,"fighter"]call ACW_fnc_warAssetClass,_at,_pos,0]call ACW_fnc_warSpawn;
 _objects append(_escort select 0);_groups append(_escort select 1);
};
private _record=createHashMapFromArray[["objects",_objects],["groups",_groups],["until",time+600],["operation",true],["cruise",true],["bomber",_bomber],["site",_site get "id"],["target",+_pos],["fired",0],["quota",_payload select 0],["projectiles",[]],["status","APPROACH"],["started",time]];
(ACW_war get "airFlights")pushBack _record;ACW_war set["lastCruise",_record];
_record set["intel",_site getOrDefault["intel",20]];_record set["aimPoints",[]];
_bomber setVariable["ACW_cruiseRecord",_record];
_bomber addEventHandler["Fired",{
 params["_v","_weapon","_muzzle","_mode","_ammo","_mag","_projectile"];
 private _r=_v getVariable["ACW_cruiseRecord",createHashMap];
 if(count _r>0 && {"Cruise"in getArray(configFile>>"CfgAmmo">>_ammo>>"flightProfiles")})then{
  _r set["fired",(_r get "fired")+1];(_r get "projectiles")pushBack _projectile;
  private _radius=["cruiseSpread",[_r get "intel"]]call ACW_fnc_warRules;
  private _aim=(_r get "target")getPos[sqrt(random 1)*_radius,random 360];_aim set[2,0];
  (_r get "aimPoints")pushBack _aim;_projectile setMissileTargetPos(ATLToASL _aim);
  _projectile setVariable["ACW_cruiseIncoming",true];
  if(isNil "ACW_cruiseMissiles")then{ACW_cruiseMissiles=[];};
  ACW_cruiseMissiles pushBack _projectile;
  diag_log format["[ACW][CRUISE] LAUNCH carrier=%1 ammo=%2 shot=%3/%4 projectile=%5",typeOf _v,_ammo,_r get "fired",_r get "quota",_projectile];
 };
}];
private _radarSees={(vehicles findIf{alive _x && {([typeOf _x]call ACW_fnc_defenceProfile)select 0=="radar"} && {damage _x<0.8} && {isVehicleRadarOn _x} && {_x distance2D _bomber<(([typeOf _x]call ACW_fnc_radarRole)select 1)} && {(crew _x findIf{alive _x && {side group _x==SIDE_FRIENDLY}})>=0}})>=0};
private _radar=false;
private _task=format["ACW_cruise_%1",floor(time*10)];
// Called when an allied radar first holds the bomber: at once if it appears inside coverage, later if it flies into it.
private _warn={
 [GROUP_PLAYERS,_task,[format["Ракетоносец направляется к базе «%1». Перехватите до рубежа пуска. Боекомплект: до %2 ракет. Уничтожение самолёта после пуска не останавливает уже летящие ракеты.",_site get "title",_payload select 0],"Перехват ракетного удара",""],_bomber,"CREATED",2,true,"plane"]call BIS_fnc_taskCreate;
 [format["РЛС: %1 с сопровождением идёт к базе «%2». Возможен пуск до %3 крылатых ракет.",getText(configOf _bomber>>"displayName"),_site get "title",_payload select 0],true]call ACW_fnc_warLog;
};
if(call _radarSees)then{_radar=true;call _warn;};
private _aim=createVehicle["Land_HelipadEmpty_F",_pos,[],0,"NONE"];
private _ready=time+20;private _timeout=time+240;
waitUntil{sleep 1;if(!_radar && {alive _bomber} && {call _radarSees})then{_radar=true;call _warn;};!alive _bomber || {!alive driver _bomber} || {missionNamespace getVariable["ACW_persistenceBusy",false]} || {time>_timeout} || {time>_ready && {_bomber distance2D _pos<16000}}};
if(alive _bomber && {alive driver _bomber} && {time<=_timeout} && {!(missionNamespace getVariable["ACW_persistenceBusy",false])})then{
 _record set["status","LAUNCHING"];
 private _next=time;private _end=time+100;
 waitUntil{
  sleep 0.5;
  if(time>=_next && {alive _bomber} && {alive driver _bomber} && {(_record get "fired")<(_record get "quota")})then{
   _next=time+8;
   // Pylon magazines are not reliably included in vehicle ammo/magazinesAmmo before selection.
   private _available=[];
   {private _mag=_x;if(_bomber ammoOnPylon(_forEachIndex+1)>0 && {_mag!=""})then{_available pushBackUnique getText(configFile>>"CfgMagazines">>_mag>>"pylonWeapon");};}forEach getPylonMagazines _bomber;
   if(count _available>0)then{
    private _weapon=_available select 0;_bomber selectWeaponTurret[_weapon,_bomber getVariable["ACW_cruiseTurret",[-1]]];
    private _fired=_bomber fireAtTarget[_aim,_weapon];
    diag_log format["[ACW][CRUISE] TRIGGER carrier=%1 weapon=%2 accepted=%3 remaining=%4",typeOf _bomber,_weapon,_fired,(getAllPylonsInfo _bomber)apply{_x select 4}];
   };
  };
  !alive _bomber || {!alive driver _bomber} || {time>_end} || {(_record get "fired")>=(_record get "quota")} || {missionNamespace getVariable["ACW_persistenceBusy",false]}
 };
};
private _intercepted=!alive _bomber || {!alive driver _bomber};
_record set["status",if(_intercepted)then{"INTERCEPTED"}else{if((_record get "fired")>0)then{"WITHDRAWING"}else{"NO_LAUNCH"}}];
if(_radar)then{[_task,if(_intercepted && {(_record get "fired")==0})then{"SUCCEEDED"}else{"FAILED"},true]call BIS_fnc_taskSetState;};
if((_record get "fired")>0)then{[format["Зафиксирован пуск %1 крылатых ракет по базе «%2». Рассредоточьте людей и технику.",_record get "fired",_site get "title"],true]call ACW_fnc_warLog;};
_site set["risk",((_site get "risk")-25)max 0];
if(alive _bomber)then{private _out=_group addWaypoint[_origin,0];_out setWaypointType "MOVE";_group setCurrentWaypoint _out;};
ACW_war set["cruiseBusy",false];
// Missiles remain physical until impact/lifetime; no scripted damage or teleport explosions.
sleep 180;
deleteVehicle _aim;_record set["operation",false];_record set["until",time];
true
