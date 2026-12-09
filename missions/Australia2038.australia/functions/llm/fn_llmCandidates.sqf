/*
    A38_fnc_llmCandidates — the offensive options a command could choose from (input for the LLM).

    Same intelligence rule as A38_fnc_strategicDecide: the estimate is what the command knows.
    The model may only pick one of these ids; anything else is discarded.

    Params: 0 side, 1 sectors, 2 formations, 3 relations
    Returns: [[sectorId, name, value, estimatedEnemyPower, ownPowerOnBorder], ...]
*/
#include "..\..\a38_macros.hpp"
params ["_side", "_sectors", "_forms", "_relations"];

private _ids = _sectors apply { _x select S_ID };
private _isFriendly = { params ["_o"]; _o >= 0 && {_o == _side || {REL(_relations, _side, _o) > 0}} };
private _power = { params ["_sid", "_hostile"];
    private _sum = 0;
    {
        if ((_x select F_ALIVE) && {(_x select F_SECTOR) == _sid} && {(_x select F_DEST) == ""}) then {
            private _s = _x select F_SIDE;
            private _match = if (_hostile) then { REL(_relations, _side, _s) < 0 } else { _s == _side };
            if (_match) then { _sum = _sum + ([_x] call A38_fnc_formPower); };
        };
    } forEach _forms;
    _sum
};

private _out = [];
{
    private _sec = _x;
    if (!([_sec select S_OWNER] call _isFriendly)) then {
        private _bases = (_sec select S_LINKS) select { private _k = _ids find _x; _k >= 0 && {((_sectors select _k) select S_OWNER) == _side} };
        if (count _bases > 0) then {
            private _intel = (_sec select S_INTEL) select _side;
            private _actual = [_sec select S_ID, true] call _power;
            private _est = switch (true) do { case (_intel >= 40): { _actual }; case (_intel >= 15): { _actual * 1.25 }; default { (_sec select S_VALUE) * 15 }; };
            private _own = 0;
            { _own = _own + ([_x, false] call _power); } forEach _bases;
            _out pushBack [_sec select S_ID, _sec select S_NAME, _sec select S_VALUE, round _est, round _own];
        };
    };
} forEach _sectors;
_out
