/* Naval layer: up to three different armed ship types per side, taken from the loaded mods by the
   ship's own config side, each assigned an anchorage in deep water off a coastal sector that side holds.
   Ships are created by fn_navalTick only while the player is in the region. Not saved: a loaded
   campaign gets fresh ships.                                                                           */
if(!isServer || {isNil "ACW_war"})exitWith{};
{if(!isNull(_x getOrDefault["ship",objNull]))then{private _v=_x get "ship";{_v deleteVehicleCrew _x;}forEach crew _v;deleteVehicle _v;};deleteMarker(_x getOrDefault["marker",""]);}forEach(missionNamespace getVariable["ACW_naval",[]]);
ACW_naval=[];
private _turretWeapons={
 params["_c"];
 private _w=getArray(_c>>"weapons");
 {_w append([_x]call _turretWeapons);}forEach("true"configClasses(_c>>"Turrets"));
 _w
};
// one pass over the ship classes: [score, class, side number, model]
if(isNil "ACW_navalCatalog")then{
 ACW_navalCatalog=[];
 {
  private _cfg=_x;private _class=configName _cfg;
  private _weapons=[_cfg]call _turretWeapons;
  private _aa=0;private _ssm=0;private _guns=0;
  {
   private _mags=getArray(configFile>>"CfgWeapons">>_x>>"magazines");
   if(count _mags>0)then{
    private _ammo=configFile>>"CfgAmmo">>getText(configFile>>"CfgMagazines">>(_mags select 0)>>"ammo");
    if(getText(_ammo>>"simulation")=="shotMissile")then{if(getNumber(_ammo>>"airLock")>0)then{_aa=_aa+1;}else{_ssm=_ssm+1;};}else{_guns=_guns+1;};
   };
  }forEach(_weapons arrayIntersect _weapons);
  if(_aa+_ssm+_guns>=2)then{ACW_navalCatalog pushBack[_aa*100+_ssm*40+_guns*5+((getNumber(_cfg>>"mapSize"))min 150),_class,getNumber(_cfg>>"side"),getText(_cfg>>"model")];};
  if(canSuspend && {_forEachIndex mod 40==0})then{uiSleep 0.001;};
 }forEach("getNumber(_x>>'scope')==2 && {getNumber(_x>>'isUav')==0} && {getNumber(_x>>'side')in[0,1,2]} && {(configName _x)isKindOf 'Ship'}"configClasses(configFile>>"CfgVehicles"));
 ACW_navalCatalog sort false;
};
private _sideNumber={params["_s"];switch _s do{case east:{0};case west:{1};case independent:{2};default{-1}}};
{
 private _owner=_forEachIndex;private _number=[_x]call _sideNumber;
 // three best ships of this side with different hulls
 private _classes=[];private _models=[];
 {
  _x params["_score","_class","_side","_model"];
  if(_side==_number && {count _classes<3} && {!(_model in _models)})then{_classes pushBack _class;_models pushBack _model;};
 }forEach ACW_navalCatalog;
 // anchorages: deep water 1.5-5 km off sectors this side owns, one ship per sector
 private _sectors=((ACW_war get "sectors")select{_x get "owner"==_owner})call BIS_fnc_arrayShuffle;
 {
  private _sector=_x;
  if(count _classes>0)then{
   private _spot=[];
   for "_distance" from 1500 to 5000 step 500 do{
    for "_bearing" from 0 to 330 step 30 do{
     if(count _spot==0)then{
      private _p=(_sector get "pos")getPos[_distance,_bearing];
      if(surfaceIsWater _p && {getTerrainHeightASL _p<-12} && {({!surfaceIsWater(_p getPos[120,_x]) || {getTerrainHeightASL(_p getPos[120,_x])>-8}}count[0,90,180,270])==0})then{_spot=_p;};
     };
    };
   };
   if(count _spot>0)then{
    ACW_naval pushBack(createHashMapFromArray[["owner",_owner],["class",_classes deleteAt 0],["pos",_spot],["sector",_sector get "id"],["title",_sector get "title"],["ship",objNull],["lost",false],["marker",""]]);
   };
  };
 }forEach _sectors;
}forEach[SIDE_FRIENDLY,SIDE_ENEMY];
diag_log format["[ACW][NAVAL] catalogue=%1 planned=%2 %3",count ACW_navalCatalog,count ACW_naval,ACW_naval apply{[_x get "owner",_x get "class",_x get "title"]}];
