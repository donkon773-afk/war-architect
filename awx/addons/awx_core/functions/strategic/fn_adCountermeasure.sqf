/*
    AWX_fnc_adCountermeasure  (Fired handler on an aircraft engaged by AWX air defence)
    Port of tools/campaign-assets/fn_campaignCountermeasure.sqf: when the aircraft
    releases flares/chaff, every local AWX missile guiding on it may lose the lock with
    AWX_fnc_cmChance (range-dependent, halved for radar-supported launches). The engine's
    own flare logic still applies independently. One roll per release burst (1 s).
*/
params ["_plane", "_weapon", "_muzzle", "_mode", "_ammo", "_mag"];
private _name = toLowerANSI _mag;
private _cm = getText (configFile >> "CfgAmmo" >> _ammo >> "simulation") == "shotCM" || {(_name find "flare") >= 0} || {(_name find "chaff") >= 0} || {(_name find "countermeasure") >= 0};
if (!_cm || {time - (_plane getVariable ["AWX_cmAt", -10]) < 1}) exitWith {};
_plane setVariable ["AWX_cmAt", time];
if (isNil "AWX_adMissiles") exitWith {};
AWX_adMissiles = AWX_adMissiles select { alive (_x select 0) };
{
    _x params ["_m", "_launcher", "_target"];
    if (_target == _plane && {local _m} && {(missileTarget _m) == _plane}) then {
        private _chance = [_launcher distance _plane, _launcher getVariable ["AWX_adRadarSupported", false]] call AWX_fnc_cmChance;
        if (random 1 < _chance) then {
            _m setMissileTarget objNull;
            _m setVariable ["AWX_cmBroken", true];
            ["ad: countermeasure of %1 broke the lock of a %2 missile (chance %3)", typeOf _plane, typeOf _launcher, _chance toFixed 2] call AWX_fnc_log;
        };
    };
} forEach AWX_adMissiles;
