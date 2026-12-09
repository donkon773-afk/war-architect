/*
    Drop sample cooldown records for radar/SAM pairs that are no longer active.
    Keeps marker/side churn from permanently filling the bounded 256-key ledger.
    Input: [sampleTicks HASHMAP, activePairs HASHMAP]
    Output: [valid, reason, detached retained sampleTicks]
*/
if !(_this isEqualType [] && {count _this == 2}) exitWith {[false, "INVALID_INPUT", createHashMap]};
params ["_sampleTicks", "_activePairs"];
if !(_sampleTicks isEqualType createHashMap && {_activePairs isEqualType createHashMap}) exitWith {
	[false, "INVALID_LEDGER", createHashMap]
};
private _activeKeys = keys _activePairs;
{
	if !(_x in _activeKeys) then {_sampleTicks deleteAt _x};
} forEach (keys _sampleTicks);
[true, "OK", _sampleTicks]
