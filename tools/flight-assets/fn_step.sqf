/* Cruise, maximum and afterburner envelope. Speeds m/s, profile km/h; limit 0 preserves native flight. */
params ["_speed","_previousSpeed","_dt","_cruise","_limit","_enabled","_power","_engine","_airborne","_fuel","_baseBurn","_nativeBurn",["_factor",1]];
_dt=(_dt max .01) min .25;
if (_limit<=0) exitWith {[0,0,0,1]};
private _ceiling=_limit/3.6;private _extra=0;
if (_engine && {_airborne} && {_fuel>0} && {_enabled} && {_power>.9} && {_speed<_ceiling}) then {
 private _nativeAcceleration=((_speed-_previousSpeed)/_dt) max 0;
 _extra=((3-_nativeAcceleration) max 0)*_dt min (_ceiling-_speed);
};
private _brake=if (_airborne && {_speed>_ceiling}) then {(_speed-_ceiling) min (6*_dt)} else {0};
private _burn=0;
if (_engine && {_airborne} && {_speed*3.6>_cruise} && {_factor>1}) then {
 private _target=(_baseBurn max .000025)*_factor*_dt;
 _burn=(_target-(_nativeBurn max 0)) max 0;
};
[_extra,_brake,_burn,_factor]
