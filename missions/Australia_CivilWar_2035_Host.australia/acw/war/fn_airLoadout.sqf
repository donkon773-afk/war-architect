/* Pylon weapons for the job the aircraft is sent on. Compatible magazines only; fixed weapons and the
   payload of the missile bombers stay as they are.
     intercept  air-to-air missiles
     cas/strike guided air-to-ground missiles, bombs, rockets
     sead       anti-radiation missiles on the pylons that take them (up to "seadArmPylons"),
                air-to-air missiles on the rest
     multirole  anything that is a weapon
   An aircraft with no stated role is a fighter: before 2026-11-14 it drew a random role and a random
   magazine for every pylon, so fighters flew with bombs and nothing ever carried the right missile on purpose. */
params["_plane",["_role",""]];
if(!local _plane || {{isPlayer _x}count crew _plane>0})exitWith{false};
if(_role=="")then{_role="intercept";};
private _name=toLower typeOf _plane;
if(_name find "tu22">=0 || {_name find "tu95">=0})exitWith{false};
private _changed=0;private _arms=0;
private _armLimit=ACW_warConfig getOrDefault["seadArmPylons",4];
{
 _x params["_index","_pylon","_turret","_old"];
 // A magazine whose launcher class is not loaded leaves a dead pylon ("unable to create weapon" in the log).
 private _usable=(_plane getCompatiblePylonMagazines _index)select{isClass(configFile>>"CfgWeapons">>getText(configFile>>"CfgMagazines">>_x>>"pylonWeapon"))};
 private _ofKind={
  params["_kinds"];
  _usable select{([getText(configFile>>"CfgMagazines">>_x>>"ammo")]call ACW_fnc_ammoKind)in _kinds}
 };
 private _choices=switch _role do{
  case "intercept":{[["aam"]]call _ofKind};
  case "cas";
  case "strike":{[["agm","bomb","rocket"]]call _ofKind};
  case "sead":{
   private _arm=if(_arms<_armLimit)then{[["arm"]]call _ofKind}else{[]};
   if(count _arm>0)then{_arms=_arms+1;_arm}else{[["aam"]]call _ofKind}
  };
  default{[["aam","agm","arm","bomb","rocket"]]call _ofKind};
 };
 if(count _choices>0)then{_plane setPylonLoadout[_index,selectRandom _choices,false,_turret];_changed=_changed+1;};
}forEach getAllPylonsInfo _plane;
_plane setVariable["ACW_airRole",_role,true];
_plane setVariable["ACW_loadoutChanges",_changed];
_plane setVariable["ACW_armMounted",_arms>0];
_changed>0
