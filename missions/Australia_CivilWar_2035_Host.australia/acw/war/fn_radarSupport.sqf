/* Operational radar + same side + line of sight, including integrated radar. */
params["_launcher","_target"];
private _side=side group effectiveCommander _launcher;
(vehicles findIf{
 alive _x && {damage _x<0.8} && {count crew _x>0} && {side group effectiveCommander _x==_side} && {isVehicleRadarOn _x} && {_x distance2D _launcher<12000} && {
 private _profile=[typeOf _x]call ACW_fnc_defenceProfile;
 private _sensors=listVehicleSensors _x;
 private _active=(_sensors findIf{toLower str _x find "activeradar">=0})>=0;
 private _range=([typeOf _x]call ACW_fnc_radarRole)select 1;if(_range<=0)then{_range=_profile select 2;};
 (_profile select 0=="radar" || {_active}) && {_x distance _target<_range} && {!terrainIntersectASL[(getPosASL _x)vectorAdd[0,0,5],getPosASL _target]}
 }
})>=0
