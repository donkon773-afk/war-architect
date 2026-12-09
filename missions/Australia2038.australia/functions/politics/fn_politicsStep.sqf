/*
    A38_fnc_politicsStep — the political model driven by what happened in the war.

    Event effects: combat losses accumulate per command; captures move government and
    separatist support, stability, escalation and readiness to negotiate; destroyed
    formations erode stability; civilian deaths cost legitimacy.
    Continuous drift: destruction follows infrastructure, the civilian condition follows
    destruction and the number of battles, support follows the population of held
    sectors, escalation decays, stalemate and suffering push toward negotiations.
    Leaving formations exit the theatre at a hub. War intensity follows escalation and
    stability unless an event holds it.

    Params:
        0: ARRAY  politics (modified in place)
        1: ARRAY  sectors
        2: ARRAY  formations (leaving formations may be removed)
        3: ARRAY  commands (losses updated)
        4: ARRAY  story (truce tracking)
        5: ARRAY  world events since the last step [[time, type, sectorId, arg, side], ...]
        6: NUMBER simulated seconds
        7: NUMBER campaign time
    Returns: events [[type, sectorId, arg, side]]
*/
#include "..\..\a38_macros.hpp"
params ["_politics", "_sectors", "_forms", "_commands", "_story", "_events", "_dt", "_now"];

private _out = [];
private _hours = _dt / 3600;
private _add = { params ["_i", "_d"]; _politics set [_i, (((_politics select _i) + _d) max 0) min 100]; };
private _cmdOf = { params ["_side"]; private _i = _commands findIf { (_x select C_SIDE) == _side }; if (_i < 0) then { [] } else { _commands select _i } };
private _captures = 0;

{
    _x params ["_t", "_type", "_sid", ["_arg", ""], ["_side", -1]];
    switch (_type) do {
        case "COMBAT": {
            private _sides = _arg apply { _x select 0 };
            private _lostTotal = 0;
            {
                _x params ["_s", "_lost"];
                _lostTotal = _lostTotal + _lost;
                private _cmd = [_s] call _cmdOf;
                if (count _cmd > 0) then { _cmd set [C_LOSSES, (_cmd select C_LOSSES) + _lost]; };
            } forEach _arg;
            // escalation follows casualties between the great-power coalitions, independent of step length
            if (SIDE_W in _sides && {SIDE_E in _sides}) then { [P_ESCAL, 0.02 * _lostTotal] call _add; };
        };
        case "CAPTURED": {
            _captures = _captures + 1;
            [P_NEGOT, -3] call _add;
            if (_side == SIDE_W) then { [P_GOVSUP, 1.5] call _add; [P_WSTAB, 1] call _add; };
            if (_arg == SIDE_W) then { [P_GOVSUP, -2] call _add; [P_WSTAB, -2] call _add; [P_ESCAL, 2] call _add; };
            if (_side == SIDE_E) then { [P_ESTAB, 1] call _add; };
            if (_arg == SIDE_E) then { [P_ESTAB, -2] call _add; };
            if (_side == SIDE_G) then { [P_SEPSUP, 1] call _add; };
            if (_arg == SIDE_G) then { [P_SEPSUP, -2] call _add; };
        };
        case "DESTROYED": { [[P_WSTAB, P_ESTAB, P_SEPSUP] select ((_side max 0) min 2), -1.5] call _add; };
        case "OFFENSIVE_START": { [P_ESCAL, 0.5] call _add; };
        case "CIVKILL": {
            [P_CIVIL, -0.5] call _add;
            switch (_arg) do {
                case SIDE_W: { [P_LEGGOV, -1] call _add; };
                case SIDE_G: { [P_LEGSEP, -1] call _add; };
                case SIDE_E: { [P_ESTAB, -0.3] call _add; [P_LEGSEP, -0.5] call _add; };
            };
        };
    };
} forEach _events;

private _infra = 0;
private _fighting = 0;
private _govSum = 0; private _govN = 0;
private _sepSum = 0; private _sepN = 0;
{
    _infra = _infra + (_x select S_INFRA);
    if ((_x select S_STATE) in ["FIGHTING", "CONTESTED"]) then { _fighting = _fighting + 1; };
    if ((_x select S_OWNER) == SIDE_W) then { _govSum = _govSum + (_x select S_CIVGOV); _govN = _govN + 1; };
    if ((_x select S_OWNER) == SIDE_G) then { _sepSum = _sepSum + (100 - (_x select S_CIVGOV)); _sepN = _sepN + 1; };
} forEach _sectors;
private _rate = (0.2 * _hours) min 1;
_politics set [P_DESTR, ((100 - _infra / ((count _sectors) max 1)) max 0) min 100];
private _civTarget = ((100 - 0.8 * (_politics select P_DESTR) - 3 * _fighting) max 0) min 100;
[P_CIVIL, (_civTarget - (_politics select P_CIVIL)) * _rate] call _add;
if (_govN > 0) then { [P_GOVSUP, (_govSum / _govN - (_politics select P_GOVSUP)) * 0.5 * _rate] call _add; };
if (_sepN > 0) then { [P_SEPSUP, (_sepSum / _sepN - (_politics select P_SEPSUP)) * 0.5 * _rate] call _add; };
{ if ((_politics select _x) < 70) then { [_x, 0.3 * _hours] call _add; }; } forEach [P_WSTAB, P_ESTAB];
[P_ESCAL, -0.5 * _hours] call _add;
if (_captures == 0 && {_fighting <= 2}) then { [P_NEGOT, 0.6 * _hours] call _add; };
if ((_politics select P_CIVIL) < 40) then { [P_NEGOT, 0.5 * _hours] call _add; };
[P_WUNITY, ((_politics select P_WSTAB) - 60) * 0.02 * _hours] call _add;
[P_EUNITY, ((_politics select P_ESTAB) - 60) * 0.02 * _hours] call _add;

// Leaving formations exit the theatre once at a hub of their side (not a combat loss)
private _ids = _sectors apply { _x select S_ID };
{
    if ((_x select F_ALIVE) && {(_x select F_CMD) == "LEAVING"} && {!(_x select F_PHYS)} && {(_x select F_DEST) == ""}) then {
        private _j = _ids find (_x select F_SECTOR);
        if (_j >= 0 && {((_sectors select _j) select S_HUB)}) then {
            _x set [F_ALIVE, false];
            _out pushBack ["LEFT", _x select F_SECTOR, _x select F_ID, _x select F_SIDE];
        };
    };
} forEach _forms;

// War intensity
private _hold = _story select ST_HOLD;
private _intensity = if (count _hold == 2 && {_now < (_hold select 1)}) then { _hold select 0 } else {
    private _v = 2;
    if ((_politics select P_ESCAL) >= 70) then { _v = 3; };
    if ((_politics select P_ESCAL) >= 85) then { _v = 4; };
    if ((_politics select P_WSTAB) < 35 || {(_politics select P_ESTAB) < 35}) then { _v = _v - 1; };
    (_v max 1) min 4
};
if (_intensity != (_politics select P_INTENSITY)) then { _out pushBack ["INTENSITY", "", _intensity, -1]; };
_politics set [P_INTENSITY, _intensity];
if (_intensity == 0) then {
    if ((_story select ST_TRUCE) < 0) then { _story set [ST_TRUCE, _now]; };
} else {
    _story set [ST_TRUCE, -1];
};

_out
