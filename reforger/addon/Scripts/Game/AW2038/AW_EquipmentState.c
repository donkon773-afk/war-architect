class AW_EquipmentItemData : JsonApiStruct
{
	string id; string parentId; int storageIndex; int slotId = -1; string prefab; int ammoCount = -1;
	void AW_EquipmentItemData() { RegV("id"); RegV("parentId"); RegV("storageIndex"); RegV("slotId"); RegV("prefab"); RegV("ammoCount"); }
}
class AW_EquipmentMuzzleData : JsonApiStruct
{
	int index; int ammoCount; string magazinePrefab; ref array<bool> chambered = {}; int fireMode;
	ref array<string> barrelProjectiles = {}; int currentBarrel = -1;
	void AW_EquipmentMuzzleData() { RegV("index"); RegV("ammoCount"); RegV("magazinePrefab"); RegV("chambered"); RegV("fireMode"); RegV("barrelProjectiles"); RegV("currentBarrel"); }
}
class AW_EquipmentWeaponData : JsonApiStruct
{
	string ownerId; string prefab; int ordinal; ref array<ref AW_EquipmentMuzzleData> muzzles = {};
	void AW_EquipmentWeaponData() { RegV("ownerId"); RegV("prefab"); RegV("ordinal"); RegV("muzzles"); }
}
class AW_EquipmentFuelData : JsonApiStruct
{
	string ownerId; int managerIndex; int index; int tankId = -1; float litres;
	void AW_EquipmentFuelData() { RegV("ownerId"); RegV("managerIndex"); RegV("index"); RegV("tankId"); RegV("litres"); }
}
class AW_EquipmentData : JsonApiStruct
{
	bool captured; ref array<ref AW_EquipmentItemData> items = {};
	ref array<ref AW_EquipmentWeaponData> weapons = {};
	bool fuelCaptured; ref array<ref AW_EquipmentFuelData> tanks = {};
	bool customArmamentsCaptured; ref array<ref AW_CustomArmamentState> customArmaments = {};
	string activeWeaponId;
	void AW_EquipmentData() { RegV("captured"); RegV("items"); RegV("weapons"); RegV("fuelCaptured"); RegV("tanks"); RegV("customArmamentsCaptured"); RegV("customArmaments"); RegV("activeWeaponId"); }
}

// Exact inventory graph, rather than a list added on top of the prefab loadout.
// All operations are local-master only; missing legacy snapshots remain untouched.
class AW_EquipmentState
{
	protected static string s_LastError;
	protected static ref array<ref AW_EquipmentState> s_Restores = {};
	protected IEntity m_Owner;
	protected ref AW_EquipmentData m_Data;
	protected ref array<IEntity> m_Items = {};
	protected ref array<IEntity> m_Visiting = {};
	protected bool m_ItemsRestored;
	protected bool m_Pending;
	protected bool m_Complete;
	protected bool m_Failed;
	protected string m_Error;
	protected int m_Polls;
	protected int m_LastReloadPoll = -100;
	protected BaseMuzzleComponent m_ChamberMuzzle;
	protected IEntity m_ChamberWeapon;
	protected IEntity m_InsertingItem;
	protected int m_InsertingIndex = -1;

	static string Prefab(IEntity entity)
	{
		if (!entity || !entity.GetPrefabData()) return "";
		return entity.GetPrefabData().GetPrefabName();
	}

	protected static bool Failure(string message)
	{
		s_LastError = message;
		Print("[AW2038_EQUIPMENT] " + message, LogLevel.ERROR);
		return false;
	}
	static string GetLastError() { return s_LastError; }
	static bool IsPending(IEntity owner)
	{
		foreach (AW_EquipmentState session : s_Restores)
			if (session.m_Owner == owner && session.m_Pending && !session.m_Failed && !session.m_Complete) return true;
		return false;
	}
	static void ResetRestores() { s_Restores.Clear(); s_LastError = ""; }
	protected bool Pending() { m_Pending = true; return false; }

	// Include fixed component sub-storages, but never another item's storage in
	// this owner's ordinal list. Ordinals survive replacement of container items.
	static void OwnerStorages(IEntity owner, out array<BaseInventoryStorageComponent> storages)
	{
		storages = {};
		if (!owner) return;
		array<Managed> components = {};
		owner.FindComponents(BaseInventoryStorageComponent, components);
		foreach (Managed component : components)
		{
			BaseInventoryStorageComponent storage = BaseInventoryStorageComponent.Cast(component);
			if (!storage) continue;
			if (!storages.Contains(storage)) storages.Insert(storage);
			array<BaseInventoryStorageComponent> nested = {};
			storage.GetOwnedStorages(nested, 16, true);
			foreach (BaseInventoryStorageComponent child : nested)
				if (child && child.GetOwner() == owner && !storages.Contains(child)) storages.Insert(child);
		}
	}

