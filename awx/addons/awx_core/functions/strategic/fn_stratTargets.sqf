/*
    AWX_fnc_stratTargets  (server)
    High-value targets of a side for strategic strikes, best first.
    Hostile sides are every one of teamPlayer / Occupants / Invaders with getFriend < 0.6,
    so in the player-as-faction variant the opposing enemy side is a target too, and in
    A3U gameMode 2 (occupants and invaders friendly) only the rebels are.

    - "hq":       rebel HQ (Synd_HQ) once the side knows it: A3A_curHQInfoOcc/Inv >= 1,
                  the same rule as fn_findAttackTargets.sqf:29-30
    - "airport", "milbase", "factory" (and "outpost", "seaport", "resource" when listed):
                  zones held by a hostile side
    - "artillery": hostile artillery vehicles the side knows (side knowsAbout >= 1.5)
    Allowed kinds: Strategic.<Side>.targets[]. A zone struck within the last 30 min,
    and any point with units friendly to the side within 400 m, is skipped.

    Arguments: 0 <SIDE>
    Return: [[score, pos, label, kind], ...] sorted by score, descending
*/
params [["_side", sideUnknown, [sideUnknown]]];
private _hostile = [teamPlayer, Occupants, Invaders] select { _x != _side && {(_side getFriend _x) < 0.6} };
if (_hostile isEqualTo []) exitWith { [] };
private _allowed = ([_side, "targets", ["hq", "airport", "milbase", "factory", "artillery"]] call AWX_fnc_stratCfg) apply { toLowerANSI _x };
private _values = createHashMapFromArray [["hq", 100], ["airport", 60], ["milbase", 45], ["factory", 30], ["seaport", 20], ["outpost", 15], ["resource", 10], ["artillery", 50]];
if (isNil "AWX_stratStruck") then { AWX_stratStruck = createHashMap };
private _friendlyNear = {
    params ["_pos"];
    ((_pos nearEntities [["CAManBase", "LandVehicle", "StaticWeapon"], 400]) findIf { alive _x && {private _s = side group effectiveCommander _x; _s == _side || {(_side getFriend _s) >= 0.6 && {_s != civilian}}} }) >= 0
};
private _out = [];
if ("hq" in _allowed && {teamPlayer in _hostile} && {"Synd_HQ" in allMapMarkers}) then {
    private _info = [missionNamespace getVariable ["A3A_curHQInfoOcc", 0], missionNamespace getVariable ["A3A_curHQInfoInv", 0]] select (_side == Invaders);
    if (_info >= 1) then { _out pushBack [_values get "hq", markerPos "Synd_HQ", "Synd_HQ", "hq"] };
};
{
    private _type = [_x] call AWX_fnc_zoneType;
    if (_type in _allowed && {_type != "hq"} && {(sidesX getVariable [_x, sideUnknown]) in _hostile}) then {
        private _at = AWX_stratStruck getOrDefault [_x, -1e9];
        if (serverTime - _at > 1800) then { _out pushBack [(_values getOrDefault [_type, 10]) + random 5, markerPos _x, _x, _type] };
    };
} forEach markersX;
if ("artillery" in _allowed) then {
    {
        if (alive _x && {getNumber (configOf _x >> "artilleryScanner") == 1} && {(side group effectiveCommander _x) in _hostile} && {(_side knowsAbout _x) >= 1.5}) then {
            _out pushBack [_values get "artillery", getPosATL _x, format ["artillery %1", typeOf _x], "artillery"];
        };
    } forEach vehicles;
};
_out = _out select { !([_x select 1] call _friendlyNear) };
// Sort scalar keys only: positions and strings are never compared
private _rank = [];
{ _rank pushBack [_x select 0, _forEachIndex] } forEach _out;
_rank sort false;
_rank apply { _out select (_x select 1) }
