/*
    A38_fnc_supplyStep — supply lines, resupply and replacement from the finite reserve.

    A sector is supplied when it connects to a logistics hub of its owner through
    land or sea links held by the owner or its allies; cut-off sectors lose supply.
    Regeneration scales with infrastructure; logistics formations (LOG) in the sector
    add to it. Formations resting in a friendly sector restore ammo, fuel, readiness
    and morale at the sector's expense; aircraft only at a friendly airfield, and
    away from one they burn fuel and ammunition. Strength comes back only from the
    command reserve, never from nothing.

    Params:
        0: ARRAY  sectors (modified in place)
        1: ARRAY  formations (modified in place)
        2: ARRAY  commands (modified in place)
        3: ARRAY  relation matrix
        4: NUMBER simulated seconds
        5: NUMBER campaign time
    Returns: [sectors, formations, commands, connectedIdsPerSide]
*/
#include "..\..\a38_macros.hpp"
params ["_sectors", "_forms", "_commands", "_relations", "_dt", "_now"];

private _ids = _sectors apply { _x select S_ID };
private _minutes = _dt / 60;
private _friendlyTo = { params ["_side", "_o"]; _o >= 0 && {_o == _side || {REL(_relations, _side, _o) > 0}} };

private _connected = [[], [], []];
for "_side" from 0 to 2 do {
    private _queue = [];
    { if ((_x select S_HUB) && {(_x select S_OWNER) == _side}) then { _queue pushBack (_x select S_ID); }; } forEach _sectors;
    private _seen = +_queue;
    while {count _queue > 0} do {
        private _sec = _sectors select (_ids find (_queue deleteAt 0));
        {
            private _j = _ids find _x;
            if (_j >= 0 && {!(_x in _seen)} && {[_side, (_sectors select _j) select S_OWNER] call _friendlyTo}) then {
                _seen pushBack _x;
                _queue pushBack _x;
            };
        } forEach ((_sec select S_LINKS) + (_sec select S_SEALINKS));
    };
    _connected set [_side, _seen];
};

{
    private _sector = _x;
    private _owner = _sector select S_OWNER;
    if (_owner >= 0) then {
        private _sid = _sector select S_ID;
        private _log = {
            (_x select F_ALIVE) && {(_x select F_TYPE) == "LOG"} && {(_x select F_SECTOR) == _sid} && {(_x select F_DEST) == ""} && {[_owner, _x select F_SIDE] call _friendlyTo}
        } count _forms;
        private _delta = if (_sid in (_connected select _owner)) then {
            3 * _minutes * (0.4 + 0.6 * (_sector select S_INFRA) / 100)
        } else {
            -1 * _minutes
        };
        _delta = _delta + 2 * _minutes * (_log min 2);
        _sector set [S_SUPPLY, (((_sector select S_SUPPLY) + _delta) max 0) min 100];
    };
} forEach _sectors;

{
    private _f = _x;
    if ((_f select F_ALIVE) && {!(_f select F_PHYS)} && {(_f select F_DEST) == ""}) then {
        private _j = _ids find (_f select F_SECTOR);
        private _side = _f select F_SIDE;
        private _isAir = (_f select F_TYPE) == "AIR";
        if (_j >= 0) then {
            private _sec = _sectors select _j;
            private _friendly = [_side, _sec select S_OWNER] call _friendlyTo;
            if (_isAir && {!(_friendly && {[_sec] call A38_fnc_hasAirfield})}) then {
                _f set [F_FUEL, ((_f select F_FUEL) - 2 * _minutes) max 0];
                _f set [F_AMMO, ((_f select F_AMMO) - 1 * _minutes) max 0];
            } else {
                if (_friendly && {_now - (_f select F_CONTACT) > 300}) then {
                    private _gain = 5 * _minutes;
                    {
                        private _missing = (100 - (_f select _x)) max 0;
                        private _add = (_gain min _missing) min ((_sec select S_SUPPLY) * 4);
                        if (_add > 0) then {
                            _f set [_x, (_f select _x) + _add];
                            _sec set [S_SUPPLY, ((_sec select S_SUPPLY) - _add * 0.25) max 0];
                        };
                    } forEach [F_AMMO, F_FUEL, F_READY, F_MORALE];

                    private _c = _commands findIf { (_x select C_SIDE) == _side };
                    if (_c >= 0 && {(_f select F_SECTOR) in (_connected select _side)} && {(_f select F_ORDER) in ["HOLD", "WITHDRAW", "REINFORCE"]}) then {
                        private _cmd = _commands select _c;
                        private _add = (((_f select F_MAX) - (_f select F_STR)) min (2 * _minutes)) min (_cmd select C_RESERVE);
                        if (_add > 0) then {
                            _f set [F_STR, (_f select F_STR) + _add];
                            _cmd set [C_RESERVE, (_cmd select C_RESERVE) - _add];
                        };
                    };
                };
            };
        };
    };
} forEach _forms;

[_sectors, _forms, _commands, _connected]
