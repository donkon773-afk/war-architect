/* Ballistic reach of the loaded shell magazines from weapon/magazine config:
   artillery shells fly without drag, so reach is v^2/g at the top charge.
   Weapons without artillery charges (coaxial guns) are ignored. Rocket motors
   are not modelled; 0 means "unknown" and callers keep their default. */
params ["_v"];
private _best=0;
{
 private _turret=_x;private _shells=(_v magazinesTurret _turret) select {_x in getArtilleryAmmo [_v]};
 {
  private _w=configFile >> "CfgWeapons" >> _x;private _charges=[];
  {private _mode=if (_x=="this") then {_w} else {_w >> _x};if (isNumber(_mode >> "artilleryCharge")) then {_charges pushBack getNumber(_mode >> "artilleryCharge");};} forEach getArray(_w >> "modes");
  if (count _charges>0) then {
   private _top=selectMax _charges;
   {
    private _mag=configFile >> "CfgMagazines" >> _x;
    if (getText(configFile >> "CfgAmmo" >> getText(_mag >> "ammo") >> "simulation")=="shotShell") then {
     private _speed=(if (getNumber(_w >> "initSpeed")>0) then {getNumber(_w >> "initSpeed")} else {getNumber(_mag >> "initSpeed")})*_top;
     _best=_best max (_speed*_speed/9.81);
    };
   } forEach _shells;
  };
 } forEach (_v weaponsTurret _turret);
} forEach allTurrets _v;
_best
