/*
    AWX_fnc_playerTasks  (server; player-as-faction only)
    "init": snapshots zone owners and registers a listener on the A3U event
            "markerChange" (events\Events.hpp, raised by fn_markerChange.sqf:402 with
            [marker, winner]) through A3A_events_fnc_addEventListener.
    [marker, winner]: when a zone of the player side falls to the rebels, the player side
            gets the task "Отбить <zone>"; when the player side owns it again, the task
            succeeds. A zone lost again later reopens the same task.
*/
if (!isServer) exitWith {};
params [["_marker", "", [""]], "_winner"];

if (_marker == "init") exitWith {
    AWX_zoneOwners = createHashMap;
    { AWX_zoneOwners set [_x, sidesX getVariable [_x, sideUnknown]] } forEach markersX;
    AWX_playerTaskState = createHashMap;     // marker -> "open" | "done"
    ["markerChange", "AWX_playerTasks", { _this call AWX_fnc_playerTasks }] call A3A_events_fnc_addEventListener;
    ["playerTasks: listening for markerChange (%1 zones)", count AWX_zoneOwners] call AWX_fnc_log;
};

if (isNil "AWX_zoneOwners") exitWith {};
private _playerSide = call AWX_fnc_playerSideValue;
if (_playerSide == teamPlayer) exitWith {};

private _previous = AWX_zoneOwners getOrDefault [_marker, sideUnknown];
AWX_zoneOwners set [_marker, _winner];

private _taskId = "AWX_retake_" + _marker;
private _name = markerText ("Dum" + _marker);
if (_name == "") then { _name = _marker };

if (_previous == _playerSide && {_winner == teamPlayer}) exitWith {
    private _title = format ["Отбить %1", _name];
    private _desc = format ["Повстанцы захватили «%1». Верните зону под контроль своей стороны: уничтожьте противника в зоне.", _name];
    if (_taskId call BIS_fnc_taskExists) then {
        [_taskId, "ASSIGNED", false] call BIS_fnc_taskSetState;
        [_taskId, [_desc, _title, _marker]] call BIS_fnc_taskSetDescription;
    } else {
        [_playerSide, _taskId, [_desc, _title, _marker], getMarkerPos _marker, "ASSIGNED", 10, true, "attack", true] call BIS_fnc_taskCreate;
    };
    AWX_playerTaskState set [_marker, "open"];
    ["playerTasks: %1 lost to rebels, task %2", _marker, _taskId] call AWX_fnc_log;
};

if (_winner == _playerSide && {(AWX_playerTaskState getOrDefault [_marker, ""]) == "open"}) exitWith {
    [_taskId, "SUCCEEDED", true] call BIS_fnc_taskSetState;
    AWX_playerTaskState set [_marker, "done"];
    ["playerTasks: %1 retaken, task %2 succeeded", _marker, _taskId] call AWX_fnc_log;
};
