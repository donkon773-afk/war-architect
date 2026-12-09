// Independent extension of OR's public stocking seam. Workshop sources stay intact.
class AWC_StorageRegistry
{
	static ref array<AROR_OutpostSupplyComponent> stores = {};
	static int serializedStores;
	static int deserializedStores;
	static int postInitCalls;
	static int deleteCalls;
	static int initNotPlaying;
	static int initNotServer;
}

modded class AROR_OutpostSupplyComponent
{
	AWC_OutpostStateComponent AWC_State() { return AWC_OutpostStateComponent.Cast(GetOwner().FindComponent(AWC_OutpostStateComponent)); }

	string AWC_Category() { return m_sCategory; }
	string AWC_Location() { return LocationId(); }
	bool AWC_WasStocked() { AWC_OutpostStateComponent state = AWC_State(); return state && state.WasStocked(); }
	void AWC_RestoreStocked(bool value) { AWC_OutpostStateComponent state = AWC_State(); if (state) state.SetStocked(value); }
	int AWC_StockLimit() { return m_iStockCount; }

	override void OnPostInit(IEntity owner)
	{
		super.OnPostInit(owner);
		AWC_StorageRegistry.postInitCalls++;
		if (!GetGame().InPlayMode()) AWC_StorageRegistry.initNotPlaying++;
		if (!Replication.IsServer()) AWC_StorageRegistry.initNotServer++;
		if (GetGame().InPlayMode() && Replication.IsServer())
			AWC_StorageRegistry.stores.Insert(this);
	}

	override void OnDelete(IEntity owner)
	{
		AWC_StorageRegistry.stores.RemoveItem(this);
		AWC_StorageRegistry.deleteCalls++;
		super.OnDelete(owner);
	}

	override int Stock_S(AROR_EFactionRole role)
	{
		AWC_OutpostStateComponent state = AWC_State();
		if (!Replication.IsServer() || !state || state.IsAwaitingLoad() || state.WasStocked()) return 0;
		InventoryStorageManagerComponent inventory = FindInventory(GetOwner());
		if (inventory)
		{
			array<IEntity> existing = {};
			inventory.GetItems(existing);
			if (!existing.IsEmpty())
			{
				// Preserve native/restored contents. A nonempty store is not a refill request.
				state.SetStocked(true);
				return 0;
			}
		}
		int placed = super.Stock_S(role);
		if (placed > 0) state.SetStocked(true);
		return placed;
	}

	protected void AWC_AddCandidate(ResourceName prefab, AROR_EFactionRole role, array<ResourceName> pool)
	{
		if (prefab.IsEmpty()) return;
		prefab = AROR_ContentPacksComponent.Resolve(prefab);
		if (prefab.IsEmpty() || pool.Contains(prefab) || !AROR_ContentPacksComponent.IsAvailableAtReadiness(prefab, role)) return;
		AROR_ContentPacksComponent packs = AROR_ContentPacksComponent.GetInstance();
		if (!packs) return;
		AROR_ContentPackEntry entry = packs.FindEntry(prefab);
		if (!entry) return;
		AROR_EFactionPresetCategory category = entry.GetCategory();
		bool accepted;
		if (m_sCategory == "Weapons") accepted = category == AROR_EFactionPresetCategory.WEAPONS;
		else if (m_sCategory == "Ammunition") accepted = category == AROR_EFactionPresetCategory.AMMUNITION;
		else if (m_sCategory == "Medical") accepted = category == AROR_EFactionPresetCategory.EQUIPMENT && entry.GetTypeValue() == AROR_EEquipmentType.MEDICAL;
		else if (m_sCategory == "Equipment")
			accepted = category == AROR_EFactionPresetCategory.GEAR || (category == AROR_EFactionPresetCategory.EQUIPMENT && entry.GetTypeValue() != AROR_EEquipmentType.MEDICAL);
		if (accepted) pool.Insert(prefab);
	}

	protected void AWC_CollectItems(array<AROR_LoadoutItem> items, AROR_EFactionRole role, array<ResourceName> pool, int depth = 0)
	{
		if (depth > 16) return;
		foreach (AROR_LoadoutItem item : items)
		{
			if (!item) continue;
			AWC_AddCandidate(item.GetPrefab(), role, pool);
			array<AROR_LoadoutItem> contents = {};
			item.GetContents(contents);
			AWC_CollectItems(contents, role, pool, depth + 1);
		}
	}

	override protected void StockPool(notnull AROR_FactionPreset preset, AROR_EFactionRole role, notnull array<ResourceName> pool)
	{
		int readiness = 1;
		AROR_OperationManagerComponent operations = AROR_OperationManagerComponent.GetInstance();
		if (operations) readiness = operations.GetReadinessLevel(role);
		array<AROR_FactionPresetEntry> units = {};
		preset.GetAllEntries(AROR_EFactionPresetCategory.UNITS, units);
		foreach (AROR_FactionPresetEntry candidate : units)
		{
			AROR_FactionPresetUnit unit = AROR_FactionPresetUnit.Cast(candidate);
			if (!unit || !unit.HasLoadouts()) continue;
			AROR_UnitLoadout kit = unit.PickLoadout(readiness);
			if (!kit) continue;
			array<AROR_LoadoutWeapon> weapons = {};
			kit.GetWeapons(weapons);
			foreach (AROR_LoadoutWeapon weapon : weapons)
			{
				AWC_AddCandidate(weapon.GetPrefab(), role, pool);
				AWC_AddCandidate(weapon.GetMagazine(), role, pool);
			}
			array<AROR_LoadoutClothing> clothing = {};
			kit.GetClothing(clothing);
			foreach (AROR_LoadoutClothing worn : clothing)
			{
				AWC_AddCandidate(worn.GetPrefab(), role, pool);
				array<AROR_LoadoutItem> carried = {};
				worn.GetContents(carried);
				AWC_CollectItems(carried, role, pool);
			}
			array<AROR_LoadoutItem> loose = {};
			kit.GetItems(loose);
			AWC_CollectItems(loose, role, pool);
		}
	}
}

