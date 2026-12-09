/*
    AWX_fnc_missionTypeCfg
    One mission-kind setting: Missions >> Types >> <id> >> field, else the AWX_fnc_missionTypes default.

    Arguments: 0 <STRING> kind id, 1 <STRING> "enabled" | "reward"
    Return: <NUMBER> (0 for an unknown id)
*/
params [["_id", "", [""]], ["_field", "", [""]]];
private _types = call AWX_fnc_missionTypes;
private _i = _types findIf { (_x select 0) == _id };
if (_i < 0) exitWith { 0 };
private _default = if (_field == "reward") then { (_types select _i) select 3 } else { 1 };
private _base = missionConfigFile >> "CfgWarArchitectAWX" >> "Missions" >> "Types" >> _id;
if (isClass _base) then { [[_field], _default, _base] call AWX_fnc_cfg } else { _default }
