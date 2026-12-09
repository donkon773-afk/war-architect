/*
    AWX_fnc_buildGate  (pure; executed by SQF-VM in tests/awx-build-logic.sqf)
    Decides whether a structure may be placed. Order: unknown, disabled, tier, limit,
    placement rule, distance to hostile zones, enemies near, terrain, budget.

    Arguments:
    0 <BOOL> known type            1 <BOOL> type enabled         2 <STRING> rule (AWX_fnc_buildTypes)
    3 <BOOL> inside a build area   4 <BOOL> inside an own airport 5 <BOOL> road within 25 m
    6 <NUMBER> distance to the nearest hostile military zone (-1: none)
    7 <NUMBER> required distance for fob/field/road
    8 <BOOL> hostile units near    9 <NUMBER> structures of this type   10 <NUMBER> limit
    11 <NUMBER> pool               12 <NUMBER> cost
    13 <NUMBER> tierWar            14 <NUMBER> required tier      15 <BOOL> terrain usable

    Return: [<BOOL> allowed, <STRING> reason code ("" when allowed)]
*/
params ["_known", "_enabled", "_rule", "_inArea", "_onAirport", "_nearRoad", "_enemyZoneDist", "_minEnemyDist",
    "_enemyNear", "_count", "_limit", "_pool", "_cost", "_tier", "_minTier", "_terrainOk"];
if (!_known) exitWith { [false, "unknown"] };
if (!_enabled) exitWith { [false, "disabled"] };
if (_tier < _minTier) exitWith { [false, "tier"] };
if (_count >= _limit) exitWith { [false, "limit"] };
if (_rule == "area" && {!_inArea}) exitWith { [false, "area"] };
if (_rule == "airport" && {!_onAirport}) exitWith { [false, "airport"] };
if (_rule == "road" && {!_nearRoad}) exitWith { [false, "road"] };
if ((_rule in ["fob", "field", "road"]) && {_enemyZoneDist >= 0} && {_enemyZoneDist < _minEnemyDist}) exitWith { [false, "enemyZone"] };
if (_enemyNear) exitWith { [false, "enemyNear"] };
if (!_terrainOk) exitWith { [false, "terrain"] };
if (_pool < _cost) exitWith { [false, "budget"] };
[true, ""]
