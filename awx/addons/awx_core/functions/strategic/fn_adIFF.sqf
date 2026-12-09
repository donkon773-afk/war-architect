/*
    AWX_fnc_adIFF
    Hostility check for the air defence and the strategic weapons.
    Port of tools/campaign-assets/fn_campaignIFF.sqf: an explicit launch allegiance
    (AWX_side on AWX missiles and their radar proxies, or on their source) takes
    priority over the engine side of a UAV or proxy crew. Otherwise the side of the
    commanding unit decides, through the engine friendship table. A3U sets that table,
    so gameMode 2 (Occupants and Invaders friendly, fn_initServer.sqf:101-105) is respected.
    Unknown, civilian and empty vehicles are never hostile: unknown IFF is not
    permission to fire.

    Arguments: 0: <SIDE> observer side, 1: <OBJECT> target
    Return: <BOOL> true = hostile
*/
params [["_side", sideUnknown, [sideUnknown]], ["_target", objNull, [objNull]]];
if (isNull _target || {_side in [sideUnknown, civilian, sideLogic]}) exitWith { false };
private _tside = _target getVariable ["AWX_side", sideUnknown];
if (_tside == sideUnknown) then {
    private _source = _target getVariable ["AWX_source", objNull];
    if (!isNull _source) then { _tside = _source getVariable ["AWX_side", side group effectiveCommander _source] };
};
if (_tside == sideUnknown) then {
    private _unit = if (_target isKindOf "CAManBase") then { _target } else { effectiveCommander _target };
    if (!isNull _unit) then { _tside = side group _unit };
};
if (_tside in [sideUnknown, civilian, sideLogic]) exitWith { false };
(_side getFriend _tside) < 0.6
