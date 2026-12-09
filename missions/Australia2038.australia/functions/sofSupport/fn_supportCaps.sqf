/*
    A38_fnc_supportCaps — what NATO command can give the players right now. Pure.

    Rests on the state of the war, not on a script: infantry comes from a rested formation, armour from
    the mechanised units, shells from a supplied sector, aircraft from the Perth airfield.
    Phase 0 (a save from before the phases) counts as phase II.

    Params: 0 ARRAY sectors, 1 ARRAY formations, 2 ARRAY commands, 3 ARRAY politics,
            4 NUMBER campaign phase, 5 NUMBER act stage
    Returns: [[key, max, regenSec, code], ...] in a fixed order. code is "" while the key works;
             regenSec is real seconds, 1.5 times longer while West unity is below 50.
*/
#include "..\..\a38_macros.hpp"
params ["_sectors", "_forms", "_commands", "_politics", "_phase", "_stage"];

private _second = _phase != 1;
private _late = _second || {_stage >= 3};
private _ids = _sectors apply { _x select S_ID };
private _quiet = {
    private _j = _ids find _this;
    _j >= 0 && {((_sectors select _j) select S_THREAT) < 60}
};

private _west = _forms select { (_x select F_ALIVE) && {(_x select F_SIDE) == SIDE_W} };
// The instructors held in Perth (UA_HOLD) stand outside the front until stage 3: nobody draws men from them.
private _free = _west select { (_x select F_CMD) != "UA_HOLD" };
private _heavy = 0;
{
    if ((_x select F_TYPE) in ["MECH", "ARM"]) then { _heavy = _heavy + (_x select F_STR); };
    if ((_x select F_TYPE) == "MOT") then { _heavy = _heavy + (_x select F_STR) / 2; };
} forEach _west;
private _infantry = (_free findIf {
    !(_x select F_PHYS) && {(_x select F_TYPE) in ["INF", "MOT", "GAR"]} && {(_x select F_STR) >= 12} && {(_x select F_SECTOR) call _quiet}
}) >= 0;
private _donor = (_free findIf {
    (_x select F_TYPE) in ["MECH", "ARM", "MOT"] && {(_x select F_STR) >= 6} && {(_x select F_SECTOR) call _quiet}
}) >= 0;

// Enemy-held Perth feeds neither the rocket batteries nor the runway.
private _p = _ids find "W_PERTH";
private _held = _p >= 0 && {((_sectors select _p) select S_OWNER) == SIDE_W};
private _supply = if (_held) then { (_sectors select _p) select S_SUPPLY } else { 0 };
private _air = _held && {_supply >= 30};
private _fires = (_sectors findIf { (_x select S_OWNER) == SIDE_W && {(_x select S_SUPPLY) >= 25} }) >= 0;
private _slow = [1, 1.5] select ((_politics select P_WUNITY) < 50);

private _armor = 0;
if (_late) then { _armor = 1 + ([0, 1] select (_heavy >= 40)) + ([0, 1] select (_heavy >= 80)); };
private _sorties = 1 + ([0, 1] select _late) + ([0, 2] select _second);

[
    ["SQUAD", [1, 2] select _second, 1500, _infantry, "NO_RESERVE"],
    ["ARMOR", _armor, 2400, _armor > 0 && {_donor}, "NO_HEAVY"],
    ["ARTY", 1 + ([0, 1] select _late) + ([0, 1] select _second), 1500, _fires, "NO_SUPPLY"],
    ["MLRS", ([0, 1] select (_second || {_stage >= 2})) + ([0, 1] select _second), 2700, _supply >= 40, "NO_SUPPLY"],
    ["CAS", _sorties, 2400, _air, "NO_AIRBASE"],
    ["INTERCEPT", _sorties, 1800, _air, "NO_AIRBASE"]
] apply {
    _x params ["_key", "_max", "_regen", "_works", "_code"];
    [_key, _max, _regen * _slow, [_code, ""] select _works]
}
