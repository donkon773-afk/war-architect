/*
    A38_fnc_politicsTick — political model, events, story chains and outcomes (server loop).

    Params: 0 ARRAY world events collected since the previous tick, 1 NUMBER simulated seconds
    Returns: events for A38_fnc_handleEvents
*/
#include "..\..\a38_macros.hpp"
params ["_worldEvents", "_dt"];

private _out = [];
private _rels0 = +(A38_POLITICS select P_RELATIONS);
private _step = [A38_POLITICS, A38_SECTORS, A38_FORMATIONS, A38_COMMANDS, A38_STORY, _worldEvents, _dt, A38_NOW] call A38_fnc_politicsStep;
_out append (_step apply { [A38_NOW] + _x });

private _eval = [A38_EVENT_DEFS, A38_POLITICS, A38_COMMANDS, A38_SECTORS, A38_STORY, A38_NOW, _dt] call A38_fnc_eventsEvaluate;
_eval params ["_fired", "_effects"];
{ _out pushBack [A38_NOW, "POLITICAL", "", [_x select 1, _x select 2], -1]; } forEach _fired;
private _fx = [_effects, A38_SECTORS, A38_FORMATIONS, A38_COMMANDS, A38_POLITICS, A38_STORY, A38_NOW] call A38_fnc_effectsApply;
_out append (_fx apply { [A38_NOW] + _x });
{ if ((_x select F_PHYS) && {(_x select F_CMD) == "LEAVING"}) then { [_forEachIndex] call A38_fnc_physOrders; }; } forEach A38_FORMATIONS;

if !((A38_POLITICS select P_RELATIONS) isEqualTo _rels0) then { [] call A38_fnc_syncSides; };

if (((A38_STORY select ST_OUTCOME) select 0) == "") then {
    private _outcome = [A38_SECTORS, A38_POLITICS, A38_STORY, A38_NOW] call A38_fnc_outcomeCheck;
    if (_outcome != "") then {
        A38_STORY set [ST_OUTCOME, [_outcome, A38_NOW]];
        _out pushBack [A38_NOW, "OUTCOME", "", _outcome, -1];
        publicVariable "A38_STORY";
    };
};
_out
