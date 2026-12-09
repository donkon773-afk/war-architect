/*
    Server world tick. Offer optional chapters and rotate a limited number of secondary tasks.
    In phase I the story is Act I (A38_fnc_sofActTick); the side rotation joins it from stage 3.
    The texts of the standing operations and of the rotation live in A38_fnc_sofActTexts.
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
private _players = allPlayers select { alive _x && {isPlayer _x} && {!(_x isKindOf "HeadlessClient_F")} && {side group _x == west} };
{
    if ((_x getVariable ["A38_sofReady", false]) && {!(_x getVariable ["A38_sofTeamAttached", false])}) then {
        private _uid = getPlayerUID _x;
        if (_uid == "" && {!isMultiplayer}) then { _uid = "_SP_PLAYER_"; };
        if (_uid != "") then { [_x, _uid] call A38_fnc_sofTeam; };
    };
} forEach _players;

private _state = A38_EXT getOrDefault ["SOF_STORY", [0, "", 0, 0]];
_state params ["_chapter", "_branch", "_nextSide", "_sideIndex"];
private _coalition = (A38_STORY select ST_CHAINS) select { (_x select 0) == "COALITION" };
private _phase = if (count _coalition == 0) then { 0 } else { (_coalition select 0) select 1 };
// Legacy campaigns without the chain keep their original story and task IDs.
private _plan = if (_phase == 1) then { [] } else { [_chapter, _branch, _phase] call A38_fnc_sofStoryPlan };
private _keys = _plan apply { format ["SOF-MAIN-%1-%2", _chapter, _x select 0] };
private _won = A38_OPS findIf { (_x select OP_ID) in _keys && {(_x select OP_STATE) == "SUCCEEDED"} };
if (_won >= 0) then {
    private _key = (A38_OPS select _won) select OP_ID;
    if (_chapter == 1) then { _branch = ((_plan select (_keys find _key)) select 0); };
    {
        if ((_x select OP_ID) in _keys && {(_x select OP_STATE) == "ACTIVE"}) then {
            private _id = _x select OP_ID;
            _x set [OP_STATE, "EXPIRED"];
            _x set [OP_RESULT, "Штаб отменил эту операцию: людей хватило только на одно дело."];
            _x set [OP_DEADLINE, A38_NOW];
            private _accepted = (_x select OP_PLAYERS) select { (_x select 1) == "ACCEPTED" } apply { _x select 0 };
            {
                private _uid = getPlayerUID _x;
                if (_uid == "" && {!isMultiplayer}) then { _uid = "_SP_PLAYER_"; };
                if (_uid in _accepted) then { [_id, "", "", [], "CANCELED"] remoteExec ["A38_fnc_opTask", _x]; };
            } forEach _players;
        };
    } forEach A38_OPS;
    _chapter = _chapter + 1;
    _plan = [_chapter, _branch, _phase] call A38_fnc_sofStoryPlan;
    A38_SAVE_REQUEST = true;
    ["SOF", ["Main chapter=%1 branch=%2", _chapter, _branch]] call A38_fnc_log;
};

private _make = {
    params ["_id", "_cat", "_row", "_deadline"];
    _row params ["_code", "_kind", "_sid", "_title", "_desc", "_importance", "_difficulty"];
    private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
    if (_j < 0) exitWith { [] };
    [_id, _cat, _kind, _title, _desc, _sid, +((A38_SECTORS select _j) select S_POS), [], A38_NOW,
        _deadline, "ACTIVE", [], _importance, _difficulty, "", "WCOM", [false, 0, [], "", false, _code], 0]
};

([] call A38_fnc_sofActTexts) params ["_secondary", "_rowLeonora", "_rowNullarbor", "_rowHold"];

if (_phase >= 1) then {
    private _own = {
        params ["_sid", ["_minimum", 0]];
        (A38_SECTORS findIf { (_x select S_ID) == _sid && {(_x select S_OWNER) == SIDE_W} &&
            {(_x select S_CONTROL) >= _minimum} && {_minimum <= 0 || {!((_x select S_STATE) in ["SKIRMISH", "FIGHTING", "CONTESTED"])}} }) >= 0
    };
    private _coalitionOffer = {
        params ["_category", "_row", "_deadline", ["_data", []]];
        private _id = "A38-COALITION-" + (_row select 0);
        private _i = A38_OPS findIf { (_x select OP_ID) == _id };
        if (_i >= 0) exitWith { A38_OPS select _i };
        private _op = [_id, _category, _row, _deadline] call _make;
        if (count _op > 0) then {
            if (count _data > 0) then { _op set [OP_DATA, _data]; };
            private _sid = _op select OP_SECTOR;
            _op set [OP_UNITS, (A38_FORMATIONS select {
                (_x select F_ALIVE) && {(_x select F_SIDE) == SIDE_W}
                && {(_x select F_SECTOR) == _sid || {(_x select F_DEST) == _sid}}
            }) apply { _x select F_ID }];
            A38_OPS pushBack _op;
            A38_SAVE_REQUEST = true;
        };
        _op
    };
    private _eta = -1;
    {
        if ((_x select C_SIDE) == SIDE_W) then {
            {
                if ((_x param [5, ""]) == "MAIN") then {
                    private _t = _x select 0;
                    _eta = if (_eta < 0) then { _t } else { _eta min _t };
                };
            } forEach (_x select C_ARRIVALS);
        };
    } forEach A38_COMMANDS;
    private _holdId = A38_OPS findIf { (_x select OP_ID) == "A38-COALITION-HOLD" };
    if (_phase == 1 || {_holdId >= 0}) then {
        private _hold = ["MAIN", _rowHold, _eta, [_phase, 0, [], "", false, "COALITION_HOLD"]] call _coalitionOffer;
        if (count _hold > 0 && {(_hold select OP_STATE) == "ACTIVE"}) then {
            _hold set [OP_DEADLINE, _eta];
            (_hold select OP_DATA) set [0, _phase];
            (_hold select OP_DATA) set [4, !(["W_PERTH"] call _own)];
        };
    };
    if (_phase == 1) then {
        (A38_EXT getOrDefault ["SOF_ACT", []]) params [["_stage", 5], "", "", "", "", "", "", ["_line", ""]];
        if (_line == "GUR" && {_stage <= 2}) then {
            // A neutral group gets no defence of its own: take back what was offered before the first UA profile.
            A38_OPS = A38_OPS select {
                !((_x select OP_ID) in ["A38-COALITION-LEONORA", "A38-COALITION-NULLARBOR"]) || {(_x select OP_STATE) != "ACTIVE"}
                || {((_x select OP_PLAYERS) findIf { (_x select 1) == "ACCEPTED" }) >= 0}
            };
        } else {
            {
                private _sid = _x select 2;
                if ([_sid] call _own) then {
                    ["DEF", _x, _eta max (A38_NOW + 900)] call _coalitionOffer;
                };
            } forEach [_rowLeonora, _rowNullarbor];
        };
    };
    if (_phase == 2) then {
        {
            ["MAIN", _x, 1e9] call _coalitionOffer;
        } forEach ([-1, "", 2] call A38_fnc_sofStoryPlan);
        // Opening any land corridor is enough to offer the coastal objectives.
        private _corridors = ["NW_WILLARE", "S_PORTLINCOLN", "C_COOBER"];
        if ((_corridors findIf { [_x, 50] call _own }) >= 0 ||
            {(A38_OPS findIf { (_x select OP_ID) in ["A38-COALITION-WILLARE", "A38-COALITION-LINCOLN", "A38-COALITION-COOBER"]
                && {(_x select OP_STATE) == "SUCCEEDED"} }) >= 0}) then {
            {
                ["MAIN", _x, 1e9] call _coalitionOffer;
            } forEach ([-2, "", 2] call A38_fnc_sofStoryPlan);
        };
    };
    [] call A38_fnc_sofActTick;
};
{
    private _id = format ["SOF-MAIN-%1-%2", _chapter, _x select 0];
    private _i = A38_OPS findIf { (_x select OP_ID) == _id };
    if (_i < 0 || {((A38_OPS select _i) select OP_STATE) in ["FAILED", "EXPIRED"] && {A38_NOW >= ((A38_OPS select _i) select OP_DEADLINE) + 600}}) then {
        private _row = [_id, "MAIN", _x, A38_NOW + 10000000] call _make;
        if (count _row > 0) then {
            if (_i < 0) then { A38_OPS pushBack _row; } else { A38_OPS set [_i, _row]; };
        };
    };
} forEach _plan;

private _activeSide = { ((_x select OP_ID) find "SOF-SIDE-") == 0 && {(_x select OP_STATE) == "ACTIVE"} } count A38_OPS;
private _freePlay = ((A38_EXT getOrDefault ["SOF_ACT", []]) param [7, ""]) == "FREE";
if ((_phase != 1 || {_freePlay} || {((A38_EXT getOrDefault ["SOF_ACT", []]) param [0, 5]) >= 3}) && {_activeSide < ([2, 3] select _freePlay)} && {A38_NOW >= _nextSide}) then {
    private _def = _secondary select (_sideIndex mod count _secondary);
    private _already = A38_OPS findIf {
        (_x select OP_CAT) == "SOF" && {(_x select OP_STATE) == "ACTIVE"}
        && {((_x select OP_DATA) param [5,""]) == (_def select 0)}
    };
    if (_already < 0) then {
        private _row = [format ["SOF-SIDE-%1", _sideIndex], "SOF", _def, A38_NOW + 21600] call _make;
        if (count _row > 0) then { A38_OPS pushBack _row; };
    };
    _nextSide = A38_NOW + 300;
    _sideIndex = _sideIndex + 1;
};
A38_EXT set ["SOF_STORY", [_chapter, _branch, _nextSide, _sideIndex]];
// The central scheduler already updates physical scenes once per world iteration.
