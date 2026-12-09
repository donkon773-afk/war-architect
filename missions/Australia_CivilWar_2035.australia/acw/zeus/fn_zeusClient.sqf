/* Reattaches to replacement display 46 and respawned players; Loaded restarts this loop. */
if (!hasInterface) exitWith {};
if !(scriptDone (missionNamespace getVariable ["ACW_zeusClientHandle", scriptNull])) exitWith {};
ACW_zeusClientHandle = [] spawn {
    disableSerialization;
    [] call ACW_fnc_zeusInventoryCache;
    while {true} do {
        private _display = findDisplay 46;
        if (!isNull _display && {!(_display getVariable ["ACW_zeusKeysReady", false])}) then {
            _display setVariable ["ACW_zeusKeysReady", true];
            _display displayAddEventHandler ["KeyDown", {
                params ["_display", "_key", "_shift", "_ctrl", "_alt"];
                private _zeusKeys = actionKeys "CuratorInterface";
                if ((_key == 21 || {_key in _zeusKeys}) && {!_shift && {!_ctrl && {!_alt}}}) exitWith {
                    [] call ACW_fnc_zeusOpen;
                    true
                };
                false
            }];
        };
        if (!isNull player) then {
            if !((player getVariable ["ACW_zeusActionId", -1]) in actionIDs player) then {
                player setVariable ["ACW_zeusActionReady", true];
                private _actionId=player addAction ["<t color='#77cfff'>Zeus — полный редактор [Y]</t>", {[] call ACW_fnc_zeusOpen;}, nil, 1.5, false, true, "", "!isNull getAssignedCuratorLogic _this"];
                player setVariable ["ACW_zeusActionId",_actionId];
            };
            private _curator = getAssignedCuratorLogic player;
            if (!isNull _curator && {!(_curator getVariable ["ACW_zeusClientReady", false])}) then {
                _curator setVariable ["ACW_zeusClientReady", true];
                {
                    [_curator, _x, ["%ALL"]] call BIS_fnc_setCuratorAttributes;
                } forEach ["object", "player", "group", "waypoint", "marker"];
                {
                    _curator addEventHandler [_x, {(_this select 1) spawn ACW_fnc_zeusAttributes;}];
                } forEach ["CuratorObjectDoubleClicked", "CuratorGroupDoubleClicked", "CuratorWaypointDoubleClicked", "CuratorMarkerDoubleClicked"];
                diag_log "[ACW][ZEUS] Client key and full attribute handlers ready.";
            };
        };
        uiSleep 0.5;
    };
};
