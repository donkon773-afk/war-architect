// Explicit opt-in, isolated-profile mod compatibility matrix. No model calls.
class AW_ModEquipmentCase : JsonApiStruct
{
	string id; string prefab; string kind; string weaponPrefab; string attachmentPrefab;
	// JsonApiStruct may leave a float initializer untouched for integer JSON 0.
	// Zero default keeps the explicit empty-tank case exact.
	int rounds = 11; float fuelFraction;
	bool requireAmmo = true; bool requireFuel; bool requireSmoke;
	void AW_ModEquipmentCase() { RegV("id"); RegV("prefab"); RegV("kind"); RegV("weaponPrefab"); RegV("attachmentPrefab"); RegV("rounds"); RegV("fuelFraction"); RegV("requireAmmo"); RegV("requireFuel"); RegV("requireSmoke"); }
}
class AW_ModEquipmentOptions : JsonApiStruct
{
	bool enabled; string mode;
	ref array<ref AW_ModEquipmentCase> cases = {};
	void AW_ModEquipmentOptions() { RegV("enabled"); RegV("mode"); RegV("cases"); }
}
class AW_ModEquipmentRecord : JsonApiStruct
{
	string worldId; string prefab; string kind; string name;
	ref AW_EquipmentData equipment = new AW_EquipmentData();
	void AW_ModEquipmentRecord() { RegV("worldId"); RegV("prefab"); RegV("kind"); RegV("name"); RegV("equipment"); }
}
class AW_ModEquipmentProofCase : JsonApiStruct
{
	ref AW_ModEquipmentCase test = new AW_ModEquipmentCase();
	string worldId; int changedMagazines; int changedRocketBarrels; int changedCustomProjectiles; int changedFuelNodes;
	int observedFuelNodes; int observedMuzzles;
	int observedSmokeComponents; int initialSmokeCharges; int finalSmokeCharges; int changedSmokeCharges;
	void AW_ModEquipmentProofCase() { RegV("test"); RegV("worldId"); RegV("changedMagazines"); RegV("changedRocketBarrels"); RegV("changedCustomProjectiles"); RegV("changedFuelNodes"); RegV("observedFuelNodes"); RegV("observedMuzzles"); RegV("observedSmokeComponents"); RegV("initialSmokeCharges"); RegV("finalSmokeCharges"); RegV("changedSmokeCharges"); }
}
class AW_ModEquipmentProof : JsonApiStruct
{
	int revision;
	ref AW_EquipmentData player = new AW_EquipmentData();
	ref array<ref AW_ModEquipmentProofCase> cases = {};
	ref array<ref AW_ModEquipmentRecord> records = {};
	void AW_ModEquipmentProof() { RegV("revision"); RegV("player"); RegV("cases"); RegV("records"); }
}

class AW_ModEquipmentSmoke
{
	static ref AW_ModEquipmentSmoke s_Instance;
	protected ref AW_ModEquipmentOptions m_Options;
	protected ref AW_ModEquipmentProof m_Proof;
	protected ref array<IEntity> m_CaseEntities = {};
	protected ref array<IEntity> m_Replacements = {};
	protected int m_LastFixtureReloadTick = -100;
	protected int m_Ticks;
	protected int m_Stage;
	protected int m_StageTick;
	protected int m_PreSaveCount;
	protected bool m_Stopped;

