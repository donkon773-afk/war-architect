/*
    A38_fnc_hasAirfield — true when the sector contains an airport or airstrip of the map.
    Params: 0: ARRAY sector record
*/
#include "..\..\a38_macros.hpp"
params ["_sector"];
((_sector select S_OBJECTS) findIf { (_x select 0) in ["airport", "airstrip"] }) >= 0
