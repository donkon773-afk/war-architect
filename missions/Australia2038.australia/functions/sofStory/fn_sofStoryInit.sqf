/*
    Server. Validate the small campaign extension, track casualties by UID/role slot and watch the rule
    of the GUR group not to fire first (A38_ACT_SHOTS is merged into SOF_ACT by A38_fnc_sofActTick).
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
private _origins = ["AUS", "US", "UK", "USMC", "CA", "FR", "DE", "UA"];
private _profiles = A38_EXT getOrDefault ["SOF", []];
if !(_profiles isEqualType []) then { _profiles = []; };
_profiles = _profiles select {
    _x isEqualType [] && {count _x == 4} && {(_x select 0) isEqualType ""} && {(_x select 0) != ""}
    && {(_x select 1) in _origins} && {(_x select 2) isEqualType ""} && {(_x select 3) isEqualType []}
    && {count (_x select 3) == 9} && {((_x select 3) findIf {
        !(_x isEqualType [] && {count _x == 3} && {(_x select 0) isEqualType ""} && {(_x select 1) isEqualType ""} && {(_x select 2) isEqualType true})
    }) < 0}
};
A38_EXT set ["SOF", _profiles];
private _story = A38_EXT getOrDefault ["SOF_STORY", []];
if !(_story isEqualType [] && {count _story == 4} && {(_story select 0) in [0,1,2,3,4,5]} && {(_story select 1) in ["","WITNESS","RELAY"]} && {(_story select 2) isEqualType 0} && {(_story select 3) isEqualType 0}) then {
    A38_EXT set ["SOF_STORY", [0, "", 0, 0]];
};
A38_SOF_OBJECTS = createHashMap;
A38_SOF_RECORD_LOSS = {
    params [["_dead", objNull, [objNull]]];
    if (!isServer || {isRemoteExecuted} || {isNull _dead}) exitWith {};
    private _uid = _dead getVariable ["A38_sofUid", ""];
    if (_uid == "") exitWith {};
    private _slot = _dead getVariable ["A38_sofSlot", -1];
    private _profiles = A38_EXT getOrDefault ["SOF", []];
    private _i = _profiles findIf { (_x select 0) == _uid };
    if (_i >= 0 && {_slot >= 0 && {_slot < 9}}) then {
        (((_profiles select _i) select 3) select _slot) set [2, false];
    };
};
addMissionEventHandler ["EntityKilled", { [_this select 0] call A38_SOF_RECORD_LOSS; }];

// The first shot counts only against an enemy who was not fighting: the group, its men and its formation were calm.
addMissionEventHandler ["EntityKilled", {
    params ["_killed", "_killer", "_instigator"];
    private _act = A38_EXT getOrDefault ["SOF_ACT", []];
    if (count _act != 12 || {(_act select 7) != "GUR"} || {(_act select 0) > 2} || {_act select 10}) exitWith {};
    private _victims = group _killed;
    if !((side _victims) in [east, independent]) exitWith {};
    private _shooter = if (isNull _instigator) then { _killer } else { _instigator };
    if (isNull _shooter) exitWith {};
    if !(_shooter isKindOf "CAManBase") then { _shooter = effectiveCommander _shooter; };
    if (isNull _shooter) exitWith {};
    private _guides = ((A38_EXT getOrDefault ["SOF", []]) select { (_x select 1) == "UA" }) apply { _x select 0 };
    private _ours = (units group _shooter) findIf {
        private _uid = getPlayerUID _x;
        if (_uid == "" && {!isMultiplayer} && {isPlayer _x}) then { _uid = "_SP_PLAYER_"; };
        isPlayer _x && {_uid in _guides}
    };
    if (_ours < 0 || {combatBehaviour _victims == "COMBAT"} || {_victims getVariable ["A38_hostile", false]}) exitWith {};
    private _fid = _killed getVariable ["A38_fid", ""];
    if (_fid != "") then {
        private _i = A38_FORMATIONS findIf { (_x select F_ID) == _fid };
        if (_i >= 0 && {A38_NOW - ((A38_FORMATIONS select _i) select F_CONTACT) < 60}) then { _victims = grpNull; };
    };
    if (!isNull _victims) then { A38_ACT_SHOTS = (missionNamespace getVariable ["A38_ACT_SHOTS", 0]) + 1; };
}];
[] call A38_fnc_sofActInit;
