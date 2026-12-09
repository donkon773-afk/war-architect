class CfgPatches {
    class A3UE_ai {
        name = "A3UE AI Protocol (dry-run)";
        author = "War Architect";
        requiredVersion = 2.20;
        requiredAddons[] = {"A3A_core", "A3A_events", "cba_settings"};
        units[] = {};
        weapons[] = {};
        version = "0.1.0";
    };
};

class CfgFunctions {
    class A3UE {
        tag = "A3UE";
        class AI {
            file = "\x\wa_a3ue\addons\ai\functions";
            class aiRuntimeInit {postInit = 1;};
            class aiValidateIntent {};
            class aiAcceptIntent {};
            class aiGetAcceptedIntent {};
            class aiAcceptBridgeResponse {};
            class aiPollBridgeResponses {};
            class aiQueueBridgeRequest {};
            class aiBuildStrategicSnapshot {};
            class aiDispatchCounterAttack {};
            class aiReconcileCounterAttackDispatch {};
            class aiRunCounterAttack {};
            class aiCounterAttackAck {};
            class aiRollbackCounterAttack {};
            class aiTrimCounterAttackHistory {};
            class aiTrimCounterAttackRunnerLedger {};
            class aiRequestTacticalContacts {};
            class aiCollectTacticalContacts {};
            class aiAcceptTacticalContacts {};
            class aiBuildTacticalSnapshot {};
            class aiScheduleTacticalContacts {};
        };
    };
};

class CfgRemoteExec {
    class Functions {
        class A3UE_fnc_aiCollectTacticalContacts {allowedTargets = 1; jip = 0;};
        class A3UE_fnc_aiAcceptTacticalContacts {allowedTargets = 2; jip = 0;};
        class A3UE_fnc_aiRunCounterAttack {allowedTargets = 0; jip = 0;};
        class A3UE_fnc_aiCounterAttackAck {allowedTargets = 2; jip = 0;};
    };
};
