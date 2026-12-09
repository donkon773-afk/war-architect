/*
    A38_fnc_outcomeCheck — has the war reached one of the six outcomes?

    Nothing is decided at start; every outcome is a condition on the simulated world.
      FED_VICTORY     the West holds the key capitals and the Willare beachhead
      SEP_VICTORY     no West-held sectors remain (legacy: Perth and Hobart are lost)
      PARTITION       a truce has held for 48 simulated hours
      SETTLEMENT      readiness to negotiate 90+ with escalation 40 or less
      FRAGMENTATION   East and separatists no longer allied, each of the three holds 3+ sectors, after 72 h
      ESCALATION      escalation reaches 98

    Params: 0 sectors, 1 politics, 2 story, 3 campaign time
    Returns: STRING outcome id or ""
*/
#include "..\..\a38_macros.hpp"
params ["_sectors", "_politics", "_story", "_now"];

private _ids = _sectors apply { _x select S_ID };
private _owner = { params ["_sid"]; private _j = _ids find _sid; if (_j < 0) then { -2 } else { (_sectors select _j) select S_OWNER } };
private _count = { params ["_side"]; { (_x select S_OWNER) == _side } count _sectors };
private _rels = _politics select P_RELATIONS;
private _coalition = ((_story select ST_CHAINS) findIf { (_x select 0) == "COALITION" }) >= 0;
private _capitals = ["E_SYDNEY", "NE_BRISBANE", "SE_MELBOURNE", "N_DARWIN", "NW_WILLARE"];
if (_coalition) then { _capitals pushBack "S_ADELAIDE"; };
private _defeat = if (_coalition) then { ([SIDE_W] call _count) == 0 } else {
    (["W_PERTH"] call _owner) in [SIDE_E, SIDE_G] && {(["T_HOBART"] call _owner) in [SIDE_E, SIDE_G]}
};

switch (true) do {
    case ((_capitals findIf { ([_x] call _owner) != SIDE_W }) < 0): { "FED_VICTORY" };
    case (_defeat): { "SEP_VICTORY" };
    case ((_politics select P_ESCAL) >= 98): { "ESCALATION" };
    case ((_politics select P_NEGOT) >= 90 && {(_politics select P_ESCAL) <= 40}): { "SETTLEMENT" };
    case ((_story select ST_TRUCE) >= 0 && {_now - (_story select ST_TRUCE) >= 172800}): { "PARTITION" };
    case (REL(_rels, SIDE_E, SIDE_G) <= 0 && {_now >= 259200} && {([SIDE_W] call _count) >= 3} && {([SIDE_E] call _count) >= 3} && {([SIDE_G] call _count) >= 3}): { "FRAGMENTATION" };
    default { "" };
}
