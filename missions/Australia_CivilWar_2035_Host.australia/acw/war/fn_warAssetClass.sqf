/* Resolve actual loaded classes. Named bombers never silently turn into other aircraft. */
params ["_owner","_role"];
if(isNil "ACW_warClassCache")then{ACW_warClassCache=createHashMap;};
// The pool is always the complete list of public classes, so an answer stays valid when the shop catalog
// finishes loading. With the catalog version in the key every role was scanned twice, inside the campaign loop.
private _key=str[_owner,_role];
private _cached=ACW_warClassCache get _key;
if(!isNil "_cached")exitWith{if(_cached isEqualType [])then{selectRandom _cached}else{_cached}};
private _side=[SIDE_FRIENDLY,SIDE_ENEMY]select _owner;
private _faction=[FACTION_FRIENDLY,FACTION_ENEMY]select _owner;
if(_faction=="")then{_faction=FACTION_PLAYER;};
private _prefix=switch _side do{case west:{"B"};case east:{"O"};default{"I"}};
private _fallback=switch _role do{
 case "infantry":{[ACW_friendlyInfantry,ACW_enemyInfantry]select _owner select 0};
 case "officer":{[ACW_friendlyInfantry,ACW_enemyInfantry]select _owner select 0};
 case "armor":{switch _side do{case west:{"B_MBT_01_cannon_F"};case east:{"O_MBT_02_cannon_F"};default{"I_MBT_03_cannon_F"}}};
 case "truck":{_prefix+"_Truck_02_ammo_F"};
 case "fighter":{switch _side do{case west:{"B_Plane_Fighter_01_F"};case east:{"O_Plane_Fighter_02_F"};default{"I_Plane_Fighter_04_F"}}};
 case "cas":{switch _side do{case west:{"B_Plane_CAS_01_dynamicLoadout_F"};case east:{"O_Plane_CAS_02_dynamicLoadout_F"};default{"I_Plane_Fighter_03_dynamicLoadout_F"}}};
 case "sam":{if(_side==east)then{"O_SAM_System_04_F"}else{"B_SAM_System_03_F"}};
 case "mobileAA":{if(_side==east)then{"O_APC_Tracked_02_AA_F"}else{"B_APC_Tracked_01_AA_F"}};
 case "radar":{if(_side==east)then{"O_Radar_System_02_F"}else{"B_Radar_System_01_F"}};
 case "mortar":{_prefix+"_Mortar_01_F"};
 case "artillery":{if(_side==east)then{"O_MBT_02_arty_F"}else{"B_MBT_01_arty_F"}};
 case "mlrs":{"B_MBT_01_mlrs_F"};
 default {""};
};
if(_role=="truck" && {_side==west})then{_fallback="B_Truck_01_ammo_F";};
private _pool=missionNamespace getVariable["ACW_publicVehicles",[]];
if(count _pool==0)then{_pool=("getNumber(_x >> 'scope')==2"configClasses(configFile>>"CfgVehicles"))apply{configName _x};ACW_publicVehicles=_pool;};
// Scan only the classes of the kind this role can be: a few thousand names instead of every public class.
private _base=switch _role do{case "infantry";case "officer":{"CAManBase"};case "armor":{"Tank"};case "truck":{"Truck_F"};case "fighter";case "cas";case "sead";case "tu22";case "tu95":{"Plane"};case "mortar":{"StaticMortar"};default{"LandVehicle"}};
if(isNil "ACW_warPoolByKind")then{ACW_warPoolByKind=createHashMap;};
private _poolKey=_base+str count _pool;
private _kindPool=ACW_warPoolByKind get _poolKey;
if(isNil "_kindPool")then{_kindPool=_pool select{_x isKindOf _base};ACW_warPoolByKind set[_poolKey,_kindPool];};
private _preferred=[];private _sameSide=[];private _named=[];
{
 private _class=_x;private _cfg=configFile>>"CfgVehicles">>_class;
 private _name=toLower(_class+" "+getText(_cfg>>"displayName"));
 private _compact=(_name splitString " -_")joinString "";
 private _matches=switch _role do{
  case "infantry":{_class isKindOf "CAManBase" && {[_class]call ACW_fnc_unitClassAllowed}};
  case "officer":{_class isKindOf "CAManBase" && {[_class]call ACW_fnc_unitClassAllowed} && {(_name find "officer")>=0 || {(_name find "general")>=0} || {(_name find "commander")>=0}}};
  case "armor":{_class isKindOf "Tank" && {getNumber(_cfg>>"isUav")==0} && {getNumber(_cfg>>"armor")>=150} && {getNumber(_cfg>>"artilleryScanner")==0} && {getText(_cfg>>"editorSubcategory")!="EdSubcat_AAs"}};
  case "truck":{_class isKindOf "Truck_F" && {getNumber(_cfg>>"transportAmmo")>0 || {getNumber(_cfg>>"transportRepair")>0} || {getNumber(_cfg>>"transportFuel")>0}}};
  case "fighter":{_class isKindOf "Plane" && {getNumber(_cfg>>"isUav")==0} && {(_name find "fighter")>=0 || {(_name find "f-16")>=0} || {(_name find "mig")>=0} || {(_name find "su-27")>=0} || {(_name find "su-35")>=0} || {(_name find "f/a")>=0}}};
  case "cas":{_class isKindOf "Plane" && {"CAS_Bombing" in getArray(_cfg>>"availableForSupportTypes")}};
  case "sead":{_class isKindOf "Plane" && {getNumber(_cfg>>"isUav")==0} && {[_class]call ACW_fnc_armCapable}};
  case "tu22":{_class isKindOf "Plane" && {(_compact find "tu22")>=0 || {(_compact find "ту22")>=0}}};
  case "tu95":{_class isKindOf "Plane" && {(_compact find "tu95")>=0 || {(_compact find "ту95")>=0}}};
  case "sam":{private _p=[_class]call ACW_fnc_defenceProfile;(_p select 0)=="sam" && {(_p select 1)>=2}};
  case "mobileAA":{_class isKindOf "LandVehicle" && {!(_class isKindOf "StaticWeapon")} && {getNumber(_cfg>>"maxSpeed")>20} && {getNumber(_cfg>>"isUav")==0} && {getText(_cfg>>"editorSubcategory")=="EdSubcat_AAs" || {(["strela","sa8","sa9","sa13","9k35","9k37","9k317","9k33","96k6","pooktor","osa"]findIf{_compact find _x>=0})>=0} || {(_compact find "shilka")>=0} || {(_compact find "tunguska")>=0} || {(_compact find "pantsir")>=0}}};
  case "radar":{([_class]call ACW_fnc_defenceProfile)select 0=="radar"};
  case "mortar":{_class isKindOf "StaticMortar"};
  case "mlrs":{_class isKindOf "LandVehicle" && {getNumber(_cfg>>"artilleryScanner")>0} && {(_name find "mlrs")>=0 || {(_name find "grad")>=0} || {(_name find "himars")>=0} || {(_name find "m270")>=0} || {(_name find "rm70")>=0}}};
  case "artillery":{_class isKindOf "LandVehicle" && {!(_class isKindOf "StaticMortar")} && {getNumber(_cfg>>"artilleryScanner")>0} && {(_name find "mlrs")<0} && {(_name find "grad")<0}};
  default {false};
 };
 if(_matches && {_role in["sam","mobileAA"]})then{
  private _hasAA=false;
  private _scan={params["_node"];{private _ammo=configFile>>"CfgAmmo">>getText(configFile>>"CfgMagazines">>_x>>"ammo");if(getText(_ammo>>"simulation")=="shotMissile" && {getNumber(_ammo>>"airLock")>0})then{_hasAA=true;};}forEach getArray(_node>>"magazines");{[_x]call _scan;}forEach("true"configClasses(_node>>"Turrets"));};
  [_cfg]call _scan;_matches=_hasAA;
 };
 if(_matches)then{
  if(getText(_cfg>>"faction")==_faction)then{_preferred pushBack _class;};
  if(getNumber(_cfg>>"side")==([east,west,independent,civilian]find _side))then{_sameSide pushBack _class;};
  if(_role in["tu22","tu95"])then{_named pushBack _class;};
 };
}forEach _kindPool;
private _result=if(_role in["tu22","tu95"])then{if(count _preferred>0)then{_preferred select 0}else{if(count _sameSide>0)then{_sameSide select 0}else{_named param[0,""]}}}else{if(count _preferred>0)then{selectRandom _preferred}else{if(isClass(configFile>>"CfgVehicles">>_fallback))then{_fallback}else{_sameSide param[0,""]}}};
if(_role in["sam","mobileAA","radar"])then{
 private _modded=_sameSide select{toLower _x find "pook"==0 || {toLower _x find "e22_"==0}};
 if(count _modded>0)then{_result=selectRandom _modded;};
};
if(_role in["fighter","cas","sead"])then{
 private _variants=if(count _preferred>0)then{_preferred}else{if(count _sameSide>0)then{_sameSide}else{[_result]}};
 ACW_warClassCache set[_key,_variants];_result=selectRandom _variants;
}else{ACW_warClassCache set[_key,_result];};

_result
