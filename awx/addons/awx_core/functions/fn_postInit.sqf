/*
    AWX_fnc_postInit  (CfgFunctions postInit = 1, every machine)
    Does nothing unless the mission defines class CfgWarArchitectAWX.

    Server: registers AWX_fnc_serverStart on the A3U "server init done" event
            (fn_initServer.sqf:315, A3A_fnc_onServerInitDone).
    Client: starts AWX_fnc_playerFactionInit (player-as-faction variant only) and
            AWX_fnc_stratPlayer (strategic strike actions, Strategic.playerStrikes = 1).
    Headless client: AWX_fnc_stratInit after the server is ready (air defence and
            artillery loops for vehicles local to the headless client).

    AWX_fnc_prelude is NOT started here: the generated initServer.sqf calls it
    explicitly before A3A_fnc_initServer, so it always runs first.
*/
if !(isClass (missionConfigFile >> "CfgWarArchitectAWX")) exitWith {};

AWX_version = "0.4.0";
["postInit: scenario %1 rev %2, playerSide %3",
    ["scenarioId", ""] call AWX_fnc_cfg,
    ["revision", 0] call AWX_fnc_cfg,
    ["playerSide", "rebels"] call AWX_fnc_cfg] call AWX_fnc_log;

if (isServer) then {
    if (isNil "A3A_fnc_onServerInitDone") then {
        // Fallback: poll the public flag set right before the event (fn_initServer.sqf:310)
        [] spawn {
            waitUntil { sleep 1; !isNil "serverInitDone" };
            [] spawn AWX_fnc_serverStart;
        };
    } else {
        [{ [] spawn AWX_fnc_serverStart }] call A3A_fnc_onServerInitDone;
    };
};

if (hasInterface) then {
    // A3U's setup dialog must not stay open when the scenario starts the game (autoStart = 1)
    [] spawn AWX_fnc_setupGuard;
    [] spawn AWX_fnc_playerFactionInit;
    [] spawn AWX_fnc_stratPlayer;
    // Base building and flag capture (Build.enabled = 1, player-as-faction only)
    [] spawn AWX_fnc_buildPlayer;
    [] spawn AWX_fnc_buildCapture;
};

if (!isServer && {!hasInterface}) then {
    [] spawn {
        waitUntil { sleep 2; !isNil "AWX_serverReady" };
        call AWX_fnc_stratInit;
    };
};
