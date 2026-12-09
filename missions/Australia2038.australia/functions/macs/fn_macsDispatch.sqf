/*
    A38_fnc_macsDispatch — sends a side's nearest ready formations to a sector (server).

    Used by the campaign agent's ASSAULT event.
    Near the players the formation is moved to the edge of their activation
    range on its own side of the sector, so it arrives in minutes instead of crawling for an hour.

    The pace of Act I holds here too: OSPD and ORA are not sent to a sector in A38_ACT_FORBIDDEN.
    NATO may not attack in phase I, except to take back Perth. The instructors held in reserve stay put.

    Params: 0 NUMBER side index, 1 STRING sector id, 2 NUMBER how many, 3 STRING order (ATTACK | REINFORCE)
    Returns: [[formation id, faction, type], ...] of the formations sent
*/
#include "..\..\a38_macros.hpp"
params ["_idx", "_sid", ["_count", 1], ["_order", "ATTACK"]];
private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
if (_idx < 0 || {_j < 0}) exitWith { [] };
private _sec = A38_SECTORS select _j;
if (_idx != SIDE_W && {_sid in (missionNamespace getVariable ["A38_ACT_FORBIDDEN", []])}) exitWith { [] };
private _retake = _sid == "W_PERTH" && {(_sec select S_OWNER) != SIDE_W};
if (_idx == SIDE_W && {!_retake} && {_order == "ATTACK" || {(_sec select S_OWNER) != SIDE_W}} &&
    {((A38_STORY select ST_CHAINS) findIf { (_x select 0) == "COALITION" && {(_x select 1) == 1} }) >= 0}) exitWith { [] };
private _pos = _sec select S_POS;
private _cands = [];
{
    if ((_x select F_ALIVE) && {(_x select F_SIDE) == _idx} && {(_x select F_TYPE) in MOBILE_TYPES} && {!((_x select F_CMD) in ["PLAYER", "LEAVING", "UA_HOLD"])}
        && {(_x select F_DEST) == ""} && {(_x select F_SECTOR) != _sid} && {(_x select F_STR) >= 0.5 * (_x select F_MAX)}) then {
        _cands pushBack [(_x select F_POS) distance2D _pos, _forEachIndex];
    };
} forEach A38_FORMATIONS;
_cands sort true;
private _players = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };
private _hot = (_players findIf { (_x distance2D _pos) < 4000 }) >= 0;
private _sent = [];
{
    private _fi = _x select 1;
    private _f = A38_FORMATIONS select _fi;
    _f set [F_ORDER, _order];
    _f set [F_DEST, _sid];
    if (_hot && {!(_f select F_PHYS)}) then {
        private _radius = [A38_PROFILE select 3, A38_PROFILE select 2] select ((_f select F_TYPE) == "INF");
        private _from = _f select F_POS;
        private _dir = _pos getDir _from;
        private _d = (_sec select S_RADIUS) + _radius;
        private _spot = _pos getPos [_d, _dir];
        while {_d < (_from distance2D _pos) && {(_players findIf { (_x distance2D _spot) < 0.9 * _radius }) >= 0}} do {
            _d = _d + 500;
            _spot = _pos getPos [_d, _dir];
        };
        if (_d < (_from distance2D _pos)) then { _f set [F_POS, [_spot select 0, _spot select 1, 0]]; };
    };
    if (_f select F_PHYS) then { [_fi] call A38_fnc_physOrders; };
    _sent pushBack [_f select F_ID, _f select F_FACTION, _f select F_TYPE];
} forEach (_cands select [0, _count]);
_sent
