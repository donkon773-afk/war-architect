/*
    A38_fnc_sofActStep — one step of the Act I stages. Pure, the state passed in is not modified.

    What counts toward a stage: a SUCCEEDED operation finished after the stage began and not counted yet.
    Stages 1-2 take only their own plan. Stages 3-4 also take SOF-SIDE-*, and the war operations
    (DEF, OFF, RECON, AIR, LOG, HUM, SPEC, A38-COALITION-LEONORA/NULLARBOR) only from the worked list:
    a player who accepted them spent 120 real seconds in their sector. A38-COALITION-HOLD never counts.
    The line "FREE" counts all of this on every stage, its orders A38-FREE-* too. Air tasks A38-AIR-* count from
    stage 3, on the line "FREE" from the start: the pilot was there by the nature of the task.
    The reporter line runs through stages 3-4 and phase II, so its operations count on either stage
    and evidence moves in every phase. A stage moves at most once per call. Stage 2 also ends when both
    people who could carry the witness line are dead.

    Params:
        0: ARRAY  state A38_EXT["SOF_ACT"]
        1: ARRAY  operations
        2: NUMBER campaign time
        3: NUMBER need of the current stage
        4: ARRAY  ids of the operations in the worked list
        5: ARRAY  optional [phase, landedAt, west unity, time scale], default [1, 0, 0, 1]
    Returns: [state, events, forbidden, pinned]
        events: ["COUNTED", id], ["STAGE", newStage], ["ACT_END"] and, for the server tick,
                ["EVIDENCE", step], ["HELD", tag], ["SCHEDULE", tags, firstDelay, delayStep].
                Delays are real seconds; the tick multiplies them by A38_TIMESCALE.
        forbidden: sectors the enemy may not be sent to at this moment of the war
        pinned: sectors A38_fnc_controlStep keeps in the hands of their owner
*/
#include "..\..\a38_macros.hpp"
params ["_state", "_ops", "_now", "_need", ["_worked", []], ["_ctx", []]];
_ctx params [["_phase", 1], ["_landedAt", 0], ["_unity", 0], ["_scale", 1]];
(+_state) params ["_stage", "_stageDone", "_totalDone", "_firstShots", "_evidence", "_counted", "_stageAt", "_line", "_beats", "_deadLeads", "_engaged", "_held"];

private _events = [];
private _prefix = "A38-ACT-";

// The reporter line and the people the story cannot lose: these follow the operations in every phase.
{
    private _id = _x select OP_ID;
    if ((_id find _prefix) == 0) then {
        private _code = _id select [count _prefix, 32];
        private _result = _x select OP_STATE;
        if (_result == "SUCCEEDED") then {
            private _step = (["REPORTER_1", "REPORTER_2", "REPORTER_3"] find _code) + 1;
            if (_step > _evidence) then {
                _evidence = _step;
                _events pushBack ["EVIDENCE", _step];
            };
        };
        if (_result == "FAILED" && {_code in ["CONSUL", "NORTHSHORE", "REPORTER_3"]}) then {
            // A row with "lead2" was the last person who could carry this line.
            private _mark = [_code, _code + "_2"] select ("lead2" in ((_x select OP_DATA) param [7, []]));
            if !(_mark in _deadLeads) then { _deadLeads pushBack _mark; };
        };
    };
} forEach _ops;

if (_stage >= 1 && {_stage <= 4}) then {
    private _plan = (([_stage, _line, _deadLeads] call A38_fnc_sofActPlan) select 3) apply { _prefix + (_x select 0) };
    if (_stage >= 3) then { { _plan pushBackUnique (_prefix + _x); } forEach ["REPORTER_1", "REPORTER_2", "REPORTER_3"]; };
    private _qualifies = {
        params ["_op"];
        private _id = _op select OP_ID;
        switch (true) do {
            case (_id == "A38-COALITION-HOLD"): { false };
            case (_id in _plan): { true };
            case ((_id find "A38-AIR-") == 0): { _stage >= 3 || {_line == "FREE"} };
            case ((_id find "A38-FREE-") == 0): { true };
            case (_stage < 3 && {_line != "FREE"}): { false };
            case ((_id find "SOF-SIDE-") == 0): { true };
            case (_id in ["A38-COALITION-LEONORA", "A38-COALITION-NULLARBOR"]): { _id in _worked };
            case ((_id find "A38-") == 0): { false };
            case ((_op select OP_CAT) in ["DEF", "OFF", "RECON", "AIR", "LOG", "HUM", "SPEC"]): { _id in _worked };
            default { false };
        }
    };
    private _moved = false;
    private _advance = {
        _moved = true;
        _stage = _stage + 1;
        _stageDone = 0;
        _stageAt = _now;
        if (_stage >= 5) then { _events pushBack ["ACT_END"]; } else { _events pushBack ["STAGE", _stage]; };
        switch (_stage) do {
            case 3: { _events pushBack ["SCHEDULE", ["QRF1"], 600, 0]; };
            case 4: { _events pushBack ["SCHEDULE", ["QRF2", "QRF3"], 600, 600]; };
            case 5: { _events pushBack ["SCHEDULE", ["MAIN"], 900, 300]; };
        };
    };
    {
        if (!_moved && {(_x select OP_STATE) == "SUCCEEDED"} && {(_x select OP_DEADLINE) >= _stageAt}
            && {!((_x select OP_ID) in _counted)} && {[_x] call _qualifies}) then {
            _counted pushBack (_x select OP_ID);
            _stageDone = _stageDone + 1;
            _totalDone = _totalDone + 1;
            _events pushBack ["COUNTED", _x select OP_ID];
            if (_stageDone >= _need) then { call _advance; };
        };
    } forEach _ops;
    // Nobody is left to bring out of the north: the war goes on without the witness.
    if (!_moved && {_stage == 2} && {"NORTHSHORE_2" in _deadLeads}) then { call _advance; };
    while { count _counted > 64 } do { _counted deleteAt 0; };
};

// The held-back contingents of phase II. HELD3 never gets a date.
if (_phase == 2) then {
    if ((_held mod 2) == 0 && {_evidence >= 3 || {_now >= _landedAt + 14400 * _scale}}) then {
        _held = _held + 1;
        _events pushBack ["HELD", "HELD1"];
        _events pushBack ["SCHEDULE", ["HELD1"], 1800, 600];
    };
    if (_held < 2 && {_evidence >= 3} && {_unity >= 70}) then {
        _held = _held + 2;
        _events pushBack ["HELD", "HELD2"];
        _events pushBack ["SCHEDULE", ["HELD2"], 2400, 600];
    };
};

private _forbidden = switch (true) do {
    case (_phase != 1): { [] };
    case (_stage <= 2): { ["W_PERTH", "W_LEONORA", "W_NULLARBOR", "NW_WILLARE"] };
    case (_stage == 4 && {_now >= _stageAt + 7200 * _scale}): { [] };
    default { ["W_PERTH"] };
};
private _pinned = if (_phase == 1 && {_stage <= 2}) then { ["NW_WILLARE"] } else { [] };

[[_stage, _stageDone, _totalDone, _firstShots, _evidence, _counted, _stageAt, _line, _beats, _deadLeads, _engaged, _held], _events, _forbidden, _pinned]