	static void AllInventoryItems(IEntity owner, out array<IEntity> items)
	{
		items = {};
		if (!owner) return;
		InventoryStorageManagerComponent manager = InventoryStorageManagerComponent.Cast(owner.FindComponent(InventoryStorageManagerComponent));
		array<BaseInventoryStorageComponent> storages = {};
		if (manager)
		{
			manager.GetItems(items, EStoragePurpose.PURPOSE_ANY);
			manager.GetStorages(storages, EStoragePurpose.PURPOSE_ANY);
		}
		else OwnerStorages(owner, storages);
		// Standalone weapon/container prefabs have storage components without an
		// inventory manager. Their factory attachments must also be cleared.
		for (int i = 0; i < storages.Count() && i < 2048; i++)
		{
			array<BaseInventoryStorageComponent> nested = {};
			storages[i].GetOwnedStorages(nested, 16, true);
			foreach (BaseInventoryStorageComponent child : nested)
				if (child && !storages.Contains(child)) storages.Insert(child);
		}
		foreach (BaseInventoryStorageComponent storage : storages)
		{
			array<IEntity> direct = {};
			storage.GetAll(direct, false);
			foreach (IEntity item : direct)
				if (item && item != owner && !items.Contains(item)) items.Insert(item);
		}
	}

	protected string ItemId(IEntity item)
	{
		int index = m_Items.Find(item);
		if (index < 0) return "";
		return m_Data.items[index].id;
	}

	protected bool CaptureItem(IEntity item, int depth)
	{
		if (!item || item == m_Owner || m_Items.Contains(item)) return true;
		if (depth > 16 || m_Visiting.Contains(item) || m_Items.Count() >= 256) return Failure("Inventory graph exceeds supported depth/count or contains a cycle");
		InventoryItemComponent component = InventoryItemComponent.Cast(item.FindComponent(InventoryItemComponent));
		if (!component || !component.GetParentSlot()) return true; // e.g. internal muzzle magazine, captured below
		BaseInventoryStorageComponent storage = component.GetParentSlot().GetStorage();
		if (!storage || !storage.GetOwner()) return Failure("Item has no persistent parent storage: " + Prefab(item));
		IEntity parent = storage.GetOwner();
		m_Visiting.Insert(item);
		if (parent != m_Owner && !CaptureItem(parent, depth + 1)) return false;
		m_Visiting.RemoveItem(item);
		string parentId = "ROOT";
		if (parent != m_Owner)
		{
			parentId = ItemId(parent);
			if (parentId.IsEmpty()) return Failure("Item parent is outside saved inventory: " + Prefab(item));
		}
		array<BaseInventoryStorageComponent> ownerStorages = {};
		OwnerStorages(parent, ownerStorages);
		int storageIndex = ownerStorages.Find(storage);
		if (storageIndex < 0) return Failure("Cannot identify parent storage component: " + Prefab(item));
		AW_EquipmentItemData data = new AW_EquipmentItemData();
		data.id = "I" + m_Items.Count().ToString();
		data.parentId = parentId; data.prefab = Prefab(item);
		if (data.prefab.IsEmpty()) return Failure("Inventory item has no prefab identity");
		data.storageIndex = storageIndex; data.slotId = component.GetParentSlot().GetID();
		BaseMagazineComponent magazine = BaseMagazineComponent.Cast(item.FindComponent(BaseMagazineComponent));
		if (magazine) data.ammoCount = magazine.GetAmmoCount();
		m_Items.Insert(item); m_Data.items.Insert(data);
		return true;
	}

	static void CollectWeapons(IEntity entity, out array<BaseWeaponComponent> weapons, int depth = 0)
	{
		if (!entity || depth > 16 || weapons.Count() > 64) return;
		// Occupants are saved under their own character records. A seated crew
		// member's rifle must never be mistaken for an embedded vehicle turret.
		if (depth > 0 && entity.FindComponent(CharacterControllerComponent)) return;
		array<Managed> components = {};
		entity.FindComponents(BaseWeaponComponent, components);
		foreach (Managed component : components)
		{
			BaseWeaponComponent weapon = BaseWeaponComponent.Cast(component);
			if (weapon && !WeaponSlotComponent.Cast(weapon) && !weapons.Contains(weapon)) weapons.Insert(weapon);
		}
		IEntity child = entity.GetChildren();
		while (child) { CollectWeapons(child, weapons, depth + 1); child = child.GetSibling(); }
	}

