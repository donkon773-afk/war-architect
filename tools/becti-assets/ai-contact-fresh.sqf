/* A perceived report is tactical only while its engine sighting is current.
   The fourth tuple field is targetKnowledge lastSeen in mission time units. */
params ["_contact",["_now",time],["_maxAge",30]];
if (!(_contact isEqualType []) || {count _contact<4}) exitWith {false};
private _seen=_contact#3;
if !(_seen isEqualType 0) exitWith {false};
private _age=_now-_seen;
_age>=0 && {_age<=_maxAge}
