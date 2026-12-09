/*
    A38_fnc_controlStep — sector control, states and threat.

    Control changes only through military presence: a sector flips only when
    the hostile side holds it with no friendly force left and control reaches zero.
    A pinned sector (the besieged Willare of Act I) never falls: control stays at 15 or more
    and the owner does not change until the pin is lifted.
    States: STABLE, THREATENED, SKIRMISH, FIGHTING, CONTESTED, CAPTURED,
    CONSOLIDATING, RESTORING.
    NATO takes a sector faster than the others and settles in it faster: a player does not wait out the numbers.
    The other way to take one is the flag, A38_fnc_flagTick.

    Params:
        0: ARRAY  sectors (modified in place)
        1: ARRAY  formations (virtual and physical; physical strength is synced separately)
        2: ARRAY  relation matrix
        3: NUMBER simulated seconds
        4: ARRAY  optional ids of pinned sectors
    Returns: [sectors, events]
*/
#include "..\..\a38_macros.hpp"
params ["_sectors", "_forms", "_relations", "_dt", ["_pinned", []]];

private _events = [];
private _ids = _sectors apply { _x select S_ID };
private _presence = _sectors apply { [0, 0, 0] };
{
    if ((_x select F_ALIVE) && {(_x select F_DEST) == ""}) then {
        private _i = _ids find (_x select F_SECTOR);
        if (_i >= 0) then {
            private _p = _presence select _i;
            private _side = _x select F_SIDE;
            _p set [_side, (_p select _side) + ([_x] call A38_fnc_formPower)];
        };
    };
} forEach _forms;

private _minutes = _dt / 60;
{
    private _sector = _x;
    private _p = _presence select _forEachIndex;
    private _owner = _sector select S_OWNER;
    private _control = _sector select S_CONTROL;
    private _state = _sector select S_STATE;
    private _pin = (_sector select S_ID) in _pinned;
    private _friendly = 0;
    private _hostile = 0;
    private _attacker = -1;
    private _best = 0;
    for "_s" from 0 to 2 do {
        private _v = _p select _s;
        if (_v > 0) then {
            if (_owner >= 0 && {_s == _owner || {REL(_relations, _owner, _s) > 0}}) then {
                _friendly = _friendly + _v;
            } else {
                if (_owner < 0 || {REL(_relations, _owner, _s) < 0}) then {
                    _hostile = _hostile + _v;
                    if (_v > _best) then { _best = _v; _attacker = _s; };
                };
            };
        };
    };

    if (_hostile > 0) then {
        if (_friendly > 0) then {
            private _ratio = _hostile / (_friendly + _hostile);
            _state = ["SKIRMISH", "FIGHTING"] select (_ratio > 0.2);
            _control = (_control - 6 * _minutes * _ratio) max ([5, 15] select _pin);
        } else {
            _state = "CONTESTED";
            _control = _control - ([10, 25] select (_attacker == SIDE_W)) * _minutes;
            if (_pin) then {
                _control = _control max 15;
            } else {
                if (_control <= 0) then {
                    _events pushBack ["CAPTURED", _sector select S_ID, _owner, _attacker];
                    _owner = _attacker;
                    _control = [10, 60] select (_attacker == SIDE_W);
                    _state = "CAPTURED";
                };
            };
        };
    } else {
        if (_owner >= 0) then {
            _control = _control + ([2, 8] select (_owner == SIDE_W)) * _minutes;
            _state = switch (true) do {
                case (_control < 50): {"CONSOLIDATING"};
                case (_control < 80): {"RESTORING"};
                default {"STABLE"};
            };
        };
    };

    _sector set [S_OWNER, _owner];
    _sector set [S_CONTROL, (_control max 0) min 100];
    _sector set [S_STATE, _state];
} forEach _sectors;

// Threat: hostile power in linked sectors against the force holding the sector
{
    private _sector = _x;
    private _owner = _sector select S_OWNER;
    private _threat = 0;
    if (_owner >= 0) then {
        private _near = 0;
        {
            private _j = _ids find _x;
            if (_j >= 0) then {
                private _p = _presence select _j;
                for "_s" from 0 to 2 do {
                    if (REL(_relations, _owner, _s) < 0) then { _near = _near + (_p select _s); };
                };
            };
        } forEach (_sector select S_LINKS);
        private _own = (_presence select _forEachIndex) select _owner;
        _threat = (round (_near / (_own + 1) * 25)) min 100;
        if (_threat >= 40 && {(_sector select S_STATE) == "STABLE"}) then { _sector set [S_STATE, "THREATENED"]; };
    };
    _sector set [S_THREAT, _threat];
} forEach _sectors;

[_sectors, _events]
