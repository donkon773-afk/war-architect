/*
    AWX_fnc_buildSave  (server)
    Persists completed structures across save/load (Build.persist = 1), like AWX_fnc_elapsed:
    missionProfileNamespace "AWX_<scenarioId>_build" = [gameID, [[type, pos, dir, cost], ...]].
    "load" restores them only when the running campaign was loaded and has the same gameID.
    Construction sites and drop points are not saved.

    Arguments: 0 <STRING> "save" | "load"
*/
params [["_mode", "save", [""]]];
if (!isServer || {isNil "AWX_buildSites"}) exitWith {};
if (([["Build", "persist"], 1] call AWX_fnc_cfg) != 1) exitWith {};
private _key = format ["AWX_%1_build", ["scenarioId", "noid"] call AWX_fnc_cfg];
private _gameID = if (isNil "A3A_saveTarget") then { "" } else { str (A3A_saveTarget param [1, ""]) };

if (_mode == "load") exitWith {
    private _stored = missionProfileNamespace getVariable [_key, []];
    private _startType = if (isNil "A3A_saveData") then { "new" } else { A3A_saveData getOrDefault ["startType", "new"] };
    if !(_startType == "load" && {_stored isEqualType []} && {count _stored == 2} && {(_stored select 0) isEqualTo _gameID}) exitWith {
        ["buildSave: nothing to restore (start %1)", _startType] call AWX_fnc_log;
    };
    {
        _x params [["_type", "", [""]], ["_pos", [], [[]]], ["_dir", 0, [0]], ["_cost", 0, [0]]];
        if (_type != "" && {count _pos >= 2}) then {
            private _id = AWX_buildNextId;
            AWX_buildNextId = AWX_buildNextId + 1;
            AWX_buildSites pushBack [_id, _type, _pos, _dir, "building", objNull, [], [], "", _cost, serverTime, -1e6];
            [_id] call AWX_fnc_buildFinish;
        };
    } forEach (_stored select 1);
};

private _list = (AWX_buildSites select { (_x select 4) == "done" }) apply { [_x select 1, _x select 2, _x select 3, _x select 9] };
missionProfileNamespace setVariable [_key, [_gameID, _list]];
saveMissionProfileNamespace;
