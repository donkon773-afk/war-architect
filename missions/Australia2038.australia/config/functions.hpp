class CfgFunctions
{
    class A38
    {
        tag = "A38";
        class core
        {
            file = "functions\core";
            class log {};
            class serverInit {};
            class serverLoop {};
            class handleEvents {};
            class endCampaign {};
        };
        class world
        {
            file = "functions\world";
            class campaignBuild {};
            class baseCreate {};
        };
        class strategicAI
        {
            file = "functions\strategicAI";
            class strategicDecide {};
            class strategicTick {};
        };
        class operationalAI
        {
            file = "functions\operationalAI";
            class applyOrders {};
        };
        class tacticalAI
        {
            file = "functions\tacticalAI";
            class activationTick {};
            class physSpawn {};
            class physHandoff {};
            class physSync {};
            class physDespawn {};
            class physOrders {};
            class groupOrders {};
            class activityPlan {};
            class activityTick {};
            class roadMarch {};
        };
        class factions
        {
            file = "functions\factions";
            class factionsResolve {};
        };
        class simulation
        {
            file = "functions\simulation";
            class formPower {};
            class combatResolve {};
            class controlStep {};
            class moveStep {};
        };
        class logistics
        {
            file = "functions\logistics";
            class supplyStep {};
            class arrivalsStep {};
            class infraStep {};
            class hasAirfield {};
        };
        class intelligence
        {
            file = "functions\intelligence";
            class intelStep {};
        };
        class politics
        {
            file = "functions\politics";
            class politicsStep {};
            class eventsEvaluate {};
            class effectsApply {};
            class outcomeCheck {};
            class politicsTick {};
            class syncSides {};
        };
        class missions
        {
            file = "functions\missions";
            class operationsGenerate {};
            class operationsUpdate {};
            class operationsTick {};
            class opAction {};
            class convoyTruck {};
            class evidenceTick {};
            class evidenceAction {};
            class evidenceFound {};
        };
        class players
        {
            file = "functions\players";
            class zeusInit {};
            class zeusGrant {};
            class zeusClient {};
            class zeusOrder {};
            class rankOf {};
            class playerRecord {};
            class playerJoin {};
            class playerRestore {};
            class playersPublish {};
            class playerReward {};
            class playerNotify {};
            class playerService {};
            class playerCommand {};
            class playerBuy {};
            class spawnPlayerSquad {};
            class buyCatalog {};
            class shopCategory {};
            class playerMessage {};
            class walletGet {};
            class walletAdd {};
            class walletPublish {};
        };
        class civilians
        {
            file = "functions\civilians";
            class civiliansTick {};
        };
        class llm
        {
            file = "functions\llm";
            class llmCandidates {};
            class llmTick {};
        };
        class sofStory
        {
            file = "functions\sofStory";
            class sofOrigin {};
            class sofRoster {};
            class sofTeam {};
            class sofApply {};
            class sofSelect {};
            class sofChoose {};
            class sofClient {};
            class sofStoryInit {};
            class sofStoryPlan {};
            class sofStoryTick {};
            class sofSceneTick {};
            class sofInteract {};
        };
        class sofLogistics
        {
            file = "functions\sofLogistics";
            class sofLogisticsInit {};
            class sofLogisticsTick {};
            class sofLogisticsClient {};
            class sofLogisticsBuild {};
            class sofLogisticsTravel {};
            class sofLogisticsEffect {};
            class sofBuildCatalog {};
            class sofLogisticsSnapshot {};
        };
        class sofWorld
        {
            file = "functions\sofWorld";
            class sofWorldRules {};
            class sofWorldInit {};
            class sofWorldDisposition {};
            class sofWorldIntel {};
            class sofWorldTrust {};
            class sofWorldSpawn {};
            class sofWorldStrike {};
            class sofWorldTick {};
        };
        class sofRadio
        {
            file = "functions\sofRadio";
            class sofRadioInit {};
            class sofRadioTick {};
            class sofRadioParse {};
            class sofRadioResolve {};
            class sofRadioAction {};
            class sofRadioDispatch {};
            class sofRadioExecute {};
            class sofRadioKit {};
            class sofRadioClient {};
            class sofRadioOpen {};
            class sofRadioPanel {};
        };
        class sofAct
        {
            file = "functions\sofAct";
            class sofActPlan {};
            class sofActLines {};
            class sofActTexts {};
            class sofActChatter {};
            class sofActPrologue {};
            class sofActStep {};
            class sofActSchedule {};
            class sofActInit {};
            class sofActTick {};
            class sofActBeat {};
            class sofActClient {};
            class sofActDiary {};
            class sofActRoe {};
            class sofFreePlan {};
            class sofFreeTick {};
        };
        class sofAir
        {
            file = "functions\sofAir";
            class sofAirPlan {};
            class sofAirSpawn {};
            class sofAirTick {};
            class sofAirReveal {};
            class sofAirDown {};
        };
        class sofFlags
        {
            file = "functions\sofFlags";
            class flagInit {};
            class flagEnemies {};
            class flagTick {};
            class flagRaise {};
            class flagClient {};
        };
        class sofSupport
        {
            file = "functions\sofSupport";
            class supportCaps {};
            class supportBearing {};
            class supportFront {};
            class supportReact {};
            class supportDecide {};
            class supportValue {};
            class supportParse {};
            class supportLine {};
            class supportPoint {};
            class supportLink {};
            class supportLook {};
            class supportTrust {};
            class supportInit {};
            class supportTick {};
            class supportReport {};
            class supportRequest {};
            class supportFire {};
            class supportAir {};
            class supportGround {};
        };
        class sofOps
        {
            file = "functions\sofOps";
            class sofOpsScene {};
            class sofOpsEvac {};
            class sofOpsHold {};
            class sofOpsHunt {};
            class sofOpsCorridor {};
            class sofOpsGuards {};
            class sofOpsSpawn {};
        };
        class macs
        {
            file = "functions\macs";
            class macsInit {};
            class macsTick {};
            class macsDirective {};
            class macsEvent {};
            class macsRp {};
            class rpContext {};
            class macsDispatch {};
            class knownEnemies {};
            class radioSay {};
            class radioChunks {};
            class radioMarks {};
        };
        class persistence
        {
            file = "functions\persistence";
            class checksum {};
            class saveBuild {};
            class saveValidate {};
            class saveMigrate {};
            class save {};
            class load {};
            class resetCampaign {};
        };
        class interface
        {
            file = "functions\interface";
            class publish {};
            class briefing {};
            class clientLoop {};
            class showReport {};
            class hqActions {};
            class terminalTab {};
            class terminal {};
            class textEscape {};
            class terminalFill {};
            class terminalSelect {};
            class terminalButton {};
            class myRank {};
            class opTask {};
            class myFunds {};
        };
        class diagnostics
        {
            file = "functions\diagnostics";
            class diag {};
            class qaTick {};
        };
    };
};
