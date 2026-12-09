/*
    A38_fnc_combatResolve — virtual combat between formations that hold the same sector.

    Only virtual formations (not spawned by the engine) that have arrived (no destination)
    take part. Every side present takes losses in proportion to the hostile power it faces;
    losses never create strength, and broken formations get the WITHDRAW order.
    Aircraft resting in a linked sector with ammunition add 40% of their power to their
    side's fight and spend ammunition doing so.

    Params:
        0: ARRAY  sectors
        1: ARRAY  formations (modified in place)
        2: ARRAY  3x3 relation matrix (<0 hostile)
        3: NUMBER simulated seconds since the previous resolution
        4: NUMBER campaign time (seconds)
        5: CODE   random multiplier source (default 0.85..1.15)
    Returns: [formations, events]
*/
#include "..\..\a38_macros.hpp"
params ["_sectors", "_forms", "_relations", "_dt", "_now", ["_rng", {0.85 + random 0.3}]];

private _events = [];
private _k = 0.12 * (_dt / 600);

{
    private _sector = _x;
    private _sid = _sector select S_ID;
    private _owner = _sector select S_OWNER;
    private _links = _sector select S_LINKS;

    private _here = [[], [], []];
    private _air = [[], [], []];
    {
        if ((_x select F_ALIVE) && {!(_x select F_PHYS)} && {(_x select F_DEST) == ""}) then {
            if ((_x select F_SECTOR) == _sid) then {
                (_here select (_x select F_SIDE)) pushBack _forEachIndex;
            } else {
                if ((_x select F_TYPE) == "AIR" && {(_x select F_AMMO) >= 30} && {(_x select F_SECTOR) in _links}) then {
                    (_air select (_x select F_SIDE)) pushBack _forEachIndex;
                };
            };
        };
    } forEach _forms;

    private _power = [0, 0, 0];
    {
        private _side = _forEachIndex;
        private _bonus = [0, _sector select S_FORT] select (_side == _owner);
        private _p = 0;
        { _p = _p + ([_forms select _x, _bonus] call A38_fnc_formPower); } forEach _x;
        _power set [_side, _p];
    } forEach _here;

    private _hostileTo = {
        params ["_s"];
        private _e = 0;
        for "_o" from 0 to 2 do { if (_o != _s && {REL(_relations, _s, _o) < 0}) then { _e = _e + (_power select _o); }; };
        _e
    };
    private _effective = +_power;
    for "_s" from 0 to 2 do {
        if ((_power select _s) > 0 && {([_s] call _hostileTo) > 0}) then {
            {
                private _f = _forms select _x;
                _effective set [_s, (_effective select _s) + 0.4 * ([_f] call A38_fnc_formPower)];
                _f set [F_AMMO, ((_f select F_AMMO) - 5 * _dt / 600) max 0];
            } forEach (_air select _s);
        };
    };

    private _engaged = [];
    for "_s" from 0 to 2 do {
        private _enemy = 0;
        for "_o" from 0 to 2 do {
            if (_o != _s && {REL(_relations, _s, _o) < 0}) then { _enemy = _enemy + (_effective select _o); };
        };
        if ((_power select _s) > 0 && {_enemy > 0}) then {
            private _lossFrac = (_k * _enemy / ((_effective select _s) + _enemy) * (call _rng)) min 0.35;
            private _lost = 0;
            {
                private _f = _forms select _x;
                private _loss = (_f select F_STR) * _lossFrac;
                _lost = _lost + _loss;
                _f set [F_STR, ((_f select F_STR) - _loss) max 0];
                _f set [F_MORALE, ((_f select F_MORALE) - _lossFrac * 150) max 0];
                _f set [F_READY, ((_f select F_READY) - _lossFrac * 100) max 0];
                _f set [F_AMMO, ((_f select F_AMMO) - 10 * _dt / 600) max 0];
                _f set [F_EXP, ((_f select F_EXP) + 1) min 100];
                _f set [F_CONTACT, _now];
                if ((_f select F_STR) < 1) then {
                    _f set [F_STR, 0];
                    _f set [F_ALIVE, false];
                    _events pushBack ["DESTROYED", _sid, _f select F_ID, _s];
                } else {
                    if (((_f select F_STR) < 0.3 * (_f select F_MAX) || {(_f select F_MORALE) < 20}) && {(_f select F_ORDER) != "WITHDRAW"} && {(_f select F_TYPE) != "GAR"}) then {
                        _f set [F_ORDER, "WITHDRAW"];
                        _events pushBack ["BROKEN", _sid, _f select F_ID, _s];
                    };
                };
            } forEach (_here select _s);
            _engaged pushBack [_s, _lost];
        };
    };
    if (count _engaged > 0) then { _events pushBack ["COMBAT", _sid, _engaged, -1]; };
} forEach _sectors;

[_forms, _events]
