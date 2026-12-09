/*
    Make one slot for a new dispatch by evicting the oldest terminal record.
    Pending and active requests are never candidates.
    Params: [history hashmap, pending hashmap, active hashmap, maximum rows]
    Returns: [available, trimmed history]
*/
params [
    ["_history", createHashMap, [createHashMap]],
    ["_pending", createHashMap, [createHashMap]],
    ["_active", createHashMap, [createHashMap]],
    ["_limit", 256, [0]]
];

if !(_history isEqualType createHashMap && {_pending isEqualType createHashMap} && {_active isEqualType createHashMap}) exitWith {[false, _history]};
if !(_limit isEqualType 0 && {_limit >= 1} && {_limit == floor _limit}) exitWith {[false, _history]};
if (count (keys _history) < _limit) exitWith {[true, _history]};

private _oldestId = "";
private _oldestAt = 1e30;
{
    private _id = _x;
    private _row = _history get _id;
    if (
        !(_id in (keys _pending)) && {!(_id in (keys _active))} &&
        {_row isEqualType []} && {count _row >= 2} &&
        {(_row#0) in ["NATIVE_RETURNED", "REFUSED_PRE_SPAWN"]} &&
        {(_row#1) isEqualType 0} && {finite (_row#1)}
    ) then {
        if ((_row#1) < _oldestAt) then {_oldestAt = _row#1; _oldestId = _id};
    };
} forEach (keys _history);

if (_oldestId isEqualTo "") exitWith {[false, _history]};
_history deleteAt _oldestId;
[count (keys _history) < _limit, _history]
