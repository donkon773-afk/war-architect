/*
    A38_fnc_serverLoop — the single scheduler of the war simulation.

    Everything that changes the war state runs from this one scheduled thread, so the
    physical and virtual layers never race. Simulated time advances with game time
    multiplied by A38_TIMESCALE.

    every 5 s        physical activation and sync, vehicles on the roads
    every 30 s sim   movement, combat, control, intelligence, infrastructure, arrivals, operations
    every 60 s sim   politics, events, story chains, outcomes
    every 300 s sim  supply and strategic decisions
    real time        map publication 20 s, civilians 15 s, LLM 30 s, diagnostics 60 s, save 600 s,
                     hostile activity near players 20 s, radio and living world use their own budgets
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};

private _last = time;
private _accWorld = 0;
private _accPolitics = 0;
private _accStrategic = A38_STRAT_INTERVAL - 30;
private _accPublish = 0;
private _accCivil = 0;
private _accLlm = 0;
private _accSave = 0;
private _accDiag = 0;
private _accAct = 0;
private _accLogistics = 0;
private _accMacs = 0;
private _politicsEvents = [];

while {A38_RUNNING} do {
    sleep 5;
    private _real = time - _last;
    _last = time;
    if (_real > 0) then {
        private _dt = _real * A38_TIMESCALE;
        A38_NOW = A38_NOW + _dt;
        private _rels = A38_POLITICS select P_RELATIONS;

        [] call A38_fnc_activationTick;
        [] call A38_fnc_sofSceneTick;
        [] call A38_fnc_sofWorldTick;
        [] call A38_fnc_sofRadioTick;
        [] call A38_fnc_supportTick;
        [] call A38_fnc_sofAirTick;
        [] call A38_fnc_flagTick;
        [] call A38_fnc_roadMarch;

        _accWorld = _accWorld + _dt;
        if (_accWorld >= 30) then {
            private _events = [];
            _events append (([A38_SECTORS, A38_FORMATIONS, _accWorld] call A38_fnc_moveStep) select 1);
            _events append (([A38_SECTORS, A38_FORMATIONS, _rels, _accWorld, A38_NOW] call A38_fnc_combatResolve) select 1);
            _events append (([A38_SECTORS, A38_FORMATIONS, _rels, _accWorld, missionNamespace getVariable ["A38_ACT_PINNED", []]] call A38_fnc_controlStep) select 1);
            [A38_SECTORS, A38_FORMATIONS, _rels, _accWorld] call A38_fnc_intelStep;
            [A38_SECTORS, _accWorld] call A38_fnc_infraStep;
            _events append (([A38_SECTORS, A38_FORMATIONS, A38_COMMANDS, A38_NOW, A38_STORY] call A38_fnc_arrivalsStep) select 2);
            _events = _events apply { [A38_NOW] + _x };
            _events append ([_accWorld] call A38_fnc_operationsTick);
            _events append A38_PENDING_EVENTS;
            A38_PENDING_EVENTS = [];
            _politicsEvents append _events;
            [_events] call A38_fnc_handleEvents;
            if (A38_QA) then {
                [missionNamespace getVariable ["A38_QA_EVENTS", []]] call A38_fnc_qaTick;
                A38_QA_EVENTS = [];
            };
            _accWorld = 0;
        };

        _accPolitics = _accPolitics + _dt;
        if (_accPolitics >= 60) then {
            [[_politicsEvents, _accPolitics] call A38_fnc_politicsTick] call A38_fnc_handleEvents;
            _politicsEvents = [];
            _accPolitics = 0;
        };

        _accStrategic = _accStrategic + _dt;
        if (_accStrategic >= A38_STRAT_INTERVAL) then {
            [A38_SECTORS, A38_FORMATIONS, A38_COMMANDS, _rels, _accStrategic, A38_NOW] call A38_fnc_supplyStep;
            [] call A38_fnc_strategicTick;
            _accStrategic = 0;
        };

        _accPublish = _accPublish + _real;
        if (_accPublish >= 20) then { [] call A38_fnc_publish; _accPublish = 0; };

        _accCivil = _accCivil + _real;
        if (_accCivil >= 15) then { [] call A38_fnc_civiliansTick; _accCivil = 0; };

        _accLlm = _accLlm + _real;
        if (_accLlm >= 30) then { [] call A38_fnc_llmTick; _accLlm = 0; };

        _accSave = _accSave + _real;
        if (_accSave >= 600 || {A38_SAVE_REQUEST}) then {
            A38_SAVE_REQUEST = false;
            [] call A38_fnc_save;
            _accSave = 0;
        };

        _accAct = _accAct + _real;
        if (_accAct >= 20) then { [] call A38_fnc_activityTick; _accAct = 0; };

        _accLogistics = _accLogistics + _real;
        if (_accLogistics >= 15) then {
            [] call A38_fnc_sofLogisticsTick;
            _accLogistics = 0;
        };

        _accMacs = _accMacs + _real;
        if (_accMacs >= 10) then { [] call A38_fnc_macsTick; _accMacs = 0; };

        _accDiag = _accDiag + _real;
        if (_accDiag >= 60) then { [] call A38_fnc_diag; _accDiag = 0; };
    };
};
["LOOP", "simulation loop stopped"] call A38_fnc_log;
