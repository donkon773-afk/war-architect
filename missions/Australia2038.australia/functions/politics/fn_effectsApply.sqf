/*
    A38_fnc_effectsApply — applies effects of events and operations to the world state.

    Effects:
      ["POLITICS", index, delta]            indicator change, clamped 0..100
      ["RELATION", a, b, value]             symmetric relation change (<0 hostile, 0 neutral, >0 allied)
      ["CANCEL_ARRIVALS", side, faction]    drop scheduled contingents ("" = all of the side)
      ["RESERVE", side, delta]              command reserve change (never below 0)
      ["ADD_ARRIVAL", side, delay, faction, type, strength, sectorId]
      ["WITHDRAW_FACTION", faction]         the faction's formations leave the theatre through a hub
      ["HOLD_INTENSITY", value, seconds]    war intensity fixed for a period
      ["CHAIN", chainId, stage]             story chain stage
      ["EVIDENCE_SPAWN", count]             evidence placed in enemy front-line sectors
      ["CIVGOV", sectorId, delta]           ["SUPPLY", sectorId, delta]
      ["INTEL", sectorId, value]            West intelligence of a sector (player reconnaissance)
      ["NEUTRALIZE", sectorId]              sector leaves the war; its separatist garrison withdraws
      ["DEFECT", formationId, side]         formation changes side
      ["PAUSE", side, seconds]              operational pause of a command

    Params: 0 effects, 1 sectors, 2 formations, 3 commands, 4 politics, 5 story, 6 campaign time
    Returns: events [[type, sectorId, arg, side]]
*/
#include "..\..\a38_macros.hpp"
params ["_effects", "_sectors", "_forms", "_commands", "_politics", "_story", "_now"];

private _events = [];
private _ids = _sectors apply { _x select S_ID };
private _clamp = { (_this max 0) min 100 };
private _cmdOf = { params ["_side"]; private _i = _commands findIf { (_x select C_SIDE) == _side }; if (_i < 0) then { [] } else { _commands select _i } };
private _rels = _politics select P_RELATIONS;

