/*
    A38_fnc_zeusInit — full Zeus access (server).

    The host (in singleplayer: you), a logged-in admin or every player, by the A38_Zeus
    parameter, gets a curator of his own (A38_fnc_zeusGrant): every addon and module, no point
    costs, every unit and vehicle of the war editable — the ones spawned later near the players
    and the purchased ones too. Players themselves are not editable. A waypoint placed from Zeus
    holds for five minutes against the mission's orders and the MACS agents (A38_fnc_zeusOrder).
*/
if (!isServer) exitWith {};
A38_ZEUS = createHashMap; // player uid -> curator
A38_ZEUS_KINDS = ["AllVehicles", "ReammoBox_F", "WeaponHolder", "Thing", "Static"]; // what Zeus can edit
if ((["A38_Zeus", 1] call BIS_fnc_getParamValue) == 0) exitWith { ["ZEUS", "off (mission parameter)"] call A38_fnc_log; };

addMissionEventHandler ["EntityCreated", {
    params ["_entity"];
    // 02.11.2026: items too — ammo boxes, weapons on the ground, props and base structures built in the mission
    if ((A38_ZEUS_KINDS findIf { _entity isKindOf _x }) >= 0 && {!isPlayer _entity}) then { { _x addCuratorEditableObjects [[_entity], true]; } forEach (values A38_ZEUS); };
}];
addMissionEventHandler ["EntityRespawned", {
    params ["_new"];
    if (isPlayer _new) then { [_new] spawn A38_fnc_zeusGrant; };
}];
addMissionEventHandler ["HandleDisconnect", {
    params ["_unit", "_id", "_uid"];
    private _curator = A38_ZEUS getOrDefault [_uid, objNull];
    if (!isNull _curator) then {
        private _assigned = getAssignedCuratorUnit _curator;
        if (isNull _assigned || {_assigned isEqualTo _unit}) then {
            unassignCurator _curator;
            A38_ZEUS deleteAt _uid;
        };
    };
    false
}];
// units that reach the server some other way (a headless client, a script of another mod)
[] spawn {
    while {A38_RUNNING} do {
        sleep 30;
        private _all = (allUnits + vehicles + (entities [A38_ZEUS_KINDS - ["AllVehicles"], [], false, true])) - allPlayers;
        { _x addCuratorEditableObjects [_all, true]; } forEach (values A38_ZEUS);
    };
};
["ZEUS", ["full access for %1", ["", "the host and logged-in admins", "every player"] select ((["A38_Zeus", 1] call BIS_fnc_getParamValue) min 2)]] call A38_fnc_log;
