/*
    AWX_fnc_elapsed  (server)
    Scenario play time in minutes, persisted across save/load for Conditions.timeLimit
    and "timeElapsed" outcomes.

    Storage: missionProfileNamespace variable "AWX_<scenarioId>_elapsed" = [gameID, minutes],
    written by every call (AWX_fnc_conditionsLoop calls it every 60 s) followed by
    saveMissionProfileNamespace. gameID is A3A_saveTarget select 1 (fn_initServer.sqf);
    the stored value is only reused when the running campaign was loaded and has the
    same gameID, so a new game (or another campaign) starts from 0.

    Return: <NUMBER> elapsed minutes
*/
if (!isServer) exitWith { missionNamespace getVariable ["AWX_elapsedMinutes", 0] };

private _key = format ["AWX_%1_elapsed", ["scenarioId", "noid"] call AWX_fnc_cfg];
private _gameID = if (isNil "A3A_saveTarget") then { "" } else { str (A3A_saveTarget param [1, ""]) };

if (isNil "AWX_elapsedBase") then {
    AWX_elapsedBase = 0;
    AWX_elapsedStart = time;
    private _stored = missionProfileNamespace getVariable [_key, []];
    private _startType = if (isNil "A3A_saveData") then { "new" } else { A3A_saveData getOrDefault ["startType", "new"] };
    if (_startType == "load" && {_stored isEqualType []} && {count _stored == 2} && {(_stored select 0) isEqualTo _gameID}) then {
        AWX_elapsedBase = _stored select 1;
    };
    ["elapsed: key %1, game %2, restored %3 min", _key, _gameID, AWX_elapsedBase] call AWX_fnc_log;
};

private _minutes = AWX_elapsedBase + ((time - AWX_elapsedStart) max 0) / 60;
AWX_elapsedMinutes = _minutes; publicVariable "AWX_elapsedMinutes";
missionProfileNamespace setVariable [_key, [_gameID, _minutes]];
saveMissionProfileNamespace;
_minutes
