/*
    A38_fnc_arrivalsStep — scheduled contingents arriving at a port or airfield.

    A contingent lands only if its command still owns the arrival sector;
    otherwise it is delayed by 30 minutes. Contingents are a finite list
    defined at campaign start, so reinforcements never appear from nothing.

    Params:
        0: ARRAY  sectors
        1: ARRAY  formations (new formations are appended)
        2: ARRAY  commands (modified in place)
        3: NUMBER campaign time
        4: ARRAY  optional story (advances the coalition phase on an actual MAIN landing)
    Returns: [formations, commands, events]
*/
#include "..\..\a38_macros.hpp"
params ["_sectors", "_forms", "_commands", "_now", ["_story", []]];

private _events = [];
private _ids = _sectors apply { _x select S_ID };
{
    private _cmd = _x;
    private _side = _cmd select C_SIDE;
    private _keep = [];
    {
        _x params ["_t", "_faction", "_type", "_strength", "_sid", ["_tag", ""], ["_staging", ""]];
        if (_now >= _t) then {
            private _j = _ids find _sid;
            if (_j >= 0 && {((_sectors select _j) select S_OWNER) == _side}) then {
                private _n = _cmd select C_NEXTID;
                _cmd set [C_NEXTID, _n + 1];
                private _id = format ["%1-%2", ["W", "E", "G"] select _side, _n];
                private _k = _ids find _staging;
                if (_k < 0 || {!(_staging in ((_sectors select _j) select S_LINKS))} || {((_sectors select _k) select S_OWNER) != _side}) then { _staging = ""; };
                _forms pushBack [_id, _faction, _side, _type, _strength, _strength, 70, 70, 100, 100, 100, +((_sectors select _j) select S_POS), _sid, _staging, ["REINFORCE", "HOLD"] select (_staging == ""), _cmd select C_NAME, 10, -100000, false, true];
                _events pushBack ["ARRIVAL", _sid, _id, _side];
                if (_side == SIDE_W && {_tag == "MAIN"} && {count _story > ST_CHAINS}) then {
                    private _chains = _story select ST_CHAINS;
                    private _c = _chains findIf { (_x select 0) == "COALITION" && {(_x select 1) == 1} };
                    if (_c >= 0) then {
                        _chains set [_c, ["COALITION", 2, _now]];
                        _events pushBack ["SYSTEM", "", "В Перт дошла только часть сил НАТО. В союзе спорят о вводе войск, европейские правительства держат боеспособные части дома из-за угрозы РФ, срок следующей волны не подтверждён. Фаза II: штаб наступает тем, что есть.", 0];
                    };
                };
            } else {
                private _retry = +_x;
                _retry set [0, _now + 1800];
                _keep pushBack _retry;
                _events pushBack ["ARRIVAL_DELAYED", _sid, _faction, _side];
            };
        } else {
            _keep pushBack _x;
        };
    } forEach (_cmd select C_ARRIVALS);
    _cmd set [C_ARRIVALS, _keep];
} forEach _commands;

[_forms, _commands, _events]
