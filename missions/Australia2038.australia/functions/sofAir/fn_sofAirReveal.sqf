/* A38_fnc_sofAirReveal — the pilot's aircraft is told where the targets of his task are (client). */
if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
params [["_targets", [], [[]]]];
{ if (!isNull _x) then { player reveal [_x, 4]; }; } forEach _targets;