	static void Start()
	{
		if (s_Instance || !FileIO.FileExists("$profile:AW2038-mod-equipment.json")) return;
		AW_ModEquipmentOptions options = new AW_ModEquipmentOptions();
		if (!options.LoadFromFile("$profile:AW2038-mod-equipment.json") || !options.enabled) return;
		s_Instance = new AW_ModEquipmentSmoke(); s_Instance.m_Options = options;
		s_Instance.m_Proof = new AW_ModEquipmentProof();
		if (!s_Instance.ValidateOptions()) return;
		GetGame().GetCallqueue().CallLater(s_Instance.Tick, 1000, true);
		Print("[AW2038_MOD] matrix enabled mode=" + options.mode + " cases=" + options.cases.Count().ToString());
	}
	static void Stop()
	{
		if (s_Instance && GetGame()) GetGame().GetCallqueue().Remove(s_Instance.Tick);
		s_Instance = null;
	}
	protected bool Fail(string reason)
	{
		m_Stopped = true;
		Print("[AW2038_MOD] FAIL " + m_Options.mode + ": " + reason, LogLevel.ERROR);
		if (GetGame()) GetGame().GetCallqueue().Remove(Tick);
		return false;
	}
	protected bool ValidateOptions()
	{
		if (m_Options.mode != "write" && m_Options.mode != "read") return Fail("expected mode write/read");
		if (m_Options.cases.IsEmpty() || m_Options.cases.Count() > 16) return Fail("case count must be 1..16");
		array<string> ids = {};
		foreach (AW_ModEquipmentCase test : m_Options.cases)
		{
			if (!test || test.id.IsEmpty() || test.id.Length() > 80 || ids.Contains(test.id)) return Fail("invalid/duplicate case ID");
			if (test.kind != "character" && test.kind != "vehicle") return Fail(test.id + " invalid kind");
			if (test.kind != "character" && (!test.weaponPrefab.IsEmpty() || !test.attachmentPrefab.IsEmpty())) return Fail(test.id + " loadout replacement is for character cases only");
			if (!test.attachmentPrefab.IsEmpty() && test.weaponPrefab.IsEmpty()) return Fail(test.id + " attachment needs an explicit replacement weapon");
			if (test.prefab.IsEmpty() || test.rounds < 0 || test.fuelFraction < 0 || test.fuelFraction > 1) return Fail(test.id + " invalid mutation parameters");
			ids.Insert(test.id);
		}
		return true;
	}
	protected AW_WorldTracked TrackedId(string id)
	{
		foreach (AW_WorldTracked tracked : AW_WorldStore.s_Instance.objects)
			if (tracked.data && tracked.data.id == id) return tracked;
		return null;
	}
	protected AW_WorldTracked TrackedEntity(IEntity entity)
	{
		foreach (AW_WorldTracked tracked : AW_WorldStore.s_Instance.objects)
			if (entity && tracked.entity == entity) return tracked;
		return null;
	}
	protected bool VerifyCaseOwners(bool requireProofRecord)
	{
		foreach (AW_ModEquipmentProofCase testCase : m_Proof.cases)
		{
			AW_WorldTracked tracked = TrackedId(testCase.worldId);
			if (!tracked || !tracked.data || !tracked.data.alive || !tracked.entity) return Fail(testCase.test.id + " case owner is missing or no longer alive");
			DamageManagerComponent damage = DamageManagerComponent.Cast(tracked.entity.FindComponent(DamageManagerComponent));
			if (damage && damage.IsDestroyed()) return Fail(testCase.test.id + " case owner was destroyed");
			if (tracked.data.prefab != testCase.test.prefab || AW_EquipmentState.Prefab(tracked.entity) != testCase.test.prefab) return Fail(testCase.test.id + " case owner prefab identity changed");
			if (!requireProofRecord) continue;
			AW_ModEquipmentRecord saved;
			foreach (AW_ModEquipmentRecord candidate : m_Proof.records)
				if (candidate.worldId == testCase.worldId) { saved = candidate; break; }
			if (!saved || !saved.equipment || !saved.equipment.captured) return Fail(testCase.test.id + " case equipment was omitted from the saved proof");
			if (!tracked.data.equipment || !tracked.data.equipment.captured) return Fail(testCase.test.id + " case equipment was omitted from the world snapshot");
		}
		return true;
	}

	// Observability deliberately uses the native BASE class and the whole owned
	// entity hierarchy. It can expose a mod tank missed by the production adapter.
	static void ObserveFuelManagers(IEntity entity, out array<FuelManagerComponent> managers, int depth = 0)
	{
		if (!entity || depth > 16 || managers.Count() > 64) return;
		if (depth > 0 && entity.FindComponent(CharacterControllerComponent)) return;
		array<Managed> components = {}; entity.FindComponents(FuelManagerComponent, components);
		foreach (Managed component : components)
		{
			FuelManagerComponent manager = FuelManagerComponent.Cast(component);
			if (manager && !managers.Contains(manager))
			{
				managers.Insert(manager);
				Print("[AW2038_MOD] observed fuel owner=" + AW_EquipmentState.Prefab(entity) + " depth=" + depth.ToString());
			}
		}
		IEntity child = entity.GetChildren();
		while (child) { ObserveFuelManagers(child, managers, depth + 1); child = child.GetSibling(); }
	}

