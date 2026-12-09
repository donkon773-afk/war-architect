/*
    AWX_fnc_log
    diag_log with the "[AWX]" prefix.

    Arguments: 0: <STRING> format string, 1..N: format arguments
    Example: ["Zone %1 moved to %2", _mrk, _pos] call AWX_fnc_log
*/
private _args = +_this;
if (_args isEqualType "") then { _args = [_args] };
if (_args isEqualTo []) exitWith {};
private _text = format _args;
diag_log text format ["[AWX] %1", _text];
