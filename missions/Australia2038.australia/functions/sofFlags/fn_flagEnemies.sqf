/*
    A38_fnc_flagEnemies — what still holds a district against its flag (server).

    The men and crews of the enemy within 400 m of the flag (less in a small district), and the enemy formations of
    the sector that have not come out on the map yet. A formation on the map is counted by its men.

    Params: 0 ARRAY sector, 1 OBJECT flag
    Returns: [ARRAY men and vehicles, NUMBER formations still virtual]
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith { [[], 0] };
params ["_sector", "_flag"];
private _radius = (_sector select S_RADIUS) min 400;
private _left = (_flag nearEntities [["CAManBase", "LandVehicle"], _radius]) select {
    private _who = effectiveCommander _x;
    alive _x && {!isNull _who} && {!captive _who} && {(west getFriend side group _who) < 0.6}
};
private _sid = _sector select S_ID;
private _rels = A38_POLITICS select P_RELATIONS;
private _waiting = 0;
if (count A38_PHYS < (A38_PROFILE select 0)) then {
    _waiting = {
        (_x select F_ALIVE) && {!(_x select F_PHYS)} && {(_x select F_SECTOR) == _sid} && {(_x select F_DEST) == ""}
        && {(_x select F_STR) > 0} && {REL(_rels, SIDE_W, _x select F_SIDE) < 0}
    } count A38_FORMATIONS;
};
[_left, _waiting]
