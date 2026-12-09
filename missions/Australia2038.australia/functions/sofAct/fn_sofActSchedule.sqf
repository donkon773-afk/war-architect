/*
    A38_fnc_sofActSchedule — brings tagged West contingents forward. Pure, works in place on the commands.

    Every row of the West command with a tag from the list gets t = min(t, now + firstDelay + i * delayStep),
    i counting the rows found in their order. A contingent that is already closer keeps its date.

    Params: 0 commands, 1 ARRAY tags, 2 NUMBER campaign time, 3 NUMBER first delay, 4 NUMBER delay step
    Returns: commands
*/
#include "..\..\a38_macros.hpp"
params ["_commands", "_tags", "_now", "_firstDelay", "_delayStep"];
private _i = 0;
{
    if ((_x select C_SIDE) == SIDE_W) then {
        {
            if ((_x param [5, ""]) in _tags) then {
                _x set [0, (_x select 0) min (_now + _firstDelay + _i * _delayStep)];
                _i = _i + 1;
            };
        } forEach (_x select C_ARRIVALS);
    };
} forEach _commands;
_commands