// Authored on our eight finite storage prefabs with an explicit stable GUID.
// Native entity/inventory formats stay unchanged, including for pre-addon saves.
[ComponentEditorProps(category: "GameScripted/AWCompat", description: "Persistent finite outpost stock allocation")]
class AWC_OutpostStateComponentClass : ScriptComponentClass {}

class AWC_OutpostStateComponent : ScriptComponent
{
	protected bool m_bStocked;
	protected bool m_bRestored;
	protected bool m_bAwaitingLoad;
	bool WasStocked() { return m_bStocked; }
	bool WasRestored() { return m_bRestored; }
	bool IsAwaitingLoad() { return m_bAwaitingLoad; }
	void SetStocked(bool value) { m_bStocked = value; }
	void RestoreStocked(bool value) { m_bStocked = value; m_bRestored = true; m_bAwaitingLoad = false; }

	override void OnPostInit(IEntity owner)
	{
		super.OnPostInit(owner);
		if (!GetGame().InPlayMode() || !Replication.IsServer() || m_bRestored) return;
		PersistenceSystem persistence = PersistenceSystem.GetInstance();
		SaveGameManager saves = GetGame().GetSaveGameManager();
		// Only entities present during initial native restore qualify for migration.
		// A crate created later in a running saved session remains a new crate.
		m_bAwaitingLoad = saves && saves.GetActiveSave() && (!persistence || persistence.GetState() < EPersistenceSystemState.ACTIVE);
		if (m_bAwaitingLoad) GetGame().GetCallqueue().CallLater(FinishLegacyLoad, 100, false);
	}
	protected void FinishLegacyLoad()
	{
		if (!m_bAwaitingLoad || m_bRestored) return;
		PersistenceSystem persistence = PersistenceSystem.GetInstance();
		if (!persistence || persistence.GetState() < EPersistenceSystemState.ACTIVE)
		{
			GetGame().GetCallqueue().CallLater(FinishLegacyLoad, 100, false);
			return;
		}
		// Do not permit new allocation after a failed or shutting-down native restore.
		if (persistence.GetState() != EPersistenceSystemState.ACTIVE) return;
		m_bAwaitingLoad = false;
		// Old OR saves have no AWC component record. Preserve their inventory and
		// conservatively forbid an extra allocation, including already-looted boxes.
		if (persistence.WasDataLoaded()) m_bStocked = true;
	}
	override void OnDelete(IEntity owner)
	{
		if (GetGame()) GetGame().GetCallqueue().Remove(FinishLegacyLoad);
		super.OnDelete(owner);
	}
}

class AWC_OutpostStateSerializer : ScriptedComponentSerializer
{
	override static typename GetTargetType() { return AWC_OutpostStateComponent; }
	override static EComponentDeserializeEvent GetDeserializeEvent() { return EComponentDeserializeEvent.AFTER_ENTITY_FINALIZE; }
	override protected ESerializeResult Serialize(notnull IEntity owner, notnull GenericComponent component, notnull SaveContext context)
	{
		AWC_OutpostStateComponent state = AWC_OutpostStateComponent.Cast(component);
		if (!state) return ESerializeResult.ERROR;
		context.WriteValue("version", 1);
		context.WriteValue("stocked", state.WasStocked());
		AWC_StorageRegistry.serializedStores++;
		return ESerializeResult.OK;
	}
	override protected bool Deserialize(notnull IEntity owner, notnull GenericComponent component, notnull LoadContext context)
	{
		AWC_OutpostStateComponent state = AWC_OutpostStateComponent.Cast(component);
		int version;
		bool stocked;
		if (!state || !context.ReadValue("version", version) || version != 1 || !context.ReadValue("stocked", stocked)) return false;
		state.RestoreStocked(stocked);
		AWC_StorageRegistry.deserializedStores++;
		return true;
	}
}
