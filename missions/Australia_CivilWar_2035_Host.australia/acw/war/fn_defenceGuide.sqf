/* Flight of one real interceptor toward a cruise missile, and the decision at the closest pass.

   The two close at about a kilometre per second. Checking "nearer than 180 m" five times a second stepped
   over the pass (three of four guidance runs of the test session of 2026-11-11 ended without a decision).
   The closest distance of the coming step is now computed from the relative velocity, the interceptor is
   steered to the predicted meeting point, and a burst right next to the target still counts as a pass. */
params["_interceptor","_incoming","_chance","_sam"];
private _deadline=time+45;private _attempt=false;private _killed=false;private _last=1e6;
private _radius=ACW_warConfig getOrDefault["interceptRadius",180];
private _samName=getText(configOf _sam>>"displayName");
private _decide={
 _attempt=true;
 if(random 1<_chance)then{
  _killed=true;
  deleteVehicle _incoming;
  if(!isNull _interceptor)then{triggerAmmo _interceptor;};
  ACW_war set["missilesIntercepted",(ACW_war getOrDefault["missilesIntercepted",0])+1];
  [format["ПВО: крылатая ракета перехвачена комплексом %1.",_samName],true]call ACW_fnc_warLog;
 }else{
  // A miss must not later become a guaranteed proximity deletion.
  if(!isNull _interceptor)then{_interceptor setMissileTarget objNull;_interceptor setMissileTargetPos((getPosASL _incoming)vectorAdd[500,500,200]);};
 };
};
while{!isNull _interceptor && {!isNull _incoming} && {time<_deadline} && {!_attempt}}do{
 private _separation=(getPosASL _incoming)vectorDiff(getPosASL _interceptor);
 private _closing=(velocity _interceptor)vectorDiff(velocity _incoming);
 private _speed2=_closing vectorDotProduct _closing;
 // Seconds to the closest approach on the present courses.
 private _toPass=if(_speed2>1)then{((_separation vectorDotProduct _closing)/_speed2)max 0}else{0};
 _last=vectorMagnitude _separation;
 private _miss=vectorMagnitude(_separation vectorDiff(_closing vectorMultiply(_toPass min 0.3)));
 // Same two calls, in the same order, as the version that did steer interceptors in the test session; the
 // point is now the predicted meeting point instead of where the missile is at this instant.
 _interceptor setMissileTarget[_incoming,true];
 _interceptor setMissileTargetPos((getPosASL _incoming)vectorAdd((velocity _incoming)vectorMultiply(_toPass min 6)));
 if(_miss<_radius)then{call _decide;};
 sleep 0.05;
};
// The interceptor burst or left the world right beside the missile: that was a real close pass.
if(!_attempt && {isNull _interceptor} && {!isNull _incoming} && {_last<2*_radius})then{call _decide;};
if(!_killed && {!isNull _incoming})then{_incoming setVariable["ACW_interceptUntil",time+5];};
diag_log format["[ACW][DEFENCE] terminal=%1 probability=%2 killed=%3 lastSeparation=%4 battery=%5",_attempt,_chance,_killed,round _last,typeOf _sam];
