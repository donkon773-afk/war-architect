/*
    A38_fnc_sofActInit — checks the saved state of Act I and prepares what is never saved (server).
    Called at the end of A38_fnc_sofStoryInit.

    A38_EXT["SOF_ACT"] = [stage, stageDone, totalDone, firstShots, evidence, counted, stageAt, line, beats, deadLeads, engaged, heldMask]

    A save without a usable state starts the Act at stage 1. A campaign that is not in phase I has no Act to
    play: legacy campaigns and old saves already in phase II get stage 5 without beats, and whatever
    A38-ACT-* operations they hold end as EXPIRED. A38_ACT_CLOSE does that, A38_fnc_sofActTick calls it
    too, because a save from before the Act can land its main forces while stages are still open.
    A save of the build before the Act closes it at once: it has no state and Willare is not NATO's, while
    the texts of the Act tell of 8 November and of a garrison there. A state lost on a save of this build
    starts from stage 1 and counts the operations already won again, or the stage could not be closed.
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};

A38_ACT_PRESENCE = createHashMap;
A38_ACT_ENGAGED_REQ = false;
A38_ACT_SHOTS = 0;
A38_ACT_BEAT_UNTIL = 0;

A38_ACT_CANCEL = {
    params ["_id", "_uids"];
    {
        private _uid = getPlayerUID _x;
        if (_uid == "" && {!isMultiplayer}) then { _uid = "_SP_PLAYER_"; };
        if (_uid in _uids) then { [_id, "", "", [], "CANCELED"] remoteExec ["A38_fnc_opTask", _x]; };
    } forEach allPlayers;
};

// The beats go into the state so that they never sound. The mark keeps them out of the diary.
A38_ACT_CLOSE = {
    params ["_state"];
    private _played = count (_state select 8);
    private _mark = format ["ACT_CLOSED:%1:%2", [0, _state select 0] select (_played > 0), _played];
    _state set [0, 5];
    _state set [1, 0];
    _state set [6, A38_NOW];
    { (_state select 8) pushBackUnique _x; } forEach ["INTRO", "FIRST_SHOT", "S1_DONE", "S2_START", "S2_ENGAGED", "S2_DONE", "S3_DONE", "S4_START", "ACT_END", "LANDING", "HOLD_RELEASE"];
    (_state select 8) pushBack _mark;
    {
        if ((_x select OP_STATE) == "ACTIVE" && {((_x select OP_ID) find "A38-ACT-") == 0}) then {
            private _uids = ((_x select OP_PLAYERS) select { (_x select 1) == "ACCEPTED" }) apply { _x select 0 };
            _x set [OP_STATE, "EXPIRED"];
            _x set [OP_RESULT, "Штаб снял задачу."];
            _x set [OP_DEADLINE, A38_NOW];
            if (count _uids > 0) then {
                [_x select OP_ID, _uids] call A38_ACT_CANCEL;
                A38_PENDING_EVENTS pushBack [A38_NOW, "SYSTEM", "", format ["Штаб снял задачу «%1»: планы изменила высадка.", _x select OP_TITLE], 0];
            };
        };
    } forEach A38_OPS;
    _state
};

private _state = A38_EXT getOrDefault ["SOF_ACT", []];
private _valid = _state isEqualType [] && {_state isEqualTypeArray [0, 0, 0, 0, 0, [], 0, "", [], [], true, 0]}
    && {(_state select 0) in [1, 2, 3, 4, 5]} && {(_state select 7) in ["", "GUR", "FREE"]};
private _fromSave = (missionNamespace getVariable ["A38_LOADED_FROM", "NEW"]) == "SAVE";
if (_valid) then {
    { _state set [_x, (_state select _x) select { _x isEqualType "" }]; } forEach [5, 8, 9];
} else {
    _state = [1, 0, 0, 0, 0, [], [A38_NOW, 0] select _fromSave, "", [], [], false, 0];
};
private _chain = (A38_STORY select ST_CHAINS) select { (_x select 0) == "COALITION" };
private _phase = if (count _chain == 0) then { 0 } else { (_chain select 0) select 1 };
private _willare = A38_SECTORS findIf { (_x select S_ID) == "NW_WILLARE" };
private _older = !_valid && {_fromSave} && {_willare < 0 || {((A38_SECTORS select _willare) select S_OWNER) != SIDE_W}};
if ((_phase != 1 || {_older}) && {(_state select 0) < 5}) then { _state = [_state] call A38_ACT_CLOSE; };
A38_EXT set ["SOF_ACT", _state];

// The first A38_fnc_sofActTick refines these. A legacy campaign never reaches it.
A38_ACT_FORBIDDEN = [];
A38_ACT_PINNED = [];
private _title = ([_state select 0, _state select 7, _state select 9] call A38_fnc_sofActPlan) select 0;
A38_ACT_PUBLIC = [_state select 0, _title, 0, 0, _state select 2, 10, _state select 7, _phase, _state select 10];
A38_ACT_BEATS = [_state select 8, _state select 3, _state select 4, _state select 9, _state select 5];
{ publicVariable _x; } forEach ["A38_ACT_FORBIDDEN", "A38_ACT_PINNED", "A38_ACT_PUBLIC", "A38_ACT_BEATS"];
