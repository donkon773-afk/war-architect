/*
    A38_fnc_physOrders — translates the formation order into engine waypoints.

    Moving formations get a MOVE toward the destination sector; motorised and mechanised
    infantry are given their formation's vehicles and mount up. Holding formations
    dismount and defend: garrisons use LAMBS garrison when LAMBS is loaded,
    infantry patrols, vehicles hold near the centre. LAMBS only drives the fight
    itself; strategic destinations come from here alone.
    Orders run where the group is local (server or headless client).
    Groups handed to the Multi-Agent Combat Simulator (A38_macs, A38_fnc_macsTick) get their
    waypoints from the side agents instead, unless a player commands their formation.
    A group that got a waypoint from Zeus keeps it for five minutes (A38_fnc_zeusOrder).

    Params: 0: NUMBER index in A38_FORMATIONS
*/
#include "..\..\a38_macros.hpp"
params ["_idx"];

private _f = A38_FORMATIONS select _idx;
private _r = A38_PHYS findIf { (_x select PH_FID) == (_f select F_ID) };
if (_r < 0) exitWith {};
private _rec = A38_PHYS select _r;
private _target = _f select F_DEST;
private _sid = [_f select F_SECTOR, _target] select (_target != "");
private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
if (_j < 0) exitWith {};
private _pos = (A38_SECTORS select _j) select S_POS;
private _vehicles = (_rec select PH_VEHICLES) select { alive _x && {(_x emptyPositions "Cargo") > 0} };
private _mode = ["HOLD", "MOVE"] select (_target != "");
private _order = _f select F_ORDER;

private _byPlayer = (_f select F_CMD) == "PLAYER";
{
    if (({ alive _x } count units _x) > 0 && {_byPlayer || {!(_x getVariable ["A38_macs", false])}} && {(_x getVariable ["A38_zeusUntil", -1]) < time}) then {
        private _args = [_x, _mode, _pos, _f select F_TYPE, _vehicles, _order];
        if (local _x) then { _args call A38_fnc_groupOrders; } else { _args remoteExec ["A38_fnc_groupOrders", groupOwner _x]; };
    };
} forEach (_rec select PH_GROUPS);
