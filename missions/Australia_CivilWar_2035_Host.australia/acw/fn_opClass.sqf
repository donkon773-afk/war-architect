/* Role -> class for operation objects, taken from the selected enemy faction where it has one. */
params["_role"];
if(isNil "ACW_opClassCache")then{ACW_opClassCache=createHashMap;};
if(_role=="friendly")exitWith{selectRandom ACW_friendlyInfantry};
private _hit=ACW_opClassCache get _role;
if(!isNil "_hit")exitWith{_hit};
private _pool=(missionNamespace getVariable["ACW_factionPools",createHashMap])getOrDefault[FACTION_ENEMY,[]];
private _pick={
 params["_filter","_fallback"];
 private _candidates=_pool select _filter;
 if(count _candidates>0)then{selectRandom _candidates}else{_fallback}
};
private _result=switch _role do{
 case "heli":{[{_x isKindOf "Helicopter" && {getNumber(configFile>>"CfgVehicles">>_x>>"isUav")==0}},"O_Heli_Light_02_dynamicLoadout_F"]call _pick};
 case "uav":{[{_x isKindOf "Plane" && {getNumber(configFile>>"CfgVehicles">>_x>>"isUav")==1}},"O_UAV_02_dynamicLoadout_F"]call _pick};
 case "fuel":{[{_x isKindOf "Truck_F" && {getNumber(configFile>>"CfgVehicles">>_x>>"transportFuel")>0}},"O_Truck_03_fuel_F"]call _pick};
 case "truck":{[{_x isKindOf "Truck_F"},"O_Truck_03_transport_F"]call _pick};
 case "car":{[FACTION_ENEMY,"car","O_MRAP_02_hmg_F"]call ACW_fnc_factionClass};
 case "ammo":{"Box_East_AmmoVeh_F"};
 case "armor":{ACW_enemyArmor};
 case "aa":{ACW_enemyAA};
 case "plane":{ACW_enemyPlane};
 case "officer":{ACW_officerClass};
 case "civ":{ACW_civilianClass};
 default{
  // fighter, artillery, mlrs, mortar, radar, sam ... come from the campaign's own asset picker
  private _class=[1,_role]call ACW_fnc_warAssetClass;
  if(_class isEqualType "" && {isClass(configFile>>"CfgVehicles">>_class)})then{_class}else{ACW_enemyArmor}
 };
};
ACW_opClassCache set[_role,_result];
_result
