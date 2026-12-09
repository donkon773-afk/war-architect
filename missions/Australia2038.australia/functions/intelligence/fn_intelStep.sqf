/*
    A38_fnc_intelStep — what each side knows about each sector (0..100).

    Own and allied sectors, and sectors where the side has a formation, are fully known.
    Sectors adjacent to the side's territory are scouted up to 60; everything
    else decays by one point per simulated minute, so old knowledge goes stale.

    Params:
        0: ARRAY  sectors (modified in place)
        1: ARRAY  formations
        2: ARRAY  relation matrix
        3: NUMBER simulated seconds
    Returns: sectors
*/
#include "..\..\a38_macros.hpp"
params ["_sectors", "_forms", "_relations", "_dt"];

private _ids = _sectors apply { _x select S_ID };
private _minutes = _dt / 60;
private _friendlyTo = { params ["_side", "_o"]; _o >= 0 && {_o == _side || {REL(_relations, _side, _o) > 0}} };

private _presentSides = _sectors apply { [false, false, false] };
{
    if ((_x select F_ALIVE) && {(_x select F_DEST) == ""}) then {
        private _i = _ids find (_x select F_SECTOR);
        if (_i >= 0) then {
            private _side = _x select F_SIDE;
            (_presentSides select _i) set [_side, true];
            for "_a" from 0 to 2 do {
                if (_a != _side && {REL(_relations, _side, _a) > 0}) then { (_presentSides select _i) set [_a, true]; };
            };
        };
    };
} forEach _forms;

{
    private _sector = _x;
    private _intel = +(_sector select S_INTEL);
    private _present = _presentSides select _forEachIndex;
    for "_side" from 0 to 2 do {
        private _value = _intel select _side;
        if ([_side, _sector select S_OWNER] call _friendlyTo || {_present select _side}) then {
            _value = 100;
        } else {
            private _adjacent = (_sector select S_LINKS) findIf {
                private _j = _ids find _x;
                _j >= 0 && {[_side, (_sectors select _j) select S_OWNER] call _friendlyTo}
            };
            if (_adjacent >= 0 && {_value < 60}) then {
                _value = (_value + 3 * _minutes) min 60;
            } else {
                _value = (_value - _minutes) max 0;
            };
        };
        _intel set [_side, _value];
    };
    _sector set [S_INTEL, _intel];
} forEach _sectors;

_sectors
