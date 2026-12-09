class CfgPatches
{
	class WA_A3UE_Integration
	{
		name = "War Architect Antistasi AI to Fires Dry-Run Adapter";
		author = "War Architect";
		requiredVersion = 2.20;
		requiredAddons[] = {"A3A_core", "A3A_events", "A3A_gui", "A3UE_ai", "WA_A3UE_Fires"};
		units[] = {};
		weapons[] = {};
		version = "0.1.0";
	};
};

class CfgFunctions
{
	class WA_A3UE_Integration
	{
		tag = "WA_A3UE_Integration";
		class DryRun
		{
			file = "\x\wa_a3ue\addons\integration\functions";
			class planIntentFireDryRun {};
			class planAcceptedIntentFireDryRun {};
		};
		class Setup
		{
			file = "\x\wa_a3ue\addons\integration\functions\Setup";
			class setupImporterInit { postInit = 1; };
			class setupGetTransportDbName {};
			class setupImporterAttachButton {};
			class setupImporterRequest {};
			class setupImporterRequestServer {};
			class setupImporterAckServer {};
			class setupImporterDeliver {};
			class setupValidateCampaignPackage {};
		};
	};
};

class CfgRemoteExec
{
	class Functions
	{
		class WA_A3UE_Integration_fnc_setupImporterRequestServer { allowedTargets = 2; jip = 0; };
		class WA_A3UE_Integration_fnc_setupImporterAckServer { allowedTargets = 2; jip = 0; };
		class WA_A3UE_Integration_fnc_setupImporterDeliver { allowedTargets = 1; jip = 0; };
	};
};
