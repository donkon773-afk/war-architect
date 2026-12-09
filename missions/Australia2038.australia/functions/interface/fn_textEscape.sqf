/*
    A38_fnc_textEscape — plain text for parseText: & < > become entities. Pure.
    Params: 0 STRING text
    Returns: STRING
*/
params [["_text", "", [""]]];
private _codes = [];
{
    _codes append (switch (_x) do {
        case 38: { toArray "&amp;" };
        case 60: { toArray "&lt;" };
        case 62: { toArray "&gt;" };
        default { [_x] };
    });
} forEach (toArray _text);
toString _codes
