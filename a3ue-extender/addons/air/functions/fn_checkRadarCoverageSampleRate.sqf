/*
    Pure rate/capacity gate for the server-only on-demand coverage observation.
    Input: [nowTick, lastSampleTick (-1 if absent), pairIsNew, ledgerCount]
    Output: [allowed, reason]
*/
if !(_this isEqualType [] && {count _this == 4}) exitWith {[false, "INVALID_INPUT"]};
params ["_now", "_lastSample", "_pairIsNew", "_ledgerCount"];
if !(_now isEqualType 0 && {_now >= 0} && {_now <= 1e12}) exitWith {[false, "INVALID_NOW"]};
if !(_lastSample isEqualType 0 && {_lastSample >= -1} && {_lastSample <= _now}) exitWith {[false, "INVALID_LAST_SAMPLE"]};
if !(_pairIsNew isEqualType true) exitWith {[false, "INVALID_PAIR_STATE"]};
if !(_ledgerCount isEqualType 0 && {_ledgerCount >= 0} && {_ledgerCount <= 256} && {floor _ledgerCount == _ledgerCount}) exitWith {[false, "INVALID_LEDGER_COUNT"]};
if (_pairIsNew && {_ledgerCount >= 256}) exitWith {[false, "SAMPLE_LEDGER_LIMIT"]};
if (_lastSample >= 0 && {_now - _lastSample < 4}) exitWith {[false, "SAMPLE_RATE_LIMITED"]};
[true, "SAMPLE_ALLOWED"]
