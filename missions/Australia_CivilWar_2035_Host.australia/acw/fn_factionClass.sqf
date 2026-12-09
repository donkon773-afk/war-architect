/* Resolve a role from the selected faction, retaining a usable fallback for factions
   without aircraft/support assets. The cache is rebuilt after the startup dialog. */
params ["_faction","_role","_fallback"];
private _key=_faction+":"+_role;
private _cached=ACW_factionCache get _key;
if(!isNil "_cached")exitWith{_cached};
if(isNil "ACW_factionPools")then{ACW_factionPools=createHashMap;};
if(isNil{ACW_factionPools get _faction})then{
 private _pool=((format["getNumber(_x >> 'scope')==2 && {getText(_x >> 'faction')==%1}",str _faction])configClasses(configFile>>"CfgVehicles"))apply{configName _x};
 ACW_factionPools set[_faction,_pool];
};
private _candidates=(ACW_factionPools get _faction)select {
 private _cfg=configFile>>"CfgVehicles">>_x;
 private _name=toLower _x;
 getText(_cfg>>"faction")==_faction && {!(_x isKindOf "CAManBase") || {[_x]call ACW_fnc_unitClassAllowed}} && {
  switch _role do {
   case "rifle":{_x isKindOf "CAManBase" && {getText(_cfg>>"simulation")=="soldier"}};
   case "medic":{_x isKindOf "CAManBase" && {getNumber(_cfg>>"attendant")==1}};
   case "engineer":{_x isKindOf "CAManBase" && {getNumber(_cfg>>"engineer")==1}};
   case "officer":{_x isKindOf "CAManBase" && {(_name find "officer")>=0 || {(_name find "commander")>=0} || {(_name find "_tl")>=0}}};
   case "pilot":{_x isKindOf "CAManBase" && {(_name find "pilot")>=0 || {(_name find "helicrew")>=0}}};
   case "truck":{_x isKindOf "Truck_F"};
   case "car":{_x isKindOf "Car" && {!(_x isKindOf "Truck_F")} && {getNumber(_cfg>>"transportSoldier")>=3}};
   case "armor":{_x isKindOf "Tank" || {_x isKindOf "Wheeled_APC_F"}};
   case "aa":{(_x isKindOf "LandVehicle") && {!(_x isKindOf "StaticWeapon")} && {getText(_cfg>>"editorSubcategory")=="EdSubcat_AAs" || {(_name find "_aa")>=0} || {(_name find "antiair")>=0}}};
   case "staticAA":{_x isKindOf "StaticAAWeapon"};
   case "plane":{_x isKindOf "Plane" && {getNumber(_cfg>>"isUav")==0}};
   default {false};
  }
 }
};
private _selected=if(count _candidates>0)then{selectRandom _candidates}else{_fallback};
ACW_factionCache set[_key,_selected];
_selected
