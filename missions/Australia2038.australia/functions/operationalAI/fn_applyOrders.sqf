/*
    A38_fnc_applyOrders — writes strategic orders into formation records.

    Params:
        0: ARRAY formations (modified in place)
        1: ARRAY orders [[formationId, order, destinationId]]
    Returns: ARRAY indices of formations whose order changed
*/
#include "..\..\a38_macros.hpp"
params ["_forms", "_orders"];

private _changed = [];
{
    _x params ["_fid", "_what", "_dest"];
    private _i = _forms findIf { (_x select F_ID) == _fid };
    if (_i >= 0) then {
        private _f = _forms select _i;
        _f set [F_ORDER, _what];
        _f set [F_DEST, [_dest, ""] select (_what == "HOLD")];
        _changed pushBack _i;
    };
} forEach _orders;

_changed
