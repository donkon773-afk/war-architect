/*
    AWX_fnc_adFired  (Fired event handler of AD vehicles, AWX_fnc_adInitVehicle)
    Port of the Fired handler in tools/campaign-assets/fn_campaignAirDefense.sqf and
    fn_campaignMissileEngage.sqf, adapted to A3U assets (no generated magazines):

    1. Every missile is tagged with its launcher and side (AWX_source, AWX_side) for IFF.
    2. A missile requested by AWX_fnc_adEngage is bound to the radar-tracked target
       (setMissileTarget), so it does not wait for the launcher's own acquisition.
    3. A missile aimed at a non-hostile object (friendly side, gameMode 2 ally) is deleted.
    4. A launch at an air target farther than the own visual envelope without a fresh
       radar authorization (AWX_adAuthorized) is deleted and the round is returned to the
       magazine: without a radar the launcher is limited to what it sees, 4 km by default.
    5. Authorized missiles get AWX_fnc_adGuide (radar data-link re-binding, countermeasures).
    6. Programmable-fuse guns (Skynex class) spawn AWX_fnc_adAhead for their shells.
*/
params ["_v", "_weapon", "_muzzle", "_mode", "_ammo", "_mag", "_p", ["_gunner", objNull]];
if (isNull _p || {!local _p}) exitWith {};
private _sim = getText (configFile >> "CfgAmmo" >> _ammo >> "simulation");
private _side = _v getVariable ["AWX_adSide", side group effectiveCommander _v];

if (_sim == "shotMissile") exitWith {
    _p setVariable ["AWX_source", _v, true];
    _p setVariable ["AWX_side", _side, true];
    _v setVariable ["AWX_adShotAt", time];
    private _target = missileTarget _p;
    private _request = _v getVariable ["AWX_adRequest", [objNull, -100]];
    if (alive (_request select 0) && {time - (_request select 1) <= 6}) then {
        _target = _request select 0;
        _p setMissileTarget _target;
    };
    if (isNull _target && {!isNull _gunner}) then { _target = assignedTarget _gunner };
    if (isNull _target) exitWith {};
    if !([_side, _target] call AWX_fnc_adIFF) exitWith {
        deleteVehicle _p;
        ["ad: %1 launch at non-hostile %2 deleted", typeOf _v, typeOf _target] call AWX_fnc_log;
    };
    if !(_target isKindOf "Air") exitWith {};
    private _external = ((_v getVariable ["AWX_adAuthorized", []]) findIf { (_x select 0) == _target }) >= 0;
    private _own = _v getVariable ["AWX_adVisualRange", 4000];
    if (!_external && {(_v distance _target) > _own}) exitWith {
        deleteVehicle _p;
        private _path = if (isNull _gunner || {_gunner == driver _v}) then { [-1] } else { _v unitTurret _gunner };
        private _left = _v magazineTurretAmmo [_mag, _path];
        if (_left > 0) then { _v setMagazineTurretAmmo [_mag, _left + 1, _path] } else { _v addMagazineTurret [_mag, _path, 1] };
        ["ad: %1 launch at %2 m without radar link denied (own limit %3 m), round returned", typeOf _v, round (_v distance _target), round _own] call AWX_fnc_log;
    };
    [_p, _v, _target, _external] spawn AWX_fnc_adGuide;
};

if (_sim == "shotBullet" && {_v getVariable ["AWX_adAhead", false]}) then {
    private _target = if (isNull _gunner) then { objNull } else { assignedTarget _gunner };
    if (isNull _target) then { _target = _v getVariable ["AWX_adTarget", objNull] };
    if (!isNull _target && {_target isKindOf "Air"} && {(_v distance _target) <= 4000}) then { [_p, _v, _target, _gunner] spawn AWX_fnc_adAhead };
};
