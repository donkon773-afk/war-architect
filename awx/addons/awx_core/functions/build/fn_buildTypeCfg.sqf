/*
    AWX_fnc_buildTypeCfg
    One structure setting: Build >> Types >> <id> >> field, else the AWX_fnc_buildTypes default.

    Arguments: 0 <STRING> structure id, 1 <STRING> "cost" | "time" | "limit" | "enabled"
    Return: <NUMBER> cost and time already multiplied by Build.costMul / Build.timeMul;
            enabled as 1/0 (0 for an unknown id)
*/
params [["_id", "", [""]], ["_field", "", [""]]];
private _types = call AWX_fnc_buildTypes;
private _i = _types findIf { (_x select 0) == _id };
if (_i < 0) exitWith { 0 };
(_types select _i) params ["", "", "", "_cost", "_time", "_limit"];
private _base = missionConfigFile >> "CfgWarArchitectAWX" >> "Build" >> "Types" >> _id;
private _default = call {
    if (_field == "cost") exitWith { _cost };
    if (_field == "time") exitWith { _time };
    if (_field == "limit") exitWith { _limit };
    1
};
private _value = if (isClass _base) then { [[_field], _default, _base] call AWX_fnc_cfg } else { _default };
call {
    if (_field == "cost") exitWith { _value * ([["Build", "costMul"], 1] call AWX_fnc_cfg) };
    if (_field == "time") exitWith { (_value * ([["Build", "timeMul"], 1] call AWX_fnc_cfg)) max 3 };
    _value
}
