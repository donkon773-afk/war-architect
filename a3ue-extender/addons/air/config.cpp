class CfgPatches
{
	class WA_A3UE_Air
	{
		name = "War Architect Antistasi Ultimate Air Adapter";
		author = "War Architect";
		requiredVersion = 2.20;
		requiredAddons[] = {"A3A_core", "A3A_events", "A3A_ultimate"};
		units[] = {};
		weapons[] = {};
	};
};

class CfgFunctions
{
	class WA_A3UE_Air
	{
		tag = "WA_A3UE_Air";
		class Adapter
		{
			file = "\x\wa_a3ue\addons\air\functions";
			class getMissileProfile {};
			class buildRadarCoverageObservation {};
			class checkRadarCoverageSampleRate {};
			class getRadarTemplateClasses {};
			class onAIVehicleInit {};
			class onRadarPairAIVehInit {};
			class onRadarPairLocationSpawned {};
			class planEnemyLongRangeSortie {};
			class inspectAircraftClasses {};
			class extractFactionAircraft {};
			class inspectFactionAircraft {};
			class queryRadarCoverageObservation {};
			class queryPhysicalDefenceAssets {};
			class pruneRadarCoverageSampleTicks {};
			class registerAIVehicleInitAdapter { postInit = 1; };
			class registerRadarPairObserver { postInit = 1; };
			class reconcileRadarPairs {};
			class resolveRadarTemplateRole {};
			class sampleRadarPairSensors {};
			class shouldLogSensorSummary {};
			class summarizeSensorContactRows {};
			class validateLinkedRadarDryRun {};
		};
	};
};
