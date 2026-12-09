/*
    AWX_fnc_missionTargets  (server)
    Zones a mission can aim at, with their distance from the player base:
    hostile (not friendly to the side: rebels, invaders or occupants) and own (not the base).
    The rebel HQ and civilian towns are never targets.

    Arguments: 0 <SIDE>
    Return: [<ARRAY> hostile rows, <ARRAY> own rows], a row is [marker, position, kind, distance]
*/
params [["_side", sideUnknown, [sideUnknown]]];
private _base = [["PlayerFaction", "baseMarker"], ""] call AWX_fnc_cfg;
private _basePos = if (_base != "" && {_base in allMapMarkers}) then { getMarkerPos _base } else { getMarkerPos "Synd_HQ" };
private _enemy = [];
private _own = [];
{
    _x params ["_var", "_kind"];
    {
        private _m = _x;
        private _owner = sidesX getVariable [_m, sideUnknown];
        if (_owner != sideUnknown && {_owner != civilian} && {_m != "Synd_HQ"}) then {
            private _pos = getMarkerPos _m;
            private _row = [_m, _pos, _kind, _basePos distance2D _pos];
            if (_owner == _side) then {
                if (_m != _base) then { _own pushBack _row };
            } else {
                if ((_side getFriend _owner) < 0.6) then { _enemy pushBack _row };
            };
        };
    } forEach (missionNamespace getVariable [_var, []]);
} forEach [["airportsX", "Аэродром"], ["milbases", "Военная база"], ["outposts", "Аванпост"], ["seaports", "Порт"], ["factories", "Завод"], ["resourcesX", "Ресурсный объект"]];
[_enemy, _own]
