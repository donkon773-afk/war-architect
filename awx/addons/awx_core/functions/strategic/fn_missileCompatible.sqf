/*
    AWX_fnc_missileCompatible  (pure)
    Verbatim port of tools/campaign-assets/fn_campaignMissileCompatible.sqf:
    weaponLockSystem defines the guidance a missile needs; config flags may be
    permissive inheritance.

    Arguments: 0 air target <BOOL>, 1 airLock, 2 manualControl <BOOL>, 3 laserLock <BOOL>,
               4 weaponLockSystem bits, 5 anti-radiation <BOOL>, 6 target emitting <BOOL>
    Return: <BOOL>
*/
params ["_airTarget", "_airLock", "_manual", "_laser", "_locks", "_arm", "_emitting"];
private _independent = (_locks mod 4) > 0 || {(floor (_locks / 8) mod 2) > 0};
!_manual && {!_laser || {_independent}} && {if (_airTarget) then { _airLock >= 2 && {!_arm} } else { _airLock < 2 || {_arm} }} && {!_arm || {_emitting}}
