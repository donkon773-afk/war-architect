/* A loadout read from a class config (not from a live unit) arrives with weapons but, for many mod
   classes, without loaded or spare magazines: the squad started the campaign unable to fire.
   Give the unit the magazines its class lists and make sure every carried weapon is loaded.          */
params ["_unit",["_class",""]];
if (isNull _unit) exitWith {false};
if (_class == "") then {_class = typeOf _unit;};
private _cfg = configFile >> "CfgVehicles" >> _class;
// 1. magazines the class itself lists (rifle magazines, grenades, smoke ...), up to the listed amount
private _want = getArray (_cfg >> "magazines");
private _carried = (magazines _unit) apply {toLower _x};
{
 private _mag = _x;private _key = toLower _mag;
 private _missing = ({toLower _x == _key} count _want) - ({_x == _key} count _carried);
 for "_i" from 1 to _missing do {if (_unit canAdd _mag) then {_unit addMagazine _mag;};};
} forEach (_want arrayIntersect _want);
// 2. every weapon in hand: one magazine in the weapon and a sensible reserve
{
 _x params ["_weapon","_reserve"];
 if (_weapon != "") then {
  private _compatible = compatibleMagazines _weapon;
  if (count _compatible > 0) then {
   private _lower = _compatible apply {toLower _x};
   private _preferred = _want select {toLower _x in _lower};
   private _mag = if (count _preferred > 0) then {_preferred select 0} else {_compatible select 0};
   private _loaded = switch _weapon do {
    case (primaryWeapon _unit): {primaryWeaponMagazine _unit};
    case (handgunWeapon _unit): {handgunMagazine _unit};
    default {secondaryWeaponMagazine _unit};
   };
   if (count _loaded == 0) then {_unit addWeaponItem [_weapon,_mag,true];};
   private _spare = {toLower _x in _lower} count (magazines _unit);
   for "_i" from 1 to (_reserve - _spare) do {if (_unit canAdd _mag) then {_unit addMagazine _mag;};};
  };
 };
} forEach [[primaryWeapon _unit,6],[handgunWeapon _unit,2],[secondaryWeapon _unit,1]];
true
