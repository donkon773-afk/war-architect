/*
    Make one runner-ledger slot by removing the oldest completed native routine.
    SPAWNING and HANDLER_SPAWNED rows are live and can never be evicted.
    Params: [runnerSeen hashmap, maximum rows]
    Returns: [available, trimmed hashmap]
*/
params [
    ["_runnerSeen", createHashMap, [createHashMap]],
    ["_limit", 256, [0]]
];

if !(_runnerSeen isEqualType createHashMap) exitWith {[false, _runnerSeen]};
if !(_limit isEqualType 0 && {_limit >= 1} && {_limit == floor _limit}) exitWith {[false, _runnerSeen]};
if (count (keys _runnerSeen) < _limit) exitWith {[true, _runnerSeen]};

private _oldestKey = "";
private _oldestAt = 1e30;
{
    private _row = _runnerSeen get _x;
    if (
        _row isEqualType [] && {count _row == 3} &&
        {(_row#1) isEqualTo "NATIVE_RETURNED"} &&
        {(_row#2) isEqualType 0} && {finite (_row#2)}
    ) then {
        if ((_row#2) < _oldestAt) then {_oldestAt = _row#2; _oldestKey = _x};
    };
} forEach (keys _runnerSeen);

if (_oldestKey isEqualTo "") exitWith {[false, _runnerSeen]};
_runnerSeen deleteAt _oldestKey;
[count (keys _runnerSeen) < _limit, _runnerSeen]
