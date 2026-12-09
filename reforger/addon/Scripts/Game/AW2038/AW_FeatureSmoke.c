// Isolated-profile native integration fixture. Never enabled in a shipped profile.
// Run "write", restart the same world/profile, then run "read".
class AW_FeatureSmokeOptions : JsonApiStruct
{
	bool enabled;
	string mode;
	void AW_FeatureSmokeOptions() { RegV("enabled"); RegV("mode"); }
}

class AW_FeatureProof : JsonApiStruct
{
	string medicId;
	string casualtyId;
	string campId;
	string campPrefab;
	int teamId;
	int revision;
	ref array<string> squadIds = {};
	ref array<float> playerPosition = {0, 0, 0};
	ref array<float> medicPosition = {0, 0, 0};
	ref array<float> campPosition = {0, 0, 0};
	void AW_FeatureProof()
	{
		RegV("medicId"); RegV("casualtyId"); RegV("campId"); RegV("campPrefab");
		RegV("teamId"); RegV("revision"); RegV("squadIds");
		RegV("playerPosition"); RegV("medicPosition"); RegV("campPosition");
	}
}

class AW_EquipmentProof : JsonApiStruct
{
	string soldierId; string firstVehicleId; string secondVehicleId; int revision;
	string replacementPrefab; string attachmentPrefab;
	ref AW_EquipmentData player = new AW_EquipmentData();
	ref AW_EquipmentData soldier = new AW_EquipmentData();
	ref AW_EquipmentData firstVehicle = new AW_EquipmentData();
	ref AW_EquipmentData secondVehicle = new AW_EquipmentData();
	void AW_EquipmentProof()
	{
		RegV("soldierId"); RegV("firstVehicleId"); RegV("secondVehicleId"); RegV("revision");
		RegV("replacementPrefab"); RegV("attachmentPrefab");
		RegV("player"); RegV("soldier"); RegV("firstVehicle"); RegV("secondVehicle");
	}
}

class AW_FeatureSmoke
{
	static ref AW_FeatureSmoke s_Instance;
	protected ref AW_FeatureSmokeOptions m_Options;
	protected ref AW_FeatureProof m_Proof;
	protected int m_Stage;
	protected int m_Ticks;
	protected int m_StageTick;
	protected int m_PreSaveCount;
	protected IEntity m_Medic;
	protected IEntity m_Casualty;
	protected IEntity m_Camp;
	protected ref array<string> m_OriginalObjects = {};
	protected bool m_AmbientStarted;
	protected ref array<IEntity> m_CivilianSamples = {};
	protected ref array<vector> m_CivilianPositions = {};
	protected int m_CivilianSampleTick;
	protected bool m_CivilianMoved;
	protected bool m_DialogueFound;
	protected IEntity m_Aircraft;
	protected vector m_AircraftPosition;
	protected int m_AircraftSampleTick;
	protected bool m_AircraftMoved;
	protected ref AW_EquipmentProof m_EquipmentProof;
	protected IEntity m_EquipmentSoldier;
	protected IEntity m_FirstVehicle;
	protected IEntity m_SecondVehicle;
	protected string m_VehicleEntry;
	protected IEntity m_ReplacementWeapon;
	protected bool m_ChamberRequested;

	static void Start()
	{
		if (s_Instance || !FileIO.FileExists("$profile:AW2038-feature-smoke.json")) return;
		AW_FeatureSmokeOptions options = new AW_FeatureSmokeOptions();
		if (!options.LoadFromFile("$profile:AW2038-feature-smoke.json") || !options.enabled) return;
		if (options.mode != "write" && options.mode != "read" && options.mode != "ambient" && options.mode != "equipmentwrite" && options.mode != "equipmentread")
		{
			Print("[AW2038_FEATURE] FAIL: unknown fixture mode", LogLevel.ERROR);
			return;
		}
		s_Instance = new AW_FeatureSmoke();
		s_Instance.m_Options = options;
		s_Instance.m_Proof = new AW_FeatureProof();
		GetGame().GetCallqueue().CallLater(s_Instance.Tick, 1000, true);
	}

	static void Stop()
	{
		if (s_Instance && GetGame()) GetGame().GetCallqueue().Remove(s_Instance.Tick);
		s_Instance = null;
	}

	protected void Fail(string reason)
	{
		Print("[AW2038_FEATURE] FAIL " + m_Options.mode + ": " + reason, LogLevel.ERROR);
		GetGame().GetCallqueue().Remove(Tick);
	}

	protected AW_WorldTracked Tracked(IEntity entity)
	{
		foreach (AW_WorldTracked tracked : AW_WorldStore.s_Instance.objects)
			if (tracked.entity == entity) return tracked;
		return null;
	}

