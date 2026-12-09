disableSerialization;
private _assert={params["_name","_ok",["_detail",""]];diag_log format["[ACW][QA] %1 CR_%2 %3",["FAIL","PASS"]select _ok,_name,_detail];};
player allowDamage false;closeDialog 0;
ACW_war set["nextStrategic",time+10000];ACW_war set["nextAir",time+10000];ACW_war set["cruiseUntil",time+10000];
ACW_war set["nextExposure",0];[]call ACW_fnc_cruiseTick;
private _sites=ACW_war get "exposure";
["SITES",count _sites>1,count _sites]call _assert;
// Physical purchased/automatically placed protection uses the same budget and crews.
DCW_SCORE=10000;ACW_war set["hq",[4000,3000]];
private _before=DCW_SCORE;private _built=["SAM3",getPosATL player,false]call ACW_fnc_defenceBuild;
private _sam=ACW_war getOrDefault["lastDefence",objNull];
["BUILD_SAM",_built && {alive _sam} && {DCW_SCORE==_before-1600} && {_sam in ACW_assets} && {(crew _sam findIf{side group _x==SIDE_FRIENDLY})>=0}]call _assert;
private _ally=["RADAR",getPosATL player,true]call ACW_fnc_defenceBuild;
private _radar=ACW_war getOrDefault["lastDefence",objNull];
["BUILD_ALLY_RADAR",_ally && {alive _radar} && {DCW_SCORE==_before-1600} && {_radar getVariable["ACW_defence",false]}]call _assert;
// Keep these batteries from engaging the carrier during its isolated launch checks.
{_x enableSimulationGlobal false;}forEach(ACW_war get "friendlyDefence");
private _site=_sites select 0;_site set["risk",10];
[_site get "pos",20,"QA activity"]call ACW_fnc_warActivity;
["ACTIVITY",_site get "risk"==30]call _assert;
_site set["detected",false];
private _class=[1,"tu95"]call ACW_fnc_warAssetClass;
private _rejected=[_site,_class]call ACW_fnc_cruiseLaunch;
["UNKNOWN_GUARD",!_rejected && {!(ACW_war get "cruiseBusy")}]call _assert;
// Remote barren aim point keeps the scenario's own HQ/defence out of the test impact area.
private _target=ACW_basePos getPos[14000,0];_target set[2,0];
private _testSite=createHashMapFromArray[["id","QA_CRUISE"],["title","Проверочный полигон"],["pos",_target],["detected",true],["risk",100]];
{
 private _role=_x;private _class=[1,_role]call ACW_fnc_warAssetClass;
 ACW_war set["hq",[2000,3000]];_testSite set["risk",100];
 private _script=[_testSite,_class]spawn ACW_fnc_cruiseLaunch;
 private _deadline=diag_tickTime+20;
 waitUntil{uiSleep 0.2;diag_tickTime>_deadline || {ACW_war getOrDefault["cruiseBusy",false] && {count(ACW_war getOrDefault["lastCruise",createHashMap])>0}}};
 private _r=ACW_war getOrDefault["lastCruise",createHashMap];
 if(count _r>0)then{
  private _b=_r get "bomber";private _expected=if(_role=="tu95")then{5}else{3};
  [toUpper _role+"_PAYLOAD",typeOf _b==_class && {_r get "quota"==_expected},[typeOf _b,getPylonMagazines _b,magazinesAmmo _b]]call _assert;
  private _positions=createHashMap;private _moved=false;private _distance=1e9;
  _deadline=diag_tickTime+260;
  waitUntil{
   uiSleep 0.5;
   {
    if(!isNull _x)then{
     private _id=str _x;private _p=getPosASL _x;
     if(_id in _positions)then{if(_p distance(_positions get _id)>500)then{_moved=true;};}else{_positions set[_id,_p];};
     _distance=_distance min(_x distance2D _target);
    };
   }forEach(_r get "projectiles");
   diag_tickTime>_deadline || {!(_r get "status"in["APPROACH","LAUNCHING"]) && {_moved || {(_r get "fired")==0}}}
  };
  [toUpper _role+"_FIRED",_r get "fired"==_expected && {_r get "fired"<=5},[_r get "status",_r get "fired",_r get "quota"]]call _assert;
  [toUpper _role+"_MOVED",_moved && {_distance<16000},_distance]call _assert;
  diag_log format["[ACW][QA] CR_TELEMETRY %1 pos=%2 speed=%3 weapons=%4 ammo=%5 status=%6",_role,getPosATL _b,speed _b,weapons _b,magazinesAmmo _b,_r get "status"];
  [_r get "objects",_r get "groups"]call ACW_fnc_warCleanup;
 }else{[toUpper _role+"_PAYLOAD",false,"no flight"]call _assert;};
 ACW_war set["airFlights",[]];ACW_war set["cruiseBusy",false];ACW_war deleteAt "lastCruise";
}forEach["tu95","tu22"];
ACW_war set["hq",[2000,3000]];
[_testSite,[1,"tu95"]call ACW_fnc_warAssetClass]spawn ACW_fnc_cruiseLaunch;
uiSleep 4;
private _r=ACW_war getOrDefault["lastCruise",createHashMap];
if(count _r>0)then{
 (_r get "bomber")setDamage 1;uiSleep 3;
 ["INTERCEPT",_r get "fired"==0 && {_r get "status"=="INTERCEPTED"},_r get "status"]call _assert;
};
_site set["detected",true];_site set["risk",72];
private _saved=[]call ACW_fnc_warCapture;
["SAVE_RISK",count _saved==13 && {((_saved select 10)findIf{_x select 0==_site get "id" && {_x select 1==72} && {_x select 2}})>=0} && {([_saved]call ACW_fnc_warValidate)select 0}]call _assert;
// Independent incoming missile fixture exercises actual SAM ammunition, launch and closing geometry.
{_x enableSimulationGlobal true;}forEach([_sam,_radar]+crew _sam+crew _radar);
_radar setVehicleRadar 1;
private _shots=ACW_war getOrDefault["interceptorLaunches",0];private _hits=ACW_war getOrDefault["missilesIntercepted",0];
ACW_war set["airFlights",[]];ACW_war set["nextDefence",time+10000];
for "_attempt" from 1 to 3 do{
 private _at=(getPosATL _sam)getPos[3500,45];_at set[2,450];
 private _missile=createVehicle["tu95_Kh65",_at,[],0,"CAN_COLLIDE"];
 _missile setDir(_at getDir getPosATL _sam);_missile setVectorDirAndUp[vectorDir _missile,[0,0,1]];_missile setVelocityModelSpace[0,150,0];
 _missile setMissileTargetPos(getPosASL _sam);
 private _r=createHashMapFromArray[["objects",[]],["groups",[]],["until",time+90],["operation",true],["cruise",true],["projectiles",[_missile]]];
 (ACW_war get "airFlights")pushBack _r;
 private _end=diag_tickTime+65;
 if(isNil "ACW_cruiseMissiles")then{ACW_cruiseMissiles=[];};
 ACW_cruiseMissiles pushBack _missile;
 waitUntil{uiSleep 0.5;isNull _missile || {diag_tickTime>_end}};
 if(!isNull _missile)then{deleteVehicle _missile;};
};
["INTERCEPTOR_FIRED",(ACW_war getOrDefault["interceptorLaunches",0])>_shots,ACW_war getOrDefault["interceptorLaunches",0]]call _assert;
["MISSILE_INTERCEPTED",(ACW_war getOrDefault["missilesIntercepted",0])>_hits,ACW_war getOrDefault["missilesIntercepted",0]]call _assert;
ACW_cruiseQADone=true;
