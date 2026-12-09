/*
    A38_fnc_strategicDecide — one decision cycle of a strategic command.

    The command sees enemy strength only through its own intelligence:
    a sector known at 40+ is seen as it is, 15..39 is overestimated by 25%,
    below that the command assumes a doctrinal estimate from the sector value.

    Decisions, in order:
      1. close finished offensives (success, or failure -> 30 min operational pause)
      2. HOLD for formations that reached a friendly sector
      3. WITHDRAW damaged or broken formations to the best supplied linked sector
      4. REINFORCE threatened or fighting own sectors from quiet neighbours
      5. ATTACK a linked enemy/neutral sector when the force ratio allows it
         (number of offensives and the required ratio depend on war intensity)

    Params:
        0: NUMBER side index
        1: ARRAY  sectors
        2: ARRAY  formations (read only)
        3: ARRAY  relation matrix
        4: ARRAY  command record (copied, not modified)
        5: NUMBER intensity 0 truce, 1 low, 2 moderate, 3 high, 4 critical
        6: NUMBER campaign time
        7: STRING preferred offensive target (validated LLM advice), "" for none
        8: BOOL permit new offensives, false for the West in the opening defense
        9: ARRAY sector ids this command sends no one to: no new offensive, no reinforcement (A38_ACT_FORBIDDEN)
    Returns: [orders [[formationId, order, destinationId]], command, events]

    Formations under player command (F_CMD "PLAYER") or leaving the theatre
    (F_CMD "LEAVING") are never given orders here, and the instructors held in reserve
    (F_CMD "UA_HOLD") are never picked for a mission. Aircraft away from a friendly
    airfield are sent to the nearest one; logistics formations move to starving
    neighbours.
*/
#include "..\..\a38_macros.hpp"
params ["_side", "_sectors", "_forms", "_relations", "_command", "_intensity", "_now", ["_preferred", ""], ["_canAttack", true], ["_forbidden", []]];

private _cmd = +_command;
private _orders = [];
private _events = [];
private _assigned = [];
private _ids = _sectors apply { _x select S_ID };
private _isFriendly = { params ["_o"]; _o >= 0 && {_o == _side || {REL(_relations, _side, _o) > 0}} };
private _isHostile = { params ["_o"]; _o >= 0 && {REL(_relations, _side, _o) < 0} };

private _presence = _sectors apply { [0, 0, 0] };
{
    if ((_x select F_ALIVE) && {(_x select F_DEST) == ""}) then {
        private _i = _ids find (_x select F_SECTOR);
        if (_i >= 0) then {
            private _p = _presence select _i;
            _p set [_x select F_SIDE, (_p select (_x select F_SIDE)) + ([_x] call A38_fnc_formPower)];
        };
    };
} forEach _forms;

private _estimate = {
    params ["_j"];
    private _sec = _sectors select _j;
    private _intel = (_sec select S_INTEL) select _side;
    private _p = _presence select _j;
    private _actual = 0;
    for "_o" from 0 to 2 do { if ([_o] call _isHostile) then { _actual = _actual + (_p select _o); }; };
    switch (true) do {
        case (_intel >= 40): { _actual };
        case (_intel >= 15): { _actual * 1.25 };
        default { (_sec select S_VALUE) * 15 };
    }
};
private _isAvailable = {
    params ["_f", "_minReady"];
    (_f select F_ALIVE) && {(_f select F_SIDE) == _side} && {!((_f select F_ID) in _assigned)} && {!((_f select F_CMD) in ["PLAYER", "LEAVING", "UA_HOLD"])}
    && {(_f select F_DEST) == ""} && {(_f select F_ORDER) == "HOLD"} && {(_f select F_TYPE) in MOBILE_TYPES}
    && {(_f select F_READY) >= _minReady} && {(_f select F_STR) >= 0.6 * (_f select F_MAX)}
};
private _order = {
    params ["_f", "_what", "_dest"];
    _orders pushBack [_f select F_ID, _what, _dest];
    _assigned pushBack (_f select F_ID);
};

// 1. Offensive bookkeeping
private _attacks = [];
{
    _x params ["_target", "_started"];
    private _j = _ids find _target;
    if (_j >= 0 && {[(_sectors select _j) select S_OWNER] call _isFriendly}) then {
        _events pushBack ["OFFENSIVE_SUCCESS", _target, _side, _side];
    } else {
        private _active = {
            (_x select F_ALIVE) && {(_x select F_SIDE) == _side} && {(_x select F_ORDER) == "ATTACK"}
            && {(_x select F_DEST) == _target || {(_x select F_SECTOR) == _target}}
        } count _forms;
        if (_active == 0) then {
            _events pushBack ["OFFENSIVE_FAILED", _target, _side, _side];
            _cmd set [C_PAUSE, _now + 1800];
        } else {
            _attacks pushBack _x;
        };
    };
} forEach (_cmd select C_ATTACKS);

