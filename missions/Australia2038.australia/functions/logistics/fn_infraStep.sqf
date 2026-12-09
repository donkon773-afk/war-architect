/*
    A38_fnc_infraStep — infrastructure wear and repair.

    Fighting destroys infrastructure (roads, bridges, utilities); quiet supplied
    sectors slowly repair it. Infrastructure scales supply regeneration in
    A38_fnc_supplyStep and feeds the destruction index of the political model.

    Params:
        0: ARRAY  sectors (modified in place)
        1: NUMBER simulated seconds
    Returns: sectors
*/
#include "..\..\a38_macros.hpp"
params ["_sectors", "_dt"];

private _minutes = _dt / 60;
{
    private _rate = switch (_x select S_STATE) do {
        case "FIGHTING": { -2 };
        case "CONTESTED": { -1.5 };
        case "SKIRMISH": { -0.5 };
        case "CAPTURED": { -0.5 };
        default { [0, 0.5] select ((_x select S_SUPPLY) >= 50) };
    };
    _x set [S_INFRA, (((_x select S_INFRA) + _rate * _minutes) max 0) min 100];
} forEach _sectors;

_sectors
