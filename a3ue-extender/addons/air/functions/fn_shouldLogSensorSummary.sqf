/*
    Pure decision for bounded radar/SAM telemetry emission.
    Params: [currentSummary, lastLoggedSummary, nowTick, nextLogTick, pairLogCount, globalLogCount]
    Returns: [shouldLog, reason, nextPairCount, nextLogTick, nextGlobalCount, nextLastLoggedSummary]
*/
if !(_this isEqualType [] && {count _this == 6}) exitWith {[false, "INVALID_INPUT", 0, 0, 0, []]};
params ["_summary", "_lastLoggedSummary", "_now", "_nextLogTick", "_pairLogCount", "_globalLogCount"];
if !(
	_summary isEqualType [] && {_lastLoggedSummary isEqualType []} &&
	{_now isEqualType 0} && {_now >= 0} && {_now <= 1e12} &&
	{_nextLogTick isEqualType 0} && {_nextLogTick >= 0} && {_nextLogTick <= 1e12} &&
	{_pairLogCount isEqualType 0} && {_pairLogCount >= 0} && {_pairLogCount <= 1000000} && {floor _pairLogCount == _pairLogCount} &&
	{_globalLogCount isEqualType 0} && {_globalLogCount >= 0} && {_globalLogCount <= 1000000} && {floor _globalLogCount == _globalLogCount}
) exitWith {[false, "INVALID_STATE", 0, 0, 0, []]};
if (_summary isEqualTo _lastLoggedSummary) exitWith {[false, "UNCHANGED", _pairLogCount, _nextLogTick, _globalLogCount, _lastLoggedSummary]};
if (_pairLogCount >= 64) exitWith {[false, "PAIR_LIMIT_REACHED", _pairLogCount, _nextLogTick, _globalLogCount, _lastLoggedSummary]};
if (_globalLogCount >= 512) exitWith {[false, "GLOBAL_LIMIT_REACHED", _pairLogCount, _nextLogTick, _globalLogCount, _lastLoggedSummary]};
if (_now < _nextLogTick) exitWith {[false, "RATE_LIMITED", _pairLogCount, _nextLogTick, _globalLogCount, _lastLoggedSummary]};
[true, "LOG", _pairLogCount + 1, _now + 60, _globalLogCount + 1, _summary]
