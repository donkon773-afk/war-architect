/* One battle along an actual ownership boundary. Remote results are strategic simulation;
   near the player, only actual surviving forces / occupation can decide the outcome. */
if(!isServer || {isNil "ACW_war"})exitWith{};
// Surviving nearby forces awaiting cleanup also count against the budget.
if({alive _x && {_x getVariable["ACW_directorEntity",false]}}count allUnits>=70)exitWith{};
private _sectors=ACW_war get "sectors";private _edges=[];
{
 private _from=_x;
 {private _id=_x;private _to=_sectors select{_x get "id"==_id};
  if(count _to>0 && {(_to select 0)get "owner"!=_from get "owner"})then{_edges pushBack[_from,_to select 0];};
 }forEach(_from get "neighbors");
}forEach _sectors;
if(count _edges==0)exitWith{};
private _pressure=["pressure",[(ACW_war get "strength")select 1,time<(ACW_war get "suppressedUntil"),(ACW_war get "hq")select 1]]call ACW_fnc_warRules;
private _owner=if(random 1<(0.5*_pressure))then{1}else{0};
private _available=_edges select{(_x select 0)get "owner"==_owner && {(_x select 0)get "stock">=30} && {!((_x select 1)get "contested")}};
if(count _available==0)exitWith{};
// Prefer a visible front near the player instead of repeatedly resolving distant provinces.
private _near=_available select{player distance2D((_x select 1)get "pos")<9000};
private _edge=selectRandom(if(count _near>0 && {random 1<(ACW_warConfig getOrDefault["nearBattleBias",0.6])})then{_near}else{_available});
_edge params["_from","_to"];
private _pos=_to get "pos";
private _physical=player distance2D _pos<9000;
private _active=ACW_war get "battles";
if(_physical && {count _active>=(ACW_warConfig get "physicalBattleLimit")})exitWith{};
if(((ACW_war get "hq")select _owner)<30)exitWith{};
_from set["stock",(_from get "stock")-30];[_owner,0,-30]call ACW_fnc_warChange;
if(!_physical)exitWith{
 private _strength=ACW_war get "strength";
 private _a=(_strength select _owner)*(if(_owner==1)then{_pressure}else{1});
 private _d=(_strength select(1-_owner))*1.15;
 private _result=["battle",[_a,_d,random 1]]call ACW_fnc_warRules;
 [_owner,-(_result select 1),-10]call ACW_fnc_warChange;[1-_owner,-(_result select 2),-10]call ACW_fnc_warChange;
 if(_result select 0)then{[_to,_owner,"Сводка штаба: бой вне района игрока"]call ACW_fnc_warSectorOwner;}else{[format["Сводка штаба: атака на %1 отбита; потери учтены у обеих армий.",_to get "title"],true]call ACW_fnc_warLog;};
};
private _direction=_pos getDir(_from get "pos");
private _attackPos=[_pos getPos[1100,_direction],0,200,8]call ACW_fnc_safePos;
private _defendPos=[_pos,30,160,8]call ACW_fnc_safePos;
if(count _attackPos!=3 || {count _defendPos!=3})exitWith{[_owner,0,30]call ACW_fnc_warChange;_from set["stock",(_from get "stock")+30];};
private _attack=[_owner,[_owner,"armor"]call ACW_fnc_warAssetClass,_attackPos,_pos,5]call ACW_fnc_warSpawn;
private _defence=[1-_owner,[1-_owner,"armor"]call ACW_fnc_warAssetClass,_defendPos,_pos,4]call ACW_fnc_warSpawn;
// Each physical formation receives one mobile air-defence escort, within the
// existing battle lifecycle and director entity budget.
{
 _x params["_sideOwner","_formation","_origin"];
 private _coverPos=[_origin getPos[180,_direction+90],0,100,8]call ACW_fnc_safePos;
 if(count _coverPos==3)then{
  private _cover=[_sideOwner,[_sideOwner,"mobileAA"]call ACW_fnc_warAssetClass,_coverPos,_origin,0]call ACW_fnc_warSpawn;
  (_formation select 0)append(_cover select 0);
  (_formation select 1)append(_cover select 1);
  private _lead=(_formation select 0)param[0,objNull];
  {private _g=_x;_g setVariable["ACW_escort",_lead];private _wp=[_g,1];_wp setWaypointType "MOVE";}forEach(_cover select 1);
 };
}forEach[[_owner,_attack,_attackPos],[1-_owner,_defence,_defendPos]];
_to set["contested",true];
_active pushBack(createHashMapFromArray[["sector",_to get "id"],["attacker",_owner],["attack",_attack select 0],["defence",_defence select 0],["groups",(_attack select 1)+(_defence select 1)],["started",time],["hold",0]]);
ACW_war set["battles",_active];
[format["Бой с бронетехникой у %1: атакуют %2. Захват определяется реальным боем.",_to get "title",if(_owner==0)then{"союзники"}else{"противники"}],true]call ACW_fnc_warLog;
