/*
    A38_fnc_llmTick — optional LLM advice for strategic commands through INIDBI2 (server).

    Off unless the A38_LLM parameter is on and INIDBI2 is loaded. Each command sends
    its offensive options to db A38_out; bridge/a38-advisor.js answers in A38_in with
    [choice, report]. The choice is accepted only if it is one of the offered sector ids;
    it then becomes the preferred target of A38_fnc_strategicDecide for 30 simulated
    minutes, which still checks the force ratio. West reports appear in the operations
    summary. No answer within 120 s means no advice: the normal AI goes on unchanged.
*/
#include "..\..\a38_macros.hpp"

// The Multi-Agent Combat Simulator supplies strategic preferences when it is active.
if (!A38_LLM_ENABLED || {!isNil "A38_MACS_ON" && {A38_MACS_ON}}) exitWith {};
if (isNil "OO_INIDBI") exitWith { A38_LLM_ENABLED = false; ["LLM", "disabled: INIDBI2 is not loaded"] call A38_fnc_log; };
if (isNil "A38_LLM_DB") then {
    A38_LLM_DB = [["new", "A38_out"] call OO_INIDBI, ["new", "A38_in"] call OO_INIDBI];
    A38_LLM_PENDING = [];
    A38_LLM_PREF = [["", 0], ["", 0], ["", 0]];
    A38_LLM_SESSION = (systemTimeUTC apply { str _x }) joinString "_";
    A38_LLM_SEQ = 0;
    ["LLM", "enabled, transport A38_out/A38_in"] call A38_fnc_log;
};
A38_LLM_DB params ["_out", "_in"];

// Responses
private _keys = ["getKeys", "A38_in"] call _in;
if (_keys isEqualType []) then {
    {
        private _entry = ["read", ["A38_in", _x]] call _in;
        ["deleteKey", ["A38_in", _x]] call _in;
        private _rid = if (_entry isEqualType [] && {count _entry == 2} && {(_entry select 1) isEqualType []} && {count (_entry select 1) == 4}) then { (_entry select 1) select 1 } else { "" };
        private _p = A38_LLM_PENDING findIf { (_x select 0) isEqualTo _rid };
        if (_p >= 0 && {_rid isEqualTo _x} && {(_entry select 0) isEqualTo "response"} && {((_entry select 1) select 0) isEqualTo 1}) then {
            (_entry select 1) params ["", "", ["_choice", "NONE", [""]], ["_report", "", [""]]];
            (A38_LLM_PENDING deleteAt _p) params ["_rid", "_side", "_options"];
            ["deleteKey", ["A38_out", _rid]] call _out;
            if (_choice in _options) then {
                A38_LLM_PREF set [_side, [_choice, A38_NOW + 1800]];
                ["LLM", ["%1 prefers %2", _side, _choice]] call A38_fnc_log;
            } else {
                if (_choice != "NONE") then { ["LLM", ["%1 answer %2 rejected: not an offered option", _side, _choice]] call A38_fnc_log; };
            };
            if (_side == SIDE_W && {_report != ""}) then {
                [[[A38_NOW, "SYSTEM", "", "Донесение штаба: " + (_report select [0, 240]), 1]]] call A38_fnc_handleEvents;
            };
        };
    } forEach _keys;
};
A38_LLM_PENDING = A38_LLM_PENDING select {
    if (diag_tickTime - (_x select 3) > 120) then { ["deleteKey", ["A38_out", _x select 0]] call _out; false } else { true }
};

// Requests: one per command at a time
{
    private _side = _x select C_SIDE;
    if ((A38_LLM_PENDING findIf { (_x select 1) == _side }) < 0) then {
        private _cands = [_side, A38_SECTORS, A38_FORMATIONS, A38_POLITICS select P_RELATIONS] call A38_fnc_llmCandidates;
        if (count _cands > 0) then {
            A38_LLM_SEQ = A38_LLM_SEQ + 1;
            private _id = format ["a38_%1_%2_%3", A38_LLM_SESSION, _side, A38_LLM_SEQ];
            private _intensity = A38_POLITICS select P_INTENSITY;
            ["write", ["A38_out", _id, ["request", [1, _id, _side, _cands, _intensity, round (_x select C_RESERVE), round A38_NOW]]]] call _out;
            A38_LLM_PENDING pushBack [_id, _side, _cands apply { _x select 0 }, diag_tickTime];
        };
    };
} forEach A38_COMMANDS;
