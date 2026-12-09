/*
    AWX_fnc_dropGate  (pure; executed by SQF-VM in tests/awx-build-logic.sqf)
    Decides whether a temporary drop point (paratrooper landing zone) may be set.

    Arguments:
    0 <BOOL> drops enabled   1 <NUMBER> active drop points   2 <NUMBER> maximum
    3 <BOOL> point on the map and on land
    4 <NUMBER> distance to the nearest hostile military zone (-1: none)   5 <NUMBER> required distance
    6 <NUMBER> pool          7 <NUMBER> cost

    Return: [<BOOL> allowed, <STRING> reason code ("" when allowed)]
*/
params ["_enabled", "_active", "_max", "_onLand", "_enemyZoneDist", "_minDist", "_pool", "_cost"];
if (!_enabled) exitWith { [false, "disabled"] };
if (_active >= _max) exitWith { [false, "dropMax"] };
if (!_onLand) exitWith { [false, "terrain"] };
if (_enemyZoneDist >= 0 && {_enemyZoneDist < _minDist}) exitWith { [false, "enemyZone"] };
if (_pool < _cost) exitWith { [false, "budget"] };
[true, ""]