{
    private _e = _x;
    switch (_e select 0) do {
        case "POLITICS": { _politics set [_e select 1, ((_politics select (_e select 1)) + (_e select 2)) call _clamp]; };
        case "RELATION": {
            (_rels select (_e select 1)) set [_e select 2, _e select 3];
            (_rels select (_e select 2)) set [_e select 1, _e select 3];
            _events pushBack ["RELATIONS", "", [_e select 1, _e select 2, _e select 3], -1];
        };
        case "CANCEL_ARRIVALS": {
            private _cmd = [_e select 1] call _cmdOf;
            if (count _cmd > 0) then {
                _cmd set [C_ARRIVALS, (_cmd select C_ARRIVALS) select { (_e select 2) != "" && {(_x select 1) != (_e select 2)} }];
            };
        };
        case "RESERVE": {
            private _cmd = [_e select 1] call _cmdOf;
            if (count _cmd > 0) then { _cmd set [C_RESERVE, ((_cmd select C_RESERVE) + (_e select 2)) max 0]; };
        };
        case "ADD_ARRIVAL": {
            _e params ["", "_side", "_delay", "_faction", "_type", "_strength", "_sid"];
            private _cmd = [_side] call _cmdOf;
            if (count _cmd > 0) then { (_cmd select C_ARRIVALS) pushBack [_now + _delay, _faction, _type, _strength, _sid]; };
        };
        case "WITHDRAW_FACTION": {
            {
                if ((_x select F_ALIVE) && {(_x select F_FACTION) == (_e select 1)}) then {
                    _x set [F_CMD, "LEAVING"];
                    _x set [F_ORDER, "WITHDRAW"];
                    private _side = _x select F_SIDE;
                    private _here = _x select F_POS;
                    private _best = "";
                    private _bestDist = 1e9;
                    {
                        if ((_x select S_HUB) && {(_x select S_OWNER) == _side}) then {
                            private _d = (_x select S_POS) distance2D _here;
                            if (_d < _bestDist) then { _bestDist = _d; _best = _x select S_ID; };
                        };
                    } forEach _sectors;
                    _x set [F_DEST, [_best, ""] select (_best == (_x select F_SECTOR))];
                };
            } forEach _forms;
        };
        case "HOLD_INTENSITY": { _story set [ST_HOLD, [_e select 1, _now + (_e select 2)]]; };
        case "CHAIN": {
            private _i = (_story select ST_CHAINS) findIf { (_x select 0) == (_e select 1) };
            if (_i < 0) then { (_story select ST_CHAINS) pushBack [_e select 1, _e select 2, _now]; } else { ((_story select ST_CHAINS) select _i) set [1, _e select 2]; ((_story select ST_CHAINS) select _i) set [2, _now]; };
        };
        case "EVIDENCE_SPAWN": {
            private _candidates = _sectors select {
                private _o = _x select S_OWNER;
                _o != SIDE_W && {_o >= 0} && {((_x select S_LINKS) findIf { private _k = _ids find _x; _k >= 0 && {((_sectors select _k) select S_OWNER) == SIDE_W} }) >= 0}
            };
            private _kinds = [true, false, true, true];
            for "_n" from 0 to ((_e select 1) min (count _candidates)) - 1 do {
                private _bi = 0;
                { if ((_x select S_VALUE) > ((_candidates select _bi) select S_VALUE)) then { _bi = _forEachIndex; }; } forEach _candidates;
                private _sec = _candidates deleteAt _bi;
                (_story select ST_EVIDENCE) pushBack [_sec select S_ID, _kinds select (_n min 3), false];
                _events pushBack ["EVIDENCE", _sec select S_ID, "", SIDE_W];
            };
        };
        case "INTEL": { private _j = _ids find (_e select 1); if (_j >= 0) then { ((_sectors select _j) select S_INTEL) set [SIDE_W, _e select 2]; }; };
        case "CIVGOV": { private _j = _ids find (_e select 1); if (_j >= 0) then { (_sectors select _j) set [S_CIVGOV, (((_sectors select _j) select S_CIVGOV) + (_e select 2)) call _clamp]; }; };
        case "SUPPLY": { private _j = _ids find (_e select 1); if (_j >= 0) then { (_sectors select _j) set [S_SUPPLY, (((_sectors select _j) select S_SUPPLY) + (_e select 2)) call _clamp]; }; };
        case "NEUTRALIZE": {
            private _j = _ids find (_e select 1);
            if (_j >= 0) then {
                private _sec = _sectors select _j;
                private _old = _sec select S_OWNER;
                _sec set [S_OWNER, -1];
                _sec set [S_CONTROL, 20];
                _sec set [S_STATE, "STABLE"];
                { if ((_x select F_ALIVE) && {(_x select F_SECTOR) == (_e select 1)} && {(_x select F_SIDE) == SIDE_G}) then { _x set [F_ORDER, "WITHDRAW"]; }; } forEach _forms;
                _events pushBack ["NEUTRALIZED", _e select 1, _old, -1];
            };
        };
        case "DEFECT": {
            private _i = _forms findIf { (_x select F_ID) == (_e select 1) };
            if (_i >= 0) then {
                private _f = _forms select _i;
                private _side = _e select 2;
                _f set [F_SIDE, _side];
                _f set [F_CMD, ["WCOM", "ECOM", "GCOM"] select _side];
                _f set [F_ORDER, "HOLD"];
                _f set [F_DEST, ""];
                _f set [F_MORALE, 60];
                _events pushBack ["DEFECTED", _f select F_SECTOR, _f select F_ID, _side];
            };
        };
        case "PAUSE": {
            private _cmd = [_e select 1] call _cmdOf;
            if (count _cmd > 0) then { _cmd set [C_PAUSE, (_cmd select C_PAUSE) max (_now + (_e select 2))]; };
        };
    };
} forEach _effects;

_events
