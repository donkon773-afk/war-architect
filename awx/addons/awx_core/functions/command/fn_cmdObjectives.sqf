/*
    AWX_fnc_cmdObjectives  (server, scheduled; from AWX_fnc_cmdInit)
    Keeps Jev-Luna's objectives in step with the A3U map. Every ThreeTier.objectiveRefresh (120 s)
    all airports, military bases, outposts, seaports, factories and resource zones are scored
    (AWX_fnc_cmdScore) and the best ThreeTier.maxObjectives become objectives (id = zone marker,
    value 3 for airports and military bases, 2 for the rest, owner = the A3U side). Zones that
    drop out are removed, owners of the rest follow sidesX. A short list keeps Luna's request
    small; the rebel-held zones are always near the top, so the rebels also defend.
*/
if (!isServer) exitWith {};
if (!isNil "AWX_cmdObjectivesRunning") exitWith {};
AWX_cmdObjectivesRunning = true;
private _max = (round ([["ThreeTier", "maxObjectives"], 18] call AWX_fnc_cfg)) max 4;
private _refresh = ([["ThreeTier", "objectiveRefresh"], 120] call AWX_fnc_cfg) max 30;
AWX_cmdObjectiveIds = [];
while { isNil "AWX_ended" } do {
    private _rebelPos = (markersX select { sidesX getVariable [_x, sideUnknown] == teamPlayer } apply { getMarkerPos _x }) + [getMarkerPos "Synd_HQ"];
    private _rows = [];
    {
        _x params ["_var", "_kind", "_value"];
        {
            private _m = _x;
            private _owner = sidesX getVariable [_m, sideUnknown];
            if (_owner != sideUnknown && {_owner != civilian} && {_m != "Synd_HQ"}) then {
                private _pos = getMarkerPos _m;
                private _dist = selectMin (_rebelPos apply { _x distance2D _pos });
                _rows pushBack [_m, _value, _owner, [_value, _dist, _owner == teamPlayer] call AWX_fnc_cmdScore, _kind];
            };
        } forEach (missionNamespace getVariable [_var, []]);
    } forEach [["airportsX", "Аэродром", 3], ["milbases", "Военная база", 3], ["outposts", "Аванпост", 2], ["seaports", "Порт", 2], ["factories", "Завод", 2], ["resourcesX", "Ресурсный объект", 2]];

    private _chosen = ([_rows, [], { _x select 3 }, "DESCEND"] call BIS_fnc_sortBy) select [0, _max];
    private _ids = _chosen apply { _x select 0 };
    { if !(_x in _ids) then { [_x] call JLC_fnc_removeObjective } } forEach AWX_cmdObjectiveIds;
    {
        _x params ["_m", "_value", "_owner", "", "_kind"];
        if (_m in AWX_cmdObjectiveIds) then {
            [_m, _owner] call JLC_fnc_setObjectiveOwner;
        } else {
            private _name = markerText ("Dum" + _m);
            if (_name == "") then { _name = _m };
            [_m, format ["%1 %2", _kind, _name], _m, _owner, _value] call JLC_fnc_addObjective;
        };
    } forEach _chosen;
    AWX_cmdObjectiveIds = _ids;
    sleep _refresh;
};
AWX_cmdObjectivesRunning = nil;
