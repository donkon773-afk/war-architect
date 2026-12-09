params ["_target","_actor","_actionId","_arguments"];
_arguments params ["_kind",["_seconds",6]];
if (_actor getVariable ["LF_actionBusy",false]) exitWith {};
_actor setVariable ["LF_actionBusy",true];
[_kind,_target,_actor,_seconds] spawn {
 params ["_kind","_target","_actor","_seconds"];
 private _ok = true;
 for "_i" from 1 to _seconds do {
  if (!alive _actor || {isNull _target} || {_actor distance _target > 7}) exitWith {_ok = false;};
  hintSilent format ["Действие: %1 / %2 с",_i,_seconds];
  sleep 1;
 };
 hintSilent "";
 if (_ok) then {[_kind,_target,_actor] remoteExecCall ["LF_fnc_action",2];};
 _actor setVariable ["LF_actionBusy",false];
};
