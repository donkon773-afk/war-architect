/* Reattaches to replacement display 46 and respawned players; Loaded restarts this loop. */
if (!hasInterface || {!isServer}) exitWith {};
if !(scriptDone (missionNamespace getVariable ["ACW_zeusClientHandle", scriptNull])) exitWith {};
ACW_zeusClientHandle = [] spawn {
    disableSerialization;
    [] call ACW_fnc_zeusInventoryCache;
    while {true} do {
        if (!isNull player) then {
            private _curator = getAssignedCuratorLogic player;
            if (!isNull _curator && {!(_curator getVariable ["ACW_zeusClientReady", false])}) then {
                _curator setVariable ["ACW_zeusClientReady", true];
                {
                    [_curator, _x, ["%ALL"]] call BIS_fnc_setCuratorAttributes;
                } forEach ["object", "player", "group", "waypoint", "marker"];
                if(isNil "zen_attributes_fnc_open")then{
                    {_curator addEventHandler [_x,{(_this select 1)spawn ACW_fnc_zeusAttributes;}];}forEach["CuratorObjectDoubleClicked","CuratorGroupDoubleClicked","CuratorWaypointDoubleClicked","CuratorMarkerDoubleClicked"];
                };
                diag_log "[ACW][ZEUS] Client key and full attribute handlers ready.";
            };
        };
        uiSleep 0.5;
    };
};
