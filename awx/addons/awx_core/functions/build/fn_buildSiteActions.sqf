/*
    AWX_fnc_buildSiteActions  (every client, JIP on the site object; from AWX_fnc_buildRequest)
    Hold action "Строить: <structure>" on a construction site, as A3U's
    fn_addBuildingActions.sqf: any player of the scenario side within 8 m holds it for
    the build time; completion asks the server to finish the site (AWX_fnc_buildComplete).

    Arguments: 0 <OBJECT> site, 1 <NUMBER> site id, 2 <STRING> label, 3 <NUMBER> seconds
*/
params [["_site", objNull, [objNull]], ["_id", -1, [0]], ["_label", "", [""]], ["_time", 30, [0]]];
if (!hasInterface || {isNull _site}) exitWith {};
[
    _site,
    format ["Строить: %1", _label],
    "\a3\ui_f\data\IGUI\Cfg\holdactions\holdAction_repair_ca.paa",
    "\a3\ui_f\data\IGUI\Cfg\holdactions\holdAction_repair_ca.paa",
    "_this distance _target < 8 && {[_this] call AWX_fnc_isPlayerFactionUnit}",
    "_caller distance _target < 8",
    {},
    {},
    { params ["", "_caller", "", "_args"]; [_args select 0, _caller] remoteExecCall ["AWX_fnc_buildComplete", 2] },
    {},
    [_id],
    _time,
    10,
    true,
    false
] call BIS_fnc_holdActionAdd;
