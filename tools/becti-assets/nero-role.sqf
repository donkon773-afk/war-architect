/* Role choice with the NeroAI BECTI mix. NeroOP_fnc_bectiAISetRole keeps all of
   its guards (player control, fixed role, busy or ready squads, queued
   purchases, usable templates); this only narrows the candidate roles to those
   still below the requested share, and passes the full list otherwise. */
params ["_category","_group","_side","_teams"];
private _state=missionNamespace getVariable ["WA_NERO_"+str _side,[]];
if (count _state<5) exitWith {_this call NeroOP_fnc_bectiAISetRole};
private _mix=(_state#3) select {serverTime<(_x#2)};
if (count _mix==0) exitWith {_this call NeroOP_fnc_bectiAISetRole};
private _total=(count _teams) max 1;
private _short=_category select {
 private _name=_x#0;private _slot=_mix findIf {(_x#0)==_name};
 // A role without a squad template would make the native picker fall back to Infantry.
 _slot>=0 && {count (missionNamespace getVariable [format ["CTI_SQUAD_%1_%2",_side,_name],[]])>3} && {({_x getVariable ["cti_role",""]==_name} count _teams)<((_mix#_slot)#1)*_total/100}
};
[if (count _short>0) then {_short} else {_category},_group,_side,_teams] call NeroOP_fnc_bectiAISetRole