	protected AW_WorldTracked TrackedId(string id)
	{
		foreach (AW_WorldTracked tracked : AW_WorldStore.s_Instance.objects)
			if (tracked.data && tracked.data.id == id) return tracked;
		return null;
	}

	protected void Tick()
	{
		m_Ticks++;
		if (m_Ticks > 180) { Fail("timeout stage " + m_Stage.ToString()); return; }
		AW_WorldStore store = AW_WorldStore.s_Instance;
		AW_OperationRuntime runtime = AW_OperationRuntime.s_Instance;
		AW_CampaignSession session = AW_CampaignSession.s_Instance;
		AW_BrainSession brain = AW_BrainSession.s_Instance;
		if (!store || !store.loaded || store.IsBusy() || !runtime || !runtime.IsReady()) return;
		if (!session || session.IsBusy() || !session.view || !brain || session.view.catalog.IsEmpty()) return;
		array<IEntity> readyMembers = {};
		if (brain.GetAssignedMembers(readyMembers) == 0) return;
		if (m_Options.mode == "read") { CheckRestored(); return; }
		if (m_Options.mode == "ambient") { CheckAmbient(); return; }
		if (m_Options.mode == "equipmentwrite" || m_Options.mode == "equipmentread") { CheckEquipment(); return; }
		if (m_Stage == 0)
		{
			// Do not modify an existing campaign even if this diagnostic profile was
			// accidentally pointed at the player's normal bridge save directory.
			if (store.initial && !store.initial.entities.IsEmpty()) { Fail("write requires a fresh isolated world directory"); return; }
			string failure;
			if (!brain.RunSelectionSmoke(failure)) { Fail(failure); return; }
			m_Medic = readyMembers[1];
			m_Casualty = readyMembers[readyMembers.Count() - 1];
			AW_WorldTracked medic = Tracked(m_Medic);
			AW_WorldTracked casualty = Tracked(m_Casualty);
			if (!medic || !casualty) { Fail("original squad is not tracked for persistence"); return; }
			m_Proof.medicId = medic.data.id;
			m_Proof.casualtyId = casualty.data.id;
			foreach (AW_WorldTracked original : store.objects)
			{
				m_OriginalObjects.Insert(original.data.id);
				if (original.data.kind == "squad") m_Proof.squadIds.Insert(original.data.id);
			}
			if (m_Proof.squadIds.Count() != 9) { Fail("fresh world does not track exactly nine squad members"); return; }
			vector playerPosition;
			vector medicPosition;
			if (!SCR_WorldTools.FindEmptyTerrainPosition(playerPosition, runtime.GetPlayer().GetOrigin() + "28 0 0", 10, 0.7, 2)) { Fail("no player relocation space"); return; }
			if (!SCR_WorldTools.FindEmptyTerrainPosition(medicPosition, playerPosition + "10 0 0", 7, 0.7, 2)) { Fail("no medic relocation space"); return; }
			playerPosition[1] = playerPosition[1] + 0.2;
			medicPosition[1] = medicPosition[1] + 0.2;
			runtime.GetPlayer().SetOrigin(playerPosition);
			m_Medic.SetOrigin(medicPosition);
			string action;
			vector priorPosition;
			if (!brain.GetMemberOrder(m_Medic, m_Proof.teamId, action, priorPosition) || m_Proof.teamId <= 0) { Fail("detached team metadata missing"); return; }
			if (!brain.RestoreMemberOrder(m_Medic, m_Proof.teamId, "HOLD", medicPosition)) { Fail("relocated hold order rejected"); return; }
			DamageManagerComponent damage = DamageManagerComponent.Cast(m_Casualty.FindComponent(DamageManagerComponent));
			if (!damage) { Fail("casualty has no damage manager"); return; }
			// The native bool is not a success receipt: destruction can return false.
			// Observe health here and actual CharacterController death on the next stage.
			damage.SetHealthScaled(0);
			if (damage.GetHealthScaled() > 0.001 && !damage.IsDestroyed()) { Fail("casualty health did not change"); return; }
			session.Buy("BUILD_CAMP");
			m_Stage = 1; m_StageTick = m_Ticks;
			return;
		}
		if (m_Stage == 1)
		{
			foreach (AW_WorldTracked candidate : store.objects)
			{
				if (m_OriginalObjects.Contains(candidate.data.id) || candidate.data.kind != "camp" || !candidate.entity) continue;
				m_Camp = candidate.entity;
				m_Proof.campId = candidate.data.id;
				m_Proof.campPrefab = candidate.data.prefab;
				break;
			}
			if (!m_Camp)
			{
				if (m_Ticks - m_StageTick > 30) Fail("BUILD_CAMP did not produce a tracked physical camp");
				return;
			}
			if (AW_SquadCommandManager.Living(m_Casualty)) { Fail("casualty is still alive"); return; }
			if (brain.GetAssignedMembers(readyMembers) != 8) { Fail("dead member still assigned or living member lost"); return; }
			m_Proof.playerPosition = AW_WorldStore.ArrayFromVector(runtime.GetPlayer().GetOrigin());
			m_Proof.medicPosition = AW_WorldStore.ArrayFromVector(m_Medic.GetOrigin());
			m_Proof.campPosition = AW_WorldStore.ArrayFromVector(m_Camp.GetOrigin());
			m_PreSaveCount = store.saveCount;
			if (!store.Save()) return;
			m_Stage = 2;
			return;
		}
		if (m_Stage == 2)
		{
			if (store.saveCount <= m_PreSaveCount) return;
			AW_WorldTracked savedCasualty = TrackedId(m_Proof.casualtyId);
			if (!savedCasualty || savedCasualty.data.alive) { Fail("saved casualty was not marked dead"); return; }
			m_Proof.revision = store.revision;
			m_Proof.Pack();
			if (!m_Proof.SaveToFile("$profile:AW2038-feature-proof.json")) { Fail("could not write proof file"); return; }
			Print("[AW2038_FEATURE] PASS write: individual orders, camp purchase, moved player/medic, casualty, committed world revision=" + store.revision.ToString());
			GetGame().GetCallqueue().Remove(Tick);
		}
	}

