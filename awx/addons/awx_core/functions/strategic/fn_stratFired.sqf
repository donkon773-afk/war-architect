/*
    AWX_fnc_stratFired  (Fired event handler of AWX strategic carriers and launchers)
    Hands every missile/rocket projectile of a vehicle with an active order
    (AWX_stratOrder = [side, target pos, profile, cruise speed, label]) to
    AWX_fnc_stratMissile. Guns and countermeasures of the carrier are ignored.
*/
params ["_v", "_weapon", "_muzzle", "_mode", "_ammo", "_mag", "_p"];
if (isNull _p || {!local _p}) exitWith {};
private _order = _v getVariable ["AWX_stratOrder", []];
if (_order isEqualTo []) exitWith {};
private _sim = getText (configFile >> "CfgAmmo" >> _ammo >> "simulation");
if !(_sim in ["shotMissile", "shotRocket", "shotSubmunitions", "shotShell"]) exitWith {};
_order params ["_side", "_pos", "_profile", "_speed", "_label"];
_v setVariable ["AWX_stratShots", (_v getVariable ["AWX_stratShots", 0]) + 1];
[_p, _v, _side, _pos, _profile, _speed, _label] call AWX_fnc_stratMissile;
