if(!isServer || {isNil "ACW_war"} || {missionNamespace getVariable["ACW_persistenceBusy",false]})exitWith{};
if(time<(ACW_war get "nextTick"))exitWith{};
ACW_war set["nextTick",time+(ACW_warConfig get "tick")];
private _sectors=ACW_war get "sectors";
// Original DCW skirmishes feed the same loss ledger, without disabling their cache.
{if(alive _x && {!isPlayer _x} && {side group _x in[SIDE_FRIENDLY,SIDE_ENEMY]} && {!(_x getVariable["ACW_lossHandler",false])})then{
 private _cached=_x getVariable["DCW_disable_cache",false];
 [_x,if(side group _x==SIDE_FRIENDLY)then{0}else{1},0.04]call ACW_fnc_warTrack;
 _x setVariable["DCW_disable_cache",_cached];
};}forEach allUnits;
private _units=allUnits select{alive _x && {!captive _x} && {side group _x in[SIDE_FRIENDLY,SIDE_ENEMY]} && {!(vehicle _x isKindOf "Air") || {(getPosATL vehicle _x select 2)<4}}};
private _occupied=0;
{if(_x get "garrisonReady")then{_occupied=_occupied+1;};}forEach _sectors;
{
 private _sector=_x;private _pos=_sector get "pos";
 private _distance=player distance2D _pos;
 if(_distance<2500 && {!(_sector get "garrisonReady")} && {_occupied<(ACW_warConfig get "sectorGarrisonLimit")} && {time>=(_sector get "nextGarrison")})then{
  private _owner=_sector get "owner";
  private _spawn=[_owner,"",_pos,[],4]call ACW_fnc_warSpawn;
  _sector set["units",_spawn select 0];_sector set["groups",_spawn select 1];_sector set["garrisonReady",true];_occupied=_occupied+1;
 };
 if(_distance>4500 && {_sector get "garrisonReady"} && {!(_sector get "contested")})then{
  [_sector get "units",_sector get "groups"]call ACW_fnc_warCleanup;
  _sector set["units",[]];_sector set["groups",[]];_sector set["garrisonReady",false];_sector set["nextGarrison",time+180];
 };
 if(_distance<4500 || {_sector get "contested"})then{
  private _near=_units select{_x distance2D _pos<420};
  private _friendly={side group _x==SIDE_FRIENDLY}count _near;
  private _enemy={side group _x==SIDE_ENEMY}count _near;
  private _owner=_sector get "owner";
  private _meter=["capture",[_sector get "capture",_friendly,_enemy,ACW_warConfig get "tick"]]call ACW_fnc_warRules;
  if((_owner==0 && {_friendly>0}) || {_owner==1 && {_enemy>0}} || {_friendly==0 && {_enemy==0}})then{_meter=0;};
  _sector set["capture",_meter];
  if(_meter>=60 && {_owner!=0})then{[_sector,0,"Район занят и удержан"]call ACW_fnc_warSectorOwner;};
  if(_meter<=-60 && {_owner!=1})then{[_sector,1,"Район занят и удержан"]call ACW_fnc_warSectorOwner;};
 };
}forEach _sectors;
private _battles=[];
{
 private _battle=_x;private _sector=(_sectors select{_x get "id"==_battle get "sector"})select 0;
 private _a=(_battle get "attack")select{alive _x && {_x isKindOf "CAManBase"}};
 private _d=(_battle get "defence")select{alive _x && {_x isKindOf "CAManBase"}};
 // The occupation loop above already requires sixty seconds and counts all defenders,
 // including DCW garrisons and key-object guards outside this battle's private group.
 private _won=(_sector get "owner")==(_battle get "attacker") && {(_a findIf{_x distance2D(_sector get "pos")<420})>=0};
 private _done=count _a==0 || {_won};
 if(_done)then{
  if(_won)then{[format["Бой с бронетехникой у %1 завершён захватом района.",_sector get "title"],true]call ACW_fnc_warLog;}else{[format["Атака у %1 отбита.",_sector get "title"],true]call ACW_fnc_warLog;};
  _sector set["contested",false];
  [_battle get "attack",_battle get "defence",_battle get "groups"]spawn{
   params["_a","_d","_groups"];sleep 180;
   private _all=_a+_d;
   waitUntil{sleep 20;(_all findIf{!isNull _x && {player distance2D _x<2000}})<0};
   [_all,_groups]call ACW_fnc_warCleanup;
  };
 }else{
  if(time-(_battle get "started")>1200 && {player distance2D(_sector get "pos")>5000})then{
   [(_battle get "attack")+(_battle get "defence"),_battle get "groups"]call ACW_fnc_warCleanup;_sector set["contested",false];
   [format["Бой у %1 прекратился без смены контроля. Учтены фактические потери.",_sector get "title"],true]call ACW_fnc_warLog;
  }else{_battles pushBack _battle;};
 };
}forEach(ACW_war get "battles");
ACW_war set["battles",_battles];
{
 private _target=_x;
 if(!(_target get "done"))then{
  private _range=if(vehicle player isKindOf "Air")then{14000}else{6500};
  if(player distance2D(_target get "pos")<_range || {_target getOrDefault["pinned",false]})then{
   if(_target get "spawned")then{
    private _lost=-1;private _objs=_target get "objects";
    for "_j" from 0 to(count _objs-1)do{if(isNull(_objs select _j) && {!(_j in(_target get "killed"))})exitWith{_lost=_j;};};
    if(_lost>=0)then{[(_target get "objects")+(_target getOrDefault["guards",[]]),_target get "groups"]call ACW_fnc_warCleanup;_target set["spawned",false];_target set["guardsCreated",false];};
   };
   [_target]call ACW_fnc_warTargetSpawn;
   if(_target get "spawned" && {player distance2D(_target get "pos")<2500} && {!(_target getOrDefault["guardsCreated",false])})then{
    private _guard=[1,"",_target get "pos",_target get "pos",3]call ACW_fnc_warSpawn;
    (_target get "groups")append(_guard select 1);_target set["guards",_guard select 0];_target set["guardsCreated",true];
   };
  }else{
   if(_target get "spawned" && {player distance2D(_target get "pos")>18000})then{
    [(_target get "objects")+(_target getOrDefault["guards",[]]),_target get "groups"]call ACW_fnc_warCleanup;
    _target set["objects",[]];_target set["groups",[]];_target set["guards",[]];_target set["spawned",false];_target set["guardsCreated",false];
   };
  };
 };
}forEach(ACW_war get "targets");
// Reconcile regional ownership into DCW's original local population layer between its passes.
if(!(missionNamespace getVariable["IN_MARKERS_LOOP",true]) && {count(missionNamespace getVariable["MARKERS",[]])>0})then{
 private _dirty=_sectors select{_x getOrDefault["nativeDirty",true]};
 if(count _dirty>0)then{
  {
   private _native=_x;private _s=[_native select 1]call ACW_fnc_warNearest;
   if(_s in _dirty && {!((_native select 12)in["humanitary","massacred"])})then{
    private _friendly=_s get "owner"==0;
    _native set[12,if(_friendly)then{"secured"}else{"bastion"}];
    _native set[13,if(_friendly)then{75}else{20}];_native set[3,false];
    private _counts=_native select 6;
    _counts set[2,if(_friendly)then{0}else{4}];_counts set[9,if(_friendly)then{3}else{0}];
    _native set[6,_counts];MARKERS set[_forEachIndex,_native];
    (_native select 0)setMarkerColor(if(_friendly)then{"ColorWEST"}else{"ColorEAST"});
   };
  }forEach MARKERS;
  {_x set["nativeDirty",false];}forEach _dirty;
 };
};
if(time>=(ACW_war get "nextIncome"))then{
 ACW_war set["nextIncome",time+60];
 {
  private _owner=_x;private _owned=_sectors select{_x get "owner"==_owner};
  [_owner,0,4*count _owned]call ACW_fnc_warChange;
  {if(!(_x get "contested") && {(_x get "stock")<750} && {((ACW_war get "hq")select _owner)>=10})then{_x set["stock",((_x get "stock")+10)min 750];[_owner,0,-10]call ACW_fnc_warChange;};}forEach _owned;
 }forEach[0,1];
};
if(time>=(ACW_war get "nextStrategic") && {!ACW_victory})then{
 ACW_war set["nextStrategic",time+(ACW_warConfig get "strategicInterval")];[]call ACW_fnc_warBattle;
};
[]call ACW_fnc_warAirTick;
[]call ACW_fnc_warConvoyTick;
[]call ACW_fnc_navalTick;
[]call ACW_fnc_cruiseTick;
[]call ACW_fnc_defenceTick;
[]call ACW_fnc_samSupplyTick;
[]call ACW_fnc_logisticsTick;
[]call ACW_fnc_warRefresh;
private _hvt=(ACW_war get "targets")select{_x get "kind"in["officer","general"]};
private _keys=(ACW_war get "targets")-_hvt;
if(!ACW_victory && {["victory",[ACW_war get "control",(ACW_war get "strength")select 1,_hvt apply{_x get "done"},_keys apply{_x get "done"},ACW_warConfig get "controlRequired",ACW_warConfig get "exhaustRequired"]]call ACW_fnc_warRules})then{
 ACW_victory=true;
 ["Все ключевые цели уничтожены. Союзники обеспечили превосходство на карте. Кампания завершена.",true]call ACW_fnc_warLog;
 []spawn{sleep 8;["ACW_Victory",true,5]call BIS_fnc_endMission;};
};
