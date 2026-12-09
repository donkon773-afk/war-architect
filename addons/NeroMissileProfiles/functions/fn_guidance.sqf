/* Pure tangent guidance for the authored short-map arc. Feed-forward pitch
   starts the descent before the target; bounded cross-track correction avoids
   orbiting a point only 200 m ahead of a fast projectile. */
params ["_position","_start","_target","_speed"];
private _range=(_start distance2D _target) max 1;
private _horizontal=_target vectorDiff _start;_horizontal set [2,0];
private _axis=vectorNormalized _horizontal;
private _u=(((_position vectorDiff _start) vectorDotProduct _axis)/_range) max 0 min 1;
if (_u>.88 || {_position distance _target<1500}) exitWith {[vectorNormalized (_target vectorDiff _position),_u]};
private _apex=40000 min (_range*.30);
private _path=_start vectorAdd (_horizontal vectorMultiply _u);
_path set [2,(_start#2)+((_target#2)-(_start#2))*_u+4*_apex*_u*(1-_u)];
private _error=_path vectorDiff _position;
_error=_error vectorDiff (_axis vectorMultiply (_error vectorDotProduct _axis));
private _look=(_speed*2) max 800 min 4000;
private _correction=_error vectorMultiply (1/_look);
if (vectorMagnitude _correction>.4) then {_correction=(vectorNormalized _correction) vectorMultiply .4;};
private _slope=((_target#2)-(_start#2)+4*_apex*(1-2*_u))/_range;
[vectorNormalized ((_axis vectorAdd [0,0,_slope]) vectorAdd _correction),_u]
