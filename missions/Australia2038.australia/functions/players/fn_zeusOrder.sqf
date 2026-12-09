/*
    A38_fnc_zeusOrder — a group got a waypoint from Zeus (server): for five minutes neither the
    mission's orders (A38_fnc_physOrders) nor the MACS agents replace it. Only a Zeus may call it.
    Params: 0 GROUP
*/
params [["_group", grpNull, [grpNull]]];
if (!isServer || {isNull _group} || {isNil "A38_ZEUS"}) exitWith {};
if (isMultiplayer && {!(remoteExecutedOwner in ((values A38_ZEUS) apply { owner (getAssignedCuratorUnit _x) }))}) exitWith {};
_group setVariable ["A38_zeusUntil", time + 300];
if (!isNil "JLC_fnc_pauseGroup") then { [_group, 300] call JLC_fnc_pauseGroup; };
