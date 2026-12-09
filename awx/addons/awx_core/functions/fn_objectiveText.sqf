/*
    AWX_fnc_objectiveText
    Russian, player-facing summary of the scenario goals (outcome messages with
    result "win", then "lose", plus the time limit). Works on any machine.

    Return: <STRING> structured-text-safe plain text, lines joined with "<br/>"
*/
private _lines = [];
private _wins = [];
private _loses = [];
{
    private _message = ["message", "", _x] call AWX_fnc_cfg;
    if (_message == "") then { _message = format ["правило %1", ["type", "", _x] call AWX_fnc_cfg] };
    if ((toLowerANSI (["result", "win", _x] call AWX_fnc_cfg)) == "win") then { _wins pushBack _message } else { _loses pushBack _message };
} forEach ("true" configClasses (missionConfigFile >> "CfgWarArchitectAWX" >> "Conditions" >> "Outcomes"));

if (_wins isNotEqualTo []) then { _lines pushBack ("Победа: " + (_wins joinString "; ")) };
if (_loses isNotEqualTo []) then { _lines pushBack ("Поражение: " + (_loses joinString "; ")) };
private _limit = [["Conditions", "timeLimit"], 0] call AWX_fnc_cfg;
if (_limit > 0) then {
    private _res = ["поражение", "победа"] select ((toLowerANSI ([["Conditions", "timeLimitResult"], "lose"] call AWX_fnc_cfg)) == "win");
    _lines pushBack format ["Лимит времени: %1 мин, затем %2", round _limit, _res];
};
if (_lines isEqualTo []) then { _lines pushBack "Цели сценария не заданы." };
_lines joinString "<br/>"
