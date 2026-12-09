if (isMultiplayer && {!isRemoteExecuted || {remoteExecutedOwner != 2}}) exitWith {};
params ["_leader", "_intent", "_aim", "_vehicle", "_members"];
if (!alive _leader || {leader group _leader != _leader}) exitWith {};
private _local = _members select {local _x && {alive _x} && {!isPlayer _x} && {group _x isEqualTo group _leader}};

{
    switch (_intent) do {
        case "HOLD": { doStop _x; };
        case "FOLLOW": { _x doWatch objNull; _x setUnitPos "AUTO"; _x doFollow _leader; };
        case "MOVE": { _x doWatch objNull; _x doMove _aim; };
        case "COVER": { doStop _x; _x doWatch _aim; _x setUnitPos "MIDDLE"; };
        case "STEALTH": { _x setBehaviour "STEALTH"; _x setUnitPos "AUTO"; _x doFollow _leader; };
        case "CEASE": { _x setUnitCombatMode "BLUE"; _x doTarget objNull; };
        case "FIRE": { _x setUnitCombatMode "YELLOW"; };
        case "BOARD": { if (!isNull _vehicle) then { _x assignAsCargo _vehicle; [_x] orderGetIn true; }; };
        case "EXIT": { unassignVehicle _x; [_x] orderGetIn false; };
    };
} forEach _local;
