/*
    AWX_fnc_rebelAITarget  (server)
    Best enemy zone for the AWX rebel AI to attack (doc section 7).

    Candidates: airports, milbases, outposts, seaports, resources, factories not owned
    by the rebels. Airports / milbases are skipped below war tier 3 because A3U's
    markerChange refuses rebel captures there (fn_markerChange.sqf:9-10).
    score = value / ((1 + d / 1000) * (1 + g / tolerance))
      value     Zones.<z>.value x type weight (A3U tier points: airport 8, milbase 6,
                seaport 4, others 2)
      d         distance to the nearest rebel zone (or HQ)
      g         garrison size (garrison getVariable marker)
      tolerance squadSize x (0.5 + 1.5 x RebelAI.aggression)
    Zones with g > 3 x tolerance are avoided while any other candidate exists.

    Arguments: 0: <ARRAY> markers to exclude
    Return: <STRING> marker or ""
*/
params [["_exclude", [], [[]]]];

private _squadSize = ([["RebelAI", "squadSize"], 8] call AWX_fnc_cfg) max 1;
private _aggression = (([["RebelAI", "aggression"], 0.5] call AWX_fnc_cfg) max 0) min 1;
private _tolerance = _squadSize * (0.5 + 1.5 * _aggression);

if (isNil "AWX_zoneValues") then {
    AWX_zoneValues = createHashMap;
    {
        private _marker = ["marker", "", _x] call AWX_fnc_cfg;
        if (_marker != "") then { AWX_zoneValues set [_marker, ["value", 1, _x] call AWX_fnc_cfg] };
    } forEach ("true" configClasses (missionConfigFile >> "CfgWarArchitectAWX" >> "Zones"));
};

private _rebelZones = markersX select { sidesX getVariable [_x, sideUnknown] == teamPlayer };
if (_rebelZones isEqualTo []) then { _rebelZones = ["Synd_HQ"] };
private _rebelPositions = _rebelZones apply { getMarkerPos _x };

private _candidates = (airportsX + milbases + outposts + seaports + resourcesX + factories) select {
    sidesX getVariable [_x, sideUnknown] != teamPlayer
    && {!(_x in _exclude)}
    && {tierWar >= 3 || {!(_x in airportsX) && {!(_x in milbases)}}}
};

private _best = "";
private _bestScore = -1;
private _bestHeavy = "";
private _bestHeavyScore = -1;
{
    private _marker = _x;
    private _pos = getMarkerPos _marker;
    private _distance = selectMin (_rebelPositions apply { _x distance2D _pos });
    private _garrisonSize = count (garrison getVariable [_marker, []]);
    private _typeWeight = call {
        if (_marker in airportsX) exitWith {8};
        if (_marker in milbases) exitWith {6};
        if (_marker in seaports) exitWith {4};
        2
    };
    private _value = (AWX_zoneValues getOrDefault [_marker, 1]) * _typeWeight;
    private _score = _value / ((1 + _distance / 1000) * (1 + _garrisonSize / _tolerance));
    if (_garrisonSize > 3 * _tolerance) then {
        if (_score > _bestHeavyScore) then { _bestHeavy = _marker; _bestHeavyScore = _score };
    } else {
        if (_score > _bestScore) then { _best = _marker; _bestScore = _score };
    };
} forEach _candidates;

if (_best == "") then { _best = _bestHeavy };
_best
