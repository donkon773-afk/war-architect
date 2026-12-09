/*
    A38_fnc_zeusGrant — gives one player his curator with full access (server, spawned).
    Called when a player joins (initPlayerServer.sqf) and after every respawn. The curator is
    kept per player uid until disconnect and moves to his new body. Who may have it: the A38_Zeus parameter
    (1 the host / singleplayer player and logged-in admins, 2 everyone).

    The engine initializes the eight Game Master modules placed in mission.sqm. Their Owner
    points to an intentionally undefined variable so this function is the only allocator.
    In singleplayer a blank Owner would make each module try to take over the same player.
    Params: 0 OBJECT player
*/
params ["_unit"];
if (!isServer || {isNull _unit}) exitWith {};
waitUntil { sleep 0.5; !isNil "A38_READY" && {A38_READY} && {!isNil "A38_ZEUS"} };
private _mode = ["A38_Zeus", 1] call BIS_fnc_getParamValue;
if (_mode == 0 || {!alive _unit}) exitWith {};
if (_mode == 1 && {!local _unit} && {(admin (owner _unit)) == 0}) exitWith {};

private _uid = getPlayerUID _unit;
if (_uid == "") then { _uid = "_SP_PLAYER_"; };
private _curator = A38_ZEUS getOrDefault [_uid, objNull];
private _new = isNull _curator;
if (_new) then {
    private _taken = values A38_ZEUS;
    {
        private _c = missionNamespace getVariable [_x, objNull];
        if (isNull _curator && {!isNull _c} && {!(_c in _taken)}) then { _curator = _c; };
    } forEach ["A38_curator1", "A38_curator2", "A38_curator3", "A38_curator4", "A38_curator5", "A38_curator6", "A38_curator7", "A38_curator8"];
};
if (isNull _curator) exitWith { ["ZEUS", ["no mission curator available for %1", _uid]] call A38_fnc_log; };
if (_new) then {
    _curator setVariable ["showNotification", false, true];
    { _curator setCuratorCoef [_x, 0]; } forEach ["Place", "Edit", "Delete", "Destroy", "Group", "Synchronize"];
    _curator addCuratorAddons activatedAddons;
    { [_curator, _x, ["%ALL"]] call BIS_fnc_setCuratorAttributes; } forEach ["object", "player", "group", "waypoint", "marker"];
    A38_ZEUS set [_uid, _curator];
};
if !((getAssignedCuratorUnit _curator) isEqualTo _unit) then {
    unassignCurator _curator;
    _unit assignCurator _curator;
};
_curator addCuratorEditableObjects [(allUnits + vehicles) - allPlayers, true];
[_curator] remoteExec ["A38_fnc_zeusClient", _unit];
["ZEUS", ["curator %1 for %2 (%3)", vehicleVarName _curator, name _unit, _uid]] call A38_fnc_log;
