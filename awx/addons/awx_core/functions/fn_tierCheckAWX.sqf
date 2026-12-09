/*
    AWX_fnc_tierCheckAWX  (server)
    Scenario variant of A3A_fnc_tierCheck for Start.tierMode "min" and "fixed"
    ("computed" runs the unmodified A3U body in the override).

    Derived from Antistasi Ultimate v12.0.3 core\functions\OrgPlayers\fn_tierCheck.sqf
    Copyright (c) 2023 Antistasi Ultimate Team
    Copyright (c) 2023 Socrates (Antistasi Plus)
    Copyright (c) 2019 Barbolani & The Official Antistasi Community
    MIT License - see LICENSE-A3U.txt in this addon for the full permission notice.

    - min:   A3U computed tier, but never below Start.tierValue
    - fixed: always Start.tierValue
    Unknown modes behave like "computed".
*/
params [["_silent", false]];

private _mode = toLowerANSI ([["Start", "tierMode"], "computed"] call AWX_fnc_cfg);
private _value = round ((([["Start", "tierValue"], 1] call AWX_fnc_cfg) max 1) min 10);

private _tierWar = if (_mode == "fixed") then { _value } else {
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
    private _computed = 1 + floor (9 * sqrt (_rebelPoints / ((0.7 * _totalPoints) max 1)));
    if (_computed > 10) then {_computed = 10};
    if (_mode == "min") then { _computed max _value } else { _computed }
};

if (_tierWar != tierWar) then
{
    tierWar = _tierWar;
    publicVariable "tierWar";
    if (!_silent) then { [petros,"tier",""] remoteExec ["A3A_fnc_commsMP",[teamPlayer,civilian]] };
    //Updates the vehicles and groups for the sites
    [] call A3A_fnc_updatePreference;
};
