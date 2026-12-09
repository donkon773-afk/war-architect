/*
    A38_fnc_physSync — writes the state of engine units back into their formation.

    Strength = strength at spawn x surviving fraction of the spawned men, so the
    virtual record never gains what the engine lost. Position follows the first
    alive leader; arrival is registered within 300 m of the destination sector.

    Params: 0: NUMBER index in A38_FORMATIONS
*/
#include "..\..\a38_macros.hpp"
params ["_idx"];

private _f = A38_FORMATIONS select _idx;
private _r = A38_PHYS findIf { (_x select PH_FID) == (_f select F_ID) };
if (_r < 0) exitWith { _f set [F_PHYS, false]; };
(A38_PHYS select _r) params ["_fid", "_groups", "", "_spawned", "_strAtSpawn"];

private _alive = 0;
private _leader = objNull;
private _combat = false;
{
    private _members = (units _x) select { alive _x && {!isPlayer _x} && {(_x getVariable ["A38_fid", ""]) == _fid} };
    _alive = _alive + count _members;
    if (count _members > 0) then {
        private _lead = leader _x;
        if !(_lead in _members) then { _lead = _members select 0; };
        if (isNull _leader) then { _leader = _lead; };
        if (behaviour _lead == "COMBAT") then { _combat = true; };
    };
} forEach _groups;

_f set [F_STR, (_strAtSpawn * _alive / (_spawned max 1)) min (_f select F_STR)];
if (_combat) then {
    _f set [F_CONTACT, A38_NOW];
    _f set [F_AMMO, ((_f select F_AMMO) - 0.5) max 0];
};

if (_alive == 0) exitWith {
    _f set [F_STR, 0];
    _f set [F_ALIVE, false];
    _f set [F_PHYS, false];
    A38_PHYS deleteAt _r;
    [[[A38_NOW, "DESTROYED", _f select F_SECTOR, _fid, _f select F_SIDE]]] call A38_fnc_handleEvents;
};

if (!isNull _leader) then {
    private _p = getPosATL _leader;
    _f set [F_POS, [_p select 0, _p select 1, 0]];
};
private _dest = _f select F_DEST;
if (_dest != "") then {
    private _j = A38_SECTORS findIf { (_x select S_ID) == _dest };
    if (_j >= 0 && {((_f select F_POS) distance2D ((A38_SECTORS select _j) select S_POS)) < 300}) then {
        _f set [F_SECTOR, _dest];
        _f set [F_DEST, ""];
        [_idx] call A38_fnc_physOrders;
    };
};
