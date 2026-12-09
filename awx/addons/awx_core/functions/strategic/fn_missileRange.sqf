/*
    AWX_fnc_missileRange  (pure)
    Real engagement range of a surface-to-air missile from its CfgAmmo numbers:
    the larger of missileLockMaxDistance and maxControlRange, limited by what the
    missile can fly (maxSpeed x timeToLive x 0.8). Unknown values give 5000 m.

    Arguments: 0 lock, 1 maxControlRange, 2 maxSpeed, 3 timeToLive  (numbers)
    Return: <NUMBER> metres, at most 200000
*/
params [["_lock", 0, [0]], ["_control", 0, [0]], ["_speed", 0, [0]], ["_ttl", 0, [0]]];
private _range = (_lock max _control) max 0;
private _kinematic = if (_speed > 0 && {_ttl > 0}) then { _speed * _ttl * 0.8 } else { 0 };
if (_kinematic > 0) then { _range = if (_range > 0) then { _range min _kinematic } else { _kinematic } };
if (_range <= 0) then { _range = 5000 };
_range min 200000
