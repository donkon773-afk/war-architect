/*
    AWX_fnc_missionAccept  (server; clients remoteExec it from AWX_fnc_missionShow)
    The player takes an offer. The server re-checks everything (AWX_fnc_missionGate: offer still
    exists, missions and the kind enabled, free slot, target not already taken), creates the
    mission record, a BIS task for the whole side and, for delivery, the cargo truck at the base.

    Arguments: 0 <NUMBER> offer id, 1 <OBJECT> player
*/
params [["_offerId", -1, [0]], ["_caller", objNull, [objNull]]];
if (!isServer || {isNil "AWX_missionList"}) exitWith {};
private _reply = { params ["_text"]; if (!isNull _caller) then { ["Задания", _text] remoteExecCall ["A3A_fnc_customHint", _caller] } };
if (isNull _caller || {!([_caller] call AWX_fnc_isPlayerFactionUnit)}) exitWith {};
private _npc = missionNamespace getVariable ["AWX_missionNpcObj", objNull];
if (isNull _npc || {(_caller distance _npc) > 15}) exitWith { ["Подойдите к офицеру по заданиям."] call _reply };

private _i = AWX_missionOffers findIf { (_x select 0) == _offerId };
private _offer = if (_i >= 0) then { AWX_missionOffers select _i } else { [] };
_offer params [["_oid", -1], ["_type", ""], ["_marker", ""], ["_label", ""], ["_pos", []], ["_reward", 0], ["_need", 0], ["_dist", 0]];
private _key = [_type, _marker, _pos] call AWX_fnc_missionKey;
private _taken = _i >= 0 && {(AWX_missionList findIf { ([_x get "type", _x get "marker", _x get "pos"] call AWX_fnc_missionKey) == _key }) >= 0};
private _gate = [
    _i >= 0,
    ([["Missions", "enabled"], 0] call AWX_fnc_cfg) == 1,
    _i >= 0 && {([_type, "enabled"] call AWX_fnc_missionTypeCfg) == 1},
    count AWX_missionList,
    [["Missions", "maxActive"], 3] call AWX_fnc_cfg,
    _taken
] call AWX_fnc_missionGate;
if !(_gate select 0) exitWith { [format ["Отказ: %1.", [_gate select 1] call AWX_fnc_buildReason]] call _reply };

private _side = call AWX_fnc_playerSideValue;
private _typeRow = ((call AWX_fnc_missionTypes) select { (_x select 0) == _type }) select 0;
private _radius = [_type, _marker] call AWX_fnc_missionRadius;
AWX_missionNextId = AWX_missionNextId + 1;
private _id = AWX_missionNextId;
private _taskId = format ["AWX_mission_%1", _id];
private _hm = createHashMapFromArray [
    ["id", _id], ["type", _type], ["marker", _marker], ["label", _label], ["pos", _pos], ["reward", _reward], ["need", _need],
    ["radius", _radius], ["created", serverTime], ["expires", serverTime + ([["Missions", "timeLimit"], 1800] call AWX_fnc_cfg)],
    ["present", 0], ["kills", 0], ["cargo", objNull], ["taskId", _taskId], ["by", name _caller]
];

if (_type == "delivery") then {
    private _faction = missionNamespace getVariable [["A3A_faction_occ", "A3A_faction_inv"] select (_side == Invaders), createHashMap];
    private _classes = [];
    {
        private _list = _faction getOrDefault [_x, []];
        if (_list isEqualType "") then { _list = [_list] };
        _classes append (_list select { _x isEqualType "" && {isClass (configFile >> "CfgVehicles" >> _x)} });
    } forEach ["vehiclesCargoTrucks", "vehiclesTrucks", "vehiclesAmmoTrucks"];
    private _class = if (_classes isEqualTo []) then { ["B_Truck_01_transport_F", "O_Truck_02_transport_F"] select (_side == east) } else { selectRandom _classes };
    private _base = [["PlayerFaction", "baseMarker"], ""] call AWX_fnc_cfg;
    private _at = (getMarkerPos _base) findEmptyPosition [10, 120, _class];
    if (_at isEqualTo []) then { _at = getMarkerPos _base };
    private _truck = createVehicle [_class, _at, [], 0, "NONE"];
    _truck setDir random 360;
    _truck setVariable ["AWX_missionId", _id, true];
    _hm set ["cargo", _truck];
    private _m = createMarker [format ["AWX_mcargo_%1", _id], getPosATL _truck];
    _m setMarkerType "mil_box";
    _m setMarkerColor (["ColorEAST", "ColorWEST"] select (_side == west));
    _m setMarkerText "Груз";
};

[_side, _taskId, [[_type, _label, _need, _radius] call AWX_fnc_missionDesc, format ["%1: %2", _typeRow select 1, _label], _marker], _pos, "ASSIGNED", 5, true, _typeRow select 2, true] call BIS_fnc_taskCreate;
AWX_missionOffers deleteAt _i;
AWX_missionList pushBack _hm;
["missions: %1 took %2 (%3) reward %4, limit %5 s", name _caller, _type, _label, _reward, [["Missions", "timeLimit"], 1800] call AWX_fnc_cfg] call AWX_fnc_log;
["Задание", format ["%1 принял задание: %2 — %3.<br/>Награда: %4 ресурсов.", name _caller, _typeRow select 1, _label, _reward]] remoteExecCall ["A3A_fnc_customHint", _side];
