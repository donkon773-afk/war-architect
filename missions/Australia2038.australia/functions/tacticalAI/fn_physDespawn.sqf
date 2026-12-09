/*
    A38_fnc_physDespawn — returns a physical formation to the virtual layer after syncing its losses.
    Params: 0: NUMBER index in A38_FORMATIONS
*/
#include "..\..\a38_macros.hpp"
params ["_idx"];

[_idx] call A38_fnc_physSync;
private _f = A38_FORMATIONS select _idx;
private _r = A38_PHYS findIf { (_x select PH_FID) == (_f select F_ID) };
if (_r < 0) exitWith {};
(A38_PHYS select _r) params ["_fid", "_groups", "_vehicles"];

{
    private _grp = _x;
    {
        if (!isPlayer _x && {(_x getVariable ["A38_fid", ""]) == _fid}) then {
            if (vehicle _x != _x && {!((vehicle _x) in _vehicles)}) then { moveOut _x; };
            deleteVehicle _x;
        };
    } forEach units _grp;
    if (count units _grp == 0) then { deleteGroup _grp; };
} forEach _groups;
{ if (alive _x && {(crew _x findIf { alive _x }) < 0}) then { deleteVehicle _x; }; } forEach _vehicles;

A38_PHYS deleteAt _r;
_f set [F_PHYS, false];
if (A38_DEBUG) then { ["PHYS", ["despawned %1, strength %2", _fid, round (_f select F_STR)]] call A38_fnc_log; };
