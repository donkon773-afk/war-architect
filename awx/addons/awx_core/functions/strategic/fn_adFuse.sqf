/*
    AWX_fnc_adFuse  (pure)
    Verbatim port of tools/campaign-assets/fn_campaignADFuse.sqf: ballistic intercept
    time of a programmable-fuse shell on its own axis (no steering). -1 = no fuse.

    Arguments: 0 shell pos ASL, 1 shell velocity, 2 target pos ASL, 3 target velocity
    Return: <NUMBER> fuse delay, s
*/
params ["_origin", "_velocity", "_target", "_targetVelocity"];
private _r = _target vectorDiff _origin;
private _speed = vectorMagnitude _velocity;
if (_speed < 100) exitWith { -1 };
private _relative = _targetVelocity vectorDiff _velocity;
private _square = _relative vectorDotProduct _relative;
if (_square < 1) exitWith { -1 };
private _time = -(_r vectorDotProduct _relative) / _square;
private _miss = vectorMagnitude (_r vectorAdd (_relative vectorMultiply _time));
if (_miss > 30) exitWith { -1 };
if (_time < 0.12 || {_time > 8}) exitWith { -1 };
(_time - 12 / _speed) max 0.1