	protected IEntity InsertWeaponPart(IEntity character, IEntity weapon, ResourceName prefab)
	{
		Resource resource = Resource.Load(prefab);
		if (!resource || !resource.IsValid()) return null;
		EntitySpawnParams spawn = new EntitySpawnParams(); spawn.TransformMode = ETransformMode.WORLD; spawn.Transform[3] = character.GetOrigin();
		IEntity part = GetGame().SpawnEntityPrefab(resource, GetGame().GetWorld(), spawn);
		if (!part) return null;
		InventoryStorageManagerComponent manager = InventoryStorageManagerComponent.Cast(character.FindComponent(InventoryStorageManagerComponent));
		array<BaseInventoryStorageComponent> storages = {}; AW_EquipmentState.OwnerStorages(weapon, storages);
		foreach (BaseInventoryStorageComponent storage : storages)
		{
			if (!manager.CanInsertItemInStorage(part, storage)) continue;
			manager.TryInsertItemInStorage(part, storage);
			InventoryItemComponent item = InventoryItemComponent.Cast(part.FindComponent(InventoryItemComponent));
			if (item && item.GetParentSlot() && item.GetParentSlot().GetStorage() == storage) return part;
		}
		SCR_EntityHelper.DeleteEntityAndChildren(part);
		return null;
	}
	protected bool ReplaceWeapon(IEntity character, AW_ModEquipmentCase test, out IEntity replacement)
	{
		if (test.weaponPrefab.IsEmpty()) return true;
		BaseWeaponManagerComponent weapons = BaseWeaponManagerComponent.Cast(character.FindComponent(BaseWeaponManagerComponent));
		if (!weapons || !weapons.GetCurrentWeapon()) return Fail(test.id + " replacement requires a current primary weapon");
		IEntity previous = weapons.GetCurrentWeapon().GetOwner();
		InventoryItemComponent old = InventoryItemComponent.Cast(previous.FindComponent(InventoryItemComponent));
		if (!old || !old.GetParentSlot()) return Fail(test.id + " original primary has no inventory slot");
		BaseInventoryStorageComponent storage = old.GetParentSlot().GetStorage(); int slotId = old.GetParentSlot().GetID();
		Resource resource = Resource.Load(test.weaponPrefab);
		if (!resource || !resource.IsValid()) return Fail(test.id + " replacement prefab unavailable");
		EntitySpawnParams spawn = new EntitySpawnParams(); spawn.TransformMode = ETransformMode.WORLD; spawn.Transform[3] = character.GetOrigin();
		replacement = GetGame().SpawnEntityPrefab(resource, GetGame().GetWorld(), spawn);
		if (!replacement || !replacement.FindComponent(BaseWeaponComponent)) return Fail(test.id + " replacement is not a weapon");
		SCR_EntityHelper.DeleteEntityAndChildren(previous);
		InventoryStorageManagerComponent manager = InventoryStorageManagerComponent.Cast(character.FindComponent(InventoryStorageManagerComponent));
		manager.TryInsertItemInStorage(replacement, storage, slotId);
		InventoryItemComponent inserted = InventoryItemComponent.Cast(replacement.FindComponent(InventoryItemComponent));
		if (!inserted || !inserted.GetParentSlot() || inserted.GetParentSlot().GetStorage() != storage) return Fail(test.id + " replacement weapon insertion did not commit");
		if (!test.attachmentPrefab.IsEmpty() && !InsertWeaponPart(character, replacement, test.attachmentPrefab)) return Fail(test.id + " requested attachment could not be installed");
		BaseWeaponComponent weapon = BaseWeaponComponent.Cast(replacement.FindComponent(BaseWeaponComponent));
		array<BaseMuzzleComponent> muzzles = {}; weapon.GetMuzzlesList(muzzles);
		if (muzzles.IsEmpty()) return Fail(test.id + " replacement has no muzzle");
		if (!muzzles[0].GetMagazine() && !InsertWeaponPart(character, replacement, muzzles[0].GetDefaultMagazineOrProjectileName())) return Fail(test.id + " replacement primary magazine could not be installed");
		CharacterControllerComponent controller = CharacterControllerComponent.Cast(character.FindComponent(CharacterControllerComponent));
		controller.TryEquipRightHandItem(replacement, EEquipItemType.EEquipTypeWeapon, true);
		Print("[AW2038_MOD] replacement " + test.id + " weapon=" + test.weaponPrefab + " attachment=" + test.attachmentPrefab);
		return true;
	}
	protected bool ReplacementsReady()
	{
		for (int i = 0; i < m_Replacements.Count(); i++)
		{
			IEntity item = m_Replacements[i]; if (!item) continue;
			CharacterControllerComponent controller = CharacterControllerComponent.Cast(m_CaseEntities[i].FindComponent(CharacterControllerComponent));
			BaseWeaponComponent weapon = BaseWeaponComponent.Cast(item.FindComponent(BaseWeaponComponent));
			if (controller.IsChangingItem() || controller.IsReloading()) return false;
			if (controller.GetWeaponManagerComponent().GetCurrentWeapon() != weapon) { controller.TryEquipRightHandItem(item, EEquipItemType.EEquipTypeWeapon, true); return false; }
			array<BaseMuzzleComponent> muzzles = {}; weapon.GetMuzzlesList(muzzles);
			if (weapon.GetCurrentMuzzle() != muzzles[0]) { controller.SetMuzzle(0); return false; }
			if (!muzzles[0].IsBarrelChambered(0))
			{
				if (m_Ticks - m_LastFixtureReloadTick >= 5) { controller.ReloadWeapon(); m_LastFixtureReloadTick = m_Ticks; }
				return false;
			}
		}
		return true;
	}

