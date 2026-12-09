/*
    AWX_fnc_buildComplete  (server; remoteExecCall from the hold action of a site)
    Checks that the site still waits for construction and the player stands at it, marks
    it "building" (a second completion is ignored) and spawns AWX_fnc_buildFinish.

    Arguments: 0 <NUMBER> site id, 1 <OBJECT> player
*/
params [["_id", -1, [0]], ["_caller", objNull, [objNull]]];
if (!isServer || {isNil "AWX_buildSites"}) exitWith {};
private _i = AWX_buildSites findIf { (_x select 0) == _id };
if (_i < 0) exitWith {};
private _site = AWX_buildSites select _i;
if ((_site select 4) != "site") exitWith {};
if (isNull _caller || {!([_caller] call AWX_fnc_isPlayerFactionUnit)} || {(_caller distance (_site select 5)) > 15}) exitWith {};
_site set [4, "building"];
[_id] spawn AWX_fnc_buildFinish;
