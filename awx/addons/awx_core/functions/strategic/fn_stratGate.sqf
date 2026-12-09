/*
    AWX_fnc_stratGate  (pure)
    Budget and rate gate of one strategic strike (Tu-95, cruise, ballistic) for a side.
    Side-wide like the campaign's fn_campaignSpecialGate.sqf: a cooldown after the last
    launch, a cap of strikes per rolling hour, a war-tier floor and the A3U attack
    resource pool (A3A_resourcesAttackOcc/Inv) that must cover the cost.

    Arguments:
    0 _now <NUMBER> serverTime        1 _lastAt <NUMBER> last strike time, -1 = never
    2 _cooldown <NUMBER> s            3 _recent <NUMBER> strikes in the last 3600 s
    4 _perHour <NUMBER>               5 _pool <NUMBER> attack resources
    6 _cost <NUMBER>                  7 _tier <NUMBER> tierWar
    8 _minTier <NUMBER>               9 _enabled <BOOL>
    Return: [ok <BOOL>, reason <STRING>] reason "" | disabled | tier | cooldown | hourly | budget
*/
params ["_now", "_lastAt", "_cooldown", "_recent", "_perHour", "_pool", "_cost", "_tier", "_minTier", "_enabled"];
if !(_enabled isEqualType true && {_enabled}) exitWith { [false, "disabled"] };
if (_tier < _minTier) exitWith { [false, "tier"] };
if (_lastAt >= 0 && {_now - _lastAt < _cooldown}) exitWith { [false, "cooldown"] };
if (_recent >= _perHour) exitWith { [false, "hourly"] };
if (_cost < 0 || {_pool < _cost}) exitWith { [false, "budget"] };
[true, ""]
