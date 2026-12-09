/*
    A38_fnc_eventsEvaluate — checks political events and story chain steps.

    An event fires when all its conditions hold, its own cooldown and its exclusive
    group allow it, and a roll passes the per-hour chance scaled to the elapsed time.
    Fired events are recorded in the story; their effects are returned, not applied.

    Params:
        0: ARRAY  event definitions (data\events.sqf)
        1: ARRAY  politics
        2: ARRAY  commands
        3: ARRAY  sectors
        4: ARRAY  story (ST_FIRED is appended in place)
        5: NUMBER campaign time
        6: NUMBER simulated seconds since the last evaluation
        7: CODE   random source returning 0..1 (default random 1)
    Returns: [fired [[id, title, text]], effects]
*/
#include "..\..\a38_macros.hpp"
params ["_defs", "_politics", "_commands", "_sectors", "_story", "_now", "_dt", ["_rng", {random 1}]];

private _fired = [];
private _effects = [];
private _ids = _sectors apply { _x select S_ID };
private _defIds = _defs apply { _x select 0 };

private _compare = {
    params ["_a", "_op", "_b"];
    switch (_op) do { case ">=": { _a >= _b }; case "<=": { _a <= _b }; case "!=": { _a != _b }; default { _a == _b }; }
};
private _chainStage = {
    params ["_chain"];
    private _i = (_story select ST_CHAINS) findIf { (_x select 0) == _chain };
    if (_i < 0) then { 0 } else { ((_story select ST_CHAINS) select _i) select 1 }
};
private _owner = {
    params ["_sid"];
    private _j = _ids find _sid;
    if (_j < 0) then { -1 } else { (_sectors select _j) select S_OWNER }
};
private _lastFired = {
    params ["_id"];
    private _t = -1e12;
    { if ((_x select 0) == _id) then { _t = _t max (_x select 1); }; } forEach (_story select ST_FIRED);
    _t
};

private _holds = {
    params ["_c"];
    switch (_c select 0) do {
        case "P": { [(_politics select (_c select 1)), _c select 2, _c select 3] call _compare };
        case "LOSSES": {
            private _i = _commands findIf { (_x select C_SIDE) == (_c select 1) };
            _i >= 0 && {[((_commands select _i) select C_LOSSES), _c select 2, _c select 3] call _compare}
        };
        case "OWNS": { ([_c select 2] call _owner) == (_c select 1) };
        case "NOTOWNS": { ([_c select 2] call _owner) != (_c select 1) };
        case "COUNT": { [({ (_x select S_OWNER) == (_c select 1) } count _sectors), _c select 2, _c select 3] call _compare };
        case "CHAIN": { [[_c select 1] call _chainStage, _c select 2, _c select 3] call _compare };
        case "TIME": { [_now, _c select 1, _c select 2] call _compare };
        case "STATE": {
            private _j = _ids find (_c select 1);
            _j >= 0 && {((_sectors select _j) select S_STATE) == (_c select 2)}
        };
        case "FIRED": { ([_c select 1] call _lastFired) > -1e12 };
        case "NOTFIRED": { ([_c select 1] call _lastFired) <= -1e12 };
        case "EVIDENCE": { [({ (_x select 1) && {_x select 2} } count (_story select ST_EVIDENCE)), _c select 1, _c select 2] call _compare };
        case "REL": { [REL(_politics select P_RELATIONS, _c select 1, _c select 2), _c select 3, _c select 4] call _compare };
        default { false };
    }
};

{
    _x params ["_id", "_title", "_text", "_conds", "_chance", "_cooldown", "_group", "_fx"];
    private _ready = (_now - ([_id] call _lastFired)) >= _cooldown;
    if (_ready && {_group != ""}) then {
        {
            private _k = _defIds find (_x select 0);
            if (_k >= 0 && {((_defs select _k) select 6) == _group} && {_now - (_x select 1) < _cooldown}) then { _ready = false; };
        } forEach (_story select ST_FIRED);
    };
    if (_ready && {(_conds findIf { !([_x] call _holds) }) < 0}) then {
        private _p = if (_chance >= 1) then { 1 } else { 1 - ((1 - _chance) ^ (_dt / 3600)) };
        if ((call _rng) < _p) then {
            (_story select ST_FIRED) pushBack [_id, _now];
            _fired pushBack [_id, _title, _text];
            _effects append _fx;
        };
    };
} forEach _defs;

[_fired, _effects]
