/*
    A38_fnc_publish — the picture of the war as the West coalition knows it.

    Own and allied sectors are exact. Other sectors show the last known owner only
    when West intelligence is 15+; enemy formations appear only in sectors known
    at 60+, as estimates. Nothing else about the enemy is sent to clients.

    A38_PUBLIC: [time, date, intensity, sectors, own formations, enemy estimates, events]
*/
#include "..\..\a38_macros.hpp"
if (!isServer) exitWith {};

private _rels = A38_POLITICS select P_RELATIONS;
private _sectors = A38_SECTORS apply {
    private _intel = (_x select S_INTEL) select SIDE_W;
    private _owner = _x select S_OWNER;
    private _friendly = _owner == SIDE_W || {_owner >= 0 && {REL(_rels, SIDE_W, _owner) > 0}};
    private _known = _friendly || {_intel >= 15};
    [_x select S_ID, _x select S_NAME, _x select S_POS, _x select S_RADIUS,
     [-2, _owner] select _known, ["", _x select S_STATE] select _known, [-1, round (_x select S_CONTROL)] select _friendly, round _intel, _x select S_REGION, _x select S_LINKS]
};

private _own = [];
private _enemy = [];
// A liaison officer (rank 5+) among the players gets enemy estimates from intelligence 40 instead of 60
private _threshold = [60, 40] select ((A38_PLAYERS findIf { (_x select PL_RANK) >= 5 }) >= 0);
{
    if (_x select F_ALIVE) then {
        if ((_x select F_SIDE) == SIDE_W) then {
            _own pushBack [_x select F_ID, _x select F_FACTION, _x select F_TYPE, round (100 * (_x select F_STR) / ((_x select F_MAX) max 1)), _x select F_POS, _x select F_ORDER, _x select F_DEST, _x select F_SECTOR];
        } else {
            private _sid = _x select F_SECTOR;
            private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
            if ((_x select F_DEST) == "" && {_j >= 0} && {(((A38_SECTORS select _j) select S_INTEL) select SIDE_W) >= _threshold}) then {
                _enemy pushBack [_x select F_SIDE, _x select F_TYPE, [round ((_x select F_STR) / 10) * 10, 10] select ((_x select F_STR) < 10), _x select F_POS];
            };
        };
    };
} forEach A38_FORMATIONS;

private _intensity = [A38_POLITICS select P_INTENSITY, A38_INTENSITY_OVERRIDE] select (A38_INTENSITY_OVERRIDE >= 0);
private _p = A38_POLITICS;
private _politics = [_p select P_GOVSUP, _p select P_SEPSUP, _p select P_WSTAB, _p select P_CIVIL, _p select P_ESCAL, _p select P_NEGOT] apply { round _x };
A38_PUBLIC = [A38_NOW, date, _intensity, _sectors, _own, _enemy, +A38_EVENTS, _politics, (A38_STORY select ST_OUTCOME) select 0];
publicVariable "A38_PUBLIC";
