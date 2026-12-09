/*
    AWX_fnc_chooseAttackAWX
    Scenario variant of A3A_fnc_chooseAttack, called from the override in
    functions\overrides\fn_chooseAttack.sqf when CfgWarArchitectAWX exists.

    Derived from Antistasi Ultimate v12.0.3 core\functions\Base\fn_chooseAttack.sqf
    (Maintainer: John Jordan)
    Copyright (c) 2023 Antistasi Ultimate Team
    Copyright (c) 2023 Socrates (Antistasi Plus)
    Copyright (c) 2019 Barbolani & The Official Antistasi Community
    MIT License - see LICENSE-A3U.txt in this addon for the full permission notice.

    Doctrine fields of the attacking side (Doctrine.Occupants / Doctrine.Invaders),
    missing field = A3U value:
    - attackCost (400)   resources for waved / HQ / punishment / simulated attacks
    - convoyCost (200)   resources for supply convoys to cities
    - maxWaves (3)       cap on waves of a real attack
    - cullRatio (0.1)    targets below cullRatio x best weight are dropped
    - rebelBiasMul (1)   multiplier of A3U's rebel-vs-enemy weight factor (0.4 + tier/30 + aggro/200)
    - allowedTargets[]   zone types that may be attacked (AWX_fnc_zoneType names; empty = all)

Arguments:
    <SIDE> Source side for attack

Return value:
    <BOOL> false if no valid attack was found
*/
#include "\x\A3A\addons\core\script_component.hpp"
FIX_LINE_NUMBERS()

params ["_side"];

Info_1("[AWX] Starting attack choice script for side %1", _side);

private _attackCost = [_side, "attackCost", 400] call AWX_fnc_doctrine;
private _convoyCost = [_side, "convoyCost", 200] call AWX_fnc_doctrine;
private _maxWaves = ([_side, "maxWaves", 3] call AWX_fnc_doctrine) max 1;
private _cullRatio = (([_side, "cullRatio", 0.1] call AWX_fnc_doctrine) max 0) min 1;
private _rebelBiasMul = ([_side, "rebelBiasMul", 1] call AWX_fnc_doctrine) max 0;
private _allowedTargets = ([_side, "allowedTargets", []] call AWX_fnc_doctrine) apply { toLowerANSI _x };


// Make a weighted list of rebel attack targets
private _targetsAndWeights = [teamPlayer, _side] call A3A_fnc_findAttackTargets;
_targetsAndWeights params ["_targets", "_weights"];