// 2-3. Formations at rest: settle after arrival, pull back the damaged, base the aircraft
{
    private _f = _x;
    if ((_f select F_ALIVE) && {(_f select F_SIDE) == _side} && {(_f select F_DEST) == ""} && {!((_f select F_CMD) in ["PLAYER", "LEAVING"])} && {(_f select F_TYPE) == "AIR"}) then {
        private _j = _ids find (_f select F_SECTOR);
        if (_j >= 0 && {!([(_sectors select _j) select S_OWNER] call _isFriendly && {[_sectors select _j] call A38_fnc_hasAirfield})}) then {
            private _here = (_sectors select _j) select S_POS;
            private _best = "";
            private _bestDist = 1e9;
            {
                if ([_x select S_OWNER] call _isFriendly && {[_x] call A38_fnc_hasAirfield}) then {
                    private _p = _x select S_POS;
                    private _d = sqrt (((_p select 0) - (_here select 0)) ^ 2 + ((_p select 1) - (_here select 1)) ^ 2);
                    if (_d < _bestDist) then { _bestDist = _d; _best = _x select S_ID; };
                };
            } forEach _sectors;
            if (_best != "") then { [_f, "WITHDRAW", _best] call _order; };
        };
    };
} forEach _forms;
{
    private _f = _x;
    if ((_f select F_ALIVE) && {(_f select F_SIDE) == _side} && {(_f select F_DEST) == ""} && {!((_f select F_ID) in _assigned)} && {!((_f select F_CMD) in ["PLAYER", "LEAVING"])}) then {
        private _j = _ids find (_f select F_SECTOR);
        if (_j >= 0) then {
            private _here = _sectors select _j;
            private _hereFriendly = [_here select S_OWNER] call _isFriendly;
            private _damaged = (_f select F_TYPE) != "GAR" && {(_f select F_ORDER) == "WITHDRAW" || {(_f select F_STR) < 0.35 * (_f select F_MAX)} || {(_f select F_READY) < 25}};
            if (_damaged) then {
                if (_hereFriendly && {(_here select S_THREAT) < 30} && {(_here select S_SUPPLY) >= 40} && {(_here select S_STATE) in ["STABLE", "RESTORING", "CONSOLIDATING", "THREATENED"]}) then {
                    if ((_f select F_ORDER) != "HOLD") then { [_f, "HOLD", ""] call _order; };
                } else {
                    private _best = "";
                    private _bestScore = -1e9;
                    {
                        private _k = _ids find _x;
                        if (_k >= 0) then {
                            private _s2 = _sectors select _k;
                            if ([_s2 select S_OWNER] call _isFriendly) then {
                                private _score = (_s2 select S_SUPPLY) - 2 * (_s2 select S_THREAT);
                                if (_score > _bestScore) then { _bestScore = _score; _best = _x; };
                            };
                        };
                    } forEach (_here select S_LINKS);
                    if (_best != "") then { [_f, "WITHDRAW", _best] call _order; } else {
                        if ((_f select F_ORDER) != "HOLD") then { [_f, "HOLD", ""] call _order; };
                    };
                };
            } else {
                if ((_f select F_ORDER) in ["ATTACK", "REINFORCE"] && {_hereFriendly}) then { [_f, "HOLD", ""] call _order; };
            };
        };
    };
} forEach _forms;

// 4. Reinforce threatened own sectors, one donor per sector per cycle
{
    private _sec = _x;
    private _j = _forEachIndex;
    if ((_sec select S_OWNER) == _side && {!((_sec select S_ID) in _forbidden)} && {(_sec select S_THREAT) >= 40 || {(_sec select S_STATE) in ["FIGHTING", "SKIRMISH", "CONTESTED"]}}) then {
        private _donor = -1;
        {
            private _k = _ids find _x;
            if (_donor < 0 && {_k >= 0}) then {
                private _s2 = _sectors select _k;
                if ((_s2 select S_OWNER) == _side && {(_s2 select S_THREAT) < 30}) then {
                    private _there = [];
                    { if ((_x select F_ALIVE) && {(_x select F_SIDE) == _side} && {(_x select F_SECTOR) == (_s2 select S_ID)} && {(_x select F_DEST) == ""}) then { _there pushBack _forEachIndex; }; } forEach _forms;
                    if (count _there > 1) then {
                        { if (_donor < 0 && {[_forms select _x, 50] call _isAvailable}) then { _donor = _x; }; } forEach _there;
                    };
                };
            };
        } forEach (_sec select S_LINKS);
        if (_donor >= 0) then {
            [_forms select _donor, "REINFORCE", _sec select S_ID] call _order;
            _events pushBack ["REINFORCE", _sec select S_ID, (_forms select _donor) select F_ID, _side];
        };
    };
} forEach _sectors;

