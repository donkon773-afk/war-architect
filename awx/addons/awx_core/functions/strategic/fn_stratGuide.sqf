/*
    AWX_fnc_stratGuide  (where the projectile is local, scheduled)
    Physical flight of an AWX strategic missile to its target point. The projectile stays
    a real ammunition object (engine collision, warhead, interceptable through its
    AWX_fnc_cruiseTrack proxy); this controller only sets its velocity and attitude.

    "cruise":    climb, terrain-following at 150 m AGL over a 2 km look-ahead, turn rate
                 24 deg/s, terminal dive inside 1400 m (70 deg/s) - constants of the FP-5
                 controller in addons/NeroStrategic/functions/fn_fpController.sqf.
    "ballistic": 45-degree arc for the ground distance (v0 = sqrt(d*g)), free gravity flight
                 with horizontal course correction, impact on the ground.
    The engine's own guidance is released (setMissileTarget objNull) so it does not fight
    the controller. A projectile removed by the engine (timeToLive) is logged as expired.

    Arguments: 0 <OBJECT> projectile, 1 <ARRAY> target position [x, y(, z)],
               2 <STRING> "cruise" | "ballistic", 3 <NUMBER> cruise speed m/s, 4 <STRING> label
*/
params ["_p", "_target", ["_profile", "cruise"], ["_speed", 250], ["_label", ""]];
if (isNull _p || {!local _p}) exitWith {};
if (_p getVariable ["AWX_guided", false]) exitWith {};
_p setVariable ["AWX_guided", true];
_p setMissileTarget objNull;
private _tgt = [_target select 0, _target select 1, 0];
_tgt set [2, (getTerrainHeightASL _tgt) + 1];
private _born = time;
private _last = time;
private _result = "lost (intercepted or engine timeToLive)";

if (_profile == "ballistic") then {
    private _g = 9.81;
    private _pos = getPosASL _p;
    private _d = (_pos distance2D _tgt) max 1000;
    private _v0 = sqrt (_d * _g);
    private _vh = _v0 * 0.7071;
    private _vz = _v0 * 0.7071;
    private _dir = _pos getDir _tgt;
    private _vel = [sin _dir * _vh, cos _dir * _vh, _vz];
    _p setVectorDir (vectorNormalized _vel);
    _p setVelocity _vel;
    while { alive _p } do {
        sleep 0.02;
        private _now = time;
        private _step = _now - _last;
        _last = _now;
        if (_step > 0) then {
            _pos = getPosASL _p;
            private _hdir = _pos getDir _tgt;
            _vz = (_vel select 2) - _g * _step;
            _vel = [sin _hdir * _vh, cos _hdir * _vh, _vz];
            _p setVectorDir (vectorNormalized _vel);
            _p setVelocity _vel;
        };
        private _agl = ((getPosASL _p) select 2) - (getTerrainHeightASL (getPosASL _p));
        if (((getPosASL _p) distance2D _tgt) < 25 || {_vz < 0 && {_agl < 8}}) exitWith { _result = "impact"; triggerAmmo _p };
        if (_now - _born > 900) exitWith { _result = "timeout"; triggerAmmo _p };
    };
} else {
    private _spd = (vectorMagnitude velocity _p) max 45;
    while { alive _p } do {
        sleep 0.05;
        private _now = time;
        private _step = (_now - _last) max 0.001;
        _last = _now;
        private _pos = getPosASL _p;
        private _dist = _pos distance2D _tgt;
        private _cur = vectorNormalized velocity _p;
        if (_cur isEqualTo [0, 0, 0]) then { _cur = vectorDir _p };
        private _terminal = _dist < 1400;
        private _desired = if (_terminal) then {
            vectorNormalized (_tgt vectorDiff _pos)
        } else {
            private _flat = vectorNormalized [(_tgt select 0) - (_pos select 0), (_tgt select 1) - (_pos select 1), 0];
            private _ground = 0;
            { _ground = _ground max (getTerrainHeightASL (_pos vectorAdd (_flat vectorMultiply _x))) } forEach [0, 300, 700, 1200, 2000];
            private _climb = ((((_ground + 150) - (_pos select 2)) / 800) max -0.35) min 0.6;
            vectorNormalized (_flat vectorAdd [0, 0, _climb])
        };
        private _rate = [24, 70] select _terminal;
        private _angle = acos (((_cur vectorDotProduct _desired) max -1) min 1);
        private _maxTurn = _rate * _step;
        private _new = if (_angle <= _maxTurn || {_angle < 0.01}) then { _desired } else { vectorNormalized (_cur vectorAdd ((_desired vectorDiff _cur) vectorMultiply (_maxTurn / _angle))) };
        _spd = (_spd + 10 * _step) min _speed;
        _p setVectorDir _new;
        _p setVelocity (_new vectorMultiply _spd);
        if (_dist < 15 || {_terminal && {((getPosATL _p) select 2) < 3}}) exitWith { _result = "impact"; triggerAmmo _p };
        if (_now - _born > 2400) exitWith { _result = "timeout"; triggerAmmo _p };
    };
};
["strategic: %1 %2 -> %3 %4 after %5 s", _profile, _label, _target, _result, round (time - _born)] call AWX_fnc_log;
