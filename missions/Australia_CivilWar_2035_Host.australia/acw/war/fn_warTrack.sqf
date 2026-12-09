/* Track exactly-once real combat losses. Cache deletion is not a combat loss. */
params ["_object","_owner",["_weight",0.12]];
if(isNull _object)exitWith{false};
_object setVariable["DCW_disable_cache",true];
_object setVariable["ACW_warSide",_owner];
_object setVariable["ACW_lossWeight",_weight];
if(!(_object getVariable["ACW_lossHandler",false]))then{
 _object setVariable["ACW_lossHandler",true];
 if(_owner==0 && {!(_object getVariable["ACW_signatureHandler",false])})then{
  _object setVariable["ACW_signatureHandler",true];
  _object addEventHandler["Fired",{private _u=_this select 0;if(time>=(_u getVariable["ACW_signatureNext",0]))then{_u setVariable["ACW_signatureNext",time+30];[getPosATL _u,8,"Бой у базы"]call ACW_fnc_warActivity;};}];
 };
 _object addEventHandler["Killed",{
  params["_object"];
  if(isServer && {!(_object getVariable["ACW_lossCounted",false])} && {!(missionNamespace getVariable["ACW_persistenceBusy",false])})then{
   _object setVariable["ACW_lossCounted",true];
   [_object getVariable["ACW_warSide",1],-(_object getVariable["ACW_lossWeight",0.12]),-2]call ACW_fnc_warChange;
  };
 }];
};
true