	protected bool MutateCase(IEntity owner, AW_ModEquipmentProofCase proof)
	{
		AW_ModEquipmentCase test = proof.test;
		if (!owner) return Fail(test.id + " owner disappeared");
		DamageManagerComponent damage = DamageManagerComponent.Cast(owner.FindComponent(DamageManagerComponent));
		if (damage && damage.IsDestroyed()) return Fail(test.id + " owner was destroyed before mutation");
		AIControlComponent control = AIControlComponent.Cast(owner.FindComponent(AIControlComponent));
		if (control) control.DeactivateAI();
		array<BaseWeaponComponent> weapons = {}; AW_EquipmentState.CollectWeapons(owner, weapons);
		array<BaseMagazineComponent> mutated = {};
		foreach (BaseWeaponComponent weapon : weapons)
		{
			array<BaseMuzzleComponent> muzzles = {}; weapon.GetMuzzlesList(muzzles);
			foreach (BaseMuzzleComponent muzzle : muzzles)
			{
				proof.observedMuzzles++;
				BaseMagazineComponent magazine = muzzle.GetMagazine();
				Print("[AW2038_MOD] " + test.id + " muzzle=" + muzzle.Type().ToString() + " ammo=" + muzzle.GetAmmoCount().ToString() + " magazine=" + (magazine != null).ToString() + " barrels=" + muzzle.GetBarrelsCount().ToString());
				// A rocket ejector also exposes the CURRENT rocket as a one-round
				// magazine. Mutate actual barrels before considering magazine APIs.
				RocketEjectorMuzzleComponent launcher = RocketEjectorMuzzleComponent.Cast(muzzle);
				if (launcher)
				{
					int keep = Math.Min(test.rounds, muzzle.GetAmmoCount());
					for (int barrel = muzzle.GetBarrelsCount() - 1; barrel >= 0 && muzzle.GetAmmoCount() > keep; barrel--)
					{
						if (!launcher.GetBarrelProjectile(barrel)) continue;
						launcher.UnloadBarrel(barrel); proof.changedRocketBarrels++;
					}
					if (muzzle.GetAmmoCount() != keep) return Fail(test.id + " native rocket barrel mutation did not commit");
					Print("[AW2038_MOD] " + test.id + " actual rockets remaining=" + muzzle.GetAmmoCount().ToString());
					continue;
				}
				if (magazine && !mutated.Contains(magazine))
				{
					int before = magazine.GetAmmoCount();
					int target = Math.Min(test.rounds, magazine.GetMaxAmmoCount());
					magazine.SetAmmoCount(target);
					if (magazine.GetAmmoCount() != target) return Fail(test.id + " native magazine setter did not commit");
					if (before != target) proof.changedMagazines++;
					mutated.Insert(magazine);
				}
			}
		}
		array<IEntity> items = {}; AW_EquipmentState.AllInventoryItems(owner, items);
		foreach (IEntity item : items)
		{
			if (!item) continue;
			BaseMagazineComponent spare = BaseMagazineComponent.Cast(item.FindComponent(BaseMagazineComponent));
			if (!spare || mutated.Contains(spare) || spare.IsUsed()) continue;
			int spareBefore = spare.GetAmmoCount(); spare.SetAmmoCount(0);
			if (spare.GetAmmoCount() != 0) return Fail(test.id + " empty spare magazine state did not commit");
			if (spareBefore != 0) proof.changedMagazines++;
			mutated.Insert(spare);
		}
		array<FuelManagerComponent> managers = {}; ObserveFuelManagers(owner, managers);
		array<BaseFuelNode> observedNodes = {};
		foreach (FuelManagerComponent manager : managers)
		{
			array<BaseFuelNode> nodes = {}; manager.GetFuelNodesList(nodes);
			Print("[AW2038_MOD] " + test.id + " fuelManager=" + manager.Type().ToString() + " tanks=" + nodes.Count().ToString());
			foreach (BaseFuelNode node : nodes)
			{
				if (observedNodes.Contains(node)) { Print("[AW2038_MOD] " + test.id + " shared fuel node alias skipped"); continue; }
				observedNodes.Insert(node);
				Print("[AW2038_MOD] " + test.id + " fuelNode=" + node.Type().ToString() + " fuel=" + node.GetFuel().ToString() + " capacity=" + node.GetMaxFuel().ToString());
				proof.observedFuelNodes++;
				float prior = node.GetFuel(); float fuel = node.GetMaxFuel() * test.fuelFraction;
				node.SetFuel(fuel);
				if (Math.AbsFloat(node.GetFuel() - fuel) > 0.01) return Fail(test.id + " fuel setter did not commit");
				if (Math.AbsFloat(prior - fuel) > 0.01) proof.changedFuelNodes++;
			}
		}
		if (!AW_CustomArmaments.CountCapturedType(owner, "WCS_DISPENSER", proof.observedSmokeComponents, proof.initialSmokeCharges)) return Fail(test.id + " smoke counter inspection: " + AW_CustomArmaments.GetLastError());
		if (test.requireSmoke && (proof.observedSmokeComponents == 0 || proof.initialSmokeCharges == 0)) return Fail(test.id + " required stocked smoke dispensers were not found");
		if (!AW_CustomArmaments.MutateForTest(owner, test.rounds, proof.changedCustomProjectiles)) return Fail(test.id + " custom armament mutation: " + AW_CustomArmaments.GetLastError());
		int smokeComponentsAfter;
		if (!AW_CustomArmaments.CountCapturedType(owner, "WCS_DISPENSER", smokeComponentsAfter, proof.finalSmokeCharges)) return Fail(test.id + " smoke counter readback: " + AW_CustomArmaments.GetLastError());
		if (smokeComponentsAfter != proof.observedSmokeComponents) return Fail(test.id + " smoke component topology changed during mutation");
		proof.changedSmokeCharges = proof.initialSmokeCharges - proof.finalSmokeCharges;
		if (proof.initialSmokeCharges > 0 && proof.changedSmokeCharges <= 0) return Fail(test.id + " smoke stock was not actually reduced");
		if (proof.observedSmokeComponents > 0) Print("[AW2038_MOD] " + test.id + " smokeComponents=" + proof.observedSmokeComponents.ToString() + " charges=" + proof.initialSmokeCharges.ToString() + "->" + proof.finalSmokeCharges.ToString());
		if (test.requireAmmo && proof.changedMagazines + proof.changedRocketBarrels + proof.changedCustomProjectiles == 0) return Fail(test.id + " no actual ammunition mutation; cannot claim ammo persistence coverage");
		if (test.requireFuel && proof.changedFuelNodes == 0) return Fail(test.id + " no actual fuel mutation; cannot claim fuel persistence coverage");
		AW_EquipmentData captured;
		if (!AW_EquipmentState.Capture(owner, captured)) return Fail(test.id + " capture: " + AW_EquipmentState.GetLastError());
		if (captured.tanks.Count() != proof.observedFuelNodes) return Fail(test.id + " production capture omitted actual fuel nodes: native=" + proof.observedFuelNodes.ToString() + " captured=" + captured.tanks.Count().ToString());
		int capturedMuzzles;
		foreach (AW_EquipmentWeaponData capturedWeapon : captured.weapons) capturedMuzzles += capturedWeapon.muzzles.Count();
		if (capturedMuzzles != proof.observedMuzzles) return Fail(test.id + " production capture omitted actual muzzles");
		Print("[AW2038_MOD] mutated " + test.id + " items=" + captured.items.Count().ToString() + " magazines=" + proof.changedMagazines.ToString() + " barrels=" + proof.changedRocketBarrels.ToString() + " customProjectiles=" + proof.changedCustomProjectiles.ToString() + " fuelNodes=" + proof.changedFuelNodes.ToString());
		return true;
	}

