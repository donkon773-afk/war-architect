/* Pure lookup: did the NeroAI BECTI adviser nominate this contact for this kind
   of support, and has the nomination not expired? A nomination only raises the
   contact in the owner's own ordering; the owner's gates (intel age, range,
   friendly clearance, ammunition, per-target budget, VCOM ownership) still decide
   whether anything is fired, so a nomination can never force a shot.
   Time is an input so the function stays pure. Callers pass netId _object. */
params ["_side","_netId","_kind",["_now",-1]];
if (_now<0) then {_now=serverTime;};
private _state=missionNamespace getVariable ["WA_NERO_"+str _side,[]];
if (count _state<6) exitWith {false};
(_state#5) findIf {(_x#0)==_kind && {(_x#1)==_netId} && {_now<(_x#2)}}>=0
