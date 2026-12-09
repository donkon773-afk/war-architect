/*
    AWX_fnc_conditionsLoop  (server, scheduled; started by AWX_fnc_serverStart)
    Every 60 s: updates the elapsed time, checks Conditions.timeLimit and every
    Conditions.Outcomes class in config order; the first satisfied rule ends the
    mission with its result (player perspective: "win" -> AWX_Win, "lose" -> AWX_Lose).
    Native A3U rules stay on their own 10-minute cadence (fn_resourcecheck.sqf:140-143)
    through the checkWinCondition / checkLossCondition overrides.
*/
if (!isServer) exitWith {};
if (!isNil "AWX_conditionsLoopRunning") exitWith {};
AWX_conditionsLoopRunning = true;

private _conditions = missionConfigFile >> "CfgWarArchitectAWX" >> "Conditions";
private _outcomes = "true" configClasses (_conditions >> "Outcomes");
private _timeLimit = [["Conditions", "timeLimit"], 0] call AWX_fnc_cfg;
private _timeLimitWin = (toLowerANSI ([["Conditions", "timeLimitResult"], "lose"] call AWX_fnc_cfg)) == "win";
["conditionsLoop: %1 outcomes, time limit %2 min (%3)", count _outcomes, _timeLimit, ["lose", "win"] select _timeLimitWin] call AWX_fnc_log;

while { isNil "AWX_ended" } do {
    sleep 60;
    if (!isNil "AWX_ended") exitWith {};
    private _elapsed = [] call AWX_fnc_elapsed;

    if (_timeLimit > 0 && {_elapsed >= _timeLimit}) exitWith {
        [_timeLimitWin, format ["Истёк лимит времени сценария (%1 мин).", round _timeLimit]] call AWX_fnc_endMission;
    };

    {
        private _outcome = _x;
        private _met = [_outcome, _elapsed] call AWX_fnc_evaluateOutcome;
        if (_met) exitWith {
            private _win = (toLowerANSI (["result", "win", _outcome] call AWX_fnc_cfg)) == "win";
            private _message = ["message", "", _outcome] call AWX_fnc_cfg;
            ["outcome %1 (%2) met -> %3", configName _outcome, ["type", "", _outcome] call AWX_fnc_cfg, ["lose", "win"] select _win] call AWX_fnc_log;
            [_win, _message] call AWX_fnc_endMission;
        };
    } forEach _outcomes;
};
AWX_conditionsLoopRunning = nil;
