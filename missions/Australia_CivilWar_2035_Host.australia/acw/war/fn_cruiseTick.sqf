if(time<(ACW_war getOrDefault["nextExposure",0]))exitWith{};
private _minutes=((time-(ACW_war getOrDefault["lastExposure",time]))/60)max 0 min 2;
ACW_war set["lastExposure",time];ACW_war set["nextExposure",time+60];
private _old=ACW_war getOrDefault["exposure",[]];private _sites=[];private _definitions=[];
{
 if(alive(_x get "object") && {([_x get "pos"]call ACW_fnc_warNearest)get "owner"==0})then{
  _definitions pushBack[_x get "id",_x get "title",_x get "pos",false,_x get "object"];
 };
}forEach((ACW_war get "bases")+(ACW_war get "camps"));
{
 if(_x get "owner"==0 && {_x get "type"in["airport","airstrip","military","base"]})then{
  // Do not double-count a player HQ that occupies the same military site.
  private _pos=_x get "pos";
  if((_definitions findIf{(_x select 2)distance2D _pos<1000})<0)then{
   _definitions pushBack["SECTOR_"+(_x get "id"),_x get "title",_pos,true,objNull];
  };
 };
}forEach(ACW_war get "sectors");
{
 _x params["_id","_title","_pos","_known","_object"];
 private _match=_old select{_x get "id"==_id};
 private _site=if(count _match>0)then{_match select 0}else{createHashMapFromArray[["id",_id],["risk",if(_known)then{15}else{0}],["detected",_known],["intel",if(_known)then{20}else{0}],["reason","Тихая база"]]};
 _site set["title",_title];_site set["pos",+_pos];_site set["object",_object];
 private _sector=[_pos]call ACW_fnc_warNearest;
 private _activity=if(_sector get "contested")then{8}else{0};
 if((vehicles findIf{alive _x && {_x isKindOf "Air"} && {_x distance2D _pos<3000} && {(getPosATL _x select 2)>40} && {(crew _x findIf{side group _x==SIDE_FRIENDLY})>=0}})>=0)then{_activity=_activity+6;};
 _site set["risk",["exposure",[_site get "risk",_activity,_minutes]]call ACW_fnc_warRules];
 private _seen=(allUnits findIf{alive _x && {side group _x==SIDE_ENEMY} && {_x distance2D _pos<2500} && {player distance2D _pos<800 && {(_x knowsAbout player)>1.5} || {!isNull _object && {(_x knowsAbout _object)>1}}}})>=0;
 private _intel=_site getOrDefault["intel",0];
 _site set["intel",((_intel+(if(_seen)then{18}else{0})-_minutes)max 0)min 100];
 if(!(_site get "detected"))then{
  // Off-screen reconnaissance is part of the same explicitly simulated strategic war.
  if(_seen || {(_site get "risk")>=25 && {random 1<(_site get "risk")/400}})then{
   _site set["detected",true];_site set["intel",if(_seen)then{55}else{20}];[format["Разведка: противник установил расположение базы «%1». Её активность повышает риск ракетного удара.",_title],true]call ACW_fnc_warLog;
  };
 };
 _sites pushBack _site;
}forEach _definitions;
ACW_war set["exposure",_sites];
// Player firing is tracked without changing any existing input or third-party handlers.
{
 if(!isNull _x && {!(_x getVariable["ACW_signatureHandler",false])})then{
  _x setVariable["ACW_signatureHandler",true];
  _x addEventHandler["Fired",{
   private _unit=_this select 0;
   if(time>=(_unit getVariable["ACW_signatureNext",0]))then{
    _unit setVariable["ACW_signatureNext",time+30];
    [getPosATL _unit,if(_unit isKindOf "Air")then{15}else{8},"Открытое применение оружия"]call ACW_fnc_warActivity;
   };
  }];
 };
}forEach([player,vehicle player]+(missionNamespace getVariable["ACW_assets",[]]));
if(ACW_victory || {ACW_war getOrDefault["cruiseBusy",false]})exitWith{};
private _candidates=_sites select{
 private _chance=["cruiseChance",[_x get "risk",_x get "detected",(ACW_war get "hq")select 1,(ACW_war get "strength")select 1,time<(ACW_war getOrDefault["cruiseUntil",0]),time<(ACW_war get "suppressedUntil")]]call ACW_fnc_warRules;
 random 1<_chance
};
if(count _candidates==0)exitWith{};
private _rank=[];{_rank pushBack[-(_x get "risk"),_forEachIndex];}forEach _candidates;_rank sort true;
private _site=_candidates select((_rank select 0)select 1);
private _classes=[([1,"tu95"]call ACW_fnc_warAssetClass),([1,"tu22"]call ACW_fnc_warAssetClass)]select{_x!=""};
if(count _classes>0)then{[_site,selectRandom _classes]spawn ACW_fnc_cruiseLaunch;};
