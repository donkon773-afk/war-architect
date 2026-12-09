/*
    A38_fnc_campaignBuild — builds a new campaign state from data files.

    Params:
        0: ARRAY sector definitions (data\sectors.sqf)
             [id, name, region, [x,y,0], radius, value, hub, objects, links, seaLinks]
        1: ARRAY start state (data\campaignStart.sqf)
             [date, owners, formations, commands, politics, optional story chains]
               owners:     [sectorId, owner, control, state, fort, civGov, infra, supply]
               formations: [faction, side, type, strength, maxStrength, readiness, morale, sectorId, commandName, optional attack destination]
               commands:   [side, name, reserve, hqSectorId, arrivals [[delaySeconds, faction, type, strength, sectorId, optional tag, optional staging sector]]]
        2: STRING campaign id
    Returns: payload [meta, sectors, formations, commands, politics, players, operations, story]
*/
#include "..\..\a38_macros.hpp"
params ["_defs", "_start", ["_campaignId", "A38"]];
_start params ["_date", "_owners", "_oob", "_commandDefs", "_politics", ["_chains", []]];

private _sectors = _defs apply {
    _x params ["_id", "_name", "_region", "_pos", "_radius", "_value", "_hub", "_objects", "_links", "_seaLinks"];
    [_id, _name, _region, +_pos, _radius, -1, 0, "STABLE", _value, 50, 50, 100, +_links, +_objects, [0, 0, 0], 0, 0, _hub, +_seaLinks]
};
private _ids = _sectors apply { _x select S_ID };

{
    _x params ["_sid", "_owner", "_control", "_state", "_fort", "_civGov", "_infra", "_supply"];
    private _j = _ids find _sid;
    if (_j >= 0) then {
        private _s = _sectors select _j;
        _s set [S_OWNER, _owner];
        _s set [S_CONTROL, _control];
        _s set [S_STATE, _state];
        _s set [S_FORT, _fort];
        _s set [S_CIVGOV, _civGov];
        _s set [S_INFRA, _infra];
        _s set [S_SUPPLY, _supply];
        // Strategic ownership at the time of the briefing is known; enemy unit strengths are not.
        if (count _chains > 0) then { (_s select S_INTEL) set [SIDE_W, 30]; };
        if (_owner >= 0) then { (_s select S_INTEL) set [_owner, 100]; };
    };
} forEach _owners;

private _next = [1, 1, 1];
private _forms = [];
{
    _x params ["_faction", "_side", "_type", "_strength", "_max", "_ready", "_morale", "_sid", "_cmdName", ["_dest", ""]];
    private _j = _ids find _sid;
    if (_j >= 0) then {
        private _n = _next select _side;
        _next set [_side, _n + 1];
        private _id = format ["%1-%2", ["W", "E", "G"] select _side, _n];
        if !(_dest in ((_sectors select _j) select S_LINKS)) then { _dest = ""; };
        _forms pushBack [_id, _faction, _side, _type, _strength, _max, _ready, _morale, 100, 100, 100, +((_sectors select _j) select S_POS), _sid, _dest, ["ATTACK", "HOLD"] select (_dest == ""), _cmdName, 20, -100000, false, true];
    };
} forEach _oob;

private _commands = _commandDefs apply {
    _x params ["_side", "_name", "_reserve", "_hq", "_arrivals"];
    private _openingAttacks = [];
    {
        if ((_x select F_SIDE) == _side && {(_x select F_DEST) != ""}) then {
            _openingAttacks pushBackUnique [_x select F_DEST, 0];
        };
    } forEach _forms;
    [_side, _name, _reserve, _arrivals apply { +_x }, 0, _openingAttacks, _hq, 0, _next select _side]
};

private _meta = [A38_SAVE_VERSION, _campaignId, 0, 0, +_date, 1];
private _story = [[], _chains apply { +_x }, [], ["", 0], [], -1];

[_meta, _sectors, _forms, _commands, +_politics, [], [], _story]
