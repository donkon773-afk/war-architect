/* AWX-HEADER
    War Architect - Antistasi Architect (AWX): override of A3A_fnc_initGarrisons
    CfgFunctions >> A3A >> init >> initGarrisons

    Verbatim copy of Antistasi Ultimate v12.0.3 core\functions\init\fn_initGarrisons.sqf
    Copyright (c) 2023 Antistasi Ultimate Team
    Copyright (c) 2023 Socrates (Antistasi Plus)
    Copyright (c) 2019 Barbolani & The Official Antistasi Community
    MIT License - see LICENSE-A3U.txt in this addon for the full permission notice.

    Changes against the original, nothing else:
    - the relative #include of script_component.hpp is absolute (\x\A3A\addons\core\...)
    - the lines between "// AWX-BEGIN" and "// AWX-END" run only when the mission defines
      class CfgWarArchitectAWX; otherwise the original A3U path executes unchanged.
    AWX branch: scenario start state by AWX_fnc_initGarrisonsAWX.
AWX-HEADER */

#include "\x\A3A\addons\core\script_component.hpp"
FIX_LINE_NUMBERS()
// AWX-BEGIN
// Scenario mode: zone owners, garrisons, HR, money, aggression and tier from CfgWarArchitectAWX.
if (isClass (missionConfigFile >> "CfgWarArchitectAWX")) exitWith { call AWX_fnc_initGarrisonsAWX };
// AWX-END
Info("InitGarrisons started");

// This function is now only called for a new game

_fnc_initGarrison =
{
    params ["_marker", "_occGroups", "_invGroups"];
    private _garrNum = [_marker] call A3A_fnc_garrisonSize;
    private _side = sidesX getVariable _marker;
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
[_updateMarkers] call A3U_fnc_mrkUpdateBulk;


private _occGroups = ((A3A_faction_occ get "groupsTierSquads") apply {_x select 1}) + ((A3A_faction_occ get "groupsTierMedium") apply {_x select 1});
private _invGroups = ((A3A_faction_inv get "groupsTierSquads") apply {_x select 1}) + ((A3A_faction_inv get "groupsTierMedium") apply {_x select 1});
{ [_x, _occGroups, _invGroups] call _fnc_initGarrison } forEach airportsX + milbases + (outposts select {sidesX getVariable [_x, sideUnknown] == Invaders});

private _milGroups = (A3A_faction_occ get "groupsMilitiaSquads") + (A3A_faction_occ get "groupsMilitiaMedium");
{ [_x, _milGroups, _invGroups] call _fnc_initGarrison } forEach resourcesX + factories + seaports + (outposts select {sidesX getVariable [_x, sideUnknown] == Occupants});

Info("InitGarrisons completed");
