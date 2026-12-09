/*
    A38_fnc_playersPublish — broadcasts [uid, points, rank] of every known player.
*/
#include "..\..\a38_macros.hpp"
A38_PLAYERS_PUBLIC = A38_PLAYERS apply { [_x select PL_UID, _x select PL_POINTS, _x select PL_RANK] };
publicVariable "A38_PLAYERS_PUBLIC";