	protected string ItemPath(AW_EquipmentData data, string id, int depth = 0)
	{
		if (id.IsEmpty() || id == "ROOT") return id;
		if (depth > 16) return "INVALID";
		foreach (AW_EquipmentItemData item : data.items)
			if (item.id == id) return ItemPath(data, item.parentId, depth + 1) + "/" + item.storageIndex.ToString() + ":" + item.slotId.ToString() + ":" + item.prefab;
		return "MISSING";
	}
	protected void Signature(AW_EquipmentData data, out array<string> lines)
	{
		lines = {};
		lines.Insert("CAPTURED:" + data.captured.ToString());
		foreach (AW_EquipmentItemData item : data.items) lines.Insert("ITEM:" + ItemPath(data, item.id) + ":" + item.ammoCount.ToString());
		foreach (AW_EquipmentWeaponData weapon : data.weapons)
		{
			string key = "WEAPON:" + ItemPath(data, weapon.ownerId) + ":" + weapon.prefab + ":" + weapon.ordinal.ToString();
			lines.Insert(key);
			foreach (AW_EquipmentMuzzleData muzzle : weapon.muzzles)
			{
				string state = key + ":" + muzzle.index.ToString() + ":" + muzzle.ammoCount.ToString() + ":" + muzzle.magazinePrefab + ":" + muzzle.fireMode.ToString();
				foreach (bool chamber : muzzle.chambered) state = state + ":" + chamber.ToString();
				state = state + ":BARREL=" + muzzle.currentBarrel.ToString();
				foreach (string projectile : muzzle.barrelProjectiles) state = state + ":PROJECTILE=" + projectile;
				lines.Insert(state);
			}
		}
		lines.Insert("ACTIVE:" + ItemPath(data, data.activeWeaponId));
		lines.Insert("CUSTOM_CAPTURED:" + data.customArmamentsCaptured.ToString());
		foreach (AW_CustomArmamentState armament : data.customArmaments)
		{
			string custom = "CUSTOM:" + armament.type + ":" + ItemPath(data, armament.ownerId) + ":" + armament.prefab + ":" + armament.ordinal.ToString();
			for (int projectileIndex = 0; projectileIndex < armament.projectiles.Count(); projectileIndex++) custom = custom + ":" + projectileIndex.ToString() + "=" + armament.projectiles[projectileIndex];
			lines.Insert(custom);
		}
		lines.Sort();
	}
	protected bool Compare(IEntity entity, AW_EquipmentData expected, string label)
	{
		AW_EquipmentData actual;
		if (!AW_EquipmentState.Capture(entity, actual)) return Fail(label + " recapture: " + AW_EquipmentState.GetLastError());
		array<string> wanted = {}; array<string> found = {};
		Signature(expected, wanted); Signature(actual, found);
		if (wanted.Count() != found.Count()) return Fail(label + " inventory/weapon topology changed expected=" + wanted.Count().ToString() + " actual=" + found.Count().ToString());
		for (int i = 0; i < wanted.Count(); i++)
			if (wanted[i] != found[i])
			{
				Print("[AW2038_MOD] expected " + wanted[i]); Print("[AW2038_MOD] actual " + found[i]);
				return Fail(label + " exact inventory/slot/ammunition/chamber/active mismatch");
			}
		if (actual.fuelCaptured != expected.fuelCaptured || actual.tanks.Count() != expected.tanks.Count()) return Fail(label + " fuel topology changed");
		foreach (AW_EquipmentFuelData saved : expected.tanks)
		{
			AW_EquipmentFuelData matching;
			foreach (AW_EquipmentFuelData tank : actual.tanks)
				if (ItemPath(actual, tank.ownerId) == ItemPath(expected, saved.ownerId) && tank.managerIndex == saved.managerIndex && tank.index == saved.index && tank.tankId == saved.tankId) { matching = tank; break; }
			if (!matching || Math.AbsFloat(matching.litres - saved.litres) > 0.01)
			{
				Print("[AW2038_MOD] expected fuel owner=" + ItemPath(expected, saved.ownerId) + " manager=" + saved.managerIndex.ToString() + " index=" + saved.index.ToString() + " tankId=" + saved.tankId.ToString() + " litres=" + saved.litres.ToString());
				foreach (AW_EquipmentFuelData present : actual.tanks) Print("[AW2038_MOD] actual fuel owner=" + ItemPath(actual, present.ownerId) + " manager=" + present.managerIndex.ToString() + " index=" + present.index.ToString() + " tankId=" + present.tankId.ToString() + " litres=" + present.litres.ToString());
				return Fail(label + " fuel identity/quantity changed");
			}
		}
		Print("[AW2038_MOD] matched " + label + " items=" + actual.items.Count().ToString() + " weapons=" + actual.weapons.Count().ToString() + " tanks=" + actual.tanks.Count().ToString());
		return true;
	}

