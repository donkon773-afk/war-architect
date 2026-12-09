/*
    AWX_fnc_buildPlayer  (client, spawned by AWX_fnc_postInit)
    Player-as-faction variant with Build.enabled = 1: a player of the scenario side gets
    "Строительство…" (on foot, anywhere: AWX_fnc_buildMenu) and, inside the base or a
    FOB, "Штаб стороны…" (AWX_fnc_buildHub: transfer, drop points, jumps, respawn point).
    AWX_buildHere (1 s loop) tells whether the player stands in such a hub.
    The actions are re-added after respawn.
*/
if (!hasInterface) exitWith {};
if (([["Build", "enabled"], 0] call AWX_fnc_cfg) != 1) exitWith {};
private _name = toLowerANSI (["playerSide", "rebels"] call AWX_fnc_cfg);
if !(_name in ["occupants", "invaders"]) exitWith {};
waitUntil { sleep 1; !isNull player && {!isNil "initClientDone"} && {!isNil "AWX_serverReady"} };
if !([player] call AWX_fnc_isPlayerFactionUnit) exitWith {};
AWX_buildHere = false;

AWX_buildPlayerActions = {
    params ["_unit"];
    _unit addAction ["<t color='#9fd86b'>Строительство…</t>", { [] spawn AWX_fnc_buildMenu }, nil, 0.9, false, true, "",
        "_this == _target && {vehicle _this == _this} && {isNil 'AWX_placing'}"];
    _unit addAction ["<t color='#9fd86b'>Штаб стороны…</t>", { [] spawn AWX_fnc_buildHub }, nil, 0.85, false, true, "",
        "_this == _target && {vehicle _this == _this} && {AWX_buildHere}"];
};
[player] call AWX_buildPlayerActions;
player addEventHandler ["Respawn", { params ["_unit"]; [_unit] call AWX_buildPlayerActions }];
["buildPlayer: actions for %1", name player] call AWX_fnc_log;

private _side = call AWX_fnc_playerSideValue;
while { isNil "AWX_ended" } do {
    sleep 1;
    AWX_buildHere = (([_side] call AWX_fnc_buildAreas) findIf { (_x select 2) in ["base", "fob"] && {(player distance2D (_x select 0)) <= (_x select 1)} }) >= 0;
};
