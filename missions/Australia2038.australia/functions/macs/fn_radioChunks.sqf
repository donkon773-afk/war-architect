/*
    A38_fnc_radioChunks — a line for the radio net in parts no longer than the net carries. Pure.

    Parts end on sentences when they can and on words when one sentence is too long. The size is in bytes
    of UTF-8, counted from the character codes: a Russian letter takes two.

    Params: 0 STRING text, 1 NUMBER bytes per part
    Returns: ARRAY of strings; the words are all there and in order
*/
params [["_text", "", [""]], ["_limit", 220, [0]]];
private _size = {
    private _bytes = 0;
    { _bytes = _bytes + (if (_x < 128) then { 1 } else { if (_x < 2048) then { 2 } else { 3 } }); } forEach (toArray _this);
    _bytes
};
if ((_text call _size) <= _limit) exitWith { [_text] };

private _sentences = [];
private _open = [];
{
    _open pushBack _x;
    private _codes = toArray _x;
    if ((_codes select (count _codes - 1)) in [33, 46, 63]) then {
        _sentences pushBack _open;
        _open = [];
    };
} forEach (_text splitString " ");
if (count _open > 0) then { _sentences pushBack _open; };

private _parts = [];
private _line = [];
private _used = 0;
private _flush = {
    if (count _line > 0) then { _parts pushBack (_line joinString " "); };
    _line = [];
    _used = 0;
};
private _add = {
    params ["_words", "_length"];
    if (count _line > 0 && {_used + 1 + _length > _limit}) then { call _flush; };
    _used = _used + _length + ([1, 0] select (count _line == 0));
    _line append _words;
};
{
    private _length = (_x joinString " ") call _size;
    if (_length <= _limit) then {
        [_x, _length] call _add;
    } else {
        call _flush;
        { [[_x], _x call _size] call _add; } forEach _x;
        call _flush;
    };
} forEach _sentences;
call _flush;
_parts
