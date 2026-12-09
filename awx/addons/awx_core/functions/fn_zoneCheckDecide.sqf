/*
    AWX_fnc_zoneCheckDecide  (server, scheduled)
    Final decision of A3A_fnc_zoneCheck in scenario mode, called from the override
    after the unit counts are known.

    Derived from Antistasi Ultimate v12.0.3 core\functions\Base\fn_zoneCheck.sqf
    Copyright (c) 2023 Antistasi Ultimate Team
    Copyright (c) 2023 Socrates (Antistasi Plus)
    Copyright (c) 2019 Barbolani & The Official Antistasi Community
    MIT License - see LICENSE-A3U.txt in this addon for the full permission notice.

    AWX changes:
    - capture ratio (A3U: 3) per attacker: an enemy side uses its own Doctrine.captureRatio;
      rebels use the captureRatio of the defending side's doctrine
    - rebels may capture when RebelAI.enabled = 1 and AWX rebel AI units (group variable
      AWX_rebelAI) are inside the zone (AWX_fnc_rebelAICanCapture); A3U blocks rebel auto capture

    Arguments: _marker, _side (defender), _defenderUnitCount, _enemy1, _enemy1UnitCount, _enemy2, _enemy2UnitCount
*/
params ["_marker", "_side", "_defenderUnitCount", "_enemy1", "_enemy1UnitCount", "_enemy2", "_enemy2UnitCount"];

private _fnc_ratio = {
    params ["_attacker"];
    private _doctrineSide = [_attacker, _side] select (_attacker isEqualTo teamPlayer);
    if !(_doctrineSide in [Occupants, Invaders]) exitWith { 3 };
    ([_doctrineSide, "captureRatio", 3] call AWX_fnc_doctrine) max 0
};
private _ratio1 = [_enemy1] call _fnc_ratio;
private _ratio2 = [_enemy2] call _fnc_ratio;

if (_enemy1UnitCount > _ratio1 * _defenderUnitCount || {_enemy2UnitCount > _ratio2 * _defenderUnitCount}) then
{
    private _winner = if (_enemy1UnitCount > _enemy2UnitCount) then {_enemy1} else {_enemy2};
    if (_winner isEqualTo teamPlayer) exitWith {
        if ([_marker] call AWX_fnc_rebelAICanCapture) then {
            ["zoneCheck: rebel AI captures %1 from %2 (%3 vs %4)", _marker, _side, [_enemy1UnitCount, _enemy2UnitCount] select (_enemy2 isEqualTo teamPlayer), _defenderUnitCount] call AWX_fnc_log;
            [_winner, _marker] remoteExec ["A3A_fnc_markerChange", 2];
        };
    };
    [_winner, _marker] remoteExec ["A3A_fnc_markerChange", 2];
};
