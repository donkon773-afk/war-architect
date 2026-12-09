/* Signature belongs to a real friendly base, not to a global punishment meter. */
params["_position","_amount",["_reason","Открытая активность"]];
if(!isServer || {isNil "ACW_war"} || {missionNamespace getVariable["ACW_persistenceBusy",false]})exitWith{};
private _near=(ACW_war getOrDefault["exposure",[]])select{(_x get "pos")distance2D _position<3500};
if(count _near==0)exitWith{};
private _rank=[];{_rank pushBack[(_x get "pos")distance2D _position,_forEachIndex];}forEach _near;_rank sort true;
private _site=_near select((_rank select 0)select 1);
_site set["risk",["exposure",[_site get "risk",_amount,0]]call ACW_fnc_warRules];
_site set["reason",_reason];
if(_site get "detected")then{private _intel=_site getOrDefault["intel",20];_site set["intel",_intel max ((_intel+_amount*0.2)min 65)];};