	protected bool CaptureWeapons()
	{
		array<BaseWeaponComponent> weapons = {};
		CollectWeapons(m_Owner, weapons);
		foreach (IEntity item : m_Items) CollectWeapons(item, weapons);
		if (weapons.Count() > 64) return Failure("Too many weapon components");
		foreach (BaseWeaponComponent weapon : weapons)
		{
			AW_EquipmentWeaponData data = new AW_EquipmentWeaponData();
			data.ownerId = ItemId(weapon.GetOwner());
			if (data.ownerId.IsEmpty()) data.ownerId = "ROOT";
			data.prefab = Prefab(weapon.GetOwner());
			if (data.prefab.IsEmpty()) return Failure("Weapon owner has no prefab identity");
			foreach (AW_EquipmentWeaponData previous : m_Data.weapons)
				if (previous.ownerId == data.ownerId && previous.prefab == data.prefab) data.ordinal++;
			array<BaseMuzzleComponent> muzzles = {};
			weapon.GetMuzzlesList(muzzles);
			if (muzzles.Count() > 32) return Failure("Too many muzzles");
			for (int m = 0; m < muzzles.Count(); m++)
			{
				BaseMuzzleComponent muzzle = muzzles[m];
				AW_EquipmentMuzzleData state = new AW_EquipmentMuzzleData();
				state.index = m; state.fireMode = muzzle.GetFireModeIndex();
				BaseMagazineComponent magazine = muzzle.GetMagazine();
				if (magazine) { state.ammoCount = magazine.GetAmmoCount(); state.magazinePrefab = Prefab(magazine.GetOwner()); }
				else state.ammoCount = muzzle.GetAmmoCount();
				if (muzzle.GetBarrelsCount() > 128) return Failure("Too many chambers");
				RocketEjectorMuzzleComponent launcher = RocketEjectorMuzzleComponent.Cast(muzzle);
				for (int barrel = 0; barrel < muzzle.GetBarrelsCount(); barrel++)
				{
					state.chambered.Insert(muzzle.IsBarrelChambered(barrel));
					if (launcher)
					{
						IEntity projectile = launcher.GetBarrelProjectile(barrel);
						string projectilePrefab = Prefab(projectile);
						if (projectile && projectilePrefab.IsEmpty()) return Failure("Rocket barrel projectile has no prefab identity");
						state.barrelProjectiles.Insert(projectilePrefab);
					}
				}
				if (launcher && !state.barrelProjectiles.IsEmpty()) state.currentBarrel = muzzle.GetCurrentBarrelIndex();
				data.muzzles.Insert(state);
			}
			m_Data.weapons.Insert(data);
		}
		BaseWeaponManagerComponent manager = BaseWeaponManagerComponent.Cast(m_Owner.FindComponent(BaseWeaponManagerComponent));
		if (manager && manager.GetCurrentWeapon()) m_Data.activeWeaponId = ItemId(manager.GetCurrentWeapon().GetOwner());
		return true;
	}

	static void DirectFuelManagers(IEntity owner, out array<FuelManagerComponent> managers)
	{
		managers = {};
		if (!owner) return;
		array<Managed> components = {}; owner.FindComponents(FuelManagerComponent, components);
		foreach (Managed component : components)
		{
			FuelManagerComponent manager = FuelManagerComponent.Cast(component);
			if (manager && !managers.Contains(manager)) managers.Insert(manager);
		}
	}
	protected static void FuelHierarchy(IEntity entity, out array<FuelManagerComponent> managers, out array<IEntity> owners, int depth = 0)
	{
		if (!entity || depth > 16) return;
		if (depth > 0 && entity.FindComponent(CharacterControllerComponent)) return;
		array<FuelManagerComponent> direct = {}; DirectFuelManagers(entity, direct);
		foreach (FuelManagerComponent manager : direct)
			if (!managers.Contains(manager)) { managers.Insert(manager); owners.Insert(entity); }
		IEntity child = entity.GetChildren();
		while (child) { FuelHierarchy(child, managers, owners, depth + 1); child = child.GetSibling(); }
	}
	// Keep the original SCR enumeration as a prefix so 0.3 snapshots keep their
	// manager ordinals. Inventory containers additionally receive item identities.
	static void AllFuelManagers(IEntity owner, out array<FuelManagerComponent> managers, out array<IEntity> owners)
	{
		managers = {}; owners = {};
		array<FuelManagerComponent> hierarchy = {}; array<IEntity> hierarchyOwners = {};
		FuelHierarchy(owner, hierarchy, hierarchyOwners);
		array<SCR_FuelManagerComponent> legacy = {}; SCR_FuelManagerComponent.GetAllFuelManagers(owner, legacy);
		foreach (SCR_FuelManagerComponent original : legacy)
		{
			if (managers.Contains(original)) continue;
			int location = hierarchy.Find(original);
			if (location < 0) continue;
			managers.Insert(original); owners.Insert(hierarchyOwners[location]);
		}
		for (int i = 0; i < hierarchy.Count(); i++)
			if (!managers.Contains(hierarchy[i])) { managers.Insert(hierarchy[i]); owners.Insert(hierarchyOwners[i]); }
	}

