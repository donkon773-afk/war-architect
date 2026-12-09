/* Game balance classes, not claims of real-world interception probability. */
params["_class"];
// Classification is pure per class: compute once, then answer from the cache.
if(isNil "ACW_defenceProfileCache")then{ACW_defenceProfileCache=createHashMap;};
private _cached=ACW_defenceProfileCache get _class;
if(!isNil "_cached")exitWith{_cached};
private _result=call{
private _cfg=configFile>>"CfgVehicles">>_class;
if(!(_class isKindOf "LandVehicle"))exitWith{["",0,0]};
private _name=toLower(_class+" "+getText(_cfg>>"displayName"));
private _compact=(_name splitString " -_")joinString "";
if((['anmpq','antpy','antps','64n6','76n6','91n6','92n6','96l6','30n6','36d6','pookp12']findIf{(_compact find _x)>=0})>=0)exitWith{["radar",0,40000]};
if((_name find "radar")>=0 || {(_name find "рлс")>=0})exitWith{["radar",0,32000]};
if((_compact find "mim104")>=0 || {(_compact find "patriot")>=0})exitWith{["sam",3,34000]};
if((['s300','s400','pooksa10','pooksa20','pooksa21','5p85','9k37','9k317','meads','patriot','nasams','buk','samsystem03','samsystem04']findIf{(_compact find _x)>=0})>=0)exitWith{["sam",3,16000]};
if((['pantsir','pooktor','9k330','9k331','9k332','96k6','sa19','pooksa8','pooksa9','pooksa13','strela','tunguska','samsystem01','samsystem02','roland','rapier']findIf{(_compact find _x)>=0})>=0)exitWith{["sam",2,6000]};
if((_compact find "shilka")>=0 || {(_compact find "zsu")>=0} || {_class isKindOf "StaticAAWeapon"} || {getText(_cfg>>"editorSubcategory")=="EdSubcat_AAs"} || {(_name find "_aa_")>=0})exitWith{["sam",1,2500]};
["",0,0]
};
ACW_defenceProfileCache set[_class,_result];
_result