	protected void Tick()
	{
		if (m_Stopped) return;
		m_Ticks++;
		if (m_Ticks > 240) { Fail("timeout stage=" + m_Stage.ToString()); return; }
		AW_WorldStore store = AW_WorldStore.s_Instance;
		AW_OperationRuntime runtime = AW_OperationRuntime.s_Instance;
		AW_CampaignSession campaign = AW_CampaignSession.s_Instance;
		if (!store || !store.loaded || store.IsBusy() || !runtime || !runtime.IsReady()) return;
		if (!campaign || campaign.IsBusy() || !campaign.view || !AW_BrainSession.s_Instance) return;
		if (m_Options.mode == "read") { Read(); return; }
		if (m_Stage == 0)
		{
			if (store.initial && !store.initial.entities.IsEmpty()) { Fail("write requires a fresh isolated world directory"); return; }
			if (AW_AirEvents.s_Instance) AW_AirEvents.s_Instance.SetNextSeconds(900);
			for (int i = 0; i < m_Options.cases.Count(); i++)
			{
				AW_ModEquipmentCase test = m_Options.cases[i];
				string category = "CARS"; string kind = "purchase";
				if (test.kind == "character") { category = "INFANTRY"; kind = "squad"; }
				if (!runtime.SpawnPurchase(test.prefab, category)) { Fail(test.id + " spawn: " + runtime.GetLastError()); return; }
				IEntity entity = runtime.GetLastPurchase();
				entity.SetName("AW_MOD_" + test.id);
				vector position;
				vector desired = runtime.GetBasePosition() + Vector(45 + Math.Mod(i, 4) * 25, 0, 50 + (i / 4) * 30);
				float radius = 5; float height = 6;
				if (test.kind == "character") { radius = 0.7; height = 2; }
				if (!SCR_WorldTools.FindEmptyTerrainPosition(position, desired, 20, radius, height)) { Fail(test.id + " no deterministic clear placement"); return; }
				EWaterSurfaceType water; float area;
				float waterY = SCR_WorldTools.GetWaterSurfaceY(GetGame().GetWorld(), position, water, area);
				if (water != EWaterSurfaceType.WST_NONE && waterY >= position[1] - 0.1) { Fail(test.id + " matrix placement is submerged; choose another diagnostic map/base"); return; }
				position[1] = position[1] + 0.1; entity.SetOrigin(position);
				AIControlComponent control = AIControlComponent.Cast(entity.FindComponent(AIControlComponent));
				if (control) control.DeactivateAI();
				store.Track(entity, kind, test.prefab);
				AW_WorldTracked tracked = TrackedEntity(entity);
				if (!tracked) { Fail(test.id + " was not tracked as runtime owned"); return; }
				AW_ModEquipmentProofCase proof = new AW_ModEquipmentProofCase(); proof.test = test; proof.worldId = tracked.data.id;
				m_Proof.cases.Insert(proof); m_CaseEntities.Insert(entity);
				Print("[AW2038_MOD] spawned " + test.id + " worldId=" + proof.worldId + " prefab=" + test.prefab + " position=" + position.ToString());
			}
			m_Stage = 1; m_StageTick = m_Ticks; return;
		}
		if (m_Stage == 1)
		{
			if (m_Ticks - m_StageTick < 4) return;
			for (int replacementIndex = 0; replacementIndex < m_Proof.cases.Count(); replacementIndex++)
			{
				IEntity replacement;
				if (!ReplaceWeapon(m_CaseEntities[replacementIndex], m_Proof.cases[replacementIndex].test, replacement)) return;
				m_Replacements.Insert(replacement);
			}
			m_Stage = 10; m_StageTick = m_Ticks; return;
		}
		if (m_Stage == 10)
		{
			if (m_Ticks - m_StageTick < 2 || !ReplacementsReady()) return;
			for (int c = 0; c < m_Proof.cases.Count(); c++)
				if (!MutateCase(m_CaseEntities[c], m_Proof.cases[c])) return;
			m_Stage = 2; m_StageTick = m_Ticks; return;
		}
		if (m_Stage == 2)
		{
			if (m_Ticks - m_StageTick < 1) return;
			if (!VerifyCaseOwners(false)) return;
			if (!AW_EquipmentState.Capture(runtime.GetPlayer(), m_Proof.player)) { Fail("player capture: " + AW_EquipmentState.GetLastError()); return; }
			m_PreSaveCount = store.saveCount;
			if (!store.Save()) { Fail("world checkpoint: " + AW_EquipmentState.GetLastError()); return; }
			m_Stage = 3; return;
		}
		if (m_Stage == 3)
		{
			if (store.saveCount <= m_PreSaveCount) return;
			m_Proof.records.Clear();
			foreach (AW_WorldTracked tracked : store.objects)
			{
				if (!tracked.data.alive || !tracked.data.equipment || !tracked.data.equipment.captured) continue;
				AW_ModEquipmentRecord record = new AW_ModEquipmentRecord();
				record.worldId = tracked.data.id; record.prefab = tracked.data.prefab; record.kind = tracked.data.kind;
				record.name = tracked.data.name; record.equipment = tracked.data.equipment;
				m_Proof.records.Insert(record);
			}
			if (!VerifyCaseOwners(true)) return;
			m_Proof.revision = store.revision; m_Proof.Pack();
			if (!m_Proof.SaveToFile("$profile:AW2038-mod-equipment-proof.json")) { Fail("proof could not be written"); return; }
			Print("[AW2038_MOD] PASS write: cases=" + m_Proof.cases.Count().ToString() + " equipmentOwners=" + m_Proof.records.Count().ToString() + " revision=" + store.revision.ToString());
			m_Stopped = true; GetGame().GetCallqueue().Remove(Tick);
		}
	}