	protected bool CaptureFuel()
	{
		array<FuelManagerComponent> managers = {}; array<IEntity> owners = {};
		AllFuelManagers(m_Owner, managers, owners);
		m_Data.fuelCaptured = !managers.IsEmpty();
		array<BaseFuelNode> capturedNodes = {};
		for (int i = 0; i < managers.Count(); i++)
		{
			array<BaseFuelNode> nodes = {};
			managers[i].GetFuelNodesList(nodes);
			for (int n = 0; n < nodes.Count(); n++)
			{
				if (capturedNodes.Contains(nodes[n])) continue;
				capturedNodes.Insert(nodes[n]);
				if (m_Data.tanks.Count() >= 32) return Failure("Too many fuel tanks");
				AW_EquipmentFuelData tank = new AW_EquipmentFuelData();
				tank.managerIndex = i; tank.index = n; tank.litres = nodes[n].GetFuel();
				tank.ownerId = ItemId(owners[i]);
				if (!tank.ownerId.IsEmpty())
				{
					array<FuelManagerComponent> local = {}; DirectFuelManagers(owners[i], local);
					tank.managerIndex = local.Find(managers[i]);
					if (tank.managerIndex < 0) return Failure("Inventory fuel manager identity missing");
				}
				SCR_FuelNode scripted = SCR_FuelNode.Cast(nodes[n]);
				if (scripted) tank.tankId = scripted.GetFuelTankID();
				m_Data.tanks.Insert(tank);
			}
		}
		return true;
	}

	static bool Capture(IEntity owner, out AW_EquipmentData data)
	{
		s_LastError = "";
		data = new AW_EquipmentData();
		if (!owner || RplSession.Mode() == RplMode.Client) return false;
		AW_EquipmentState session = new AW_EquipmentState();
		session.m_Owner = owner; session.m_Data = data;
		array<IEntity> items = {};
		AllInventoryItems(owner, items);
		foreach (IEntity item : items)
			if (!session.CaptureItem(item, 0)) return false;
		if (!session.CaptureWeapons() || !session.CaptureFuel()) return false;
		if (!AW_CustomArmaments.Capture(owner, data, session.m_Items)) return Failure(AW_CustomArmaments.GetLastError());
		data.captured = true;
		return true;
	}

	// Native deletion updates storage references before the replacement graph is
	// inserted. Delete children first; never remove a character/vehicle itself.
	protected bool ClearInventory(IEntity owner)
	{
		array<IEntity> items = {};
		AllInventoryItems(owner, items);
		for (int i = items.Count() - 1; i >= 0; i--)
			if (items[i] && items[i] != owner) SCR_EntityHelper.DeleteEntityAndChildren(items[i]);
		AllInventoryItems(owner, items);
		return items.IsEmpty();
	}

	protected IEntity ResolveItem(string id)
	{
		if (id == "ROOT") return m_Owner;
		for (int i = 0; i < m_Data.items.Count() && i < m_Items.Count(); i++)
			if (m_Data.items[i].id == id) return m_Items[i];
		return null;
	}

