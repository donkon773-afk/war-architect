/*
    A38_fnc_factionsResolve — finds real, loaded unit and vehicle classes for every faction template.

    Classes are read from the running game's CfgVehicles (scope 2, matching faction),
    so nothing depends on a hard-coded class that a missing mod would break.
    Result A38_POOLS: [[id, side, factionUsed, infantry, cars, ifv, tanks, helicopters, planes, trucks, usedFallback], ...]
*/
if (!isServer) exitWith {};

private _templates = call compile preprocessFileLineNumbers "data\factions.sqf";
A38_tmpWanted = [];
{ A38_tmpWanted append ((_x select 3) + (_x select 4) + (_x param [5, []])); } forEach _templates;

private _cfgs = "getNumber (_x >> 'scope') == 2 && {getText (_x >> 'faction') in A38_tmpWanted}" configClasses (configFile >> "CfgVehicles");
private _byFaction = createHashMap;
{
    private _fac = getText (_x >> "faction");
    if !(_fac in _byFaction) then { _byFaction set [_fac, []]; };
    (_byFaction get _fac) pushBack (configName _x);
} forEach _cfgs;
A38_tmpWanted = nil;

private _skip = ["pilot", "crew", "diver", "unarmed", "survivor", "story", "_vr", "uav", "ghillie", "officer", "instructor"];
private _classify = {
    params ["_classes", ["_tag", ""]];
    private _inf = []; private _car = []; private _ifv = []; private _mbt = []; private _heli = []; private _plane = []; private _truck = [];
    {
        private _cls = _x;
        private _cfg = configFile >> "CfgVehicles" >> _cls;
        private _lower = toLower _cls;
        if (getNumber (_cfg >> "isUav") != 1) then {
            switch (true) do {
                case (_cls isKindOf "CAManBase"): {
                    private _armed = ({ !(_x in ["Throw", "Put"]) } count getArray (_cfg >> "weapons")) > 0;
                    if (_armed && {(_skip findIf { (_lower find _x) >= 0 }) < 0} && {_tag == "" || {(_lower find _tag) >= 0}}) then { _inf pushBack _cls; };
                };
                case (_cls isKindOf "Tank"): { if (getNumber (_cfg >> "transportSoldier") > 0) then { _ifv pushBack _cls; } else { _mbt pushBack _cls; }; };
                case (_cls isKindOf "Car"): {
                    if (getNumber (_cfg >> "transportSoldier") >= 6 && {count ([_cls, false] call BIS_fnc_allTurrets) == 0}) then { _truck pushBack _cls; } else { _car pushBack _cls; };
                };
                case (_cls isKindOf "Helicopter"): { _heli pushBack _cls; };
                case (_cls isKindOf "Plane"): { _plane pushBack _cls; };
            };
        };
    } forEach _classes;
    [_inf, _car, _ifv, _mbt, _heli, _plane, _truck]
};

A38_POOLS = [];
{
    _x params ["_id", "_name", "_side", "_preferred", "_fallback", ["_extra", []], ["_tag", ""]];
    private _used = "";
    private _pools = [[], [], [], [], [], [], []];
    private _fellBack = false;
    {
        if (_used == "" && {isClass (configFile >> "CfgFactionClasses" >> _x)}) then {
            private _p = [_byFaction getOrDefault [_x, []], _tag] call _classify;
            if (count (_p select 0) > 0) then { _used = _x; _pools = _p; };
        };
    } forEach _preferred;
    if (_used != "") then {
        {
            private _more = [_byFaction getOrDefault [_x, []], _tag] call _classify;
            for "_k" from 1 to 6 do { (_pools select _k) append (_more select _k); };
        } forEach _extra;
    };
    if (_used == "") then {
        _fellBack = true;
        {
            if (_used == "" && {isClass (configFile >> "CfgFactionClasses" >> _x)}) then {
                private _p = [_byFaction getOrDefault [_x, []]] call _classify;
                if (count (_p select 0) > 0) then { _used = _x; _pools = _p; };
            };
        } forEach _fallback;
    };
    A38_POOLS pushBack ([_id, _side, _used] + _pools + [_fellBack]);
    ["FACTION", ["%1 -> %2%3: infantry %4, cars %5, ifv %6, tanks %7, heli %8, planes %9, trucks %10", _id, [_used, "NONE"] select (_used == ""), ["", " (FALLBACK)"] select _fellBack,
        count (_pools select 0), count (_pools select 1), count (_pools select 2), count (_pools select 3), count (_pools select 4), count (_pools select 5), count (_pools select 6)]] call A38_fnc_log;
} forEach _templates;

// Vehicles come from the mods: a faction short of a kind borrows it from the mods of its side.
// Vanilla stays only for a side with nothing else of that kind, a run without the faction mods.
private _isVanilla = {
    params ["_cls"];
    private _from = configSourceAddonList (configFile >> "CfgVehicles" >> _cls);
    count _from > 0 && {((toLower (_from select 0)) find "a3_") == 0}
};
private _dropped = 0;
for "_coalition" from 0 to 2 do {
    private _rows = A38_POOLS select { (_x select 1) == _coalition };
    for "_k" from 4 to 9 do {
        private _mods = _rows apply { (_x select _k) select { !([_x] call _isVanilla) } };
        private _side = [];
        { _side append _x; } forEach _mods;
        if (count _side > 0) then {
            {
                private _own = _mods select _forEachIndex;
                _dropped = _dropped + (count (_x select _k)) - (count _own);
                _x set [_k, [_own, +_side] select (count _own == 0)];
            } forEach _rows;
        };
    };
};
["FACTION", ["vanilla vehicles left out of the pools: %1", _dropped]] call A38_fnc_log;

// Player loadout class for the chosen origin: a squad leader if the faction has one
private _origin = A38_POOLS select (A38_POOLS findIf { (_x select 0) == A38_ORIGIN });
private _inf = _origin select 3;
private _leader = _inf findIf { private _l = toLower _x; (_l find "_sl") >= 0 || {(_l find "squadleader") >= 0} || {(_l find "teamleader") >= 0} };
A38_PLAYER_CLASS = if (count _inf == 0) then { "" } else { _inf select (_leader max 0) };
publicVariable "A38_PLAYER_CLASS";
