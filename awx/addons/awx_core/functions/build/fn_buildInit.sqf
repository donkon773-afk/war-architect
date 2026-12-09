/*
    AWX_fnc_buildInit  (server; from AWX_fnc_serverStart, player-as-faction only)
    Starts base building (CfgWarArchitectAWX >> Build, doc section 5c) when Build.enabled = 1.

    Server state:
    AWX_buildSites  [id, type, pos, dir, state "site"|"building"|"done", key object,
                     objects, groups, marker, cost, created (serverTime), last order (serverTime)]
    AWX_buildPublic [id, type, pos, dir, state, key object] (public, read by clients)
    AWX_buildDrops  [id, pos, expires (serverTime), jumps left, marker] (public)
    AWX_buildProduced  units and vehicles ordered by players (caps)
*/
if (!isServer) exitWith {};
if (([["Build", "enabled"], 0] call AWX_fnc_cfg) != 1) exitWith {};
if (!isNil "AWX_buildInitDone") exitWith {};
AWX_buildInitDone = true;
AWX_buildSites = [];
AWX_buildNextId = 1;
AWX_buildDrops = [];
publicVariable "AWX_buildDrops";
AWX_buildProduced = [];
call AWX_fnc_buildPublish;
["load"] call AWX_fnc_buildSave;
[] spawn AWX_fnc_buildLoop;
["buildInit: %1 structures restored, pool %2, types %3", count AWX_buildSites, [["Build", "pool"], "defence"] call AWX_fnc_cfg,
    ((call AWX_fnc_buildTypes) apply { _x select 0 }) select { ([_x, "enabled"] call AWX_fnc_buildTypeCfg) == 1 }] call AWX_fnc_log;
