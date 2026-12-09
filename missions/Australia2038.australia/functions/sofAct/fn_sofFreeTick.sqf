/*
    A38_fnc_sofFreeTick — main orders of free play (server, from A38_fnc_sofActTick, on the line "FREE" only).

    Two main orders at a time in every phase, the next one two minutes after a place is free. They live under
    the ids A38-FREE-<number>, count toward the stages of the war (A38_fnc_sofActStep) and end by the common
    rules of their kinds. An order nobody took goes away when its NATO district falls.
    A38_EXT["SOF_FREE"] = [next order number, campaign time of the next offer].
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};

private _state = A38_EXT getOrDefault ["SOF_FREE", []];
if !(_state isEqualTypeArray [0, 0]) then { _state = [0, A38_NOW + 60]; };
_state params ["_seq", "_next"];
// A save written before this number was kept: a number the campaign has used is never given again.
{
    if ((_x find "A38-FREE-") == 0) then { _seq = _seq max (parseNumber (_x select [9, 12])); };
} forEach ((A38_OPS apply { _x select OP_ID }) + ((A38_EXT getOrDefault ["SOF_ACT", []]) param [5, []]));

private _isFree = { ((_x select OP_ID) find "A38-FREE-") == 0 && {(_x select OP_STATE) == "ACTIVE"} };
{
    private _op = _x;
    if (_op call _isFree && {(_op select OP_KIND) in ["SOF_HOLD", "SOF_HUNT", "SOF_CORRIDOR"]}) then {
        private _sid = _op select OP_SECTOR;
        private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
        private _taken = ((_op select OP_PLAYERS) findIf { (_x select 1) == "ACCEPTED" }) >= 0;
        if (!_taken && {_j >= 0} && {((A38_SECTORS select _j) select S_OWNER) != SIDE_W}) then {
            _op set [OP_STATE, "EXPIRED"];
            _op set [OP_RESULT, "Район потерян, приказ снят."];
            _op set [OP_DEADLINE, A38_NOW];
            _next = A38_NOW + 60;
        };
    };
} forEach A38_OPS;

if (A38_NOW >= _next && {({ _x call _isFree } count A38_OPS) < 2}) then {
    private _row = [_seq, A38_SECTORS] call A38_fnc_sofFreePlan;
    _seq = _seq + 1;
    _next = A38_NOW + 120 * A38_TIMESCALE;
    if (count _row > 0) then {
        _row params ["_code", "_kind", "_sid", "_title", "_brief", "_importance", "_difficulty", "_settings"];
        private _sec = A38_SECTORS select (A38_SECTORS findIf { (_x select S_ID) == _sid });
        A38_OPS pushBack [format ["A38-FREE-%1", _seq], "MAIN", _kind, _title, _brief, _sid, +(_sec select S_POS), [], A38_NOW, A38_NOW + 21600, "ACTIVE", [],
            _importance, _difficulty, "", "WCOM", [false, 0, [], "", false, _code, 0, _settings, 0, []], 0];
        private _ready = allPlayers select { alive _x && {side group _x == west} && {_x getVariable ["A38_sofReady", false]} };
        if (count _ready > 0) then {
            ["HQ", "Перт", format ["Новый приказ: «%1», район %2. Подробности на планшете.", _title, _sec select S_NAME], _ready] call A38_fnc_radioSay;
        };
        A38_SAVE_REQUEST = true;
        ["ACT", ["free order %1: %2 at %3", _seq, _code, _sid]] call A38_fnc_log;
    };
};
A38_EXT set ["SOF_FREE", [_seq, _next]];
