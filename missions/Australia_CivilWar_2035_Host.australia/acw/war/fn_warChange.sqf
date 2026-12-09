/* Server is the sole writer. Negative strength is attrition; resource grants capped. */
params ["_sideIndex",["_strengthDelta",0],["_resourceDelta",0],["_reason",""]];
if(!isServer || {isNil "ACW_war"} || {!(_sideIndex in[0,1])})exitWith{false};
private _strength=ACW_war get "strength";private _hq=ACW_war get "hq";
_strength set[_sideIndex,["clamp",[(_strength select _sideIndex)+_strengthDelta]]call ACW_fnc_warRules];
_hq set[_sideIndex,(((_hq select _sideIndex)+_resourceDelta)max 0)min(ACW_warConfig get "hqCapacity")];
ACW_war set["strength",_strength];ACW_war set["hq",_hq];
if(_reason!="")then{[_reason,false]call ACW_fnc_warLog;};
true
