/*
    AWX_fnc_missionInit  (server; from AWX_fnc_serverStart, player-as-faction only)
    Starts the officer NPC who hands out missions (CfgWarArchitectAWX >> Missions, doc section 5g)
    when Missions.enabled = 1: state, kill counter (EntityKilled), the officer and the check loop.

    Server state: AWX_missionList (hashmaps of active missions), AWX_missionOffers
    [id, kind, marker, label, pos, reward, need, distance], AWX_missionNpcObj (public).
*/
if (!isServer) exitWith {};
if (([["Missions", "enabled"], 0] call AWX_fnc_cfg) != 1) exitWith {};
if (!isNil "AWX_missionInitDone") exitWith {};
AWX_missionInitDone = true;
AWX_missionList = [];
AWX_missionOffers = [];
AWX_missionNextId = 0;
AWX_missionOfferId = 0;
AWX_missionsDone = 0;
addMissionEventHandler ["EntityKilled", { _this call AWX_fnc_missionKilled }];
[] spawn {
    call AWX_fnc_missionNpc;
    call AWX_fnc_missionLoop;
};
["missions: started, %1 offers, max %2 active, limit %3 s, pool %4", [["Missions", "offers"], 4] call AWX_fnc_cfg, [["Missions", "maxActive"], 3] call AWX_fnc_cfg,
    [["Missions", "timeLimit"], 1800] call AWX_fnc_cfg, [["Missions", "pool"], "both"] call AWX_fnc_cfg] call AWX_fnc_log;
