/*
    AWX_fnc_missionFinish  (server)
    Closes a mission. Success pays the reward into the side's A3U resource pools
    (Missions.pool: "defence", "attack" or "both" = half and half, A3A_fnc_addEnemyResources),
    sets the BIS task SUCCEEDED / FAILED, removes the cargo marker and drops the record. The task
    disappears from the log after 45 s.

    Arguments: 0 <HASHMAP> mission, 1 <STRING> result from AWX_fnc_missionCheck or "fail:abandoned"
*/
params ["_hm", ["_result", "fail", [""]]];
if (!isServer) exitWith {};
private _side = call AWX_fnc_playerSideValue;
private _success = _result == "success";
private _reward = _hm get "reward";
private _label = _hm get "label";
private _taskId = _hm get "taskId";

if (_success && {_reward > 0}) then {
    private _pool = toLowerANSI ([["Missions", "pool"], "both"] call AWX_fnc_cfg);
    private _def = 0;
    private _att = 0;
    call {
        if (_pool == "defence") exitWith { _def = _reward };
        if (_pool == "attack") exitWith { _att = _reward };
        _def = _reward / 2;
        _att = _reward / 2;
    };
    if (_def > 0) then { [_def, _side, "defence"] call A3A_fnc_addEnemyResources };
    if (_att > 0) then { [_att, _side, "attack"] call A3A_fnc_addEnemyResources };
};
if (_success) then { AWX_missionsDone = (missionNamespace getVariable ["AWX_missionsDone", 0]) + 1 };

[_taskId, ["FAILED", "SUCCEEDED"] select _success, true] call BIS_fnc_taskSetState;
deleteMarker format ["AWX_mcargo_%1", _hm get "id"];
AWX_missionList = AWX_missionList - [_hm];

private _why = createHashMapFromArray [["fail:expired", "время вышло"], ["fail:cargo", "грузовик уничтожен"], ["fail:abandoned", "задание отменено"]] getOrDefault [_result, "провал"];
private _text = if (_success) then { format ["Задание выполнено: %1.<br/>Награда %2 ресурсов зачислена стороне.", _label, round _reward] } else { format ["Задание провалено: %1 (%2).", _label, _why] };
["Задание", _text] remoteExecCall ["A3A_fnc_customHint", _side];
["missions: #%1 %2 (%3) -> %4, reward %5", _hm get "id", _hm get "type", _label, _result, [0, _reward] select _success] call AWX_fnc_log;
[_taskId] spawn { params ["_t"]; sleep 45; [_t] call BIS_fnc_deleteTask };
