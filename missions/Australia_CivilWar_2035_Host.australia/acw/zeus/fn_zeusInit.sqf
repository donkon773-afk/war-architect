/*
    Locally hosted server. Register an editor-placed ModuleCurator_F as ACW_curator.
    Only the machine that both hosts the server and owns a player interface receives Zeus.
    Start using [] spawn ACW_fnc_zeusInit; safe to call repeatedly.
*/
if (!isServer) exitWith {};
if (!hasInterface) exitWith {diag_log "[ACW][ZEUS] This scenario requires a locally hosted server with a player interface.";};
if !(scriptDone (missionNamespace getVariable ["ACW_zeusServerHandle", scriptNull])) exitWith {};
ACW_zeusServerHandle = [] spawn {
    waitUntil {sleep 0.2; !isNull player};
    private _curator = missionNamespace getVariable ["ACW_curator", objNull];
    if (isNull _curator) then {
        // Emergency fallback for editor previews. The shipped mission uses the editor module.
        private _group = createGroup [sideLogic, true];
        _curator = _group createUnit ["ModuleCurator_F", [0,0,0], [], 0, "NONE"];
        _curator setVariable ["owner", "ACW_ZeusAssignedByScript", true];
        missionNamespace setVariable ["ACW_curator", _curator, true];
        diag_log "[ACW][ZEUS] WARNING: editor curator missing; script fallback created.";
    };
    [_curator] call ACW_fnc_zeusConfigure;
    while {!isNull _curator} do {
        if (!isNull player && {getAssignedCuratorUnit _curator != player}) then {
            private _previous = getAssignedCuratorLogic player;
            if (!isNull _previous && {_previous != _curator}) then {unassignCurator _previous;};
            unassignCurator _curator;
            player assignCurator _curator;
            diag_log format ["[ACW][ZEUS] Assigned: player=%1 curator=%2", player, _curator];
        };
        [] call ACW_fnc_zeusSync;
        sleep 2;
    };
};