	protected bool RestoreItems()
	{
		InventoryStorageManagerComponent manager = InventoryStorageManagerComponent.Cast(m_Owner.FindComponent(InventoryStorageManagerComponent));
		if (!manager) return m_Data.items.IsEmpty();
		// Validate resource availability before changing a live default loadout.
		foreach (AW_EquipmentItemData check : m_Data.items)
		{
			Resource resource = Resource.Load(check.prefab);
			if (!resource || !resource.IsValid()) return Failure("Saved item prefab unavailable: " + check.prefab);
		}
		// Reconcile existing factory items in place. ALICE suspenders, disabled
		// flashlight slots and similar prefab parts cannot be inserted through
		// the ordinary inventory API once destroyed, although they are serializable.
		// Resume after a replacement slot has had one native update to detach its
		// old item. A muzzle can report an empty inventory slot in the same frame
		// while its magazine bookkeeping still rejects a new insertion.
		for (int itemIndex = m_Items.Count(); itemIndex < m_Data.items.Count(); itemIndex++)
		{
			AW_EquipmentItemData saved = m_Data.items[itemIndex];
			IEntity parent = ResolveItem(saved.parentId);
			if (!parent) return Failure("Saved inventory parent missing: " + saved.parentId);
			array<BaseInventoryStorageComponent> storages = {};
			OwnerStorages(parent, storages);
			if (saved.storageIndex < 0 || saved.storageIndex >= storages.Count()) return Failure("Saved storage ordinal not found for " + saved.prefab);
			BaseInventoryStorageComponent destination = storages[saved.storageIndex];
			IEntity item;
			if (m_InsertingIndex == itemIndex)
			{
				if (!m_InsertingItem) return Failure("Accepted inventory insertion lost its entity: " + saved.prefab);
				InventoryItemComponent pendingItem = InventoryItemComponent.Cast(m_InsertingItem.FindComponent(InventoryItemComponent));
				if (!pendingItem || !pendingItem.GetParentSlot() || pendingItem.GetParentSlot().GetStorage() != destination) return Pending();
				if (saved.slotId >= 0 && pendingItem.GetParentSlot().GetID() != saved.slotId) return Failure("Accepted inventory insertion reached another slot: " + saved.prefab);
				item = m_InsertingItem; m_InsertingItem = null; m_InsertingIndex = -1;
			}
			else if (saved.slotId >= 0) item = destination.Get(saved.slotId);
			if (item && Prefab(item) != saved.prefab)
			{
				SCR_EntityHelper.DeleteEntityAndChildren(item);
				return Pending();
			}
			if (!item)
			{
				EntitySpawnParams spawn = new EntitySpawnParams(); spawn.TransformMode = ETransformMode.WORLD; spawn.Transform[3] = m_Owner.GetOrigin();
				item = GetGame().SpawnEntityPrefab(Resource.Load(saved.prefab), GetGame().GetWorld(), spawn);
				if (!item) return Failure("Saved item did not spawn: " + saved.prefab);
				bool accepted = manager.TryInsertItemInStorage(item, destination, saved.slotId);
				InventoryItemComponent inserted = InventoryItemComponent.Cast(item.FindComponent(InventoryItemComponent));
				if (!inserted || !inserted.GetParentSlot() || inserted.GetParentSlot().GetStorage() != destination)
				{
					if (accepted)
					{
						// Native weapon magazines may be inserted by an asynchronous
						// inventory operation even when TryInsert already returned true.
						m_InsertingItem = item; m_InsertingIndex = itemIndex;
						return Pending();
					}
					InventoryStorageSlot slot;
					if (saved.slotId >= 0) slot = destination.GetSlot(saved.slotId);
					string detail = " accepted=" + accepted.ToString() + " storageType=" + destination.Type().ToString();
					if (slot) detail = detail + " locked=" + slot.IsLocked().ToString() + " occupied=" + Prefab(slot.GetAttachedEntity());
					if (inserted && inserted.GetParentSlot()) detail = detail + " actualSlot=" + inserted.GetParentSlot().GetID().ToString();
					BaseMagazineComponent rejectedMagazine = BaseMagazineComponent.Cast(item.FindComponent(BaseMagazineComponent));
					if (rejectedMagazine && rejectedMagazine.GetMagazineWell()) detail = detail + " magazineWell=" + rejectedMagazine.GetMagazineWell().Type().ToString();
					BaseWeaponComponent parentWeapon = BaseWeaponComponent.Cast(parent.FindComponent(BaseWeaponComponent));
					if (parentWeapon && parentWeapon.GetCurrentMuzzle() && parentWeapon.GetCurrentMuzzle().GetMagazineWell()) detail = detail + " muzzleWell=" + parentWeapon.GetCurrentMuzzle().GetMagazineWell().Type().ToString();
					CharacterControllerComponent insertingController = CharacterControllerComponent.Cast(m_Owner.FindComponent(CharacterControllerComponent));
					if (insertingController) detail = detail + " reloading=" + insertingController.IsReloading().ToString() + " changingItem=" + insertingController.IsChangingItem().ToString();
					SCR_EntityHelper.DeleteEntityAndChildren(item);
					return Failure("Exact-slot insertion rejected: " + saved.prefab + " storage=" + saved.storageIndex.ToString() + " slot=" + saved.slotId.ToString() + detail);
				}
			}
			InventoryItemComponent component = InventoryItemComponent.Cast(item.FindComponent(InventoryItemComponent));
			if (!component || !component.GetParentSlot() || component.GetParentSlot().GetStorage() != storages[saved.storageIndex]) return Failure("Insertion has not committed: " + saved.prefab);
			if (saved.slotId >= 0 && component.GetParentSlot().GetID() != saved.slotId) return Failure("Exact inventory slot did not restore: " + saved.prefab);
			BaseMagazineComponent magazine = BaseMagazineComponent.Cast(item.FindComponent(BaseMagazineComponent));
			if (saved.ammoCount >= 0)
			{
				if (!magazine || saved.ammoCount > magazine.GetMaxAmmoCount()) return Failure("Saved magazine capacity no longer matches");
				magazine.SetAmmoCount(saved.ammoCount);
				if (magazine.GetAmmoCount() != saved.ammoCount) return Failure("Magazine ammo restore did not commit");
			}
			m_Items.Insert(item);
		}
		// Every saved item now has its own actual entity. Remove only unsaved
		// defaults, including the deliberately-empty captured inventory case.
		array<IEntity> actual = {};
		AllInventoryItems(m_Owner, actual);
		for (int extra = actual.Count() - 1; extra >= 0; extra--)
			if (actual[extra] && actual[extra] != m_Owner && !m_Items.Contains(actual[extra])) SCR_EntityHelper.DeleteEntityAndChildren(actual[extra]);
		AllInventoryItems(m_Owner, actual);
		foreach (IEntity expected : m_Items)
			if (!actual.Contains(expected)) return Failure("A restored item disappeared while pruning prefab defaults");
		foreach (IEntity remaining : actual)
			if (remaining && remaining != m_Owner && !m_Items.Contains(remaining)) return Failure("Unsaved prefab inventory remained after restore");
		return true;
	}

