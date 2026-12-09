/*
    AWX_fnc_endMission  (server)
    Ends the scenario the way A3U does (fn_checkWinCondition.sqf): marks the save as
    ended (A3A_fnc_writebackSaveVar "ended") and calls BIS_fnc_endMission on every
    machine, with the mission's CfgDebriefing classes AWX_Win / AWX_Lose.

    Arguments:
    0: <BOOL> true = player victory
    1: <STRING> optional reason, shown as a hint before the end screen and logged
*/
params [["_win", true, [true]], ["_message", "", [""]]];
if (!isServer) exitWith { _this remoteExec ["AWX_fnc_endMission", 2] };
if (!isNil "AWX_ended") exitWith {};
AWX_ended = true; publicVariable "AWX_ended";

["endMission: %1 (%2)", ["lose", "win"] select _win, _message] call AWX_fnc_log;
[] call AWX_fnc_elapsed;      // store the final elapsed time

if (_message != "") then {
    [["Победа", "Поражение"] select !_win, _message] remoteExec ["A3A_fnc_customHint", 0];
};
isNil { ["ended", true] call A3A_fnc_writebackSaveVar };
if (_win) then {
    ["AWX_Win", true, true, true, true] remoteExec ["BIS_fnc_endMission"];
} else {
    ["AWX_Lose", false, true] remoteExec ["BIS_fnc_endMission"];
};
