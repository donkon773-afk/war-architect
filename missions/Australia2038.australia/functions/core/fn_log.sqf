/*
    A38_fnc_log — RPT logging with a common prefix.
    Params: 0: STRING tag, 1: STRING message (or format array)
*/
params ["_tag", "_message"];
if (_message isEqualType []) then { _message = format _message; };
diag_log text format ["[A38][%1] %2", _tag, _message];
