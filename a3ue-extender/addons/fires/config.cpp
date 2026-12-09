class CfgPatches
{
	class WA_A3UE_Fires
	{
		name = "War Architect Antistasi Ultimate Fire Contract";
		author = "War Architect";
		requiredVersion = 2.20;
		requiredAddons[] = {"A3A_core", "A3A_events", "A3A_ultimate"};
		units[] = {};
		weapons[] = {};
	};
};

class CfgFunctions
{
	class WA_A3UE_Fires
	{
		tag = "WA_A3UE_Fires";
		class Contract
		{
			file = "\x\wa_a3ue\addons\fires\functions";
			class buildServerSnapshot {};
			class summarizeArtilleryAmmo {};
			class inspectArtilleryCandidates {};
			class planFireTask {};
			class registerArtilleryObserver { postInit = 1; };
			class validateFireTask {};
			class validateNoFireZoneSnapshot {};
		};
	};
};
