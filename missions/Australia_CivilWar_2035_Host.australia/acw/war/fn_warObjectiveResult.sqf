params ["_id",["_index",0]];
if(!isServer || {isNil "ACW_war"})exitWith{false};
private _rows=(ACW_war get "targets")select{_x get "id"==_id};
if(count _rows!=1)exitWith{false};
private _target=_rows select 0;
if(_target get "done")exitWith{false};
private _killed=_target get "killed";
_killed pushBackUnique _index;_target set["killed",_killed];
private _needed=if(_target get "kind"=="mlrs")then{2}else{1};
if(count _killed<_needed)exitWith{false};
_target set["done",true];_target set["revealed",true];
[1,-(_target get "loss"),-180]call ACW_fnc_warChange;
[0,1,100]call ACW_fnc_warChange;
DCW_SCORE=DCW_SCORE+600;publicVariable "DCW_SCORE";ACW_intel=ACW_intel+1;
private _kind=_target get "kind";
if(_kind in["officer","general"])then{
 private _duration=ACW_warConfig get(if(_kind=="general")then{"suppressionGeneral"}else{"suppressionOfficer"});
 ACW_war set["suppressedUntil",(ACW_war get "suppressedUntil")max(time+_duration)];
};
[]call ACW_fnc_warRefresh;
[_target get "task","SUCCEEDED",true]call BIS_fnc_taskSetState;

[format["Уничтожена ключевая цель: %1. Боеспособность врага −%2%%.%3",_target get "title",_target get "loss",if(_kind in["officer","general"])then{" Давление врага временно снижено."}else{""}],true]call ACW_fnc_warLog;
[]call ACW_fnc_warRefresh;
true
