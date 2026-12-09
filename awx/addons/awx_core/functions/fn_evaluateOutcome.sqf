/*
    AWX_fnc_evaluateOutcome  (server)
    Evaluates one class of Conditions.Outcomes (doc section 5).

    Types:
    - controlZones     side, zoneTypes[], markers[], fraction (0..1, default 1)
                       candidate zones = markers[] + all zones of zoneTypes[]; both empty =
                       every main zone (airport, milbase, outpost, seaport, resource, factory)
    - rebelsEliminated maxHr (default 0): rebels own no zone (HQ excluded) and hr <= maxHr
    - townSupport      side rebels|government, percent: population-weighted support >= percent
    - warTier          atLeast
    - money            atLeast (rebel faction money)
    - timeElapsed      minutes (AWX_fnc_elapsed)

    Arguments: 0: <CONFIG> outcome class, 1: <NUMBER> elapsed minutes
    Return: <BOOL> condition met
*/
params ["_outcome", ["_elapsed", 0]];

private _type = ["type", "", _outcome] call AWX_fnc_cfg;
switch (_type) do {
    case "controlZones": { call {
        private _side = [["side", "rebels", _outcome] call AWX_fnc_cfg] call AWX_fnc_sideFromName;
        private _types = (["zoneTypes", [], _outcome] call AWX_fnc_cfg) apply { toLowerANSI _x };
        private _zones = (["markers", [], _outcome] call AWX_fnc_cfg) select { _x isEqualType "" };
        private _pool = airportsX + milbases + outposts + seaports + resourcesX + factories + controlsX + citiesX;
        if (_types isNotEqualTo []) then {
            { if (toLowerANSI ([_x] call AWX_fnc_zoneType) in _types) then { _zones pushBackUnique _x } } forEach _pool;
        };
        if (_zones isEqualTo [] && {_types isEqualTo []}) then {
            _zones = airportsX + milbases + outposts + seaports + resourcesX + factories;
        };
        _zones = _zones arrayIntersect (_pool + ["Synd_HQ"]);
        if (_zones isEqualTo []) exitWith { false };
        private _fraction = ((["fraction", 1, _outcome] call AWX_fnc_cfg) max 0) min 1;
        private _owned = { sidesX getVariable [_x, sideUnknown] == _side } count _zones;
        (_owned / count _zones) >= _fraction - 1e-6
    } };
    case "rebelsEliminated": {
        private _maxHr = ["maxHr", 0, _outcome] call AWX_fnc_cfg;
        private _rebelZones = { sidesX getVariable [_x, sideUnknown] == teamPlayer } count (markersX - ["Synd_HQ"]);
        _rebelZones == 0 && {(server getVariable ["hr", 0]) <= _maxHr}
    };
    case "townSupport": {
        private _sideName = toLowerANSI (["side", "rebels", _outcome] call AWX_fnc_cfg);
        private _percent = ["percent", 50, _outcome] call AWX_fnc_cfg;
        private _popTotal = 0;
        private _popSide = 0;
        {
            private _cityData = A3A_townData get _x;
            if (isNil "_cityData") then { continue };
            _cityData params ["_numCiv", "_numVeh", "_supportGov", "_supportReb"];
            _popTotal = _popTotal + _numCiv;
            _popSide = _popSide + _numCiv * (([_supportReb, _supportGov] select (_sideName == "government")) / 100);
        } forEach citiesX;
        _popTotal > 0 && {(100 * _popSide / _popTotal) >= _percent}
    };
    case "warTier": { tierWar >= (["atLeast", 10, _outcome] call AWX_fnc_cfg) };
    case "money": { (server getVariable ["resourcesFIA", 0]) >= (["atLeast", 1e12, _outcome] call AWX_fnc_cfg) };
    case "timeElapsed": { _elapsed >= (["minutes", 1e12, _outcome] call AWX_fnc_cfg) };
    default {
        if (isNil "AWX_badOutcomeLogged") then { AWX_badOutcomeLogged = [] };
        if !(configName _outcome in AWX_badOutcomeLogged) then {
            AWX_badOutcomeLogged pushBack configName _outcome;
            ["outcome %1: unknown type '%2', ignored", configName _outcome, _type] call AWX_fnc_log;
        };
        false
    };
};
