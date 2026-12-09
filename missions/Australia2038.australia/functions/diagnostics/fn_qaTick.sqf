/*
    A38_fnc_qaTick — acceptance run (parameter A38_QA = minutes of real time).

    Collects what happened while nobody touches the game and, at the end, writes
    PASS/FAIL lines for the master-prompt tests that can be judged automatically:
    A autonomy, B remote combat, C front line, D/E operations without the player,
    F save and reload, G performance, J factions. Then logs "[A38][QA] DONE".

    Params: 0 ARRAY events since the previous QA sample
*/
#include "..\..\a38_macros.hpp"
params ["_events"];

if (isNil "A38_QA_STATE") then {
    A38_QA_STATE = [time, A38_FORMATIONS apply { [_x select F_ID, +(_x select F_POS)] }, createHashMap, +A38_POLITICS, 0, 1e9, A38_SECTORS apply { _x select S_OWNER }, false, count allUnits, false, 0];
    ["QA", ["started: %1 min real time, time scale %2, intensity %3", ["A38_QA", 0] call BIS_fnc_getParamValue, A38_TIMESCALE, A38_INTENSITY_OVERRIDE]] call A38_fnc_log;
};
A38_QA_STATE params ["_start", "_pos0", "_types", "_pol0", "_maxPhys", "_minFps", "_owners0", "_done", "_units0", "_hadPlayer", ["_minFpsAt", 0]];
if (_done) exitWith {};
{ _types set [_x select 1, (_types getOrDefault [_x select 1, 0]) + 1]; } forEach _events;
_maxPhys = _maxPhys max (count A38_PHYS);
A38_QA_STATE set [4, _maxPhys];
private _fps = diag_fps;
if (_fps < _minFps) then {
    _minFps = _fps;
    _minFpsAt = round (time - _start);
    A38_QA_STATE set [5, _minFps];
    A38_QA_STATE set [10, _minFpsAt];
};
_hadPlayer = _hadPlayer || {allPlayers findIf { alive _x && {!(_x isKindOf "HeadlessClient_F")} } >= 0};
A38_QA_STATE set [9, _hadPlayer];

if (time - _start < 60 * (["A38_QA", 0] call BIS_fnc_getParamValue)) exitWith {};
A38_QA_STATE set [7, true];

private _moved = 0;
{
    _x params ["_fid", "_p"];
    private _i = A38_FORMATIONS findIf { (_x select F_ID) == _fid };
    if (_i >= 0 && {(((A38_FORMATIONS select _i) select F_POS) distance2D _p) > 50}) then { _moved = _moved + 1; };
} forEach _pos0;
private _owners = A38_SECTORS apply { _x select S_OWNER };
private _changedSectors = 0;
{ if (_x != (_owners0 select _forEachIndex)) then { _changedSectors = _changedSectors + 1; }; } forEach _owners;
private _politicsMoved = 0;
{ if (abs (_x - (_pol0 select _forEachIndex)) > 0.5) then { _politicsMoved = _politicsMoved + 1; }; } forEach (A38_POLITICS select [0, P_RELATIONS]);
private _opsTotal = A38_OPNEXT - 1;
private _opsDone = { (_x select OP_STATE) != "ACTIVE" && {(_x select OP_PLAYERS) findIf { (_x select 1) == "ACCEPTED" } < 0} } count A38_OPS;
private _fallbacks = { _x select 10 } count A38_POOLS;
private _emptyPools = { count (_x select 3) == 0 } count A38_POOLS;

[] call A38_fnc_save;
private _loaded = [] call A38_fnc_load;
private _saveOk = count _loaded == A38_PAYLOAD_SIZE
    && {((_loaded select 2) apply { _x select F_ID }) isEqualTo (A38_FORMATIONS apply { _x select F_ID })}
    && {((_loaded select 1) apply { _x select S_OWNER }) isEqualTo _owners}
    && {(_loaded select 2) findIf { _x select F_PHYS } < 0};

private _line = { params ["_test", "_ok", "_detail"]; ["QA", format ["%1 %2 %3", ["FAIL", "PASS"] select _ok, _test, _detail]] call A38_fnc_log; };
["A_AUTONOMY", _moved > 0 && {(_types getOrDefault ["ARRIVED", 0]) > 0}, format ["moved=%1 arrived=%2 offensives=%3", _moved, _types getOrDefault ["ARRIVED", 0], _types getOrDefault ["OFFENSIVE_START", 0]]] call _line;
["B_REMOTE_COMBAT", (_types getOrDefault ["COMBAT", 0]) > 0, format ["combat=%1 destroyed=%2 broken=%3", _types getOrDefault ["COMBAT", 0], _types getOrDefault ["DESTROYED", 0], _types getOrDefault ["BROKEN", 0]]] call _line;
["QA", ["INFO C_FRONT captured=%1 sectorsChangedOwner=%2", _types getOrDefault ["CAPTURED", 0], _changedSectors]] call A38_fnc_log;
["D_E_OPERATIONS", _opsTotal > 0 && {_opsDone > 0}, format ["generated=%1 finishedWithoutPlayer=%2", _opsTotal, _opsDone]] call _line;
["F_SAVE_RELOAD", _saveOk, format ["payload=%1 formations=%2", count _loaded, count A38_FORMATIONS]] call _line;
["G_PERFORMANCE", _minFps >= 15, format ["minFps=%1 at=%2s fps=%3 units=%4 (start %5) groups=%6 physicalMax=%7 scripts=%8", round _minFps, _minFpsAt, round _fps, count allUnits, _units0, count allGroups, _maxPhys, count diag_activeSQFScripts]] call _line;
["J_FACTIONS", _emptyPools == 0, format ["fallbacks=%1 emptyInfantryPools=%2", _fallbacks, _emptyPools]] call _line;
["POLITICS", _politicsMoved > 0, format ["indicatorsChanged=%1 intensity=%2 events=%3", _politicsMoved, A38_POLITICS select P_INTENSITY, _types getOrDefault ["POLITICAL", 0]]] call _line;
if (isDedicated && {!_hadPlayer}) then {
    ["QA", "INFO PHYSICAL_LAYER no human player joined this dedicated server"] call A38_fnc_log;
} else {
    ["PHYSICAL_LAYER", _maxPhys > 0, format ["maxPhysicalFormations=%1", _maxPhys]] call _line;
};
["QA", "DONE"] call A38_fnc_log;
