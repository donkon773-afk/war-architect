/*
    AWX_fnc_cfg
    Typed getter for missionConfigFile >> "CfgWarArchitectAWX".

    Arguments:
    0: <ARRAY|STRING> path below CfgWarArchitectAWX, e.g. ["Start","hr"] or "playerSide"
    1: <ANY> default value; its type selects the reader (number, string, array, bool).
       A missing or mistyped entry returns the default (= A3U behaviour for that field).
    2: <CONFIG> optional base class instead of CfgWarArchitectAWX

    Return: value or default

    Example: [["RebelAI","tick"], 120] call AWX_fnc_cfg
*/
params [["_path", [], [[], ""]], "_default", ["_base", configNull, [configNull]]];

if (_path isEqualType "") then { _path = [_path] };
private _entry = if (isNull _base) then { missionConfigFile >> "CfgWarArchitectAWX" } else { _base };
{ _entry = _entry >> _x } forEach _path;

if (isNil "_default") exitWith {
    call {
        if (isNumber _entry) exitWith { getNumber _entry };
        if (isText _entry) exitWith { getText _entry };
        if (isArray _entry) exitWith { getArray _entry };
        nil
    }
};

private _type = typeName _default;
call {
    if (_type == "SCALAR") exitWith {
        if (isNumber _entry) exitWith { getNumber _entry };
        if (isText _entry && {getText _entry != ""}) exitWith { parseNumber (getText _entry) };
        _default
    };
    if (_type == "STRING") exitWith {
        if (isText _entry) exitWith { getText _entry };
        if (isNumber _entry) exitWith { str (getNumber _entry) };
        _default
    };
    if (_type == "ARRAY") exitWith {
        if (isArray _entry) exitWith { getArray _entry };
        _default
    };
    if (_type == "BOOL") exitWith {
        if (isNumber _entry) exitWith { getNumber _entry != 0 };
        if (isText _entry) exitWith { (toLowerANSI getText _entry) in ["1", "true", "yes"] };
        _default
    };
    _default
};
