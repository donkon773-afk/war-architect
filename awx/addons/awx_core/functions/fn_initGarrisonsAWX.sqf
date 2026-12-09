/*
    AWX_fnc_initGarrisonsAWX
    Scenario variant of A3A_fnc_initGarrisons (new game only; called from the
    override in functions\overrides\fn_initGarrisons.sqf when CfgWarArchitectAWX exists).

    Derived from Antistasi Ultimate v12.0.3 core\functions\init\fn_initGarrisons.sqf
    Copyright (c) 2023 Antistasi Ultimate Team
    Copyright (c) 2023 Socrates (Antistasi Plus)
    Copyright (c) 2019 Barbolani & The Official Antistasi Community
    MIT License - see LICENSE-A3U.txt in this addon for the full permission notice.

    AWX changes against A3U:
    - zone owners from Zones.owner (occupants | invaders | rebels); gameMode 3 maps invaders to occupants
    - garrison per zone: auto (A3U size) | scale (A3U size x garrisonScale) | none (empty);
      rebel-owned zones never get an enemy garrison
    - Start.hr / Start.money -> server "hr" / "resourcesFIA" (fn_initVarServer.sqf:86,88), -1 = keep A3U
    - Start.aggressionOcc / aggressionInv -> aggression stacks (fn_calculateAggression.sqf), -1 = keep A3U;
      the value decays to 0 over Start.aggressionDecayMinutes (optional, default 120), like A3U aggression
    - war tier recomputed silently through A3A_fnc_tierCheck (honours Start.tierMode)
*/
#include "\x\A3A\addons\core\script_component.hpp"
FIX_LINE_NUMBERS()
Info("[AWX] InitGarrisons (scenario) started");

private _zoneCfg = createHashMap;
{
    private _marker = ["marker", "", _x] call AWX_fnc_cfg;
    if (_marker != "") then { _zoneCfg set [_marker, _x] };
} forEach ("true" configClasses (missionConfigFile >> "CfgWarArchitectAWX" >> "Zones"));

_fnc_initGarrison =
{
    params ["_marker", "_occGroups", "_invGroups"];
    private _side = sidesX getVariable _marker;
    if (_side == teamPlayer) exitWith { garrison setVariable [_marker, [], true] };

    private _mode = "auto";
    private _scale = 1;
    private _zone = _zoneCfg get _marker;
    if (!isNil "_zone") then {
        _mode = toLowerANSI (["garrison", "auto", _zone] call AWX_fnc_cfg);
        _scale = ["garrisonScale", 1, _zone] call AWX_fnc_cfg;
    };
    if (_mode == "none") exitWith { garrison setVariable [_marker, [], true] };

    private _garrNum = [_marker] call A3A_fnc_garrisonSize;
    if (_mode == "scale") then { _garrNum = round (_garrNum * (_scale max 0)) };
    if (_garrNum <= 0) exitWith { garrison setVariable [_marker, [], true] };

    private _groupsRandom = [_occGroups, _invGroups] select (_side == Invaders);

    private _garrison = [];
    while {count _garrison < _garrNum} do {
        _garrison append (selectRandom _groupsRandom);
    };
    _garrison resize _garrNum;
    garrison setVariable [_marker, _garrison, true];
};

private _updateMarkers = outposts + airportsX + milbases;			// To sort out the faction names & flags
if (gameMode == 3) then
{
    // Set everything to government control if we have no invaders
    {
        if (sidesX getVariable _x == Occupants) then { continue };
        sidesX setVariable [_x, Occupants, true];
        _updateMarkers pushBackUnique _x;
    } forEach (markersX - ["Synd_HQ"]);
};

// AWX: scenario owners
private _owners = [0, 0, 0];
{
    private _marker = _x;
    private _zone = _y;
    if !(_marker in markersX) then {
        ["initGarrisons: zone %1 is not an A3U zone (check its name prefix), owner ignored", _marker] call AWX_fnc_log;
        continue;
    };
    if (_marker == "Synd_HQ") then { continue };
    private _owner = [["owner", "", _zone] call AWX_fnc_cfg] call AWX_fnc_sideFromName;
    if (_owner == sideUnknown) then { continue };
    if (gameMode == 3 && {_owner == Invaders}) then { _owner = Occupants };
    if (sidesX getVariable [_marker, sideUnknown] != _owner) then {
        sidesX setVariable [_marker, _owner, true];
        _updateMarkers pushBackUnique _marker;
    };
    private _index = [Occupants, Invaders, teamPlayer] find _owner;
    if (_index >= 0) then { _owners set [_index, (_owners select _index) + 1] };
} forEach _zoneCfg;
["initGarrisons: owners occupants %1, invaders %2, rebels %3", _owners select 0, _owners select 1, _owners select 2] call AWX_fnc_log;

[_updateMarkers] call A3U_fnc_mrkUpdateBulk;


private _occGroups = ((A3A_faction_occ get "groupsTierSquads") apply {_x select 1}) + ((A3A_faction_occ get "groupsTierMedium") apply {_x select 1});
private _invGroups = ((A3A_faction_inv get "groupsTierSquads") apply {_x select 1}) + ((A3A_faction_inv get "groupsTierMedium") apply {_x select 1});
{ [_x, _occGroups, _invGroups] call _fnc_initGarrison } forEach airportsX + milbases + (outposts select {sidesX getVariable [_x, sideUnknown] in [Invaders, teamPlayer]});

private _milGroups = (A3A_faction_occ get "groupsMilitiaSquads") + (A3A_faction_occ get "groupsMilitiaMedium");
{ [_x, _milGroups, _invGroups] call _fnc_initGarrison } forEach resourcesX + factories + seaports + (outposts select {sidesX getVariable [_x, sideUnknown] == Occupants});

// AWX: starting resources (-1 = A3U value from params)
private _hr = [["Start", "hr"], -1] call AWX_fnc_cfg;
if (_hr >= 0) then { server setVariable ["hr", round _hr, true] };
private _money = [["Start", "money"], -1] call AWX_fnc_cfg;
if (_money >= 0) then { server setVariable ["resourcesFIA", round _money, true] };

// AWX: starting aggression (-1 = A3U value)
private _decay = ([["Start", "aggressionDecayMinutes"], 120] call AWX_fnc_cfg) max 1;
private _aggrOcc = [["Start", "aggressionOcc"], -1] call AWX_fnc_cfg;
private _aggrInv = [["Start", "aggressionInv"], -1] call AWX_fnc_cfg;
if (_aggrOcc >= 0) then {
    _aggrOcc = _aggrOcc min 100;
    aggressionStackOccupants = [[_aggrOcc, -(_aggrOcc / _decay)]];
};
if (_aggrInv >= 0 && {gameMode != 3}) then {
    _aggrInv = _aggrInv min 100;
    aggressionStackInvaders = [[_aggrInv, -(_aggrInv / _decay)]];
};
if (_aggrOcc >= 0 || _aggrInv >= 0) then { [true] call A3A_fnc_calculateAggression };

// AWX: war tier (computed / min / fixed handled by the tierCheck override)
[true] call A3A_fnc_tierCheck;

["initGarrisons: hr %1, money %2, aggression %3/%4, tier %5",
    server getVariable ["hr", 0], server getVariable ["resourcesFIA", 0], aggressionOccupants, aggressionInvaders, tierWar] call AWX_fnc_log;
Info("[AWX] InitGarrisons (scenario) completed");
