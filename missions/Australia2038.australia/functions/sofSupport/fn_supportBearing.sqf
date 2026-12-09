/*
    A38_fnc_supportBearing — a side of the world in a report. Pure.

    The rule of short range: up to 1 km a player only says where the enemy is from him: «юг», «на юго-востоке»,
    «юго восток», «юговосток», «южнее». The first side named counts.

    Params: 0 STRING text
    Returns: NUMBER degrees 0..315 in steps of 45, -1 when the text names no side
*/
params [["_text", "", [""]]];
// Capitals by hand: what toLower does to Cyrillic depends on a flag this pure function may not set.
private _words = (toLower toString ((toArray _text) apply { if (_x >= 1040 && {_x <= 1071}) then { _x + 32 } else { if (_x == 1025) then { 1105 } else { _x } } })) splitString " ,.!?:;()/-";
private _result = -1;
{
    private _word = _x;
    private _north = (_word find "север") == 0;
    private _south = (_word find "юго") == 0 || {(_word find "южн") == 0} || {_word in ["юг", "юга", "югу", "юге", "югом"]};
    if (_north || {_south}) exitWith {
        private _joined = _word;
        if (_word in ["северо", "юго"]) then { _joined = _word + (_words param [_forEachIndex + 1, ""]); };
        private _east = (_joined find "восто") > 0;
        private _west = (_joined find "запад") > 0;
        _result = switch (true) do {
            case (_north && {_east}): { 45 };
            case (_north && {_west}): { 315 };
            case (_north): { 0 };
            case (_east): { 135 };
            case (_west): { 225 };
            default { 180 };
        };
    };
    if ((_word find "восто") == 0) exitWith { _result = 90; };
    if ((_word find "запад") == 0) exitWith { _result = 270; };
} forEach _words;
_result
