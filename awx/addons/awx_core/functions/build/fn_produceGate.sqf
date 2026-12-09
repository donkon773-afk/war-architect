/*
    AWX_fnc_produceGate  (pure; executed by SQF-VM in tests/awx-build-logic.sqf)
    Decides whether a building may produce a unit, squad or vehicle.

    Arguments:
    0 <BOOL> production enabled and the entry exists for this building
    1 <BOOL> caller within reach of the building     2 <NUMBER> tierWar
    3 <NUMBER> required tier                         4 <NUMBER> seconds of building cooldown left
    5 <NUMBER> alive produced of this class (units or vehicles)   6 <NUMBER> cap
    7 <NUMBER> how many the order adds               8 <NUMBER> pool    9 <NUMBER> cost

    Return: [<BOOL> allowed, <STRING> reason code ("" when allowed)]
*/
params ["_enabled", "_inRange", "_tier", "_minTier", "_cooldownLeft", "_alive", "_cap", "_adds", "_pool", "_cost"];
if (!_enabled) exitWith { [false, "disabled"] };
if (!_inRange) exitWith { [false, "range"] };
if (_tier < _minTier) exitWith { [false, "tier"] };
if (_cooldownLeft > 0) exitWith { [false, "cooldown"] };
if (_alive + _adds > _cap) exitWith { [false, "cap"] };
if (_pool < _cost) exitWith { [false, "budget"] };
[true, ""]
