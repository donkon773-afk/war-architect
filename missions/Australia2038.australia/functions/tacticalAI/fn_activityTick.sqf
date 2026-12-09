/*
    A38_fnc_activityTick — applies A38_fnc_activityPlan (server, every 20 s of real time).

    A dispatched formation gets the ATTACK order on the sector the players stand in; the
    strategic AI does not touch a formation that is marching (it only orders formations that
    rest with HOLD). Players near the sector are told in the chat, like a scout's report.
    Off in acceptance runs (A38_QA) and when the mission parameter is set to the original behaviour.
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isNil "A38_ACTIVITY"} || {A38_ACTIVITY < 1} || {A38_QA}) exitWith {};

private _players = allPlayers select {
    alive _x && {!(_x isKindOf "HeadlessClient_F")} && {side group _x == west}
    && {!((vehicle _x) isKindOf "Air" && {((getPosATL vehicle _x) select 2) > 30})}
};
if (count _players == 0) exitWith {};

private _res = [
    A38_SECTORS, A38_FORMATIONS, A38_OPS, A38_POLITICS select P_RELATIONS, A38_NOW,
    _players apply { getPosATL _x }, A38_ACTIVITY, [A38_PROFILE select 2, A38_PROFILE select 3], A38_ACT_LAST
] call A38_fnc_activityPlan;
_res params ["_dispatches", "_moves", "_pressed"];

private _typeNames = createHashMapFromArray [["INF", "пехотное"], ["MOT", "моторизованное"], ["MECH", "механизированное"], ["ARM", "бронетанковое"]];
{
    _x params ["_idx", "_sid"];
    private _f = A38_FORMATIONS select _idx;
    _f set [F_ORDER, "ATTACK"];
    _f set [F_DEST, _sid];
    private _k = A38_ACT_LAST findIf { (_x select 0) == _sid };
    if (_k >= 0) then { (A38_ACT_LAST select _k) set [1, A38_NOW]; } else { A38_ACT_LAST pushBack [_sid, A38_NOW]; };
    private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
    private _secName = (A38_SECTORS select _j) select S_NAME;
    private _text = format ["%1 подразделение противника (%2) выдвинулось к району %3.", _typeNames getOrDefault [_f select F_TYPE, ""], _f select F_FACTION, _secName];
    private _pos = (A38_SECTORS select _j) select S_POS;
    private _who = _players select { (_x distance2D _pos) < ((A38_SECTORS select _j) select S_RADIUS) + 2500 };
    if (count _who > 0) then { ["INTEL", "Разведка", _text, _who] call A38_fnc_radioSay; };
    ["ACT", ["%1 %2 %3 sent to %4, %5 m away", _f select F_ID, _f select F_FACTION, _f select F_TYPE, _sid, round ((_f select F_POS) distance2D _pos)]] call A38_fnc_log;
} forEach _dispatches;

{
    _x params ["_idx", "_pos"];
    private _f = A38_FORMATIONS select _idx;
    if (!(_f select F_PHYS)) then { _f set [F_POS, _pos]; };
} forEach _moves;
