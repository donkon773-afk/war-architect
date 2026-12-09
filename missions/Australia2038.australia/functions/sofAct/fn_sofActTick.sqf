/*
    A38_fnc_sofActTick — the server side of Act I. Runs from A38_fnc_sofStoryTick at phase 1 and later,
    so it holds no sleep and nothing that waits.

    Without a single SOF profile it only publishes. With one it counts operations through A38_fnc_sofActStep,
    carries out what the step decided (contingents, the end of a stage, the bonus for not firing first),
    offers the operations of the stage and the reporter line, starts the next radio beat and publishes.
    In phase II the stage is over and only the held-back contingents, the beats, the reporter line and the
    publication are left. A38_ACT_FORBIDDEN and A38_ACT_PINNED are refreshed here on every pass.

    Life of an operation of a stage: offered once. FAILED or EXPIRED, it comes back 600 s of campaign time
    later unless it was counted. A change of stage ends what nobody accepted, the accepted are played out.
    POST_*, HUNT_* and CORRIDOR_* move to the road outside Perth when their sector is not NATO's.
    An accepted operation keeps its text, one nobody touched is rebuilt when the line changes.

    A beat goes into the state only when it starts, and it starts only for ready players of NATO,
    so a beat nobody could hear waits. The next one starts when the time of the current one is over.

    The line: "GUR" with a Ukrainian group in the campaign, "FREE" for a campaign of other NATO groups, free play
    with orders from A38_fnc_sofFreeTick. "" is the story of a NATO group in a save of the build before free
    play, and a campaign nobody has joined yet.
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};

private _state = A38_EXT getOrDefault ["SOF_ACT", []];
if (count _state != 12) exitWith {};
private _chain = (A38_STORY select ST_CHAINS) select { (_x select 0) == "COALITION" };
if (count _chain == 0) exitWith {};
(_chain select 0) params ["", "_phase", ["_landedAt", 0]];
if (_phase < 1) exitWith {};
if (_phase != 1 && {(_state select 0) < 5}) then { _state = [_state] call A38_ACT_CLOSE; };

private _profiles = A38_EXT getOrDefault ["SOF", []];
private _ready = count _profiles > 0;
private _lineWas = _state select 7;
private _line = switch (true) do {
    case ((_profiles findIf { (_x select 1) == "UA" }) >= 0): { "GUR" };
    case (_lineWas == "FREE"): { "FREE" };
    case (_ready && {count (_state select 8) == 0} && {(_state select 2) == 0}): { "FREE" };
    default { "" };
};
_state set [7, _line];
// Handlers and scenes only leave requests, so nothing they write is lost to the copy of the state below.
if (missionNamespace getVariable ["A38_ACT_ENGAGED_REQ", false]) then {
    A38_ACT_ENGAGED_REQ = false;
    if (_ready && {!(_state select 10)}) then { _state set [10, true]; A38_SAVE_REQUEST = true; };
};
private _shots = missionNamespace getVariable ["A38_ACT_SHOTS", 0];
if (_shots > 0) then {
    A38_ACT_SHOTS = A38_ACT_SHOTS - _shots;
    _state set [3, (_state select 3) + _shots];
    A38_SAVE_REQUEST = true;
};

// These kinds finish on the first moments of presence, being there is their whole work.
private _worked = (keys A38_ACT_PRESENCE) select {
    private _id = _x;
    private _seconds = A38_ACT_PRESENCE get _id;
    _seconds >= 120 || {_seconds > 0 && {(A38_OPS findIf { (_x select OP_ID) == _id && {(_x select OP_KIND) in ["RECON", "AIRRECON", "EVAC", "NEGOTIATE", "DEFECTOR"]} }) >= 0}}
};
private _plan = [_state select 0, _line, _state select 9] call A38_fnc_sofActPlan;
private _stageWas = _state select 0;
private _res = [_state, [[], A38_OPS] select _ready, A38_NOW, _plan select 2, _worked,
    [_phase, _landedAt, A38_POLITICS select P_WUNITY, A38_TIMESCALE]] call A38_fnc_sofActStep;
_res params ["_next", "_events", "_forbidden", "_pinned"];
_next params ["_stage", "_stageDone", "_totalDone", "_firstShots", "_evidence", "_counted", "", "", "_beats", "_deadLeads", "_engaged", "_held"];
_plan = [_stage, _line, _deadLeads] call A38_fnc_sofActPlan;

private _accepted = { ((_this select OP_PLAYERS) select { (_x select 1) == "ACCEPTED" }) apply { _x select 0 } };
private _expire = {
    params ["_op", "_text"];
    _op set [OP_STATE, "EXPIRED"];
    _op set [OP_RESULT, _text];
    _op set [OP_DEADLINE, A38_NOW];
    [_op select OP_ID, _op call _accepted] call A38_ACT_CANCEL;
};

// What the step decided
{
    switch (_x select 0) do {
        case "COUNTED": {
            ["ACT", ["counted %1, stage %2 %3, total %4", _x select 1, _stage, _stageDone, _totalDone]] call A38_fnc_log;
        };
        case "SCHEDULE": {
            [A38_COMMANDS, _x select 1, A38_NOW, (_x select 2) * A38_TIMESCALE, (_x select 3) * A38_TIMESCALE] call A38_fnc_sofActSchedule;
        };
    };
} forEach _events;
A38_SAVE_REQUEST = A38_SAVE_REQUEST || {count _events > 0};

if (_stage != _stageWas) then {
    // The reporter line is not tied to a stage, everything else nobody accepted ends here.
    {
        if ((_x select OP_STATE) == "ACTIVE" && {((_x select OP_ID) find "A38-ACT-") == 0}
            && {((_x select OP_ID) find "A38-ACT-REPORTER_") != 0} && {count (_x call _accepted) == 0}) then {
            [_x, "Штаб снял задачу: этап закрыт."] call _expire;
        };
    } forEach A38_OPS;
    A38_PENDING_EVENTS pushBack [A38_NOW, "SYSTEM", "", if (_stage >= 5) then { "Рубеж удержан. Перт ждёт первые корабли." } else { format ["Этап %1: «%2».", _stage, _plan select 0] }, 0];

    // Nobody can say the group started it: the two first stages pay for that.
    if (_stage == 3 && {_line == "GUR"} && {_firstShots == 0}) then {
        private _uids = [];
        {
            if ((_x select OP_ID) in _counted) then { { _uids pushBackUnique _x; } forEach (_x call _accepted); };
        } forEach A38_OPS;
        {
            [_x, 150, false] call A38_fnc_walletAdd;
            [_x, 10] call A38_fnc_supportTrust;
        } forEach _uids;
        if (count _uids > 0) then {
            [] call A38_fnc_walletPublish;
            private _who = allPlayers select { (getPlayerUID _x) in _uids || {"_SP_PLAYER_" in _uids && {getPlayerUID _x == ""}} };
            if (count _who > 0) then { ["Ни одного вашего первого выстрела: штаб выделил группе 150 ОС."] remoteExec ["A38_fnc_playerMessage", _who]; };
        };
    };
};

if (_stage >= 3) then {
    { if ((_x select F_CMD) == "UA_HOLD") then { _x set [F_CMD, "WCOM"]; }; } forEach A38_FORMATIONS;
};

// Offers of the stage and the reporter line
if (_ready) then {
    private _perthIndex = A38_SECTORS findIf { (_x select S_ID) == "W_PERTH" };
    private _isMovable = { params ["_code"]; ((_code find "POST_") == 0) || {(_code find "HUNT_") == 0} || {(_code find "CORRIDOR_") == 0} };
    private _build = {
        params ["_row"];
        _row params ["_code", "_kind", "_sid", "_cat", "_title", "_brief", "_importance", "_difficulty", "_settings"];
        private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
        if (_j < 0) exitWith { [] };
        private _sec = A38_SECTORS select _j;
        private _pos = +(_sec select S_POS);
        private _name = _sec select S_NAME;
        if ([_code] call _isMovable && {(_sec select S_OWNER) != SIDE_W} && {_perthIndex >= 0}) then {
            private _perth = A38_SECTORS select _perthIndex;
            private _from = _perth select S_POS;
            private _spot = _from getPos [2500, _from getDir _pos];
            private _roads = _spot nearRoads 500;
            if (count _roads > 0) then {
                private _road = _roads select 0;
                { if ((_x distance2D _spot) < (_road distance2D _spot)) then { _road = _x; }; } forEach _roads;
                _spot = getPosATL _road;
            };
            _sid = "W_PERTH";
            _name = _perth select S_NAME;
            _pos = [_spot select 0, _spot select 1, 0];
        };
        if (_code == "REPORTER_2" && {(A38_RADIO_PUBLIC findIf { (_x select 0) == "C_COOBER" }) < 0}) then { _kind = "SOF_INTEL"; };
        ["A38-ACT-" + _code, _cat, _kind, _title, format [_brief, _name], _sid, _pos, [], A38_NOW, A38_NOW + 1e7, "ACTIVE", [],
            _importance, _difficulty, "", "WCOM", [false, 0, [], "", false, _code, 0, _settings, 0, []], 0]
    };
    private _offer = {
        params ["_row"];
        private _code = _row select 0;
        private _id = "A38-ACT-" + _code;
        if (_id in _counted || {(_code + "_2") in _deadLeads}) exitWith {};
        private _i = A38_OPS findIf { (_x select OP_ID) == _id };
        if (_i < 0) exitWith {
            private _op = [_row] call _build;
            if (count _op > 0) then { A38_OPS pushBack _op; A38_SAVE_REQUEST = true; };
        };
        private _old = A38_OPS select _i;
        private _renew = false;
        switch (_old select OP_STATE) do {
            case "ACTIVE": {
                private _sid = _old select OP_SECTOR;
                private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
                private _lost = [_code] call _isMovable && {_sid != "W_PERTH"} && {_j >= 0} && {((A38_SECTORS select _j) select S_OWNER) != SIDE_W};
                if (_lost) then {
                    if (count (_old call _accepted) > 0) then {
                        [_old, "Район потерян, задача снята."] call _expire;
                    } else {
                        _renew = true;
                    };
                };
                if (_line != _lineWas && {_stage <= 2} && {count (_old select OP_PLAYERS) == 0}) then { _renew = true; };
                if (_code == "REPORTER_2" && {(_old select OP_KIND) == "SOF_INTERCEPT"}
                    && {(A38_RADIO_PUBLIC findIf { (_x select 0) == "C_COOBER" }) < 0}) then {
                    _old set [OP_KIND, "SOF_INTEL"];
                };
            };
            case "FAILED";
            case "EXPIRED": { _renew = A38_NOW >= (_old select OP_DEADLINE) + 600; };
        };
        if (_renew) then {
            private _op = [_row] call _build;
            if (count _op > 0) then { A38_OPS set [_i, _op]; A38_SAVE_REQUEST = true; };
        };
    };

    if (_phase == 1 && {_stage <= 4}) then {
        {
            if (((_x select 0) find "REPORTER_") != 0) then { [_x] call _offer; };
        } forEach (_plan select 3);
    };
    if (_line == "FREE") then { [] call A38_fnc_sofFreeTick; };
    if (_stage >= 3 && {_evidence < 3} && {_line != "FREE"}) then {
        private _code = format ["REPORTER_%1", _evidence + 1];
        private _rows = ((([3, _line, _deadLeads] call A38_fnc_sofActPlan) select 3) + (([4, _line, _deadLeads] call A38_fnc_sofActPlan) select 3)) select { (_x select 0) == _code };
        if (count _rows > 0) then { [_rows select 0] call _offer; };
    };
};

// The next radio beat, in the order of the story. A new profile is reading the prologue, INTRO gives it a minute.
if (_ready && {count _beats == 0} && {isNil "A38_ACT_INTRO_AT"}) then {
    A38_ACT_INTRO_AT = diag_tickTime + 60;
    A38_ACT_BEAT_UNTIL = A38_ACT_INTRO_AT;
};
if (_ready && {diag_tickTime >= (missionNamespace getVariable ["A38_ACT_BEAT_UNTIL", 0])}) then {
    private _audience = allPlayers select {
        alive _x && {isPlayer _x} && {!(_x isKindOf "HeadlessClient_F")} && {side group _x == west} && {_x getVariable ["A38_sofReady", false]}
    };
    if (count _audience > 0) then {
        private _due = [["INTRO", true], ["FIRST_SHOT", _firstShots > 0 && {_line == "GUR"}], ["S1_DONE", _stage >= 2], ["S2_START", _stage >= 2], ["S2_ENGAGED", _engaged],
            ["S2_DONE", _stage >= 3], ["S3_DONE", _stage >= 4], ["S4_START", _stage >= 4], ["ACT_END", _stage >= 5], ["LANDING", _phase == 2],
            ["HOLD_RELEASE", (_held mod 2) == 1]];
        for "_step" from 1 to _evidence do { _due pushBack [format ["REPORTER_EVIDENCE%1", _step], true]; };
        private _pick = _due findIf { (_x select 1) && {!((_x select 0) in _beats)} };
        if (_pick >= 0) then {
            private _key = (_due select _pick) select 0;
            _beats pushBack _key;
            while { count _beats > 64 } do { _beats deleteAt 0; };
            private _beat = _key;
            private _told = _evidence;
            if ((_key find "REPORTER_EVIDENCE") == 0) then {
                _beat = "REPORTER_EVIDENCE";
                _told = parseNumber (_key select [17, 1]);
            };
            private _lines = [_beat, _line, [_firstShots, _told, _deadLeads, _counted]] call A38_fnc_sofActLines;
            private _length = 2;
            { _length = _length + (_x select 3); } forEach _lines;
            A38_ACT_BEAT_UNTIL = diag_tickTime + _length;
            [_lines] spawn A38_fnc_sofActBeat;
            A38_SAVE_REQUEST = true;
            ["ACT", ["beat %1", _key]] call A38_fnc_log;
        };
    };
};

// Publication
A38_EXT set ["SOF_ACT", _next];
private _public = [_stage, _plan select 0, _stageDone, _plan select 2, _totalDone, ([0, ""] call A38_fnc_sofActPlan) select 0, _line, _phase, _engaged];
private _told = [_beats, _firstShots, _evidence, _deadLeads, _counted];
{
    _x params ["_name", "_value"];
    if !(_value isEqualTo (missionNamespace getVariable [_name, []])) then {
        missionNamespace setVariable [_name, +_value, true];
    };
} forEach [["A38_ACT_PUBLIC", _public], ["A38_ACT_BEATS", _told], ["A38_ACT_FORBIDDEN", _forbidden], ["A38_ACT_PINNED", _pinned]];
