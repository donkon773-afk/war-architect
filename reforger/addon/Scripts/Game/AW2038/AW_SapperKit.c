// RHS MARSOC has no sapper role. A new-world MARSOC rifleman in the sapper slot
// receives the demolition kit of vanilla Character_US_Sapper.et (prefab IDs
// read from that installed prefab): ALICE medium backpack, five M112 blocks,
// an M34 blasting machine and a repair wrench. Saved squads are not changed;
// once applied, the kit is ordinary saved equipment.
class AW_SapperKit
{
	static const ResourceName BACKPACK = "{5C5C6EE05EE2FF1A}Prefabs/Items/Equipment/Backpacks/Backpack_ALICE_Medium_assembled.et";
	static const ResourceName DEMO = "{33CBDE73AB48172A}Prefabs/Weapons/Explosives/DemoBlock_M112/DemoBlock_M112.et";
	static const ResourceName DETONATOR = "{CE0AF733722B3978}Prefabs/Items/Equipment/Detonators/BlastingMachine_M34/BlastingMachine_M34.et";
	static const ResourceName WRENCH = "{33B2DFDCD0EBA3DB}Prefabs/Items/Equipment/Kits/RepairKit_01/RepairKit_01_wrench.et";
	static const int DEMO_COUNT = 5;

	static bool Available()
	{
		array<ResourceName> prefabs = {BACKPACK, DEMO, DETONATOR, WRENCH};
		foreach (ResourceName prefab : prefabs)
		{
			Resource resource = Resource.Load(prefab);
			if (!resource || !resource.IsValid()) return false;
		}
		return true;
	}
	protected static SCR_InventoryStorageManagerComponent Manager(IEntity soldier)
	{
		if (!soldier) return null;
		return SCR_InventoryStorageManagerComponent.Cast(soldier.FindComponent(SCR_InventoryStorageManagerComponent));
	}
	static int Count(IEntity soldier, ResourceName prefab)
	{
		SCR_InventoryStorageManagerComponent manager = Manager(soldier);
		if (!manager) return 0;
		array<IEntity> items = {};
		manager.GetItems(items);
		string guid = prefab;
		guid = guid.Substring(0, 18);
		int count;
		foreach (IEntity item : items)
		{
			if (!item || !item.GetPrefabData()) continue;
			string name = item.GetPrefabData().GetPrefabName();
			if (name.StartsWith(guid)) count++;
		}
		return count;
	}
	static bool IsComplete(IEntity soldier)
	{
		return Count(soldier, BACKPACK) >= 1 && Count(soldier, DEMO) >= DEMO_COUNT && Count(soldier, DETONATOR) >= 1 && Count(soldier, WRENCH) >= 1;
	}
	// Stage 1: the backpack must be equipped before the blocks can use it.
	static bool EquipBackpack(IEntity soldier)
	{
		SCR_InventoryStorageManagerComponent manager = Manager(soldier);
		if (!manager || !manager.GetCharacterStorage()) return false;
		if (Count(soldier, BACKPACK) > 0) return true;
		EntitySpawnParams spawn = new EntitySpawnParams(); spawn.TransformMode = ETransformMode.WORLD; spawn.Transform[3] = soldier.GetOrigin();
		IEntity backpack = GetGame().SpawnEntityPrefab(Resource.Load(BACKPACK), GetGame().GetWorld(), spawn);
		if (!backpack) return false;
		if (manager.EquipAny(manager.GetCharacterStorage(), backpack)) return true;
		SCR_EntityHelper.DeleteEntityAndChildren(backpack);
		return false;
	}
	// Stage 2: idempotent top-up; only missing pieces are spawned.
	static void AddItems(IEntity soldier)
	{
		SCR_InventoryStorageManagerComponent manager = Manager(soldier);
		if (!manager) return;
		for (int i = Count(soldier, DEMO); i < DEMO_COUNT; i++) manager.TrySpawnPrefabToStorage(DEMO);
		if (Count(soldier, DETONATOR) < 1) manager.TrySpawnPrefabToStorage(DETONATOR);
		if (Count(soldier, WRENCH) < 1) manager.TrySpawnPrefabToStorage(WRENCH);
	}
}