// Give targets within mission distance higher weight
// Returns total multiplier due to this adjustment
private _rebWeightMul = call {
    if (_targets isEqualTo []) exitWith {1};
    private _totalW = 0; private _distW = 0;
    private _hqPos = markerPos "Synd_HQ";
    {
        _totalW = _totalW + _x; 
        private _dist = markerPos (_targets#_forEachIndex#0) distance2d _hqPos;
        private _weightMul = linearConversion [3000, 8000, _dist, A3A_attackHQProximityMul, 1, true];
        _distW = _distW + _x * _weightMul;
        _weights set [_forEachIndex, _x * _weightMul];
    } forEach _weights;
    _distW / _totalW;
};

// Add in the targets for the other enemy side
if (gameMode == 1) then 
{
    private _enemySide = [Occupants, Invaders] select (_side == Occupants); 
    private _targetsAndWeightsEnemy = [_enemySide, _side] call A3A_fnc_findAttackTargets;
    if (_targetsAndWeightsEnemy#0 isEqualTo []) exitWith {};

    // Reduce chance of attacking rebels a bit at lower war tiers & aggro
    private _aggro = [aggressionOccupants, aggressionInvaders] select (_side == Invaders);
    private _weightFactor = _rebelBiasMul * (0.4 + tierWar/30 + _aggro/200) / _rebWeightMul;
    _weights = _weights apply { _x * _weightFactor };

    _targets append (_targetsAndWeightsEnemy#0);
    _weights append (_targetsAndWeightsEnemy#1);
};

// AWX: allowed target types
if (_allowedTargets isNotEqualTo []) then {
    private _keep = [];
    { if (toLowerANSI ([_x select 0] call AWX_fnc_zoneType) in _allowedTargets) then { _keep pushBack _forEachIndex } } forEach _targets;
    _targets = _keep apply { _targets select _x };
    _weights = _keep apply { _weights select _x };
};

if (_targets isEqualTo []) exitWith {
    Info_1("Aborting attack by %1 because no targets available", _side);
    false;
};

if ((areInvadersDefeated && _side == Invaders) || {(areOccupantsDefeated && _side == Occupants)}) exitWith {
    Info_1("Aborting attack by %1 because faction was defeated before.", _side);
    false;
};

Debug("Final target choice list:");
{
    Debug_2("Target: weight %1, %2", (_weights#_forEachIndex) toFixed 3, _x);
} forEach _targets;

// Cull anything worse than 1/cullRatio value ratio (A3U: 10:1), otherwise we'll launch some really stupid attacks occasionally
private _arePunishmentsAllowed = ((enablePunishments isEqualTo 1) && (tierWar >= A3U_setting_tierWarPunishments));

Info("Logging available targets: Original, Culled");
InfoArray("Original Targets:", _targets);

private _minWeight = selectMax _weights * _cullRatio;
private _culledTargets = [];
{
    private _weight = _weights select _forEachIndex;
    if (_weight > _minWeight) then { _culledTargets append [_x, _weight] };
} forEach _targets;

InfoArray("Culled Targets:", _culledTargets);

// Now we just pick a target
private _target = selectRandomWeighted _culledTargets;
_target params ["_targetMrk", "_originMrk", "_targetValue", "_localThreat", "_flyoverThreat", "_countLandAttackBases"];
Debug_1("Selected attack is %1", _target);

// Only need to check stuff that would actually break
if (sidesX getVariable _targetMrk == _side) exitWith {
    Info_1("Aborting attack because target (%1) already captured", _targetMrk);
    false;
};
if (sidesX getVariable _originMrk != _side) exitWith {
    // do we check spawner status too?
    Info_1("Aborting attack because origin (%1) changed sides", _originMrk);
    false;
};

private _resourcesAttackSide = [A3A_resourcesAttackOcc, A3A_resourcesAttackInv] select (_side isEqualTo Invaders);
private _resourcesDefenceSide = [A3A_resourcesDefenceOcc, A3A_resourcesDefenceInv] select (_side isEqualTo Invaders);

if (_targetMrk in citiesX) exitWith {
    Info_2("%1 was in citiesX. Side: %2.", _targetMrk, _side);
    if (_side isEqualTo Invaders && {_arePunishmentsAllowed}) then {
        // Punishment, unsimulated
        Info_2("Starting punishment mission from %1 to %2", _originMrk, _targetMrk);
        [-_attackCost, _side, "attack"] call A3A_fnc_addEnemyResources;
        bigAttackInProgress = true; publicVariable "bigAttackInProgress";
        [_targetMrk, _originMrk] spawn A3A_fnc_invaderPunish;
    } else {
        // Supply convoy, unsimulated
        Info_2("Sending supply convoy from %1 to %2", _originMrk, _targetMrk);
        [-_convoyCost, _side, "attack"] call A3A_fnc_addEnemyResources;
        [[_targetMrk, _originMrk, "Supplies", "attack"],"A3A_fnc_convoy"] call A3A_fnc_scheduler;
    };
    Info_3("Resources for: %1. | Attack: %2 | Defence: %3 |", _side, _resourcesAttackSide, _resourcesDefenceSide);
    true;
};

if (_targetMrk == "Synd_HQ") exitWith {
    Info_1("Starting HQ attack from %1", _originMrk);
    [-_attackCost, _side, "attack"] call A3A_fnc_addEnemyResources;
    bigAttackInProgress = true; publicVariable "bigAttackInProgress";
    HQAttackInProgress = true; publicVariable "HQAttackInProgress";
    [_side, _originMrk] spawn A3A_fnc_attackHQ;
    true;
};

// Otherwise it's a major attack. Then we need to decide whether to simulate:
if((spawner getVariable _targetMrk) != 2 || (sidesX getVariable _targetMrk) == teamPlayer) then
{
    // Sending real attack, execute the fight
    private _waves = round (1 + random 1 + _localThreat / 1000);         // TODO: magic number

    //no one actually likes multi-hour defense slog
    if(_waves > _maxWaves) then {
        _waves = _maxWaves;
    };

    Info_3("Starting waved attack with %1 waves from %2 to %3", _waves, _originMrk, _targetMrk);
    [-_attackCost, _side, "attack"] call A3A_fnc_addEnemyResources;
    bigAttackInProgress = true; publicVariable "bigAttackInProgress";
    [_targetMrk, _originMrk, _waves] spawn A3A_fnc_wavedAttack;
    true;
}
else
{
    // Get the available defence resources
    private _defSide = [Occupants, Invaders] select (_side == Occupants);
    private _defResources = [_defSide, _side, _targetMrk, 1] call A3A_fnc_maxDefenceSpend;      // might need multiplier?

    // subtract that from defender and equal quantity for attacker
    [-_defResources, _defSide, "defence"] call A3A_fnc_addEnemyResources;

    // land units are a bit cheaper, attack is generally more expensive than defence
    private _atkResources = _defResources + _localThreat + _flyoverThreat;
    _atkResources = _attackCost + _atkResources * (0.75 + 2^(-_countLandAttackBases));
    [-_atkResources, _side, "attack"] call A3A_fnc_addEnemyResources;

    // Flip marker and add garrison once flipped
    [_side, _targetMrk] spawn A3A_fnc_markerChange;        // add simulation param here? or just rely on spawn status?
    Info_4("Simulated capture of %1 by %2, atk resources %3, def resources %4", _targetMrk, _side, _atkResources, _defResources);

    sleep 10;
    if (sidesX getVariable _targetMrk != _side) exitWith {
        Error_2("%1 still not switched to side %2 after 10 seconds", _targetMrk, _side);
        false;
    };

    // Get the garrison for free because we already paid for them in the simulated attack
    private _maxTroops = 12 max round ((0.5 + random 0.5) * ([_targetMrk] call A3A_fnc_garrisonSize));
    private _soldiers = [];
    private _faction = Faction(_side);
    private _groups = (_faction get "groupsTierMedium") apply {[_x] call SCRT_fnc_unit_getTiered};
    private _squads = (_faction get "groupsTierSquads") apply {[_x] call SCRT_fnc_unit_getTiered};

    while {count _soldiers < _maxTroops} do {
        _soldiers append selectRandom (_groups + _squads);
    };
    _soldiers resize _maxTroops;
    [_soldiers, _side, _targetMrk, 0] spawn A3A_fnc_garrisonUpdate;
    true;
};