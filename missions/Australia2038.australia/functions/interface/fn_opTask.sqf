/*
    A38_fnc_opTask — the player's own map task for an accepted operation (client).
    Params: 0 id, 1 title, 2 description, 3 position, 4 state ("ASSIGNED", "SUCCEEDED", "FAILED", "CANCELED")
*/
params ["_id", "_title", "_desc", "_pos", "_state"];
if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
if (_state == "ASSIGNED") then {
    if ([_id] call BIS_fnc_taskExists) then {
        // An operation offered again keeps its id and has a new text.
        if (_desc != "") then { [_id, [_desc, _title, ""]] call BIS_fnc_taskSetDescription; };
        [_id, _pos] call BIS_fnc_taskSetDestination;
        [_id, "ASSIGNED", true] call BIS_fnc_taskSetState;
    } else {
        [player, _id, [_desc, _title, ""], _pos, "ASSIGNED", 1, true, "default", false] call BIS_fnc_taskCreate;
    };
} else {
    if ([_id] call BIS_fnc_taskExists) then { [_id, _state, true] call BIS_fnc_taskSetState; };
};
