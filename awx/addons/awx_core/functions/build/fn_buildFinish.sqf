/*
    AWX_fnc_buildFinish  (server, scheduled)
    Turns a site record into a working structure: removes the crates, spawns the
    composition (AWX_fnc_buildSpawn), adds the destruction handler, the map marker and the
    structure actions for clients (AWX_fnc_buildObjActions, JIP on the key object), then
    publishes and saves. Also used to restore saved structures.

    Arguments: 0 <NUMBER> site id
*/
params [["_id", -1, [0]]];
if (!isServer) exitWith {};
private _i = AWX_buildSites findIf { (_x select 0) == _id };
if (_i < 0) exitWith {};
private _site = AWX_buildSites select _i;
_site params ["", "_type", "_pos", "_dir", "", "_crates"];
if (!isNull _crates) then { deleteVehicle _crates };
private _side = call AWX_fnc_playerSideValue;
([_type, _pos, _dir, _side] call AWX_fnc_buildSpawn) params ["_key", "_objects", "_groups"];
private _label = [_type] call AWX_fnc_buildLabel;
if (isNull _key) exitWith {
    ["build: %1 %2 could not be spawned (class %3)", _label, _id, [_type, _side] call AWX_fnc_buildKeyClass] call AWX_fnc_log;
    [_id, "failed"] call AWX_fnc_buildRemove;
};
_site set [4, "done"];
_site set [5, _key];
_site set [6, _objects];
_site set [7, _groups];
_key setVariable ["AWX_buildId", _id, true];
_key addMPEventHandler ["MPKilled", {
    params ["_unit"];
    if (isServer) then { [_unit getVariable ["AWX_buildId", -1], "destroyed"] call AWX_fnc_buildRemove };
}];
[_site] call AWX_fnc_buildMarker;
[_key, _id, _type] remoteExec ["AWX_fnc_buildObjActions", 0, _key];
call AWX_fnc_buildPublish;
["save"] call AWX_fnc_buildSave;
["build: %1 %2 ready at %3", _label, _id, mapGridPosition _pos] call AWX_fnc_log;
["Строительство", format ["%1 построен(а) в квадрате %2.", _label, mapGridPosition _pos]] remoteExecCall ["A3A_fnc_customHint", _side];
