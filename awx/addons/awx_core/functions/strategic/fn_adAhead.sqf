/*
    AWX_fnc_adAhead  (where the shell is local, scheduled)
    Port of tools/campaign-assets/fn_campaignADAhead.sqf: programmable fuse and
    physical forward fragments for AHEAD-type guns. Never applies synthetic damage or
    guaranteed kills. The campaign uses generated NeroAD_Ahead* ammunition; AWX uses
    the vanilla B_35mm_AA burst and B_127x99_Ball fragments, so no extra addon is needed.

    Arguments: 0 shell, 1 launcher, 2 air target, 3 gunner
*/
params ["_p", "_launcher", "_target", ["_gunner", objNull]];
if (isNull _p || {!local _p} || {isNull _target} || {!alive _target}) exitWith {};
private _active = missionNamespace getVariable ["AWX_aheadActive", 0];
if (_active >= 128) exitWith {};
private _fuse = [getPosASL _p, velocity _p, getPosASL _target, velocity _target] call AWX_fnc_adFuse;
if (_fuse < 0) exitWith {};
AWX_aheadActive = _active + 1;
private _until = diag_tickTime + _fuse;
private _start = getPosASL _p;
waitUntil { sleep 0.01; isNull _p || {!local _p} || {diag_tickTime >= _until} };
if (!isNull _p && {local _p} && {alive _target} && {(getPosASL _p distance _start) > 100} && {(_p distance _target) <= 120}) then {
    private _pos = getPosASL _p;
    private _axis = vectorNormalized velocity _p;
    private _toTarget = (getPosASL _target) vectorDiff _pos;
    private _forward = _toTarget vectorDotProduct _axis;
    private _lateral = vectorMagnitude (_toTarget vectorDiff (_axis vectorMultiply _forward));
    if (_forward <= 0 || {_lateral > 12 + _forward * 0.12}) exitWith {};
    // The cone follows the programmed ballistic axis, not a homing turn toward the target
    private _up = if (abs (_axis vectorDotProduct [0, 0, 1]) > 0.95) then { [0, 1, 0] } else { [0, 0, 1] };
    private _right = vectorNormalized (_axis vectorCrossProduct _up);
    _up = vectorNormalized (_right vectorCrossProduct _axis);
    deleteVehicle _p;
    private _flash = createVehicle ["B_35mm_AA", ASLToATL _pos, [], 0, "CAN_COLLIDE"];
    _flash setPosASL _pos;
    if (isServer) then { _flash setShotParents [_launcher, _gunner] };
    triggerAmmo _flash;
    for "_i" from 1 to 18 do {
        private _angle = random 360;
        private _spread = sqrt (random 1) * 0.12;
        private _dir = vectorNormalized (_axis vectorAdd (_right vectorMultiply (cos _angle * _spread)) vectorAdd (_up vectorMultiply (sin _angle * _spread)));
        private _fragment = createVehicle ["B_127x99_Ball", ASLToATL _pos, [], 0, "CAN_COLLIDE"];
        _fragment setPosASL _pos;
        if (isServer) then { _fragment setShotParents [_launcher, _gunner] };
        _fragment setVelocity (_dir vectorMultiply 1100);
    };
};
AWX_aheadActive = ((missionNamespace getVariable ["AWX_aheadActive", 1]) - 1) max 0;
