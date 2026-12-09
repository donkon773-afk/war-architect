/*
    AWX_fnc_adEngage  (where the launcher is local)
    Port of tools/campaign-assets/fn_campaignMissileEngage.sqf: real-magazine launch
    assistance for an AI SAM. Picks a loaded, compatible air-to-air-capable missile on a
    local AI turret, turns the operator on the target (reveal 4 + doTarget) and fires
    with fireAtTarget once the launch envelope (AWX_fnc_missileGate) is met.

    AWX differences: the maximum is the AWX limit (real missile range when radar-linked,
    otherwise the own visual envelope) instead of a generated magazine's lock distance;
    a radar-supported target starts with a 2 s aim credit (fires immediately, no wait for
    own acquisition) and needs terrain line of sight instead of visual contact.

    Arguments: 0 <OBJECT> launcher, 1 <OBJECT> target, 2 <NUMBER> limit m, 3 <BOOL> radar-supported
    Return: <BOOL> launch accepted
*/
params ["_v", "_target", ["_limit", 4000], ["_external", false]];
if (!local _v || {!alive _v} || {!alive _target} || {!canFire _v}) exitWith { false };
if (((crew _v) findIf { isPlayer _x }) >= 0) exitWith { false };
if (unitIsUAV _v && {!isAutonomous _v}) exitWith { false };
private _side = _v getVariable ["AWX_adSide", side group effectiveCommander _v];
if !([_side, _target] call AWX_fnc_adIFF) exitWith { false };
if ((_v getVariable ["AWX_adAim", objNull]) != _target) then {
    _v setVariable ["AWX_adAim", _target];
    _v setVariable ["AWX_adAimAt", if (_external) then { time - 2 } else { time }];
};
private _range = _v distance _target;
private _choices = [];
{
    _x params ["_mag", "_path", "_rounds"];
    if (_rounds > 0 && {_v turretLocal _path}) then {
        private _a = configFile >> "CfgAmmo" >> getText (configFile >> "CfgMagazines" >> _mag >> "ammo");
        private _locks = getNumber (_a >> "weaponLockSystem");
        if (isText (_a >> "weaponLockSystem")) then { _locks = 0; { _locks = _locks + parseNumber _x } forEach ((getText (_a >> "weaponLockSystem")) splitString "+ ") };
        private _arm = isClass (_a >> "Components" >> "SensorsManagerComponent" >> "Components" >> "AntiRadiationSensorComponent");
        if (getText (_a >> "simulation") == "shotMissile" && {[true, getNumber (_a >> "airLock"), getNumber (_a >> "manualControl") > 0, getNumber (_a >> "laserLock") > 0, _locks, _arm, isVehicleRadarOn _target] call AWX_fnc_missileCompatible}) then {
            private _minimum = (getNumber (_a >> "missileLockMinDistance")) max 100;
            private _op = if (_path isEqualTo [-1]) then { driver _v } else { _v turretUnit _path };
            if (alive _op && {local _op} && {!isPlayer _op} && {_range >= _minimum} && {_range <= _limit}) then {
                {
                    private _weapon = _x;
                    private _loaded = weaponState [_v, _path, _weapon];
                    if (_mag in getArray (configFile >> "CfgWeapons" >> _weapon >> "magazines") || {count _loaded >= 7 && {(_loaded select 3) == _mag}}) then {
                        if ((_v currentWeaponTurret _path) != _weapon) then { _v selectWeaponTurret [_weapon, _path] };
                        _loaded = weaponState [_v, _path, _weapon];
                        if (count _loaded >= 7 && {(_loaded select 3) == _mag} && {(_loaded select 4) > 0}) then { _choices pushBack [_weapon, _path, _op, _a, _minimum] };
                    };
                } forEach (_v weaponsTurret _path);
            };
        };
    };
} forEach magazinesAllTurrets [_v, true];

if (_choices isEqualTo []) exitWith {
    if (time - (_v getVariable ["AWX_adNoWeaponAt", -100]) > 30) then {
        _v setVariable ["AWX_adNoWeaponAt", time];
        ["ad: %1 has no compatible loaded missile for %2 at %3 m", typeOf _v, typeOf _target, round _range] call AWX_fnc_log;
    };
    false
};
(_choices select 0) params ["_weapon", "_path", "_op", "_a", "_minimum"];
_op reveal [_target, 4];
_op doTarget _target;
private _state = weaponState [_v, _path, _weapon];
if (count _state < 7) exitWith { false };
private _toward = vectorNormalized ((getPosASL _target) vectorDiff (getPosASL _v));
private _angle = acos ((((vectorNormalized (_v weaponDirection _weapon)) vectorDotProduct _toward) max -1) min 1);
private _cone = getNumber (_a >> "missileLockCone");
if (_cone <= 0) then { _cone = 30 };
_cone = _cone min 170;
private _eye = (getPosASL _v) vectorAdd [0, 0, 3];
private _visible = if (_external) then { !(terrainIntersectASL [_eye, getPosASL _target]) } else { ([_v, "VIEW", _target] checkVisibility [_eye, getPosASL _target]) > 0.1 };
private _cooldown = time - ((_v getVariable ["AWX_adShotAt", -100]) max (_v getVariable ["AWX_adTryAt", -100]));
if !([_range, _minimum, _limit, _angle, _cone, vectorMagnitude velocity _target, getNumber (_a >> "missileLockMaxSpeed"), time - (_v getVariable ["AWX_adAimAt", time]), _cooldown, _state select 4, (_state select 5) max (_state select 6), _visible] call AWX_fnc_missileGate) exitWith { false };
_v setVariable ["AWX_adRequest", [_target, time]];
_v setVariable ["AWX_adTryAt", time];
private _accepted = _v fireAtTarget [_target, _state select 1];
["ad: %1 -> %2 at %3 m (%4, radar %5) accepted %6", typeOf _v, typeOf _target, round _range, _weapon, _external, _accepted] call AWX_fnc_log;
_accepted
