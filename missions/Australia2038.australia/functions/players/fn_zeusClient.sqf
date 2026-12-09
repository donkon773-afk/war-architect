/*
    A38_fnc_zeusClient — on the Zeus player's machine (client): curator events run where the
    curator player is, so the waypoint handler is added here; then a short note how to open Zeus.
*/
if (!hasInterface) exitWith {};
params ["_curator"];
private _deadline = diag_tickTime + 30;
waitUntil { sleep 0.25; (getAssignedCuratorLogic player) isEqualTo _curator || {diag_tickTime > _deadline} };
if (isNull _curator || {getAssignedCuratorLogic player != _curator}) exitWith {};
if !(_curator getVariable ["A38_zeusEh", false]) then {
    _curator setVariable ["A38_zeusEh", true];
    // attribute lists also where the curator is used (see A38_fnc_zeusGrant): double-click opens the attributes window
    { [_curator, _x, ["%ALL"]] call BIS_fnc_setCuratorAttributes; } forEach ["object", "player", "group", "waypoint", "marker"];
    _curator addEventHandler ["CuratorWaypointPlaced", {
        params ["_curator", "_group"];
        [_group] remoteExecCall ["A38_fnc_zeusOrder", 2];
    }];
};
["Зевс: полный доступ — все модули и аддоны, без ограничений по очкам, вся война редактируема. Открыть: клавиша Y.", true] call A38_fnc_playerMessage;
