// War Architect - Antistasi Architect (AWX), core addon.
// Reads only missionConfigFile >> "CfgWarArchitectAWX". Without that class every
// overridden A3U function runs its unmodified v12.0.3 body.

class CfgPatches {
    class awx_core {
        name = "War Architect - Antistasi Architect (core)";
        author = "War Architect";
        requiredVersion = 2.20;
        requiredAddons[] = {"A3A_core", "A3A_maps", "A3A_ultimate", "A3A_events", "A3A_gui", "cba_main"};
        units[] = {};
        weapons[] = {};
        version = "0.4.0";
    };
};

class CfgFunctions {
    // New AWX functions
    class AWX {
        tag = "AWX";
        class Core {
            file = "\x\wa_awx\addons\awx_core\functions";
            class postInit {postInit = 1;};
            class cfg {};
            class log {};
            class sideFromName {};
            class playerSideValue {};
            class zoneType {};
            class doctrine {};
            class prelude {};
            class autoStart {};
            class setupGuard {};
            class serverStart {};
            class initGarrisonsAWX {};
            class nativeCheck {};
            class nativeState {};
            class evaluateOutcome {};
            class conditionsLoop {};
            class elapsed {};
            class endMission {};
            class objectiveText {};
            class applyDoctrine {};
            class chooseAttackAWX {};
            class zoneCheckDecide {};
            class rebelAICanCapture {};
            class tierCheckAWX {};
            class assignBossAWX {};
            class isPlayerFactionUnit {};
            class playerFactionInit {};
            class playerFactionLoadout {};
            class playerFactionRespawn {};
            class forcedSpawnLoop {};
            class rebelAILoop {};
            class rebelAITarget {};
            class rebelAISpawnSquad {};
            class playerTasks {};
        };
        // Strategic weapons and neural air defence (CfgWarArchitectAWX >> Strategic)
        class Strategic {
            file = "\x\wa_awx\addons\awx_core\functions\strategic";
            class stratCfg {};
            class stratEnabled {};
            class stratClass {};
            class stratInit {};
            class stratApply {};
            class adIFF {};
            class adClass {};
            class adGate {};
            class missileRange {};
            class adFuse {};
            class adAhead {};
            class cmChance {};
            class missileCompatible {};
            class missileGate {};
            class adInitVehicle {};
            class adFired {};
            class adGuide {};
            class adCountermeasure {};
            class adEngage {};
            class adLoop {};
            class cruiseTrack {};
            class stratGuide {};
            class stratMissile {};
            class stratFired {};
            class stratGate {};
            class stratTargets {};
            class stratRequest {};
            class stratTu95 {};
            class stratLaunch {};
            class stratLoop {};
            class artyGate {};
            class artyLoop {};
            class stratPlayer {};
            class stratTarget {};
        };
        // Player-as-faction base building, capture and drop points (CfgWarArchitectAWX >> Build)
        class Build {
            file = "\x\wa_awx\addons\awx_core\functions\build";
            class buildTypes {};
            class buildTypeCfg {};
            class buildLabel {};
            class buildReason {};
            class buildGate {};
            class produceGate {};
            class dropGate {};
            class captureGate {};
            class buildPool {};
            class buildHostileDist {};
            class buildAreas {};
            class buildKeyClass {};
            class buildInfo {};
            class buildCatalog {};
            class buildInit {};
            class buildPublish {};
            class buildMarker {};
            class buildRequest {};
            class buildSiteActions {};
            class buildComplete {};
            class buildFinish {};
            class buildSpawn {};
            class buildRemove {};
            class buildSave {};
            class buildProduce {};
            class buildDeliver {};
            class buildLoop {};
            class dropMarker {};
            class dropRequest {};
            class dropUse {};
            class buildJump {};
            class buildSpotted {};
            class captureRequest {};
            class buildCapture {};
            class buildCaptureDo {};
            class buildPick {};
            class buildPlace {};
            class buildMenu {};
            class buildOrder {};
            class buildHub {};
            class buildObjActions {};
            class buildPlayer {};
        };
        // Officer NPC with missions (CfgWarArchitectAWX >> Missions)
        class Missions {
            file = "\x\wa_awx\addons\awx_core\functions\missions";
            class missionAbandon {};
            class missionAccept {};
            class missionCheck {};
            class missionDesc {};
            class missionFinish {};
            class missionGate {};
            class missionGenerate {};
            class missionInit {};
            class missionKey {};
            class missionKilled {};
            class missionLabel {};
            class missionLoop {};
            class missionNpc {};
            class missionNpcActions {};
            class missionOffers {};
            class missionProgress {};
            class missionRadius {};
            class missionReward {};
            class missionShow {};
            class missionTargets {};
            class missionTypeCfg {};
            class missionTypes {};
        };
        // Three-tier command of the rebel AI: Overlord - Luna - Jev (CfgWarArchitectAWX >> ThreeTier)
        class Command {
            file = "\x\wa_awx\addons\awx_core\functions\command";
            class cmdInit {};
            class cmdObjectives {};
            class cmdRegister {};
            class cmdScore {};
        };
    };

    // Overrides of A3U v12.0.3 functions. Class names and categories match
    // x\A3A\addons\core\CfgFunctions.hpp so the entries merge and only "file" changes.
    class A3A {
        class Base {
            class checkWinCondition { file = "\x\wa_awx\addons\awx_core\functions\overrides\fn_checkWinCondition.sqf"; };
            class checkLossCondition { file = "\x\wa_awx\addons\awx_core\functions\overrides\fn_checkLossCondition.sqf"; };
            class chooseAttack { file = "\x\wa_awx\addons\awx_core\functions\overrides\fn_chooseAttack.sqf"; };
            class zoneCheck { file = "\x\wa_awx\addons\awx_core\functions\overrides\fn_zoneCheck.sqf"; };
        };
        class init {
            class initGarrisons { file = "\x\wa_awx\addons\awx_core\functions\overrides\fn_initGarrisons.sqf"; };
        };
        class OrgPlayers {
            class assignBossIfNone { file = "\x\wa_awx\addons\awx_core\functions\overrides\fn_assignBossIfNone.sqf"; };
            class tierCheck { file = "\x\wa_awx\addons\awx_core\functions\overrides\fn_tierCheck.sqf"; };
        };
        class proxy {
            class onPlayerRespawn { file = "\x\wa_awx\addons\awx_core\functions\overrides\fn_onPlayerRespawn.sqf"; };
        };
    };
};
