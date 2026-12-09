/*
    A38_fnc_macsDirective — a campaign directive (MACS JLO_directive) steers the virtual war (server).

    The first priority objective of an offensive phase becomes the command's preferred
    offensive target for 40 simulated minutes (A38_fnc_strategicDecide still checks the force
    ratio); any other phase clears it. Aggression 2 also lifts the operational pause after a
    failed offensive. The WEST headline reaches the players and the operations journal.

    Params: _this = [side, directiveId, phase, priority, avoid, aggression, reserve, guidance, headline, source]
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_side", "_id", "_phase", "_priority", "_avoid", "_aggression", "_reserve", "_guidance", "_headline", "_source"];
if (isNil "A38_MACS_ON" || {!A38_MACS_ON}) exitWith {};
private _idx = [west, east, independent] find _side;
if (_idx < 0) exitWith {};
if (_idx == SIDE_W && {_phase in ["OFFENSIVE", "DESPERATE"]} &&
    {((A38_STORY select ST_CHAINS) findIf { (_x select 0) == "COALITION" && {(_x select 1) == 1} }) >= 0}) exitWith {
    ["MACS", ["directive %1 deferred: WEST awaits the first main landing", _id]] call A38_fnc_log;
};

private _target = "";
if (_phase in ["OFFENSIVE", "DESPERATE"] && {count _priority > 0}) then {
    if ((A38_SECTORS findIf { (_x select S_ID) == (_priority select 0) }) >= 0) then { _target = _priority select 0; };
};
A38_LLM_PREF set [_idx, [_target, [0, A38_NOW + 2400] select (_target != "")]];
// what the supreme command ordered, for the radio (A38_fnc_rpContext: headquarters and command desks)
A38_MACS_ORDERS set [_idx, [_phase, _priority apply {
    private _id = _x;
    private _k = A38_SECTORS findIf { (_x select S_ID) == _id };
    if (_k >= 0) then { (A38_SECTORS select _k) select S_NAME } else { _id }
}, _guidance, _headline]];
if (_aggression >= 2) then {
    private _c = A38_COMMANDS findIf { (_x select C_SIDE) == _idx };
    if (_c >= 0) then { (A38_COMMANDS select _c) set [C_PAUSE, A38_NOW min ((A38_COMMANDS select _c) select C_PAUSE)]; };
};
if (_idx == SIDE_W && {_headline != ""}) then {
    private _text = "Верховное командование: " + _headline;
    ["COMMAND", "Верховное командование", _headline, allPlayers select { side group _x == west }] call A38_fnc_radioSay;
    [[[A38_NOW, "SYSTEM", "", _text, 0]]] call A38_fnc_handleEvents;
};
["MACS", ["directive %1 for side %2: %3, priority %4, preferred offensive '%5', aggression %6 (%7)", _id, _idx, _phase, _priority, _target, _aggression, _source]] call A38_fnc_log;
