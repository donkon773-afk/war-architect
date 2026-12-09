/*
    AWX_fnc_serverStart  (server, scheduled)
    Runs once after A3U server init (CBA event A3A_event_serverInitDone,
    raised in fn_initServer.sqf:315; registered by AWX_fnc_postInit).
*/
if (!isServer) exitWith {};
if !(isClass (missionConfigFile >> "CfgWarArchitectAWX")) exitWith {};
if (!isNil "AWX_serverStarted") exitWith {};
AWX_serverStarted = true;

AWX_playerSideName = toLowerANSI (["playerSide", "rebels"] call AWX_fnc_cfg);
if !(AWX_playerSideName in ["occupants", "invaders"]) then { AWX_playerSideName = "rebels" };
publicVariable "AWX_playerSideName";

call AWX_fnc_applyDoctrine;
// Strategic weapons and neural air defence (CfgWarArchitectAWX >> Strategic, doc section 5b)
call AWX_fnc_stratInit;

// Elapsed scenario time: restore for a loaded campaign, 0 for a new one
[] call AWX_fnc_elapsed;
[] spawn AWX_fnc_conditionsLoop;

if (AWX_playerSideName != "rebels") then {
    // The rebel commander must be a rebel; drop an occupant/invader setup admin
    if (!isNil "theBoss" && {!isNull theBoss} && {side group theBoss != teamPlayer}) then {
        ["serverStart: %1 is not a rebel, re-electing commander", name theBoss] call AWX_fnc_log;
        [] call A3A_fnc_assignBossIfNone;       // AWX branch elects a rebel or clears theBoss
    };
    ["init"] call AWX_fnc_playerTasks;
    [] spawn AWX_fnc_forcedSpawnLoop;
    // Base building, drop points and flag capture (CfgWarArchitectAWX >> Build, doc section 5c)
    call AWX_fnc_buildInit;
    // Officer NPC with missions (CfgWarArchitectAWX >> Missions, doc section 5g)
    call AWX_fnc_missionInit;
    // Three-tier command of the rebel AI: Overlord -> Luna -> Jev (CfgWarArchitectAWX >> ThreeTier, doc section 5g)
    call AWX_fnc_cmdInit;
};

// Contract: the rebel AI commander is active only when humans play another side
if (([["RebelAI", "enabled"], 0] call AWX_fnc_cfg) == 1) then {
    if (AWX_playerSideName != "rebels") then {
        [] spawn AWX_fnc_rebelAILoop;
    } else {
        ["serverStart: RebelAI.enabled = 1 ignored because playerSide = rebels"] call AWX_fnc_log;
    };
};

AWX_serverReady = true; publicVariable "AWX_serverReady";
["serverStart done (playerSide %1, rebel AI %2)", AWX_playerSideName, [["RebelAI", "enabled"], 0] call AWX_fnc_cfg] call AWX_fnc_log;
