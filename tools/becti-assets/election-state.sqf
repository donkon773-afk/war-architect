/* Return [shouldOpen, migratedState]. A closed election stays closed while
   the set of eligible human commanders is unchanged. */
params ["_state","_eligibility",["_allowOpen",true]];
if (count _state<5) exitWith {[_allowOpen,_state]};
if ((_state#4) isEqualTo "OPEN") exitWith {[false,_state]};
if (count _state<6) then {_state pushBack "AI_PENDING";};
if (count _state<7) exitWith {_state pushBack (+_eligibility);[false,_state]};
private _changed=(_state#6) isNotEqualTo _eligibility;
if (_changed) then {_state set [6,+_eligibility];};
[_changed && {_allowOpen},_state]
