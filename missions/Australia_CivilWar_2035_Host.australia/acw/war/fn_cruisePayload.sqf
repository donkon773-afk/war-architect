/* Only compatible conventional cruise pylons. Never nuclear Kh-55, invented magazines or UI CALCM. */
params["_plane",["_quota",5]];
private _remaining=(floor _quota)max 1 min 5;private _loaded=0;private _weapons=[];
private _pylons=getPylonMagazines _plane;
// Pook Tu carriers have a separate bombardier. fireAtTarget uses the primary gunner.
private _turret=[-1];
if(!isNull gunner _plane)then{private _seat=(fullCrew[_plane,"",true])select{_x select 0==gunner _plane};if(count _seat>0)then{_turret=(_seat select 0)select 3;};};
_plane setVariable["ACW_cruiseTurret",_turret];
{_plane setPylonLoadOut[_forEachIndex+1,"",true];}forEach _pylons;
{
 private _index=_forEachIndex+1;
 private _compatible=_plane getCompatiblePylonMagazines _index;
 private _allowed=_compatible select{
  private _m=configFile>>"CfgMagazines">>_x;private _ammo=configFile>>"CfgAmmo">>getText(_m>>"ammo");
  private _name=toLower(_x+" "+getText(_m>>"displayName")+" "+getText(_m>>"descriptionShort"));
  getText(_ammo>>"simulation")=="shotMissile" && {"Cruise"in getArray(_ammo>>"flightProfiles")} &&
  {(_name find "kh65")>=0 || {(_name find "kh101")>=0} || {(_name find "kh22")>=0}} &&
  {(_name find "nuclear")<0} && {(_name find "kh55")<0} && {getText(_m>>"pylonWeapon")!=""}
 };
 if(_remaining>0 && {count _allowed>0})then{
  private _rank=_allowed apply{[-getNumber(configFile>>"CfgMagazines">>_x>>"count"),_x]};_rank sort true;
  private _mag=(_rank select 0)select 1;private _number=_remaining min getNumber(configFile>>"CfgMagazines">>_mag>>"count");
  if(_plane setPylonLoadOut[_index,_mag,false,_turret])then{
   _plane setAmmoOnPylon[_index,_number];_remaining=_remaining-_number;_loaded=_loaded+_number;
   _weapons pushBackUnique getText(configFile>>"CfgMagazines">>_mag>>"pylonWeapon");
  };
 };
}forEach _pylons;
[_loaded,_weapons]
