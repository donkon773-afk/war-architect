/*
    A38_fnc_activityPlan — how the hostile side presses the sectors a West player stands in.

    Why: a "Defend" operation appears when hostile power sits in a linked sector, but the
    virtual formations walk at infantry speed across tens of kilometres and only become real
    units near a player. A player who drove to the sector found nobody coming. This decides,
    for every sector where a West player is present and the war is hot, which hostile
    formation marches on it and how fast it closes in, so that it reaches the activation
    radius of the player in minutes and the existing physical layer takes over (physSpawn,
    physOrders, physSync: the fight, the losses and the strategic record stay consistent).

    Pure function: it reads its arguments and returns actions, the caller applies them.

    A sector is pressed when it is West-owned, a West player stands within its radius + 2500 m
    and it has an active defend operation, a threat of 35+ (20+ on the high level) or a hot state.
    On the raised level one hostile formation presses a sector at a time, on the high level two.
    A formation is sent from at most 14 km (20 km), the nearest first, never one that is under
    player command, withdrawing, nearly destroyed, already marching somewhere or physical.
    A sector in the forbidden list of Act I is never pressed, whoever stands in it.

    Params:
        0: ARRAY  sectors
        1: ARRAY  formations
        2: ARRAY  operations
        3: ARRAY  relation matrix
        4: NUMBER campaign time
        5: ARRAY  positions of West players on the ground
        6: NUMBER level 0 off, 1 raised, 2 high
        7: ARRAY  [infantry activation radius, vehicle activation radius]
        8: ARRAY  last dispatch per sector [[sectorId, time]]
        9: ARRAY  optional sector ids the enemy may not be sent to, default A38_ACT_FORBIDDEN
    Returns: [dispatches [[formationIndex, sectorId]], moves [[formationIndex, position]], pressed [sectorId]]
*/
#include "..\..\a38_macros.hpp"
params ["_sectors", "_forms", "_ops", "_rels", "_now", "_players", "_level", "_radii", "_last", ["_forbidden", missionNamespace getVariable ["A38_ACT_FORBIDDEN", []]]];

private _dispatches = [];
private _moves = [];
private _pressed = [];
if (_level < 1 || {count _players == 0}) exitWith { [_dispatches, _moves, _pressed] };

private _lvl = _level min 2;
private _attackers = _lvl;
private _cooldown = [0, 240, 150] select _lvl;
private _reach = [0, 14000, 20000] select _lvl;
private _stepM = [0, 700, 1100] select _lvl;
private _threatBar = [0, 35, 20] select _lvl;
private _hostile = { params ["_side"]; _side != SIDE_W && {REL(_rels, SIDE_W, _side) < 0} };
private _defending = (_ops select { (_x select OP_STATE) == "ACTIVE" && {(_x select OP_KIND) == "DEFEND"} }) apply { _x select OP_SECTOR };

{
    private _sec = _x;
    private _sid = _sec select S_ID;
    private _pos = _sec select S_POS;
    private _near = _players select { (_x distance2D _pos) < ((_sec select S_RADIUS) + 2500) };
    private _hot = _sid in _defending
        || {(_sec select S_THREAT) >= _threatBar}
        || {(_sec select S_STATE) in ["THREATENED", "SKIRMISH", "FIGHTING", "CONTESTED"]};

    if ((_sec select S_OWNER) == SIDE_W && {count _near > 0} && {_hot} && {!(_sid in _forbidden)}) then {
        _pressed pushBack _sid;

        // hostile formations already at the sector or marching on it count as pressing it
        private _pressing = 0;
        private _marching = [];
        {
            private _f = _x;
            if ((_f select F_ALIVE) && {[_f select F_SIDE] call _hostile} && {(_f select F_TYPE) in MOBILE_TYPES}) then {
                if ((_f select F_DEST) == _sid && {(_f select F_ORDER) == "ATTACK"}) then {
                    _pressing = _pressing + 1;
                    if (!(_f select F_PHYS)) then { _marching pushBack _forEachIndex; };
                } else {
                    if ((_f select F_SECTOR) == _sid && {(_f select F_DEST) == ""}) then { _pressing = _pressing + 1; };
                };
            };
        } forEach _forms;

        private _k = _last findIf { (_x select 0) == _sid };
        private _since = if (_k < 0) then { 1e9 } else { _now - ((_last select _k) select 1) };
        if (_pressing < _attackers && {_since >= _cooldown}) then {
            private _best = -1;
            private _bestDist = 1e9;
            {
                private _f = _x;
                if ((_f select F_ALIVE) && {[_f select F_SIDE] call _hostile} && {(_f select F_TYPE) in MOBILE_TYPES} && {!(_f select F_PHYS)}
                    && {!((_f select F_CMD) in ["PLAYER", "LEAVING"])} && {(_f select F_ORDER) != "WITHDRAW"}
                    && {(_f select F_STR) >= (4 max (0.25 * (_f select F_MAX)))}
                    && {(_f select F_SECTOR) != _sid} && {(_f select F_DEST) == "" || {(_f select F_ORDER) != "ATTACK"}}) then {
                    private _d = (_f select F_POS) distance2D _pos;
                    if (_d < _reach && {_d < _bestDist}) then { _best = _forEachIndex; _bestDist = _d; };
                };
            } forEach _forms;
            if (_best >= 0) then {
                _dispatches pushBack [_best, _sid];
                _marching pushBack _best;
            };
        };

        // close in: a marching virtual formation advances toward the nearest player until it is
        // just inside the activation radius, where the physical layer spawns it
        {
            private _f = _forms select _x;
            private _from = _f select F_POS;
            private _radius = [_radii select 0, _radii select 1] select ((_f select F_TYPE) in ["MOT", "MECH", "ARM"]);
            private _stand = _radius * 0.9;
            private _nearest = _near select 0;
            { if ((_x distance2D _from) < (_nearest distance2D _from)) then { _nearest = _x; }; } forEach _near;
            private _d = _from distance2D _nearest;
            if (_d > _stand) then {
                private _go = _stepM min (_d - _stand);
                private _dx = ((_nearest select 0) - (_from select 0)) / _d;
                private _dy = ((_nearest select 1) - (_from select 1)) / _d;
                _moves pushBack [_x, [(_from select 0) + _dx * _go, (_from select 1) + _dy * _go, 0]];
            };
        } forEach _marching;
    };
} forEach _sectors;

[_dispatches, _moves, _pressed]