	protected BaseWeaponComponent FindWeapon(AW_EquipmentWeaponData saved)
	{
		IEntity owner = ResolveItem(saved.ownerId);
		if (!owner) return null;
		array<BaseWeaponComponent> weapons = {};
		CollectWeapons(owner, weapons);
		int ordinal;
		foreach (BaseWeaponComponent weapon : weapons)
		{
			if (Prefab(weapon.GetOwner()) != saved.prefab) continue;
			if (saved.ownerId == "ROOT" && m_Items.Contains(weapon.GetOwner())) continue;
			if (ordinal == saved.ordinal) return weapon;
			ordinal++;
		}
		return null;
	}

	protected bool Chamber(BaseWeaponComponent weapon, BaseMuzzleComponent muzzle, AW_EquipmentMuzzleData saved)
	{
		CharacterControllerComponent controller = CharacterControllerComponent.Cast(m_Owner.FindComponent(CharacterControllerComponent));
		if (!controller) return Failure("This mounted weapon cannot chamber through a character controller: " + Prefab(weapon.GetOwner()));
		BaseWeaponManagerComponent manager = controller.GetWeaponManagerComponent();
		if (!manager) return Failure("Character has no weapon manager for chamber restoration");
		if (controller.IsChangingItem() || controller.IsReloading()) return Pending();
		if (manager.GetCurrentWeapon() != weapon)
		{
			controller.TryEquipRightHandItem(weapon.GetOwner(), EEquipItemType.EEquipTypeWeapon, true);
			if (manager.GetCurrentWeapon() != weapon) return Pending();
		}
		controller.SetMuzzle(saved.index);
		if (weapon.GetCurrentMuzzle() != muzzle) return Pending();
		if (m_ChamberWeapon != weapon.GetOwner() || m_ChamberMuzzle != muzzle)
		{
			m_ChamberWeapon = weapon.GetOwner(); m_ChamberMuzzle = muzzle; m_LastReloadPoll = -100;
		}
		// SCR_AISwitchMagazine uses ReloadWeapon when the current magazine is
		// already installed but its muzzle is unchambered. Animation completion
		// is asynchronous. Keep the extra cartridge private to the blocked restore
		// stage, then restore the exact saved magazine count after chambering.
		if (m_Polls - m_LastReloadPoll >= 10)
		{
			BaseMagazineComponent magazine = muzzle.GetMagazine();
			if (!magazine) return Failure("Cannot chamber a missing magazine");
			int needed;
			for (int b = 0; b < saved.chambered.Count(); b++)
				if (saved.chambered[b] && !muzzle.IsBarrelChambered(b)) needed++;
			if (needed > magazine.GetMaxAmmoCount()) return Failure("Magazine cannot provide the saved chambered rounds");
			magazine.SetAmmoCount(Math.Max(saved.ammoCount, needed));
			controller.ReloadWeapon();
			m_LastReloadPoll = m_Polls;
		}
		return Pending();
	}

	protected bool RestoreRocketBarrels(RocketEjectorMuzzleComponent launcher, AW_EquipmentMuzzleData state)
	{
		if (!launcher || state.barrelProjectiles.Count() != launcher.GetBarrelsCount()) return Failure("Saved rocket barrel topology changed");
		// Check every needed resource before unloading any live barrel.
		foreach (string prefab : state.barrelProjectiles)
		{
			if (prefab.IsEmpty()) continue;
			Resource resource = Resource.Load(prefab);
			if (!resource || !resource.IsValid()) return Failure("Saved rocket projectile unavailable: " + prefab);
		}
		for (int i = 0; i < state.barrelProjectiles.Count(); i++)
		{
			string wanted = state.barrelProjectiles[i];
			IEntity existing = launcher.GetBarrelProjectile(i);
			if (Prefab(existing) == wanted) continue;
			if (existing) launcher.UnloadBarrel(i);
			if (launcher.GetBarrelProjectile(i)) return Failure("Rocket barrel did not unload");
			if (wanted.IsEmpty()) continue;
			EntitySpawnParams spawn = new EntitySpawnParams(); spawn.TransformMode = ETransformMode.WORLD; spawn.Transform[3] = m_Owner.GetOrigin();
			IEntity replacement = GetGame().SpawnEntityPrefab(Resource.Load(wanted), GetGame().GetWorld(), spawn);
			if (!replacement) return Failure("Could not spawn saved rocket projectile");
			if (!launcher.IsAmmoCompatible(replacement))
			{
				SCR_EntityHelper.DeleteEntityAndChildren(replacement);
				return Failure("Saved rocket projectile is incompatible with barrel");
			}
			launcher.ReloadBarrel(i, replacement);
			if (Prefab(launcher.GetBarrelProjectile(i)) != wanted)
			{
				if (replacement && replacement != launcher.GetBarrelProjectile(i)) SCR_EntityHelper.DeleteEntityAndChildren(replacement);
				return Failure("Rocket barrel reload did not commit");
			}
		}
		if (state.currentBarrel >= 0) launcher.SetBarrelIndex(state.currentBarrel);
		if (state.currentBarrel >= 0 && launcher.GetCurrentBarrelIndex() != state.currentBarrel) return Failure("Rocket firing barrel index did not restore");
		int expectedProjectiles;
		foreach (string expected : state.barrelProjectiles) if (!expected.IsEmpty()) expectedProjectiles++;
		if (launcher.GetAmmoCount() != expectedProjectiles) return Failure("Rocket launcher total ammo did not match restored barrels");
		return true;
	}

