/*
    A38_fnc_sofActDiary — the record of Act I on the map (client).

    «Хроника: 1–8 ноября» from A38_fnc_sofActPrologue, one record per reached stage and one per radio beat
    already played. A player who joined late or was away reads here what he missed. Written records are
    kept on the unit: a respawned unit has an empty diary and gets everything again.
    A38_ACT_CLOSE marks beats and stages nobody played with "ACT_CLOSED:<last stage played>:<beats played>":
    only the beats before that count and whatever came after the mark. With no stage played the campaign
    is not this story, the chronicle of 1-8 November stays out too.
*/
if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
private _origin = missionNamespace getVariable ["A38_SOF_ORIGIN", ""];
if (_origin == "" || {!alive player}) exitWith {};
private _public = missionNamespace getVariable ["A38_ACT_PUBLIC", []];
if (count _public < 9) exitWith {};
_public params ["_stage", "", "", "", "", "", "_line"];
(missionNamespace getVariable ["A38_ACT_BEATS", []]) params [["_beats", []], ["_firstShots", 0], ["_evidence", 0], ["_deadLeads", []], ["_counted", []]];
private _reached = _stage min 4;
private _mark = _beats findIf { (_x find "ACT_CLOSED") == 0 };
if (_mark >= 0) then {
    private _closed = (_beats select _mark) splitString ":";
    _reached = parseNumber (_closed param [1, "0"]);
    _beats = (_beats select [0, parseNumber (_closed param [2, "0"])]) + (_beats select [_mark + 1, count _beats]);
};

private _done = player getVariable ["A38_actDiary", []];
private _write = {
    params ["_key", "_title", "_text"];
    if (_key in _done) exitWith {};
    player createDiarySubject ["A38ACT", "Хроника"];
    player createDiaryRecord ["A38ACT", [_title, _text]];
    _done pushBack _key;
};

private _chronicle = (([["", "GUR"] select (_origin == "UA")] call A38_fnc_sofActPrologue) apply {
    format ["<font size='14'>%1</font><br/>%2", _x select 0, _x select 1]
}) joinString "<br/><br/>";
if (_mark < 0 || {_reached > 0}) then { ["CHRONICLE", "Хроника: 1–8 ноября", _chronicle] call _write; };

for "_i" from 1 to _reached do {
    private _plan = [_i, _line, _deadLeads] call A38_fnc_sofActPlan;
    [format ["STAGE%1", _i], format ["Этап %1: %2", _i, _plan select 0], _plan select 1] call _write;
};

private _titles = createHashMapFromArray [
    ["INTRO", "Эфир: утро 8 ноября"], ["FIRST_SHOT", "Эфир: первый выстрел"], ["S1_DONE", "Эфир: материалы получены"],
    ["S2_START", "Эфир: север"], ["S2_ENGAGED", "Эфир: бой в Уилларе"], ["S2_DONE", "Эфир: вывоз из Уилларе"],
    ["S3_DONE", "Эфир: подступы держатся"], ["S4_START", "Эфир: за линию"], ["ACT_END", "Эфир: корабли"],
    ["LANDING", "Эфир: высадка"], ["HOLD_RELEASE", "Эфир: тяжёлые части"], ["REPORTER_EVIDENCE", "Эфир: поиски репортёра"]
];
{
    private _key = _x;
    private _beat = _key;
    private _told = _evidence;
    if ((_key find "REPORTER_EVIDENCE") == 0) then {
        _beat = "REPORTER_EVIDENCE";
        _told = parseNumber (_key select [17, 1]);
    };
    private _lines = [_beat, _line, [_firstShots, _told, _deadLeads, _counted]] call A38_fnc_sofActLines;
    if (count _lines > 0) then {
        private _text = (_lines apply { format ["%1: %2", _x select 1, _x select 2] }) joinString "<br/><br/>";
        [_key, _titles getOrDefault [_beat, "Эфир"], _text] call _write;
    };
} forEach _beats;
player setVariable ["A38_actDiary", _done];
