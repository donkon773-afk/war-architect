/*
    A38_fnc_formPower — combat power of one formation.

    Params:
        0: ARRAY  formation record
        1: NUMBER defence bonus in percent (fortification of the sector the formation holds)
    Returns: NUMBER
*/
#include "..\..\a38_macros.hpp"
params ["_f", ["_defBonus", 0]];

private _ready = 0.3 + 0.7 * ((_f select F_READY) / 100);
private _morale = 0.5 + (_f select F_MORALE) / 200;
private _ammo = 0.4 + 0.6 * (((_f select F_AMMO) min 100) / 100);
(_f select F_STR) * TYPE_FACTOR(_f select F_TYPE) * _ready * _morale * _ammo * (1 + _defBonus / 100)
