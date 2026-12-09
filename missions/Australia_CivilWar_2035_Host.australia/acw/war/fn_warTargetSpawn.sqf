params ["_target"];
if(!isServer || {_target get "done"} || {_target get "spawned"})exitWith{false};
if(time<(_target getOrDefault["nextSpawn",0]))exitWith{false};
_target set["nextSpawn",time+30];
private _kind=_target get "kind";private _id=_target get "id";
private _objects=[];private _groups=[];
private _count=if(_kind=="mlrs")then{2}else{1};
private _killed=_target get "killed";
for "_index" from 0 to (_count-1)do{
 private _object=objNull;
 if(!(_index in _killed))then{
  private _pos=[_target get "pos",_index*40,70+_index*40,5]call ACW_fnc_safePos;
  if(count _pos==3)then{
   if(_kind in["officer","general"])then{
    private _g=createGroup[SIDE_ENEMY,true];
    _object=_g createUnit[[1,"officer"]call ACW_fnc_warAssetClass,_pos,[],0,"NONE"];removeFromRemainsCollector[_object];
    _object setRank(if(_kind=="general")then{"COLONEL"}else{"MAJOR"});
    _object setUnitPos "UP";_g setBehaviourStrong "AWARE";
    private _wp=_g addWaypoint[_pos,0];_wp setWaypointType "HOLD";_groups pushBack _g;
    _object addAction["Получить документы командования",{
     params["_body","_caller"];
     if(alive _body || {_body getVariable["ACW_searched",false]} || {_caller distance _body>4})exitWith{};
     _body setVariable["ACW_searched",true,true];ACW_intel=ACW_intel+2;[0,0,60,"Получены документы командования: +2 разведданных, +60 ресурса штаба."]call ACW_fnc_warChange;
    },nil,3,true,true,"","!alive _target",4];
   }else{
    if(_kind in["depot","hq"])then{
     _object=createVehicle[if(_kind=="depot")then{"Box_East_AmmoVeh_F"}else{"Land_Communication_F"},_pos,[],0,"NONE"];
     if(!isNull _object && {_kind=="hq"})then{_object allowDamage true;};
    }else{
     private _spawn=[1,[1,_kind]call ACW_fnc_warAssetClass,_pos,[],0]call ACW_fnc_warSpawn;
     _object=(_spawn select 0)param[0,objNull];_groups append(_spawn select 1);
    };
   };
   if(!isNull _object)then{
    _object setVariable["ACW_keyId",_id,true];_object setVariable["ACW_keyIndex",_index];
    _object setVariable["DCW_disable_cache",true];_object enableDynamicSimulation false;
    _object addEventHandler["Killed",{
     params["_object"];
     if(isServer && {!(missionNamespace getVariable["ACW_persistenceBusy",false])})then{
      [_object getVariable["ACW_keyId",""],_object getVariable["ACW_keyIndex",0]]call ACW_fnc_warObjectiveResult;
     };
    }];
   };
  };
 };
 _objects pushBack _object;
};
if((_objects findIf{!isNull _x})<0 && {count _killed<_count})exitWith{false};
_target set["objects",_objects];_target set["groups",_groups];_target set["spawned",true];
if(player distance2D(_target get "pos")<2500)then{
 private _guard=[1,"",_target get "pos",_target get "pos",3]call ACW_fnc_warSpawn;
 _target set["guardsCreated",true];_groups append(_guard select 1);_target set["guards",_guard select 0];_target set["groups",_groups];
};
[]call ACW_fnc_zeusSync;
true