// 4b. Logistics formations move from well supplied sectors to starving neighbours
{
    private _f = _x;
    if ((_f select F_ALIVE) && {(_f select F_SIDE) == _side} && {(_f select F_TYPE) == "LOG"} && {(_f select F_DEST) == ""}
        && {(_f select F_ORDER) == "HOLD"} && {!((_f select F_ID) in _assigned)} && {!((_f select F_CMD) in ["PLAYER", "LEAVING"])}) then {
        private _j = _ids find (_f select F_SECTOR);
        if (_j >= 0 && {((_sectors select _j) select S_SUPPLY) >= 60}) then {
            private _need = "";
            private _lowest = 40;
            {
                private _k = _ids find _x;
                if (_k >= 0) then {
                    private _s2 = _sectors select _k;
                    if ((_s2 select S_OWNER) == _side && {(_s2 select S_SUPPLY) < _lowest}) then { _lowest = _s2 select S_SUPPLY; _need = _x; };
                };
            } forEach ((_sectors select _j) select S_LINKS);
            if (_need != "") then { [_f, "REINFORCE", _need] call _order; };
        };
    };
} forEach _forms;

// 5. Offensives
private _maxAttacks = [0, 0, 1, 2, 3] select ((_intensity max 0) min 4);
private _ratio = [99, 99, 1.6, 1.4, 1.25] select ((_intensity max 0) min 4);
if (_canAttack && {_now >= (_cmd select C_PAUSE)} && {count _attacks < _maxAttacks}) then {
    private _targets = [];
    {
        private _sec = _x;
        if (!([_sec select S_OWNER] call _isFriendly) && {!((_sec select S_ID) in _forbidden)} && {(_attacks findIf { (_x select 0) == (_sec select S_ID) }) < 0}) then {
            private _bases = (_sec select S_LINKS) select {
                private _k = _ids find _x;
                _k >= 0 && {((_sectors select _k) select S_OWNER) == _side}
            };
            if (count _bases > 0) then {
                private _est = [_forEachIndex] call _estimate;
                private _score = (_sec select S_VALUE) * 10 / (_est + 10) + ([0, 2] select ([_sec select S_OWNER] call _isHostile));
                _targets pushBack [_score, _forEachIndex, _est, _bases];
            };
        };
    } forEach _sectors;

    // try the three best targets, highest score first (manual selection, no array sorting)
    private _tries = 0;
    private _launched = false;
    while {!_launched && {_tries < 3} && {count _targets > 0}} do {
        _tries = _tries + 1;
        private _bi = 0;
        { if ((_x select 0) > ((_targets select _bi) select 0)) then { _bi = _forEachIndex; }; } forEach _targets;
        private _pi = _targets findIf { ((_sectors select (_x select 1)) select S_ID) == _preferred };
        if (_tries == 1 && {_pi >= 0}) then { _bi = _pi; };
        (_targets deleteAt _bi) params ["_score", "_tj", "_est", "_bases"];
        private _need = _ratio * (_est max 10);
        private _picked = [];
        private _power = 0;
        {
            private _baseId = _x;
            private _k = _ids find _baseId;
            private _base = _sectors select _k;
            if ((_base select S_SUPPLY) >= 40 && {(_base select S_THREAT) < 60}) then {
                private _here = [];
                { if ((_x select F_ALIVE) && {(_x select F_SIDE) == _side} && {(_x select F_SECTOR) == _baseId} && {(_x select F_DEST) == ""}) then { _here pushBack _forEachIndex; }; } forEach _forms;
                private _left = count _here;
                {
                    private _f = _forms select _x;
                    if (_power < _need && {_left > 1} && {[_f, 60] call _isAvailable} && {(_f select F_AMMO) >= 50} && {(_f select F_FUEL) >= 40}) then {
                        _picked pushBack _x;
                        _power = _power + ([_f] call A38_fnc_formPower);
                        _left = _left - 1;
                    };
                } forEach _here;
            };
        } forEach _bases;
        if (_power >= _need && {count _picked > 0}) then {
            private _tid = (_sectors select _tj) select S_ID;
            { [_forms select _x, "ATTACK", _tid] call _order; } forEach _picked;
            _attacks pushBack [_tid, _now];
            _events pushBack ["OFFENSIVE_START", _tid, count _picked, _side];
            _launched = true;
        };
    };
};

_cmd set [C_ATTACKS, _attacks];
[_orders, _cmd, _events]