	protected void Read()
	{
		if (m_Stage == 0)
		{
			if (!m_Proof.LoadFromFile("$profile:AW2038-mod-equipment-proof.json")) { Fail("write proof missing"); return; }
			if (!AW_WorldStore.s_Instance.worldExists || AW_WorldStore.s_Instance.revision < m_Proof.revision) { Fail("saved world revision not restored"); return; }
			if (m_Proof.cases.Count() != m_Options.cases.Count()) { Fail("read profile case count differs from proof"); return; }
			for (int i = 0; i < m_Options.cases.Count(); i++)
			{
				AW_ModEquipmentCase requested = m_Options.cases[i]; AW_ModEquipmentCase saved = m_Proof.cases[i].test;
				if (requested.id != saved.id || requested.prefab != saved.prefab || requested.kind != saved.kind || requested.weaponPrefab != saved.weaponPrefab || requested.attachmentPrefab != saved.attachmentPrefab || requested.rounds != saved.rounds || requested.fuelFraction != saved.fuelFraction || requested.requireAmmo != saved.requireAmmo || requested.requireFuel != saved.requireFuel || requested.requireSmoke != saved.requireSmoke)
				{ Fail("read profile does not match the written matrix case"); return; }
			}
			m_Stage = 1;
		}
		foreach (AW_ModEquipmentRecord pending : m_Proof.records)
		{
			AW_WorldTracked tracked = TrackedId(pending.worldId);
			if (!tracked) { Fail("saved owner ID disappeared: " + pending.worldId); return; }
			if (!tracked.entity || tracked.equipmentPending) return;
		}
		if (!VerifyCaseOwners(true)) return;
		if (!Compare(AW_OperationRuntime.s_Instance.GetPlayer(), m_Proof.player, "PLAYER")) return;
		foreach (AW_ModEquipmentRecord record : m_Proof.records)
		{
			AW_WorldTracked actual = TrackedId(record.worldId);
			if (actual.data.prefab != record.prefab || actual.data.kind != record.kind || actual.entity.GetName() != record.name) { Fail("saved equipment owner identity changed: " + record.worldId); return; }
			if (!Compare(actual.entity, record.equipment, record.name + "/" + record.worldId)) return;
		}
		Print("[AW2038_MOD] PASS read: cases=" + m_Proof.cases.Count().ToString() + " equipmentOwners=" + m_Proof.records.Count().ToString() + "; all saved item graphs, ammo, chambers, active weapons and fuel exactly matched after restart");
		m_Stopped = true; GetGame().GetCallqueue().Remove(Tick);
	}
}
