private _v=_this;
if (!local _v || {_v getVariable ["NeroMS_atacmsLoadout",false]}) exitWith {};
_v setVariable ["NeroMS_atacmsLoadout",true,true];
// M39 uses the inherited RHS launcher; M39A1 uses its guided RHS launcher.
// HIMARS carries these as a turret magazine, not a pylon magazine.
private _m39a1=typeOf _v=="WA_M142_ATACMS_M39A1";
private _weapon=if (_m39a1) then {"WA_rhs_weap_atacms_guided"} else {"rhs_weap_atacms"};
private _mag=if (_m39a1) then {"rhs_mag_mgm140b_1"} else {"rhs_mag_mgm140a_1"};
private _obsoleteWeapons=if (_m39a1) then {["rhs_weap_atacms","rhs_weap_atacms_guided"]} else {["rhs_weap_atacms_guided","WA_rhs_weap_atacms_guided"]};
{if (_x in (_v weaponsTurret [0])) then {_v removeWeaponTurret [_x,[0]];};} forEach _obsoleteWeapons;
if !(_weapon in (_v weaponsTurret [0])) then {_v addWeaponTurret [_weapon,[0]];};
private _loaded=+(_v magazinesTurret [0]);
{if (_x!=_mag) then {_v removeMagazinesTurret [_x,[0]];};} forEach _loaded;
if !(_mag in (_v magazinesTurret [0])) then {_v addMagazineTurret [_mag,[0],1];};
diag_log format ["[NeroMS] ATACMS loadout class=%1 weapon=%2 magazine=%3 preloaded=%4",typeOf _v,_weapon,_mag,_mag in _loaded];
