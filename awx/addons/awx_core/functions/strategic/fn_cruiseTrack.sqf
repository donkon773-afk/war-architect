/*
    AWX_fnc_cruiseTrack  (where the projectile is local, scheduled)
    Port of tools/campaign-assets/fn_campaignCruiseTrack.sqf: a strategic missile is an
    ammunition object that sensors do not track, so after tube clearance a radar proxy
    (a crewed UAV airframe) follows it 30 m behind (60 m for ballistic profiles). Radars
    and SAMs see and engage the proxy; when weapons damage it to 0.8 the physical
    missile is deleted (intercepted). Geometry loss is not interception: a lost proxy
    keeps the missile.

    Proxy class: NeroOP_CruiseTrack_W/E from @NeroAI_Strategic when that mod is loaded
    (FP-5 model, small radar signature), otherwise the vanilla Greyhawk/Ababil UAV of the
    launching side, stripped of weapons. Proxies carry AWX_side and AWX_cruise, so
    AWX_fnc_adIFF never treats them as friendly to the target side and the launching
    side's own air defence ignores them.

    Arguments: 0 projectile, 1 launcher, 2 <SIDE> launching side, 3 <BOOL> ballistic
*/
params ["_p", "_launcher", "_side", ["_ballistic", false]];
if (isNull _p || {!local _p} || {_p getVariable ["AWX_tracked", false]}) exitWith {};
_p setVariable ["AWX_tracked", true];
_p setVariable ["AWX_side", _side, true];
_p setVariable ["AWX_source", _launcher, true];
private _born = time;
private _until = time + 30;
waitUntil { sleep 0.05; isNull _p || {!alive _p} || {time > _until} || {((getPosATL _p) select 2) > 70 && {(_p distance2D _launcher) > 250}} };
if (isNull _p || {!alive _p} || {time > _until}) exitWith { ["cruise: %1 ended before tracking (age %2 s)", typeOf _launcher, round (time - _born)] call AWX_fnc_log };
private _active = missionNamespace getVariable ["AWX_cruiseActive", 0];
if (_active >= 48) exitWith { ["cruise: radar proxy budget exceeded; physical missile preserved"] call AWX_fnc_log };
AWX_cruiseActive = _active + 1;

private _proxyClass = call {
    private _nero = ["NeroOP_CruiseTrack_W", "NeroOP_CruiseTrack_E"] select (_side == east);
    if (_side in [west, east] && {isClass (configFile >> "CfgVehicles" >> _nero)}) exitWith { _nero };
    if (_side == east) exitWith { "O_UAV_02_dynamicLoadout_F" };
    if (_side == west) exitWith { "B_UAV_02_dynamicLoadout_F" };
    "I_UAV_02_dynamicLoadout_F"
};
private _offset = [30, 60] select _ballistic;
private _proxy = createVehicle [_proxyClass, ASLToATL ((getPosASL _p) vectorDiff ((vectorNormalized velocity _p) vectorMultiply _offset)), [], 0, "FLY"];
if (isNull _proxy) exitWith { AWX_cruiseActive = (AWX_cruiseActive - 1) max 0 };
_proxy disableCollisionWith _launcher;
{ _proxy setPylonLoadout [_forEachIndex + 1, ""] } forEach getPylonMagazines _proxy;
{
    private _path = _x;
    { _proxy removeWeaponTurret [_x, _path] } forEach (_proxy weaponsTurret _path);
} forEach ([[-1]] + allTurrets _proxy);
createVehicleCrew _proxy;
private _group = createGroup [_side, true];
(crew _proxy) joinSilent _group;
{ _x disableAI "MOVE"; _x disableAI "AUTOCOMBAT"; _x disableAI "TARGET"; _x disableAI "AUTOTARGET" } forEach crew _proxy;
_proxy setFuel 1;
_proxy setVariable ["AWX_cruise", true, true];
_proxy setVariable ["AWX_side", _side, true];
_proxy setVariable ["AWX_projectile", _p];
_proxy setVariable ["AWX_launcher", _launcher];
_p setVariable ["AWX_proxy", _proxy, true];
_proxy addEventHandler ["HandleDamage", {
    params ["_v", "_selection", "_damage", "_source", "_projectile"];
    if (_projectile == "") exitWith { 0 };
    if !(_source isEqualTo (_v getVariable ["AWX_launcher", objNull])) then { _v setVariable ["AWX_weaponHit", true] };
    _damage
}];
["cruise: tracking %1 from %2 with proxy %3", typeOf _p, typeOf _launcher, _proxyClass] call AWX_fnc_log;

private _deadline = time + 2400;
private _step = [0.1, 0.02] select _ballistic;
while { !isNull _p && {alive _p} && {alive _proxy} && {damage _proxy < 0.8} && {time < _deadline} && {local _p} } do {
    _proxy setPosASL ((getPosASL _p) vectorDiff ((vectorNormalized velocity _p) vectorMultiply _offset));
    _proxy setVectorDirAndUp [vectorDir _p, vectorUp _p];
    _proxy setVelocity velocity _p;
    sleep _step;
};
if (!isNull _p && {alive _p} && {!alive _proxy || {damage _proxy >= 0.8}}) then {
    if (_proxy getVariable ["AWX_weaponHit", false]) then {
        deleteVehicle _p;
        AWX_stratIntercepted = (missionNamespace getVariable ["AWX_stratIntercepted", 0]) + 1;
        ["cruise: INTERCEPTED %1 from %2 (total %3)", typeOf _p, typeOf _launcher, AWX_stratIntercepted] call AWX_fnc_log;
    } else {
        ["cruise: proxy lost without a weapon hit; missile from %1 preserved", typeOf _launcher] call AWX_fnc_log;
    };
};
{ deleteVehicle _x } forEach crew _proxy;
deleteVehicle _proxy;
AWX_cruiseActive = ((missionNamespace getVariable ["AWX_cruiseActive", 1]) - 1) max 0;
