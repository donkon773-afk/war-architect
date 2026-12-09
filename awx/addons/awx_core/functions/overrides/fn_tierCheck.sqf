/* AWX-HEADER
    War Architect - Antistasi Architect (AWX): override of A3A_fnc_tierCheck
    CfgFunctions >> A3A >> OrgPlayers >> tierCheck

    Verbatim copy of Antistasi Ultimate v12.0.3 core\functions\OrgPlayers\fn_tierCheck.sqf
    Copyright (c) 2023 Antistasi Ultimate Team
    Copyright (c) 2023 Socrates (Antistasi Plus)
    Copyright (c) 2019 Barbolani & The Official Antistasi Community
    MIT License - see LICENSE-A3U.txt in this addon for the full permission notice.

    Changes against the original, nothing else:
    - the relative #include of script_component.hpp is absolute (\x\A3A\addons\core\...)
    - the lines between "// AWX-BEGIN" and "// AWX-END" run only when the mission defines
      class CfgWarArchitectAWX; otherwise the original A3U path executes unchanged.
    AWX branch: tier modes min/fixed by AWX_fnc_tierCheckAWX.
AWX-HEADER */
params [["_silent", false]];
// AWX-BEGIN
// Scenario mode: Start.tierMode "min" / "fixed" (computed = A3U body below).
if (isClass (missionConfigFile >> "CfgWarArchitectAWX") && {(toLowerANSI ([["Start", "tierMode"], "computed"] call AWX_fnc_cfg)) in ["min", "fixed"]}) exitWith { [_silent] call AWX_fnc_tierCheckAWX };
// AWX-END

private _totalPoints = (8 * count airportsX) + (6 * count milbases) + (4 * count seaports) + (2 * count outposts)
	+ (count citiesX) + (2 * count resourcesX) + (2 * count factories);

private _rebelSites = markersX select {sidesX getVariable [_x,sideUnknown] == teamPlayer};
private _rebelPoints = 0;
{
	_rebelPoints = _rebelPoints + call {
		if (_x in citiesX) exitWith {1};
		if (_x in outposts or {_x in resourcesX or _x in factories}) exitWith {2};
		if (_x in seaports) exitWith {4};
		if (_x in milbases) exitWith {6};
		if (_x in airportsX) then {8} else {0};
	};
} forEach _rebelSites;

// war tier 10 = 70% of total points, WT8 = 42%, WT6 = 22%, WT4 = 8%, WT2 = 1%
private _tierWar = 1 + floor (9 * sqrt (_rebelPoints / (0.7 * _totalPoints)));
if (_tierWar > 10) then {_tierWar = 10};

if (_tierWar != tierWar) then
{
	tierWar = _tierWar;
	publicVariable "tierWar";
	if (!_silent) then { [petros,"tier",""] remoteExec ["A3A_fnc_commsMP",[teamPlayer,civilian]] };
	//Updates the vehicles and groups for the sites
	[] call A3A_fnc_updatePreference;
};
