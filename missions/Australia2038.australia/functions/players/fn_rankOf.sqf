/*
    A38_fnc_rankOf — rank index for service points (thresholds RANK_POINTS).
    Params: 0: NUMBER points
    Returns: NUMBER 0..6
*/
#include "..\..\a38_macros.hpp"
params ["_points"];
private _rank = 0;
{ if (_points >= _x) then { _rank = _forEachIndex; }; } forEach RANK_POINTS;
_rank
