/*
    A38_fnc_strategicTick — runs every command's decision cycle and applies the orders.
    A validated LLM preference (A38_fnc_llmTick) is passed as the preferred target while fresh.
    Physical formations whose order changed get new waypoints immediately.

    The pace of Act I: A38_ACT_FORBIDDEN (kept by A38_fnc_sofActTick, table in A38_fnc_sofActStep) goes to
    OSPD and ORA. NATO stays on the defense in phase I while it holds Perth. If Perth falls, NATO may attack
    only Perth. NATO also sends no one into a pinned sector: Willare is written off, the approaches keep their men.
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};

private _intensity = [A38_POLITICS select P_INTENSITY, A38_INTENSITY_OVERRIDE] select (A38_INTENSITY_OVERRIDE >= 0);
// A raised activity level keeps the war at least moderate, a high one at least high; a truce stays a truce
if (_intensity > 0 && {!isNil "A38_ACTIVITY"}) then { _intensity = _intensity max ([0, 2, 3] select (A38_ACTIVITY min 2)); };
private _rels = A38_POLITICS select P_RELATIONS;
private _phaseOne = ((A38_STORY select ST_CHAINS) findIf { (_x select 0) == "COALITION" && {(_x select 1) == 1} }) >= 0;
private _perth = A38_SECTORS findIf { (_x select S_ID) == "W_PERTH" };
private _perthHeld = _perth >= 0 && {((A38_SECTORS select _perth) select S_OWNER) == SIDE_W};
private _defense = _phaseOne && {_perthHeld};
private _forbidden = missionNamespace getVariable ["A38_ACT_FORBIDDEN", []];
private _westBan = if (_phaseOne && {!_perthHeld}) then {
    (A38_SECTORS select { (_x select S_OWNER) != SIDE_W && {(_x select S_ID) != "W_PERTH"} }) apply { _x select S_ID }
} else {
    missionNamespace getVariable ["A38_ACT_PINNED", []]
};
{
    private _side = _x select C_SIDE;
    private _preferred = "";
    if (!isNil "A38_LLM_PREF") then {
        (A38_LLM_PREF select _side) params ["_target", "_until"];
        if (A38_NOW < _until) then { _preferred = _target; };
    };
    private _res = [_side, A38_SECTORS, A38_FORMATIONS, _rels, _x, _intensity, A38_NOW, _preferred, !_defense || {_side != SIDE_W}, [_forbidden, _westBan] select (_side == SIDE_W)] call A38_fnc_strategicDecide;
    _res params ["_orders", "_cmd", "_events"];
    A38_COMMANDS set [_forEachIndex, _cmd];
    private _changed = [A38_FORMATIONS, _orders] call A38_fnc_applyOrders;
    { if ((A38_FORMATIONS select _x) select F_PHYS) then { [_x] call A38_fnc_physOrders; }; } forEach _changed;
    [_events apply { [A38_NOW] + _x }] call A38_fnc_handleEvents;
    if (A38_DEBUG || {count _orders > 0}) then {
        ["STRAT", ["%1 intensity=%2 preferred=%3 orders=%4 attacks=%5 reserve=%6", _cmd select C_NAME, _intensity, _preferred, _orders, _cmd select C_ATTACKS, round (_cmd select C_RESERVE)]] call A38_fnc_log;
    };
} forEach A38_COMMANDS;