	protected bool ChangeCharacterEquipment(IEntity character, int rounds, bool clearChamber)
	{
		array<BaseWeaponComponent> weapons = {};
		AW_EquipmentState.CollectWeapons(character, weapons);
		BaseMagazineComponent loaded;
		foreach (BaseWeaponComponent weapon : weapons)
		{
			array<BaseMuzzleComponent> muzzles = {}; weapon.GetMuzzlesList(muzzles);
			foreach (BaseMuzzleComponent muzzle : muzzles)
			{
				BaseMagazineComponent magazine = muzzle.GetMagazine();
				if (!magazine || magazine.GetMaxAmmoCount() < rounds + 1) continue;
				magazine.SetAmmoCount(rounds); loaded = magazine;
				if (clearChamber)
					for (int barrel = 0; barrel < muzzle.GetBarrelsCount(); barrel++) muzzle.ClearChamber(barrel);
				break;
			}
			if (loaded) break;
		}
		if (!loaded || loaded.GetAmmoCount() != rounds) { Fail("fixture could not change a loaded character magazine"); return false; }
		array<IEntity> items = {}; AW_EquipmentState.AllInventoryItems(character, items);
		IEntity spare;
		IEntity bandage;
		foreach (IEntity item : items)
		{
			if (!item) continue;
			BaseMagazineComponent magazine = BaseMagazineComponent.Cast(item.FindComponent(BaseMagazineComponent));
			if (!spare && magazine && magazine != loaded && !magazine.IsUsed()) { magazine.SetAmmoCount(0); spare = item; }
			string prefab = AW_EquipmentState.Prefab(item); prefab.ToLower();
			if (!bandage && (prefab.Contains("bandage") || prefab.Contains("fielddressing"))) bandage = item;
		}
		if (!spare || !bandage) { Fail("fixture requires a spare magazine and bandage"); return false; }
		InventoryStorageManagerComponent manager = InventoryStorageManagerComponent.Cast(character.FindComponent(InventoryStorageManagerComponent));
		if (!manager || !manager.TryDeleteItem(bandage)) { Fail("fixture could not remove a default bandage"); return false; }
		InventoryItemComponent spareItem = InventoryItemComponent.Cast(spare.FindComponent(InventoryItemComponent));
		BaseInventoryStorageComponent original;
		if (spareItem && spareItem.GetParentSlot()) original = spareItem.GetParentSlot().GetStorage();
		array<BaseInventoryStorageComponent> storages = {}; manager.GetStorages(storages, EStoragePurpose.PURPOSE_ANY);
		foreach (BaseInventoryStorageComponent storage : storages)
		{
			if (!storage || storage == original || storage.GetOwner() == character) continue;
			if (!manager.CanMoveItemToStorage(spare, storage)) continue;
			if (!manager.TryMoveItemToStorage(spare, storage)) continue;
			if (spareItem.GetParentSlot() && spareItem.GetParentSlot().GetStorage() == storage)
			{
				Print("[AW2038_FEATURE] equipment fixture: loaded=" + rounds.ToString() + ", empty spare moved between containers; default bandage removed");
				return true;
			}
		}
		Fail("fixture could not move empty spare to another nested container");
		return false;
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

	protected bool ReplaceFixtureWeapon(IEntity player)
	{
		BaseWeaponManagerComponent weapons = BaseWeaponManagerComponent.Cast(player.FindComponent(BaseWeaponManagerComponent));
		if (!weapons || !weapons.GetCurrentWeapon()) { Fail("fixture has no initial rifle"); return false; }
		IEntity previous = weapons.GetCurrentWeapon().GetOwner();
		InventoryItemComponent oldItem = InventoryItemComponent.Cast(previous.FindComponent(InventoryItemComponent));
		if (!oldItem || !oldItem.GetParentSlot()) { Fail("initial rifle has no equipment slot"); return false; }
		BaseInventoryStorageComponent storage = oldItem.GetParentSlot().GetStorage();
		int slotId = oldItem.GetParentSlot().GetID();
		m_EquipmentProof.replacementPrefab = "{96DFD2E7E63B3386}Prefabs/Weapons/Rifles/AK74/Rifle_AK74N.et";
		m_EquipmentProof.attachmentPrefab = "{ACDF49FACD0701A8}Prefabs/Weapons/Attachments/Optics/Optic_1P29/Optic_1P29.et";
		Resource resource = Resource.Load(m_EquipmentProof.replacementPrefab);
		if (!resource || !resource.IsValid()) { Fail("verified AK74N resource unavailable"); return false; }
		EntitySpawnParams spawn = new EntitySpawnParams(); spawn.TransformMode = ETransformMode.WORLD; spawn.Transform[3] = player.GetOrigin();
		m_ReplacementWeapon = GetGame().SpawnEntityPrefab(resource, GetGame().GetWorld(), spawn);
		if (!m_ReplacementWeapon) { Fail("replacement AK74N did not spawn"); return false; }
		SCR_EntityHelper.DeleteEntityAndChildren(previous);
		InventoryStorageManagerComponent manager = InventoryStorageManagerComponent.Cast(player.FindComponent(InventoryStorageManagerComponent));
		manager.TryInsertItemInStorage(m_ReplacementWeapon, storage, slotId);
		InventoryItemComponent inserted = InventoryItemComponent.Cast(m_ReplacementWeapon.FindComponent(InventoryItemComponent));
		if (!inserted || !inserted.GetParentSlot() || inserted.GetParentSlot().GetStorage() != storage) { Fail("non-default rifle insertion failed"); return false; }
		if (!InsertWeaponPart(player, m_ReplacementWeapon, m_EquipmentProof.attachmentPrefab)) { Fail("separate 1P29 optic insertion failed"); return false; }
		BaseWeaponComponent weapon = BaseWeaponComponent.Cast(m_ReplacementWeapon.FindComponent(BaseWeaponComponent));
		array<BaseMuzzleComponent> muzzles = {}; weapon.GetMuzzlesList(muzzles);
		if (muzzles.IsEmpty()) { Fail("AK74N has no muzzle"); return false; }
		if (!muzzles[0].GetMagazine() && !InsertWeaponPart(player, m_ReplacementWeapon, muzzles[0].GetDefaultMagazineOrProjectileName())) { Fail("replacement rifle magazine insertion failed"); return false; }
		CharacterControllerComponent controller = CharacterControllerComponent.Cast(player.FindComponent(CharacterControllerComponent));
		controller.TryEquipRightHandItem(m_ReplacementWeapon, EEquipItemType.EEquipTypeWeapon, true);
		Print("[AW2038_FEATURE] equipment fixture: replaced default rifle with AK74N and separately attached 1P29 optic");
		return true;
	}

	protected bool ChangeVehicleEquipment(IEntity vehicle, float fraction, int rounds)
	{
		array<SCR_FuelManagerComponent> managers = {};
		SCR_FuelManagerComponent.GetAllFuelManagers(vehicle, managers);
		if (managers.IsEmpty()) { Fail("fixture vehicle has no fuel manager"); return false; }
		foreach (SCR_FuelManagerComponent manager : managers)
		{
			array<BaseFuelNode> nodes = {}; manager.GetFuelNodesList(nodes);
			foreach (BaseFuelNode node : nodes) node.SetFuel(node.GetMaxFuel() * fraction);
		}
		array<BaseWeaponComponent> weapons = {}; AW_EquipmentState.CollectWeapons(vehicle, weapons);
		bool changed;
		foreach (BaseWeaponComponent weapon : weapons)
		{
			array<BaseMuzzleComponent> muzzles = {}; weapon.GetMuzzlesList(muzzles);
			foreach (BaseMuzzleComponent muzzle : muzzles)
			{
				BaseMagazineComponent magazine = muzzle.GetMagazine();
				if (!magazine || magazine.GetMaxAmmoCount() < rounds) continue;
				magazine.SetAmmoCount(rounds);
				if (magazine.GetAmmoCount() == rounds) changed = true;
			}
		}
		if (!changed) { Fail("fixture armed vehicle has no mutable turret magazine"); return false; }
		return true;
	}

	protected string EquipmentItemPath(AW_EquipmentData data, string id, int depth = 0)
	{
		if (id.IsEmpty() || id == "ROOT") return id;
		if (depth > 16) return "INVALID";
		foreach (AW_EquipmentItemData item : data.items)
			if (item.id == id) return EquipmentItemPath(data, item.parentId, depth + 1) + "/" + item.storageIndex.ToString() + ":" + item.slotId.ToString() + ":" + item.prefab;
		return "MISSING";
	}

	protected void EquipmentSignature(AW_EquipmentData data, out array<string> lines)
	{
		lines = {};
		foreach (AW_EquipmentItemData item : data.items)
			lines.Insert("I:" + EquipmentItemPath(data, item.id) + ":" + item.ammoCount.ToString());
		foreach (AW_EquipmentWeaponData weapon : data.weapons)
		{
			string key = "W:" + EquipmentItemPath(data, weapon.ownerId) + ":" + weapon.prefab + ":" + weapon.ordinal.ToString();
			foreach (AW_EquipmentMuzzleData muzzle : weapon.muzzles)
			{
				string state = key + ":" + muzzle.index.ToString() + ":" + muzzle.ammoCount.ToString() + ":" + muzzle.magazinePrefab + ":" + muzzle.fireMode.ToString();
				foreach (bool chamber : muzzle.chambered) state = state + ":" + chamber.ToString();
				lines.Insert(state);
			}
		}
		lines.Insert("ACTIVE:" + EquipmentItemPath(data, data.activeWeaponId));
		lines.Sort();
	}

	protected bool CompareEquipment(IEntity entity, AW_EquipmentData expected, string label)
	{
		AW_EquipmentData actual;
		if (!AW_EquipmentState.Capture(entity, actual)) { Fail(label + " capture: " + AW_EquipmentState.GetLastError()); return false; }
		array<string> expectedLines = {}; array<string> actualLines = {};
		EquipmentSignature(expected, expectedLines); EquipmentSignature(actual, actualLines);
		if (expectedLines.Count() != actualLines.Count()) { Fail(label + " item/weapon count differs: expected=" + expectedLines.Count().ToString() + " actual=" + actualLines.Count().ToString()); return false; }
		for (int i = 0; i < expectedLines.Count(); i++)
			if (expectedLines[i] != actualLines[i])
			{
				Print("[AW2038_FEATURE] equipment expected: " + expectedLines[i]);
				Print("[AW2038_FEATURE] equipment actual: " + actualLines[i]);
				Fail(label + " exact inventory/ammunition/chamber mismatch"); return false;
			}
		if (expected.fuelCaptured != actual.fuelCaptured || expected.tanks.Count() != actual.tanks.Count()) { Fail(label + " fuel topology mismatch"); return false; }
		for (int n = 0; n < expected.tanks.Count(); n++)
		{
			AW_EquipmentFuelData wanted = expected.tanks[n]; AW_EquipmentFuelData present = actual.tanks[n];
			if (wanted.managerIndex != present.managerIndex || wanted.index != present.index || wanted.tankId != present.tankId || Math.AbsFloat(wanted.litres - present.litres) > 0.01)
			{ Fail(label + " fuel quantity/identity mismatch"); return false; }
		}
		Print("[AW2038_FEATURE] equipment matched " + label + ": items=" + actual.items.Count().ToString() + " weapons=" + actual.weapons.Count().ToString() + " tanks=" + actual.tanks.Count().ToString());
		return true;
	}

	protected void CheckEquipment()
	{
		AW_WorldStore store = AW_WorldStore.s_Instance;
		AW_OperationRuntime runtime = AW_OperationRuntime.s_Instance;
		AW_CampaignSession session = AW_CampaignSession.s_Instance;
		if (m_Options.mode == "equipmentread")
		{
			m_EquipmentProof = new AW_EquipmentProof();
			if (!m_EquipmentProof.LoadFromFile("$profile:AW2038-equipment-proof.json")) { Fail("equipment proof missing"); return; }
			if (!store.worldExists || store.revision < m_EquipmentProof.revision) { Fail("equipment world was not loaded"); return; }
			AW_WorldTracked soldier = TrackedId(m_EquipmentProof.soldierId);
			AW_WorldTracked firstVehicle = TrackedId(m_EquipmentProof.firstVehicleId);
			AW_WorldTracked secondVehicle = TrackedId(m_EquipmentProof.secondVehicleId);
			if (!soldier || !firstVehicle || !secondVehicle || !soldier.entity || !firstVehicle.entity || !secondVehicle.entity) { Fail("equipment owners not restored"); return; }
			if (!CompareEquipment(runtime.GetPlayer(), m_EquipmentProof.player, "player")) return;
			if (!CompareEquipment(soldier.entity, m_EquipmentProof.soldier, "AI soldier")) return;
			if (!CompareEquipment(firstVehicle.entity, m_EquipmentProof.firstVehicle, "partial-fuel armed vehicle")) return;
			if (!CompareEquipment(secondVehicle.entity, m_EquipmentProof.secondVehicle, "empty-fuel armed vehicle")) return;
			Print("[AW2038_FEATURE] PASS equipmentread: exact nested inventory, removed defaults stay removed, partial/empty magazines, chamber flags, turret rounds, zero/nonzero fuel survived restart");
			GetGame().GetCallqueue().Remove(Tick); return;
		}
		if (m_Stage == 0)
		{
			if (store.initial && !store.initial.entities.IsEmpty()) { Fail("equipmentwrite requires fresh isolated world"); return; }
			m_EquipmentProof = new AW_EquipmentProof();
			array<IEntity> members = {}; AW_BrainSession.s_Instance.GetAssignedMembers(members);
			m_EquipmentSoldier = members[0];
			AW_WorldTracked soldier = Tracked(m_EquipmentSoldier);
			if (!soldier) { Fail("equipment AI is not tracked"); return; }
			m_EquipmentProof.soldierId = soldier.data.id;
			if (!ReplaceFixtureWeapon(runtime.GetPlayer())) return;
			if (!ChangeCharacterEquipment(runtime.GetPlayer(), 7, false) || !ChangeCharacterEquipment(m_EquipmentSoldier, 13, false)) return;
			foreach (AW_CatalogItem item : session.view.catalog)
			{
				if (!item.available || !item.prefab.Contains("M151A2_M2HB.et") || item.cost * 2 > session.view.state.supplies) continue;
				m_VehicleEntry = item.id; break;
			}
			if (m_VehicleEntry.IsEmpty()) { Fail("two armed M151A2 vehicles unavailable/too expensive in native catalog"); return; }
			m_Stage = 4; m_StageTick = m_Ticks; return;
		}
		if (m_Stage == 4)
		{
			CharacterControllerComponent controller = CharacterControllerComponent.Cast(runtime.GetPlayer().FindComponent(CharacterControllerComponent));
			BaseWeaponComponent active = controller.GetWeaponManagerComponent().GetCurrentWeapon();
			if (!active || active.GetOwner() != m_ReplacementWeapon)
			{
				controller.TryEquipRightHandItem(m_ReplacementWeapon, EEquipItemType.EEquipTypeWeapon, true);
				if (m_Ticks - m_StageTick > 20) Fail("replacement rifle did not become active");
				return;
			}
			controller.SetMuzzle(0);
			BaseMuzzleComponent muzzle = active.GetCurrentMuzzle();
			if (muzzle && muzzle.IsCurrentBarrelChambered() && !controller.IsReloading())
			{
				muzzle.GetMagazine().SetAmmoCount(7);
				Print("[AW2038_FEATURE] equipment fixture: non-default rifle actually chambered, magazine reset to seven rounds");
				session.Buy(m_VehicleEntry); m_Stage = 1; m_StageTick = m_Ticks; return;
			}
			if (!m_ChamberRequested && !controller.IsReloading()) { controller.ReloadWeapon(); m_ChamberRequested = true; }
			if (m_Ticks - m_StageTick > 25) Fail("native chambering of replacement rifle did not complete");
			return;
		}
		if (m_Stage == 1)
		{
			m_FirstVehicle = runtime.GetLastPurchase();
			AW_WorldTracked vehicle = Tracked(m_FirstVehicle);
			if (!m_FirstVehicle || !Vehicle.Cast(m_FirstVehicle) || !vehicle) { if (m_Ticks - m_StageTick > 30) Fail("first armed vehicle purchase did not complete"); return; }
			m_EquipmentProof.firstVehicleId = vehicle.data.id;
			if (!ChangeVehicleEquipment(m_FirstVehicle, 0.37, 11)) return;
			session.Buy(m_VehicleEntry); m_Stage = 2; m_StageTick = m_Ticks; return;
		}
		if (m_Stage == 2)
		{
			m_SecondVehicle = runtime.GetLastPurchase();
			AW_WorldTracked vehicle = Tracked(m_SecondVehicle);
			if (!m_SecondVehicle || m_SecondVehicle == m_FirstVehicle || !Vehicle.Cast(m_SecondVehicle) || !vehicle) { if (m_Ticks - m_StageTick > 30) Fail("second armed vehicle purchase did not complete"); return; }
			m_EquipmentProof.secondVehicleId = vehicle.data.id;
			if (!ChangeVehicleEquipment(m_SecondVehicle, 0, 0)) return;
			if (!AW_EquipmentState.Capture(runtime.GetPlayer(), m_EquipmentProof.player) || !AW_EquipmentState.Capture(m_EquipmentSoldier, m_EquipmentProof.soldier) || !AW_EquipmentState.Capture(m_FirstVehicle, m_EquipmentProof.firstVehicle) || !AW_EquipmentState.Capture(m_SecondVehicle, m_EquipmentProof.secondVehicle))
			{ Fail("equipment capture failed: " + AW_EquipmentState.GetLastError()); return; }
			m_PreSaveCount = store.saveCount;
			if (!store.Save()) { Fail("equipment checkpoint rejected: " + AW_EquipmentState.GetLastError()); return; }
			m_Stage = 3; return;
		}
		if (m_Stage == 3)
		{
			if (store.saveCount <= m_PreSaveCount) return;
			m_EquipmentProof.revision = store.revision; m_EquipmentProof.Pack();
			if (!m_EquipmentProof.SaveToFile("$profile:AW2038-equipment-proof.json")) { Fail("equipment proof write failed"); return; }
			Print("[AW2038_FEATURE] PASS equipmentwrite: changed player/AI loadouts and nested containers, partial/zero rounds, two real armed vehicles with 37%/0% fuel; committed revision=" + store.revision.ToString());
			GetGame().GetCallqueue().Remove(Tick);
		}
	}

	protected void CheckAmbient()
	{
		AW_LivingWorld living = AW_LivingWorld.s_Instance;
		AW_AirEvents air = AW_AirEvents.s_Instance;
		if (!living || !air) return;
		if (!m_AmbientStarted)
		{
			air.SetNextSeconds(30);
			m_AmbientStarted = true;
			Print("[AW2038_FEATURE] ambient: requesting one ordinary scheduled flight; sampling physical actors");
		}
		if (m_CivilianSamples.IsEmpty())
		{
			array<IEntity> civilians = {};
			living.GetOwnedEntities(civilians);
			foreach (IEntity person : civilians)
			{
				if (!AW_SquadCommandManager.Living(person) || living.GetCivilianTownId(person).IsEmpty()) continue;
				m_CivilianSamples.Insert(person);
				m_CivilianPositions.Insert(person.GetOrigin());
			}
			if (m_CivilianSamples.Count() < 4) { m_CivilianSamples.Clear(); m_CivilianPositions.Clear(); }
			else
			{
				m_CivilianSampleTick = m_Ticks;
				Print("[AW2038_FEATURE] ambient: physical living civilians=" + m_CivilianSamples.Count().ToString());
			}
		}
		if (!m_CivilianMoved && !m_CivilianSamples.IsEmpty() && m_Ticks - m_CivilianSampleTick >= 10)
		{
			for (int c = 0; c < m_CivilianSamples.Count(); c++)
			{
				IEntity civilian = m_CivilianSamples[c];
				if (!AW_SquadCommandManager.Living(civilian)) continue;
				float walked = vector.DistanceXZ(civilian.GetOrigin(), m_CivilianPositions[c]);
				if (walked <= 1) continue;
				m_CivilianMoved = true;
				Print("[AW2038_FEATURE] ambient: civilian walked " + walked.ToString() + " m");
				break;
			}
		}
		if (m_CivilianMoved && !m_DialogueFound)
		{
			IEntity interlocutor = m_CivilianSamples[0];
			if (AW_SquadCommandManager.Living(interlocutor))
			{
				vector nearby;
				if (SCR_WorldTools.FindEmptyTerrainPosition(nearby, interlocutor.GetOrigin() + "2 0 0", 2, 0.7, 2))
				{
					nearby[1] = nearby[1] + 0.2;
					AW_OperationRuntime.s_Instance.GetPlayer().SetOrigin(nearby);
					IEntity found = AW_BrainSession.s_Instance.GetNearbyConversationPartner();
					if (found && !living.GetCivilianTownId(found).IsEmpty())
					{
						m_DialogueFound = true;
						living.HoldForConversation(found, 30);
						Print("[AW2038_FEATURE] ambient: nearby-dialogue resolver selected a real civilian");
					}
				}
			}
		}
		if (!m_Aircraft)
		{
			array<IEntity> airborne = {};
			air.GetOwnedEntities(airborne);
			foreach (IEntity entity : airborne)
			{
				Vehicle vehicle = Vehicle.Cast(entity);
				if (!vehicle || !vehicle.GetPilot() || !entity.FindComponent(SCR_HelicopterControllerComponent)) continue;
				vector start = entity.GetOrigin();
				if (start[1] - GetGame().GetWorld().GetSurfaceY(start[0], start[2]) < 20) continue;
				m_Aircraft = entity;
				m_AircraftPosition = start;
				m_AircraftSampleTick = m_Ticks;
				Print("[AW2038_FEATURE] ambient: airborne helicopter has a seated pilot; starting ten-second sample");
				break;
			}
		}
		if (m_Aircraft && !m_AircraftMoved && m_Ticks - m_AircraftSampleTick >= 10)
		{
			vector current = m_Aircraft.GetOrigin();
			DamageManagerComponent damage = DamageManagerComponent.Cast(m_Aircraft.FindComponent(DamageManagerComponent));
			Vehicle sampledVehicle = Vehicle.Cast(m_Aircraft);
			float travel = vector.DistanceXZ(current, m_AircraftPosition);
			float height = current[1] - GetGame().GetWorld().GetSurfaceY(current[0], current[2]);
			if (sampledVehicle && sampledVehicle.GetPilot() && (!damage || !damage.IsDestroyed()) && travel > 40 && height > 20)
			{
				m_AircraftMoved = true;
				Print("[AW2038_FEATURE] ambient: helicopter moved " + travel.ToString() + " m horizontally in " + (m_Ticks - m_AircraftSampleTick).ToString() + " seconds; altitude=" + height.ToString());
			}
			else { m_AircraftPosition = current; m_AircraftSampleTick = m_Ticks; }
		}
		if (!m_CivilianMoved || !m_DialogueFound || !m_AircraftMoved) return;
		Print("[AW2038_FEATURE] PASS ambient: at least four physical civilians, walking movement, nearby conversation routing, piloted helicopter flight over forty meters");
		GetGame().GetCallqueue().Remove(Tick);
	}

	protected void CheckRestored()
	{
		AW_WorldStore store = AW_WorldStore.s_Instance;
		AW_OperationRuntime runtime = AW_OperationRuntime.s_Instance;
		AW_BrainSession brain = AW_BrainSession.s_Instance;
		if (!m_Proof.LoadFromFile("$profile:AW2038-feature-proof.json")) { Fail("write-mode proof file missing"); return; }
		if (!store.worldExists || store.revision < m_Proof.revision) { Fail("saved world revision was not loaded"); return; }
		AW_WorldTracked medic = TrackedId(m_Proof.medicId);
		AW_WorldTracked casualty = TrackedId(m_Proof.casualtyId);
		AW_WorldTracked camp = TrackedId(m_Proof.campId);
		if (!medic || !AW_SquadCommandManager.Living(medic.entity)) { Fail("medic identity not restored"); return; }
		if (!casualty || casualty.data.alive || AW_SquadCommandManager.Living(casualty.entity)) { Fail("dead soldier respawned or casualty record lost"); return; }
		if (!camp || !camp.entity || camp.data.kind != "camp" || camp.data.prefab != m_Proof.campPrefab) { Fail("physical camp not restored"); return; }
		array<IEntity> members = {};
		if (brain.GetAssignedMembers(members) != 8) { Fail("restored roster has duplicates or missing survivors"); return; }
		int trackedSquad;
		foreach (AW_WorldTracked tracked : store.objects)
		{
			if (tracked.data.kind != "squad") continue;
			trackedSquad++;
			if (!m_Proof.squadIds.Contains(tracked.data.id)) { Fail("an original soldier was replaced by a new spawn ID"); return; }
		}
		if (trackedSquad != 9) { Fail("original squad record count changed"); return; }
		if (vector.Distance(runtime.GetPlayer().GetOrigin(), AW_WorldStore.VectorFromArray(m_Proof.playerPosition)) > 3) { Fail("player position was reset"); return; }
		vector expectedMedic = AW_WorldStore.VectorFromArray(m_Proof.medicPosition);
		float medicError = vector.Distance(medic.entity.GetOrigin(), expectedMedic);
		Print("[AW2038_FEATURE] read medic actual=" + medic.entity.GetOrigin().ToString() + " proof=" + expectedMedic.ToString() + " loaded=" + AW_WorldStore.VectorFromArray(medic.data.position).ToString() + " error=" + medicError.ToString());
		if (medicError > 4) { Fail("medic position was reset: distance=" + medicError.ToString()); return; }
		if (vector.Distance(camp.entity.GetOrigin(), AW_WorldStore.VectorFromArray(m_Proof.campPosition)) > 0.5) { Fail("camp position was reset"); return; }
		int teamId;
		string action;
		vector orderPosition;
		if (!brain.GetMemberOrder(medic.entity, teamId, action, orderPosition) || teamId != m_Proof.teamId || action != "HOLD") { Fail("detached team or HOLD order was not restored"); return; }
		AIControlComponent medicControl = AIControlComponent.Cast(medic.entity.FindComponent(AIControlComponent));
		if (!medicControl || medicControl.GetControlAIAgent().GetParentGroup() == runtime.GetSquad()) { Fail("saved detached soldier was merged into home group"); return; }
		Print("[AW2038_FEATURE] PASS read: same world identities, eight survivors, casualty stays dead, positions/camp/fireteam/order restored; no fresh squad duplication");
		GetGame().GetCallqueue().Remove(Tick);
	}
}
