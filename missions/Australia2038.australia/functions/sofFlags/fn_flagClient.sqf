/*
    A38_fnc_flagClient — the actions of a player at the flags (client).

    An open flag: hold the action for 15 s, the circle runs to 100%, the server takes the district.
    A flag still held: one plain action tells what is left, so a closed flag does not look like a broken one.
*/
if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
waitUntil { !isNil "A38_FLAG_LIST" };
{
    private _flag = _x;
    [
        _flag, "Поднять флаг НАТО",
        "\a3\ui_f\data\IGUI\Cfg\holdactions\holdAction_hack_ca.paa",
        "\a3\ui_f\data\IGUI\Cfg\holdactions\holdAction_hack_ca.paa",
        "(_this distance2D _target) < 8 && {(_target getVariable ['A38_sector', '']) in (missionNamespace getVariable ['A38_FLAG_OPEN', []])}",
        "(_caller distance2D _target) < 8 && {(_target getVariable ['A38_sector', '']) in (missionNamespace getVariable ['A38_FLAG_OPEN', []])}",
        {}, {},
        {
            params ["_target", "_caller"];
            [_caller, _target getVariable ["A38_sector", ""], "RAISE"] remoteExecCall ["A38_fnc_flagRaise", 2];
        },
        {}, [], 15, 100, false, false, true
    ] call BIS_fnc_holdActionAdd;
    _flag addAction ["Флаг: что держит район", {
        params ["_target", "_caller"];
        [_caller, _target getVariable ["A38_sector", ""], "CHECK"] remoteExecCall ["A38_fnc_flagRaise", 2];
    }, nil, 5, false, true, "",
    "(_this distance2D _target) < 8 && {(_target getVariable ['A38_flagOwner', 0]) != 0} && {!((_target getVariable ['A38_sector', '']) in (missionNamespace getVariable ['A38_FLAG_OPEN', []]))}"];
} forEach A38_FLAG_LIST;