	protected bool RestoreWeapons()
	{
		CharacterControllerComponent reloading = CharacterControllerComponent.Cast(m_Owner.FindComponent(CharacterControllerComponent));
		if (m_ChamberMuzzle && reloading && reloading.IsReloading()) return Pending();
		foreach (AW_EquipmentWeaponData saved : m_Data.weapons)
		{
			BaseWeaponComponent weapon = FindWeapon(saved);
			if (!weapon) return Failure("Saved weapon component not found: " + saved.prefab);
			array<BaseMuzzleComponent> muzzles = {};
			weapon.GetMuzzlesList(muzzles);
			if (muzzles.Count() != saved.muzzles.Count()) return Failure("Weapon muzzle layout changed");
			foreach (AW_EquipmentMuzzleData state : saved.muzzles)
			{
				if (state.index < 0 || state.index >= muzzles.Count()) return false;
				BaseMuzzleComponent muzzle = muzzles[state.index];
				if (!state.barrelProjectiles.IsEmpty() && !RestoreRocketBarrels(RocketEjectorMuzzleComponent.Cast(muzzle), state)) return false;
				BaseMagazineComponent magazine = muzzle.GetMagazine();
				if (state.magazinePrefab.IsEmpty() && magazine && magazine.GetOwner() != weapon.GetOwner())
				{
					SCR_EntityHelper.DeleteEntityAndChildren(magazine.GetOwner());
					magazine = muzzle.GetMagazine();
				}
				if (!state.magazinePrefab.IsEmpty())
				{
					if (!magazine || Prefab(magazine.GetOwner()) != state.magazinePrefab) return Failure("Loaded magazine type could not be restored: " + saved.prefab);
					if (state.ammoCount > magazine.GetMaxAmmoCount()) return Failure("Loaded magazine capacity changed");
				}
				if (state.chambered.Count() != muzzle.GetBarrelsCount()) return Failure("Weapon chamber layout changed");
				bool needsChamber;
				for (int barrel = 0; barrel < state.chambered.Count(); barrel++)
				{
					if (!state.chambered[barrel] && muzzle.IsBarrelChambered(barrel)) muzzle.ClearChamber(barrel);
					if (state.chambered[barrel] && !muzzle.IsBarrelChambered(barrel)) needsChamber = true;
					if (!state.chambered[barrel] && muzzle.IsBarrelChambered(barrel)) return Failure("Chamber did not clear: " + saved.prefab);
				}
				if (needsChamber) return Chamber(weapon, muzzle, state);
				if (magazine)
				{
					magazine.SetAmmoCount(state.ammoCount);
					if (magazine.GetAmmoCount() != state.ammoCount) return Failure("Loaded magazine ammo restore failed");
				}
				else if (muzzle.GetAmmoCount() != state.ammoCount) return Failure("Unsupported ammunition system needs an exact serializer: " + saved.prefab);
				if (state.fireMode >= 0 && state.fireMode < muzzle.GetFireModesCount()) muzzle.SetFireMode(state.fireMode);
				if (muzzle.GetFireModeIndex() != state.fireMode) return Failure("Weapon fire mode did not restore: " + saved.prefab);
			}
		}
		if (!m_Data.activeWeaponId.IsEmpty())
		{
			IEntity entity = ResolveItem(m_Data.activeWeaponId);
			BaseWeaponComponent active = null;
			if (entity) active = BaseWeaponComponent.Cast(entity.FindComponent(BaseWeaponComponent));
			BaseWeaponManagerComponent manager = BaseWeaponManagerComponent.Cast(m_Owner.FindComponent(BaseWeaponManagerComponent));
			if (!manager || !active) return Failure("Saved active weapon is unavailable");
			if (manager.GetCurrentWeapon() != active) manager.SelectWeapon(active);
			if (manager.GetCurrentWeapon() != active)
			{
				CharacterControllerComponent controller = CharacterControllerComponent.Cast(m_Owner.FindComponent(CharacterControllerComponent));
				if (controller) controller.TryEquipRightHandItem(entity, EEquipItemType.EEquipTypeWeapon, true);
			}
			if (manager.GetCurrentWeapon() != active) return Pending();
		}
		else
		{
			CharacterControllerComponent unarmed = CharacterControllerComponent.Cast(m_Owner.FindComponent(CharacterControllerComponent));
			if (unarmed)
			{
				BaseWeaponManagerComponent weapons = unarmed.GetWeaponManagerComponent();
				if (weapons && weapons.GetCurrentWeapon())
				{
					unarmed.TryEquipRightHandItem(null, EEquipItemType.EEquipTypeUnarmedDeliberate, true);
					if (weapons.GetCurrentWeapon()) return Pending();
				}
			}
		}
		return true;
	}

