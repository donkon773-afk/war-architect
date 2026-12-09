/*
    AWX_fnc_buildHostileDist
    Distance from a point to the edge of the nearest military zone held by a side hostile
    to _side (airports, outposts, military bases, seaports, factories, resources and the
    rebel watchposts, roadblocks and outposts). The rebel HQ is never revealed.

    Arguments: 0 <SIDE>, 1 <ARRAY> position
    Return: <NUMBER> metres, -1 when there is no hostile zone
*/
params [["_side", sideUnknown, [sideUnknown]], ["_pos", [0, 0, 0], [[]]]];
private _list = [];
{ _list append (missionNamespace getVariable [_x, []]) } forEach ["airportsX", "outposts", "milbases", "seaports", "factories", "resourcesX", "outpostsFIA", "watchpostsFIA", "roadblocksFIA"];
private _best = -1;
{
    private _owner = sidesX getVariable [_x, sideUnknown];
    if (_x != "Synd_HQ" && {_owner != sideUnknown} && {_owner != civilian} && {_owner != _side} && {(_side getFriend _owner) < 0.6}) then {
        private _d = ((_pos distance2D getMarkerPos _x) - ((selectMax getMarkerSize _x) min 300)) max 0;
        if (_best < 0 || {_d < _best}) then { _best = _d };
    };
} forEach (_list arrayIntersect _list);
_best
