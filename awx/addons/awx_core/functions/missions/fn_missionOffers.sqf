/*
    AWX_fnc_missionOffers  (server; clients remoteExec it from the officer's action)
    A player of the scenario side asks the officer NPC for work. The offers are rebuilt when
    older than Missions.offerRefresh, empty, or on request; the caller gets the offers and
    the list of active missions (AWX_fnc_missionShow).

    Arguments: 0 <OBJECT> player, 1 <BOOL> rebuild the offers
*/
params [["_caller", objNull, [objNull]], ["_refresh", false, [false]]];
if (!isServer || {isNil "AWX_missionList"}) exitWith {};
if (isNull _caller || {!([_caller] call AWX_fnc_isPlayerFactionUnit)}) exitWith {};
private _npc = missionNamespace getVariable ["AWX_missionNpcObj", objNull];
if (isNull _npc || {(_caller distance _npc) > 15}) exitWith { ["Задания", "Подойдите к офицеру по заданиям."] remoteExecCall ["A3A_fnc_customHint", _caller] };

private _stale = isNil "AWX_missionOffersAt"
    || {(serverTime - AWX_missionOffersAt) > ([["Missions", "offerRefresh"], 300] call AWX_fnc_cfg)}
    || {AWX_missionOffers isEqualTo []};
if (_refresh || _stale) then { call AWX_fnc_missionGenerate };

private _offers = AWX_missionOffers apply {
    _x params ["_id", "_type", "_marker", "_label", "_pos", "_reward", "_need", "_dist"];
    [_id, _type, _label, _reward, round (_dist / 100) / 10, _need, [_type, _label, _need, [_type, _marker] call AWX_fnc_missionRadius] call AWX_fnc_missionDesc]
};
private _active = AWX_missionList apply {
    [_x get "id", _x get "type", _x get "label", [_x] call AWX_fnc_missionProgress, round (((_x get "expires") - serverTime) max 0)]
};
[_offers, _active] remoteExec ["AWX_fnc_missionShow", _caller];