	protected bool RestoreFuel()
	{
		if (!m_Data.fuelCaptured) return true;
		array<FuelManagerComponent> managers = {}; array<IEntity> owners = {};
		AllFuelManagers(m_Owner, managers, owners);
		foreach (AW_EquipmentFuelData saved : m_Data.tanks)
		{
			array<FuelManagerComponent> selected = managers;
			if (!saved.ownerId.IsEmpty())
			{
				IEntity tankOwner = ResolveItem(saved.ownerId);
				if (!tankOwner) return Failure("Saved fuel container item missing: " + saved.ownerId);
				DirectFuelManagers(tankOwner, selected);
			}
			if (saved.managerIndex < 0 || saved.managerIndex >= selected.Count()) return Failure("Fuel manager missing");
			array<BaseFuelNode> nodes = {}; selected[saved.managerIndex].GetFuelNodesList(nodes);
			BaseFuelNode target;
			if (saved.tankId >= 0)
			{
				foreach (BaseFuelNode node : nodes)
				{
					SCR_FuelNode scripted = SCR_FuelNode.Cast(node);
					if (scripted && scripted.GetFuelTankID() == saved.tankId) { target = node; break; }
				}
			}
			else if (saved.index >= 0 && saved.index < nodes.Count()) target = nodes[saved.index];
			if (!target || saved.litres > target.GetMaxFuel() + 0.001) return Failure("Fuel tank identity/capacity changed");
			target.SetFuel(saved.litres);
			if (Math.AbsFloat(target.GetFuel() - saved.litres) > 0.01) return Failure("Fuel restore did not commit");
		}
		return true;
	}

	static bool Restore(IEntity owner, AW_EquipmentData data)
	{
		s_LastError = "";
		if (!data || !data.captured) return true;
		if (!owner || RplSession.Mode() == RplMode.Client) return false;
		for (int retired = s_Restores.Count() - 1; retired >= 0; retired--)
			if (!s_Restores[retired].m_Owner || (s_Restores[retired].m_Owner == owner && s_Restores[retired].m_Data != data)) s_Restores.Remove(retired);
		AW_EquipmentState session;
		foreach (AW_EquipmentState existing : s_Restores)
			if (existing.m_Owner == owner && existing.m_Data == data) { session = existing; break; }
		if (!session)
		{
			session = new AW_EquipmentState(); session.m_Owner = owner; session.m_Data = data;
			s_Restores.Insert(session);
		}
		if (session.m_Complete) return true;
		if (session.m_Failed) { s_LastError = session.m_Error; return false; }
		session.m_Pending = false;
		session.m_Polls++;
		bool result = true;
		if (session.m_Polls > 600) result = Failure("Equipment restore timed out while waiting for native weapon animation");
		if (result && !session.m_ItemsRestored)
		{
			CharacterControllerComponent controller = CharacterControllerComponent.Cast(owner.FindComponent(CharacterControllerComponent));
			// The runtime suspends restored AI. Finish any already-started native
			// reload/equip transaction before changing the saved inventory graph.
			if (controller && (controller.IsReloading() || controller.IsChangingItem())) return session.Pending();
			result = session.RestoreItems(); session.m_ItemsRestored = result;
		}
		if (result) result = session.RestoreWeapons();
		if (result) result = session.RestoreFuel();
		if (result && !AW_CustomArmaments.Restore(owner, data, session.m_Items)) result = Failure(AW_CustomArmaments.GetLastError());
		if (session.m_Pending) return false;
		if (!result)
		{
			if (s_LastError.IsEmpty()) Failure("Equipment restoration failed before native state could be verified");
			session.m_Failed = true; session.m_Error = s_LastError; return false;
		}
		session.m_Complete = true;
		return true;
	}
}
