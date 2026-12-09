// Opt-in functional QA. Only a profile carrying enabled=true is mutated.
class AWC_StorageOptions : JsonApiStruct
{
	bool enabled;
	bool nativePersistence = true;
	bool quickReload;
	bool legacyReload;
	bool dagrFixture;
	ref array<string> rhsFixturePrefabs = {};
	int expectedContainers = 76;
	void AWC_StorageOptions() { RegV("enabled"); RegV("nativePersistence"); RegV("quickReload"); RegV("legacyReload"); RegV("dagrFixture"); RegV("rhsFixturePrefabs"); RegV("expectedContainers"); }
}
class AWC_StorageRecord : JsonApiStruct
{
	string key;
	string contents;
	int remaining;
	bool stocked;
	string nativeId;
	string componentId;
	void AWC_StorageRecord() { RegV("key"); RegV("contents"); RegV("remaining"); RegV("stocked"); RegV("nativeId"); RegV("componentId"); }
}
class AWC_StorageProof : JsonApiStruct
{
	string phase;
	string playthrough;
	int transfers;
	int zones;
	int stations;
	bool nestedFixture;
	bool existingContentFixture;
	bool dagrFixture;
	bool quickReload;
	bool legacyReload;
	int legacyOmitted;
	int changedFixtureMagazines;
	int observedFixtureMuzzles;
	int clearedFixtureChambers;
	int emptyCategories;
	ref array<ref AWC_StorageRecord> stores = {};
	void AWC_StorageProof() { RegV("phase"); RegV("playthrough"); RegV("transfers"); RegV("zones"); RegV("stations"); RegV("nestedFixture"); RegV("existingContentFixture"); RegV("dagrFixture"); RegV("quickReload"); RegV("legacyReload"); RegV("legacyOmitted"); RegV("changedFixtureMagazines"); RegV("observedFixtureMuzzles"); RegV("clearedFixtureChambers"); RegV("emptyCategories"); RegV("stores"); }
}

class AWC_StorageSmoke
{
	static ref AWC_StorageSmoke s_Instance;
	protected ref AWC_StorageOptions m_Options;
	protected ref AWC_StorageProof m_Proof;
	protected ref SaveGameOperationCallback m_SaveCallback;
	protected ref array<AROR_OutpostSupplyComponent> m_Stores = {};
	protected IEntity m_Actor;
	protected IEntity m_Item;
	protected InventoryStorageManagerComponent m_ActorInventory;
	protected InventoryStorageManagerComponent m_BoxInventory;
	protected BaseInventoryStorageComponent m_BoxStorage;
	protected int m_Ticks;
	protected int m_Index;
	protected int m_Stage;
	protected int m_Before;
	protected int m_ActorSpawnTick;
	protected int m_USZones;
	protected int m_USSRZones;
	protected ref array<string> m_EmptiedCategories = {};
	protected ref array<IEntity> m_LootedItems = {};
	protected IEntity m_NestedContainer;
	protected IEntity m_NestedMagazine;
	protected ref array<IEntity> m_ModFixtures = {};
	protected int m_ModDepositFailures;
	protected BaseInventoryStorageComponent m_NestedStorage;
	protected bool m_Finished;
	protected int m_LegacyOmitted;

	// The QA-only modded serializer below omits a component record during an
	// explicitly opted-in legacy save, preserving native entity/inventory data.
	static bool OmitLegacyStateForTest()
	{
		if (!s_Instance || !s_Instance.m_Options || !s_Instance.m_Options.legacyReload || !s_Instance.m_Proof || s_Instance.m_Finished || s_Instance.m_Proof.phase == "reload") return false;
		s_Instance.m_LegacyOmitted++;
		return true;
	}

	static void Start()
	{
		if (s_Instance || !Replication.IsServer() || !FileIO.FileExists("$profile:AWC-storage-smoke.json")) return;
		AWC_StorageOptions options = new AWC_StorageOptions();
		if (!options.LoadFromFile("$profile:AWC-storage-smoke.json") || !options.enabled) return;
		s_Instance = new AWC_StorageSmoke();
		s_Instance.m_Options = options;
		if (options.legacyReload && !options.quickReload) { s_Instance.Fail("legacy probe requires its separate quick-reload fixture"); return; }
		s_Instance.m_Proof = new AWC_StorageProof();
		if (FileIO.FileExists("$profile:AWC-storage-proof.json"))
		{
			if (!s_Instance.m_Proof.LoadFromFile("$profile:AWC-storage-proof.json")) { s_Instance.Fail("proof cannot be read"); return; }
			if (s_Instance.m_Proof.phase != "reload" && s_Instance.m_Proof.phase != "initial-start") { s_Instance.Fail("profile contains a prior completed/unfinished QA proof; use a fresh isolated profile"); return; }
			if (s_Instance.m_Proof.quickReload != options.quickReload || s_Instance.m_Proof.legacyReload != options.legacyReload) { s_Instance.Fail("QA mode differs from the saved proof"); return; }
		}
		else
		{
			s_Instance.m_Proof.quickReload = options.quickReload;
			s_Instance.m_Proof.legacyReload = options.legacyReload;
		}
		Print("[AWC_STORAGE] START: waiting for actual native stores, zones and catalogs");
		GetGame().GetCallqueue().CallLater(s_Instance.Tick, 250, true);
	}
	static void Stop()
	{
		if (s_Instance && GetGame()) GetGame().GetCallqueue().Remove(s_Instance.Tick);
		s_Instance = null;
	}
	protected bool Fail(string reason)
	{
		m_Finished = true;
		if (GetGame()) GetGame().GetCallqueue().Remove(Tick);
		string marker = "[AWC_STORAGE] FAIL: ";
		if (m_Options && m_Options.quickReload) marker = "[AWC_RELOAD] FAIL: ";
		if (m_Options && m_Options.legacyReload) marker = "[AWC_LEGACY] FAIL: ";
		Print(marker + reason, LogLevel.ERROR);
		return false;
	}
	protected void Pass(string scope)
	{
		m_Finished = true;
		GetGame().GetCallqueue().Remove(Tick);
		m_Proof.phase = "passed";
		m_Proof.SaveToFile("$profile:AWC-storage-proof.json");
		string marker = "[AWC_STORAGE] PASS: ";
		if (m_Options.quickReload) marker = "[AWC_RELOAD] PASS: ";
		if (m_Options.legacyReload) marker = "[AWC_LEGACY] PASS: ";
		Print(marker + scope + " containers=" + m_Stores.Count().ToString() + " transfers=" + m_Proof.transfers.ToString() + " zones=" + m_Proof.zones.ToString() + " stations=" + m_Proof.stations.ToString());
	}
	protected static IEntity Spawn(ResourceName prefab, vector position)
	{
		Resource resource = Resource.Load(prefab);
		if (!resource || !resource.IsValid()) return null;
		EntitySpawnParams params = new EntitySpawnParams();
		params.TransformMode = ETransformMode.WORLD;
		params.Transform[3] = position;
		return GetGame().SpawnEntityPrefab(resource, GetGame().GetWorld(), params);
	}
	protected static string Prefab(IEntity entity)
	{
		if (!entity || !entity.GetPrefabData()) return "";
		return entity.GetPrefabData().GetPrefabName();
	}
	protected static int Count(BaseInventoryStorageComponent storage)
	{
		array<IEntity> items = {};
		storage.GetAll(items, false);
		return items.Count();
	}
	protected static string ItemSignature(IEntity item, array<IEntity> visited, int depth = 0)
	{
		if (!item || visited.Contains(item)) return "";
		if (depth > 32) return "INVALID_DEPTH";
		visited.Insert(item);
		string value = Prefab(item);
		if (value.Contains("DestructibleArmorPlate"))
		{
			DamageManagerComponent armor = DamageManagerComponent.Cast(item.FindComponent(DamageManagerComponent));
			if (!armor) return value + "(health=UNAVAILABLE)";
			int scaledHealth = Math.Round(armor.GetHealthScaled() * 10000);
			value += "(health=" + scaledHealth.ToString() + ")";
		}
		BaseMagazineComponent magazine = BaseMagazineComponent.Cast(item.FindComponent(BaseMagazineComponent));
		if (magazine) value += "(ammo=" + magazine.GetAmmoCount().ToString() + ")";
		BaseWeaponComponent weapon = BaseWeaponComponent.Cast(item.FindComponent(BaseWeaponComponent));
		if (weapon)
		{
			array<BaseMuzzleComponent> muzzles = {}; weapon.GetMuzzlesList(muzzles);
			for (int index = 0; index < muzzles.Count(); index++)
			{
				BaseMuzzleComponent muzzle = muzzles[index];
				string magazinePrefab;
				if (muzzle.GetMagazine()) magazinePrefab = Prefab(muzzle.GetMagazine().GetOwner());
				value += "(muzzle=" + index.ToString() + ",ammo=" + muzzle.GetAmmoCount().ToString() + ",mag=" + magazinePrefab + ",mode=" + muzzle.GetFireModeIndex().ToString();
				RocketEjectorMuzzleComponent rocket = RocketEjectorMuzzleComponent.Cast(muzzle);
				if (rocket) value += ",barrel=" + muzzle.GetCurrentBarrelIndex().ToString();
				for (int barrel = 0; barrel < muzzle.GetBarrelsCount(); barrel++)
				{
					value += ",chamber=" + muzzle.IsBarrelChambered(barrel).ToString();
					if (rocket) value += ",projectile=" + Prefab(rocket.GetBarrelProjectile(barrel));
				}
				value += ")";
			}
		}
		array<Managed> storages = {};
		item.FindComponents(BaseInventoryStorageComponent, storages);
		array<string> children = {};
		foreach (Managed managed : storages)
		{
			BaseInventoryStorageComponent storage = BaseInventoryStorageComponent.Cast(managed);
			array<IEntity> contents = {}; storage.GetAll(contents, false);
			foreach (IEntity child : contents)
			{
				string nested = ItemSignature(child, visited, depth + 1);
				if (!nested.IsEmpty()) children.Insert(nested);
			}
		}
		children.Sort();
		value += "[";
		foreach (string childValue : children) value += childValue + ";";
		return value + "]";
	}
	protected static string Signature(BaseInventoryStorageComponent storage)
	{
		array<IEntity> items = {};
		array<string> prefabs = {};
		array<IEntity> visited = {};
		storage.GetAll(items, false);
		foreach (IEntity item : items) prefabs.Insert(ItemSignature(item, visited));
		prefabs.Sort();
		string signature;
		foreach (string prefab : prefabs) signature += prefab + "|";
		return signature;
	}
	protected static AROR_EFactionRole Role(AROR_OutpostSupplyComponent store)
	{
		IEntity entity = store.GetOwner();
		for (int depth = 0; entity && depth < 16; depth++)
		{
			AROR_LocationComponent location = AROR_LocationComponent.Cast(entity.FindComponent(AROR_LocationComponent));
			if (location) return location.GetControllingRole();
			entity = entity.GetParent();
		}
		return AROR_EFactionRole.OCCUPIERS;
	}
	protected bool SelectStore(int index)
	{
		AROR_OutpostSupplyComponent store = m_Stores[index];
		IEntity owner = store.GetOwner();
		if (m_Options.nativePersistence)
		{
			PersistenceSystem persistence = PersistenceSystem.GetInstance();
			if (!persistence || !persistence.IsTracked(owner)) return Fail("outpost container is not tracked by native persistence: " + store.AWC_Location() + "/" + store.AWC_Category());
			EntityPersistenceConfig config = EntityPersistenceConfig.Cast(persistence.GetConfig(owner));
			if (!config) return Fail("tracked outpost has no native entity persistence config");
			if (!config.m_bStorageRoot || !config.m_bSelfSpawn)
			{
				Print("[AWC_STORAGE] CONFIG_DIAG: root=" + config.m_bStorageRoot.ToString() + " selfSpawn=" + config.m_bSelfSpawn.ToString() + " parentHandling=" + config.m_eParentHandling.ToString() + " expectedParentHandling=IGNORE");
				return Fail("outpost-specific native persistence config was not selected");
			}
			if (index == 0)
			{
				IEntity trackedParent = persistence.GetTrackedParent(owner);
				string parentDescription = "none (independent record)";
				if (trackedParent) parentDescription = trackedParent.GetName() + " at " + trackedParent.GetOrigin().ToString();
				Print("[AWC_STORAGE] CONFIG_SELECTED: root=" + config.m_bStorageRoot.ToString() + " selfSpawn=" + config.m_bSelfSpawn.ToString() + " trackedParent=" + parentDescription);
			}
		}
		m_BoxInventory = InventoryStorageManagerComponent.Cast(owner.FindComponent(InventoryStorageManagerComponent));
		m_BoxStorage = BaseInventoryStorageComponent.Cast(owner.FindComponent(BaseInventoryStorageComponent));
		if (!m_BoxInventory || !m_BoxStorage) return Fail("missing real inventory at " + store.AWC_Location() + "/" + store.AWC_Category());
		if (SCR_ArsenalInventoryStorageManagerComponent.Cast(m_BoxInventory)) return Fail("finite store replaced by an arsenal");
		ActionsManagerComponent actions = ActionsManagerComponent.Cast(owner.FindComponent(ActionsManagerComponent));
		if (!actions) return Fail("no action manager on store");
		array<BaseUserAction> allActions = {};
		actions.GetActionsList(allActions);
		bool openAction;
		foreach (BaseUserAction action : allActions) if (SCR_OpenStorageAction.Cast(action)) openAction = true;
		if (!openAction) return Fail("native open-storage action missing");
		return true;
	}
	protected void InspectConfigTree(BaseContainer container, string path, out int entries, out int ownedRules)
	{
		if (!container) return;
		BaseContainer rule = container.GetObject("Rule");
		if (rule)
		{
			entries++;
			string componentClass;
			if (rule.GetClassName() == "ComponentClassPersistenceConfigRule") rule.Get("ComponentClass", componentClass);
			if (componentClass == "AWC_OutpostStateComponent" || path.Contains("/Storages/"))
			{
				int configuredPriority;
				container.Get("Priority", configuredPriority);
				string collection;
				int nativeParent;
				bool nativeSelfSpawn;
				container.Get("Collection", collection); container.Get("ParentHandling", nativeParent); container.Get("SelfSpawn", nativeSelfSpawn);
				Print("[AWC_STORAGE] CONFIG_CANDIDATE: path=" + path + " rule=" + rule.GetClassName() + " priority=" + configuredPriority.ToString() + " collection=" + collection + " parent=" + nativeParent.ToString() + " selfSpawn=" + nativeSelfSpawn.ToString());
			}
			if (componentClass == "AWC_OutpostStateComponent")
			{
				ownedRules++;
				int priority, handling; bool storageRoot, selfSpawn;
				container.Get("Priority", priority); container.Get("ParentHandling", handling);
				container.Get("StorageRoot", storageRoot); container.Get("SelfSpawn", selfSpawn);
				BaseContainerList serializers = container.GetObjectArray("ComponentSerializers");
				string names;
				if (serializers) for (int n = 0; n < serializers.Count(); n++) names += serializers[n].GetClassName() + ";";
				Print("[AWC_STORAGE] CONFIG_SOURCE_RULE: path=" + path + " component=" + componentClass + " priority=" + priority.ToString() + " parent=" + handling.ToString() + " root=" + storageRoot.ToString() + " selfSpawn=" + selfSpawn.ToString() + " serializers=" + names);
			}
		}
		BaseContainerList children = container.GetObjectArray("Configurations");
		if (!children) return;
		for (int i = 0; i < children.Count(); i++) InspectConfigTree(children[i], path + "/" + children[i].GetName(), entries, ownedRules);
	}
	protected void InspectPersistenceResource()
	{
		ResourceName configPath;
		Resource systemsResource = Resource.Load("{C50579A2EC48E8EF}Configs/Systems/MissionSystems.conf");
		if (systemsResource && systemsResource.IsValid())
		{
			BaseContainer systems = systemsResource.GetResource().ToBaseContainer();
			BaseContainerList entries = systems.GetObjectArray("Systems");
			if (entries) for (int i = 0; i < entries.Count(); i++) if (entries[i].GetClassName() == "SCR_PersistenceSystem") entries[i].Get("Config", configPath);
		}
		Print("[AWC_STORAGE] CONFIG_LINK: native MissionSystems persistence=" + configPath);
		if (configPath.IsEmpty()) return;
		Resource resource = Resource.Load(configPath);
		if (!resource || !resource.IsValid()) { Print("[AWC_STORAGE] CONFIG_SOURCE: native resource is unavailable"); return; }
		int entries, ownedRules;
		InspectConfigTree(resource.GetResource().ToBaseContainer(), "EditableMission", entries, ownedRules);
		Print("[AWC_STORAGE] CONFIG_SOURCE: parsedRules=" + entries.ToString() + " outpostRules=" + ownedRules.ToString());
	}
	protected bool CaptureNativeIdentity(AROR_OutpostSupplyComponent store, AWC_StorageRecord record)
	{
		IEntity owner = store.GetOwner();
		JsonSaveContext identity = new JsonSaveContext();
		identity.WriteValue("id", PersistenceSystem.GetInstance().GetId(owner));
		JsonLoadContext readIdentity = new JsonLoadContext();
		if (!readIdentity.LoadFromString(identity.SaveToString()) || !readIdentity.ReadValue("id", record.nativeId) || record.nativeId.IsEmpty()) return Fail("cannot read actual native persistence ID");
		AWC_OutpostStateComponent state = store.AWC_State();
		if (!state) return Fail("outpost has no authored persistent state component");
		BaseContainer source = state.GetComponentSource(owner);
		if (!source) return Fail("outpost component has no source identifier");
		record.componentId = state.ClassName() + ":" + SCR_ResourceNameUtils.GetPrefabGUID(source.GetResourceName());
		return true;
	}
	protected void WriteNativeRecord(AROR_OutpostSupplyComponent store, string filename)
	{
		JsonSaveContext context = new JsonSaveContext();
		ESerializeResult result = PersistenceSystem.GetInstance().Serialize(store.GetOwner(), context);
		bool written = context.SaveToFile(filename);
		Print("[AWC_RELOAD] NATIVE_RECORD: file=" + filename + " result=" + result.ToString() + " wrote=" + written.ToString());
	}
	protected void SnapshotQuickStores()
	{
		for (int index = 0; index < m_Stores.Count(); index++)
		{
			if (!SelectStore(index)) return;
			AROR_OutpostSupplyComponent store = m_Stores[index];
			AWC_StorageRecord record = new AWC_StorageRecord();
			record.key = store.AWC_Location() + "/" + store.AWC_Category();
			record.contents = Signature(m_BoxStorage); record.remaining = Count(m_BoxStorage); record.stocked = store.AWC_WasStocked();
			if (!CaptureNativeIdentity(store, record)) return;
			m_Proof.stores.Insert(record);
		}
		WriteNativeRecord(m_Stores[0], "$profile:AWC-storage-native-before.json");
		Print("[AWC_RELOAD] SNAPSHOT: 76 real stores, first store stocked and one item removed; full transfer fixture not executed");
		BeginSave();
	}
	protected bool ObserveServices(IEntity entity, string locationId, int depth = 0)
	{
		if (!entity || depth > 24) return true;
		SCR_VehicleWeaponSupportStationComponent station = SCR_VehicleWeaponSupportStationComponent.Cast(entity.FindComponent(SCR_VehicleWeaponSupportStationComponent));
		if (station)
		{
			SCR_ArsenalComponent arsenal = SCR_ArsenalComponent.Cast(entity.FindComponent(SCR_ArsenalComponent));
			SCR_ArsenalInventoryStorageManagerComponent inventory = SCR_ArsenalInventoryStorageManagerComponent.Cast(entity.FindComponent(SCR_ArsenalInventoryStorageManagerComponent));
			if (!arsenal || !inventory || arsenal.GetArsenalInventoryComponent() != inventory) return Fail("helicopter service has no bound native arsenal inventory");
			array<BaseInventoryStorageComponent> storages = {};
			inventory.GetStorages(storages);
			if (storages.IsEmpty()) return Fail("helicopter arsenal has no managed storage");
			Print("[AWC_STORAGE] STATION: location=" + locationId + " prefab=" + Prefab(entity) + " position=" + entity.GetOrigin().ToString() + " offset=" + station.GetOffset().ToString() + " storages=" + storages.Count().ToString());
			m_Proof.stations++;
		}
		SCR_SupportStationAreaMeshComponent mesh = SCR_SupportStationAreaMeshComponent.Cast(entity.FindComponent(SCR_SupportStationAreaMeshComponent));
		if (mesh)
		{
			SCR_BaseSupportStationComponent linked = SCR_BaseSupportStationComponent.FindSupportStation(entity, ESupportStationType.VEHICLE_WEAPON, SCR_EComponentFinderQueryFlags.ENTITY | SCR_EComponentFinderQueryFlags.SLOTS | SCR_EComponentFinderQueryFlags.PARENT);
			if (linked && linked.GetOffset() != vector.Zero && linked.GetOwner() != entity)
			{
				vector transform[4]; entity.GetLocalTransform(transform);
				string stationPrefab = Prefab(linked.GetOwner());
				Print("[AWC_STORAGE] ZONE: location=" + locationId + " station=" + stationPrefab + " position=" + entity.GetOrigin().ToString() + " local=" + transform[3].ToString() + " expected=" + linked.GetOffset().ToString());
				if (vector.Distance(transform[3], linked.GetOffset()) > 0.0001) return Fail("actual service zone differs from station offset: " + entity.GetOrigin().ToString());
				if (linked.GetRange() <= 0) return Fail("service zone has no usable range");
				// Embedded world entities do not necessarily retain a prefab name.
				// Their actual location root is the verified source-composition identity.
				if (locationId == "everon_airport") m_USZones++;
				else if (locationId == "everon_fortress_vostok") m_USSRZones++;
				m_Proof.zones++;
			}
		}
		IEntity child = entity.GetChildren();
		while (child)
		{
			if (!ObserveServices(child, locationId, depth + 1)) return false;
			child = child.GetSibling();
		}
		return true;
	}
	protected bool ObserveAllServices()
	{
		AROR_LocationManagerComponent locations = AROR_LocationManagerComponent.GetInstance();
		if (!locations) return false;
		AROR_LocationComponent delaware = locations.GetLocationById("everon_airport");
		AROR_LocationComponent vostok = locations.GetLocationById("everon_fortress_vostok");
		if (!delaware || !vostok) return false;
		m_Proof.stations = 0; m_Proof.zones = 0; m_USZones = 0; m_USSRZones = 0;
		if (!ObserveServices(delaware.GetOwner(), delaware.GetId()) || !ObserveServices(vostok.GetOwner(), vostok.GetId())) return false;
		Print("[AWC_STORAGE] SERVICE_COUNTS: stations=" + m_Proof.stations.ToString() + " zones=" + m_Proof.zones.ToString() + " US=" + m_USZones.ToString() + " USSR=" + m_USSRZones.ToString());
		// Vanilla USSR pads have their own nonzero 11.981/0/-2.449 offset too.
		if (m_Proof.stations != 5 || m_Proof.zones != 5 || m_USZones != 3 || m_USSRZones != 2) return Fail("unexpected real helicopter station/offset-zone count");
		return true;
	}
	protected ResourceName TestItem(string category)
	{
		if (category == "Weapons") return "{3E413771E1834D2F}Prefabs/Weapons/Rifles/M16/Rifle_M16A2.et";
		if (category == "Ammunition") return "{FB5EB0F6D447E858}Prefabs/Weapons/Magazines/Magazine_556x45_STANAG_30rnd_M193_Ball.et";
		if (category == "Medical") return "{A81F501D3EF6F38E}Prefabs/Items/Medicine/FieldDressing_01/FieldDressing_US_01.et";
		return "{61D4F80E49BF9B12}Prefabs/Items/Equipment/Compass/Compass_SY183.et";
	}
	protected void Tick()
	{
		if (m_Finished) return;
		m_Ticks++;
		int timeoutTicks = 1200;
		if (m_Options.quickReload) timeoutTicks = 240;
		if (m_Ticks > timeoutTicks) { Fail("native operation timeout, stage=" + m_Stage.ToString()); return; }
		if (m_Ticks % 40 == 0)
		{
			bool packsReady = AROR_ContentPacksComponent.GetInstance() != null;
			Print("[AWC_STORAGE] PROGRESS: stage=" + m_Stage.ToString() + " store=" + m_Index.ToString() + " transfers=" + m_Proof.transfers.ToString() + " registry=" + AWC_StorageRegistry.stores.Count().ToString() + " deserialized=" + AWC_StorageRegistry.deserializedStores.ToString() + " postInit=" + AWC_StorageRegistry.postInitCalls.ToString() + " deleted=" + AWC_StorageRegistry.deleteCalls.ToString() + " initNotPlaying=" + AWC_StorageRegistry.initNotPlaying.ToString() + " initNotServer=" + AWC_StorageRegistry.initNotServer.ToString() + " packs=" + packsReady.ToString() + " server=" + Replication.IsServer().ToString() + " playMode=" + GetGame().InPlayMode().ToString());
		}
		if (m_Stage == 0)
		{
			if (m_Ticks < 24 || AWC_StorageRegistry.stores.Count() < m_Options.expectedContainers || !AROR_ContentPacksComponent.GetInstance()) return;
			SaveGameManager initialManager = SaveGameManager.Get();
			if (m_Options.nativePersistence && m_Proof.phase != "reload")
			{
				if (!initialManager) { Fail("native save manager is absent"); return; }
				if (!initialManager.IsSavingEnabled())
				{
					if (m_Proof.phase == "initial-start") { Fail("official mission-header transition did not enable native saving"); return; }
					if (initialManager.GetActiveSave()) { Fail("refusing scenario transition from an existing save"); return; }
					m_Proof.phase = "initial-start";
					m_Proof.playthrough = "AWC-QA-" + System.GetUnixTime().ToString();
					if (!m_Proof.SaveToFile("$profile:AWC-storage-proof.json")) { Fail("cannot persist mission-header handoff"); return; }
					GetGame().GetCallqueue().Remove(Tick);
					Print("[AWC_STORAGE] STARTING_SCENARIO: official OR mission header through native StartPlaythrough");
					initialManager.StartPlaythrough("{54C4A42201F3F359}Missions/AROR_Everon.conf", m_Proof.playthrough, true);
					return;
				}
				if (m_Proof.phase == "initial-start")
				{
					string mission = SaveGameManager.GetCurrentMissionResource();
					if (!mission.Contains("Missions/AROR_Everon.conf")) { Fail("native transition did not select the official mission header: " + mission); return; }
					Print("[AWC_STORAGE] SCENARIO_READY: native saving enabled, mission=" + mission);
				}
			}
			m_Stores.Copy(AWC_StorageRegistry.stores);
			if (m_Stores.Count() != m_Options.expectedContainers) { Fail("unexpected store population " + m_Stores.Count().ToString()); return; }
			InspectPersistenceResource();
			if (!ObserveAllServices()) return;
			if (m_Proof.phase == "reload") { VerifyReload(); return; }
			SaveGameManager saveManager = SaveGameManager.Get();
			if (saveManager && saveManager.GetActiveSave() && saveManager.GetActiveSave().GetPlaythroughName() != m_Proof.playthrough) { Fail("refusing to mutate an existing playthrough; use an isolated fresh QA profile"); return; }
			if (m_Options.quickReload)
			{
				if (!m_Options.nativePersistence) { Fail("quickReload requires native persistence"); return; }
				if (!SelectStore(0)) return;
				if (m_Stores[0].Stock_S(Role(m_Stores[0])) <= 0) { Fail("quick probe could not create nondefault stock"); return; }
				m_Stage = 30; return;
			}
			m_Actor = Spawn("{26A9756790131354}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Rifleman.et", m_Stores[0].GetOwner().GetOrigin() + "2 0 0");
			if (!m_Actor) { Fail("fixture character did not spawn"); return; }
			m_ActorSpawnTick = m_Ticks; m_Stage = 1;
			return;
		}
		if (m_Stage == 1)
		{
			if (m_Ticks - m_ActorSpawnTick < 20) return;
			m_ActorInventory = InventoryStorageManagerComponent.Cast(m_Actor.FindComponent(InventoryStorageManagerComponent));
			if (!m_ActorInventory) { Fail("fixture character lacks inventory"); return; }
			array<IEntity> items = {}; m_ActorInventory.GetItems(items);
			foreach (IEntity equipped : items) if (equipped && equipped.FindComponent(BaseWeaponComponent)) SCR_EntityHelper.DeleteEntityAndChildren(equipped);
			m_Stage = 2; return;
		}
		if (m_Stage == 2)
		{
			if (m_Index == m_Stores.Count()) { m_Index = 0; m_Stage = 10; return; }
			if (!SelectStore(m_Index)) return;
			m_Before = Count(m_BoxStorage);
			vector position = m_Stores[m_Index].GetOwner().GetOrigin();
			m_Actor.SetOrigin(position + "2 0 0");
			m_Item = Spawn(TestItem(m_Stores[m_Index].AWC_Category()), position + "0 1 0");
			if (!m_Item || !m_BoxInventory.TryInsertItemInStorage(m_Item, m_BoxStorage)) { Fail("native insertion rejected at store " + m_Index.ToString()); return; }
			m_Stage = 3; return;
		}
		if (m_Stage == 3)
		{
			if (!m_BoxInventory.Contains(m_Item) || Count(m_BoxStorage) != m_Before + 1) { Fail("crate insertion did not persist"); return; }
			BaseInventoryStorageComponent destination = m_ActorInventory.FindStorageForItem(m_Item);
			if (!destination || !m_ActorInventory.TryMoveItemToStorage(m_Item, destination)) { Fail("native take into character rejected"); return; }
			m_Stage = 4; return;
		}
		if (m_Stage == 4)
		{
			if (!m_ActorInventory.Contains(m_Item) || m_BoxInventory.Contains(m_Item) || Count(m_BoxStorage) != m_Before) { Fail("take duplicated/lost the real item"); return; }
			if (!m_BoxInventory.TryMoveItemToStorage(m_Item, m_BoxStorage)) { Fail("return from character rejected"); return; }
			m_Stage = 5; return;
		}
		if (m_Stage == 5)
		{
			if (!m_BoxInventory.Contains(m_Item) || m_ActorInventory.Contains(m_Item)) { Fail("return duplicated/lost the real item"); return; }
			if (!m_BoxInventory.TryRemoveItemFromStorage(m_Item, m_BoxStorage)) { Fail("native drop rejected"); return; }
			m_Stage = 6; return;
		}
		if (m_Stage == 6)
		{
			if (m_BoxInventory.Contains(m_Item) || m_ActorInventory.Contains(m_Item) || Count(m_BoxStorage) != m_Before) { Fail("roundtrip changed prior contents"); return; }
			SCR_EntityHelper.DeleteEntityAndChildren(m_Item); m_Item = null;
			m_Proof.transfers++; m_Index++; m_Stage = 2; return;
		}
		if (m_Stage == 9)
		{
			if (!m_BoxInventory.Contains(m_Item) || Count(m_BoxStorage) != 1) { Fail("pre-existing user deposit was not retained"); return; }
			m_Proof.existingContentFixture = true;
			m_Stage = 10; return;
		}
		if (m_Stage == 10)
		{
			if (m_Index == m_Stores.Count()) { BeginSave(); return; }
			if (!SelectStore(m_Index)) return;
			AROR_OutpostSupplyComponent store = m_Stores[m_Index];
			int before = Count(m_BoxStorage);
			if (!m_Proof.existingContentFixture && before == 0 && store.AWC_Category() == "Equipment")
			{
				m_Item = Spawn(TestItem("Equipment"), store.GetOwner().GetOrigin() + "0 1 0");
				if (!m_Item || !m_BoxInventory.TryInsertItemInStorage(m_Item, m_BoxStorage)) { Fail("pre-stock user deposit failed"); return; }
				m_Stage = 9; return;
			}
			int placed = store.Stock_S(Role(store));
			if (before == 0 && placed != store.AWC_StockLimit()) { Fail("category stock is incomplete at " + store.AWC_Location() + "/" + store.AWC_Category() + " placed=" + placed.ToString()); return; }
			if (before > 0 && placed != 0) { Fail("existing content was restocked"); return; }
			if (m_Item)
			{
				if (!m_BoxInventory.Contains(m_Item) || Count(m_BoxStorage) != before) { Fail("Stock_S changed the pre-existing user item"); return; }
				Print("[AWC_STORAGE] EXISTING: original deposited Compass retained by identity; allocation=0");
				m_Item = null;
			}
			m_Stage = 11; return;
		}
		if (m_Stage == 11)
		{
			AROR_OutpostSupplyComponent store = m_Stores[m_Index];
			m_Before = Count(m_BoxStorage);
			if (m_Before <= 0 || !store.AWC_WasStocked() || store.Stock_S(Role(store)) != 0 || Count(m_BoxStorage) != m_Before) { Fail("stock allocation is empty or repeats"); return; }
			array<IEntity> stock = {}; m_BoxStorage.GetAll(stock, false);
			m_LootedItems.Clear();
			bool emptyCategory = !m_EmptiedCategories.Contains(store.AWC_Category());
			foreach (IEntity stocked : stock)
			{
				if (!emptyCategory && !m_LootedItems.IsEmpty()) break;
				if (!m_BoxInventory.TryRemoveItemFromStorage(stocked, m_BoxStorage)) { Fail("stock loot removal rejected"); return; }
				m_LootedItems.Insert(stocked);
			}
			if (emptyCategory) m_EmptiedCategories.Insert(store.AWC_Category());
			m_Stage = 12; return;
		}
		if (m_Stage == 12)
		{
			AROR_OutpostSupplyComponent store = m_Stores[m_Index];
			if (Count(m_BoxStorage) != m_Before - m_LootedItems.Count()) { Fail("looted inventory count differs"); return; }
			foreach (IEntity looted : m_LootedItems)
			{
				if (m_BoxInventory.Contains(looted)) { Fail("looted item remains in store"); return; }
				SCR_EntityHelper.DeleteEntityAndChildren(looted);
			}
			int remaining = m_Before - m_LootedItems.Count();
			if (store.Stock_S(Role(store)) != 0 || Count(m_BoxStorage) != remaining) { Fail("looting triggers duplicate stock"); return; }
			if (remaining == 0) Print("[AWC_STORAGE] EMPTY: " + store.AWC_Location() + "/" + store.AWC_Category() + " stays empty after Stock_S");
			if (!m_Proof.nestedFixture && remaining > 0 && store.AWC_Category() == "Equipment")
			{
				m_NestedContainer = Spawn("{4805E67E2AE30F8D}Prefabs/Items/Equipment/Backpacks/Backpack_Medical_M5.et", store.GetOwner().GetOrigin() + "0 1 0");
				if (!m_NestedContainer || !m_BoxInventory.TryInsertItemInStorage(m_NestedContainer, m_BoxStorage)) { Fail("user-added nested backpack insertion failed"); return; }
				m_Stage = 13; return;
			}
			CaptureStore(); return;
		}
		if (m_Stage == 13)
		{
			if (!m_BoxInventory.Contains(m_NestedContainer)) { Fail("user backpack was not retained"); return; }
			m_NestedStorage = BaseInventoryStorageComponent.Cast(m_NestedContainer.FindComponent(BaseInventoryStorageComponent));
			if (!m_NestedStorage) { Fail("backpack has no native nested storage"); return; }
			m_NestedMagazine = Spawn(TestItem("Ammunition"), m_Stores[m_Index].GetOwner().GetOrigin() + "0 1 0");
			if (!m_NestedMagazine) { Fail("nested magazine spawn failed"); return; }
			BaseMagazineComponent magazine = BaseMagazineComponent.Cast(m_NestedMagazine.FindComponent(BaseMagazineComponent));
			if (!magazine) { Fail("nested fixture is not an actual magazine"); return; }
			magazine.SetAmmoCount(7);
			if (!m_BoxInventory.TryInsertItemInStorage(m_NestedMagazine, m_NestedStorage)) { Fail("nested magazine insertion rejected"); return; }
			m_Stage = 14; return;
		}
		if (m_Stage == 14)
		{
			array<IEntity> nested = {}; m_NestedStorage.GetAll(nested, false);
			BaseMagazineComponent magazine = BaseMagazineComponent.Cast(m_NestedMagazine.FindComponent(BaseMagazineComponent));
			if (!nested.Contains(m_NestedMagazine) || !magazine || magazine.GetAmmoCount() != 7) { Fail("nested partial magazine was not retained exactly"); return; }
			m_Proof.nestedFixture = true;
			Print("[AWC_STORAGE] NESTED: user backpack retains actual magazine with 7 rounds");
			if (m_Options.dagrFixture)
			{
				if (!InsertModFixtures()) return;
				m_Stage = 15; return;
			}
			CaptureStore(); return;
		}
		if (m_Stage == 15)
		{
			if (!VerifyModFixtures()) return;
			CaptureStore(); return;
		}
		if (m_Stage == 30)
		{
			array<IEntity> stock = {}; m_BoxStorage.GetAll(stock, false);
			if (stock.Count() < 2 || !m_Stores[0].AWC_WasStocked()) { Fail("quick probe requires positive nondefault stock"); return; }
			m_Before = stock.Count(); m_Item = stock[0];
			if (!m_BoxInventory.TryRemoveItemFromStorage(m_Item, m_BoxStorage)) { Fail("quick probe native loot removal rejected"); return; }
			m_Stage = 31; return;
		}
		if (m_Stage == 31)
		{
			if (m_BoxInventory.Contains(m_Item) || Count(m_BoxStorage) != m_Before - 1) { Fail("quick probe loot did not change real inventory"); return; }
			SCR_EntityHelper.DeleteEntityAndChildren(m_Item); m_Item = null;
			if (m_Options.dagrFixture)
			{
				if (!InsertModFixtures()) return;
				m_Stage = 32; return;
			}
			SnapshotQuickStores(); return;
		}
		if (m_Stage == 32)
		{
			if (!VerifyModFixtures()) return;
			SnapshotQuickStores(); return;
		}
	}
	protected static array<ResourceName> RequiredModFixtures()
	{
		array<ResourceName> fixtures = {"{B1798B0F1258B765}Prefabs/Items/Equipment/Navigation/DAGR/DAGR.et",
			"{9ADA1F5B703C1980}Prefabs/Characters/Vests/Vest_PCGen_III/Plates/DestructibleArmorPlate_PCGenIII_ESAPIrevJ_Left.et",
			"{5A047A7C413EE006}Prefabs/Characters/Vests/Vest_PCGen_III/Plates/DestructibleArmorPlate_PCGenIII_ESAPIrevJ_Right.et",
			"{1B4129A0C0C752A3}Prefabs/Characters/Vests/Vest_PCGen_III/Plates/DestructibleArmorPlate_PCGenIII_ESAPIrevJ_Back.et",
			"{88E31AB238FFCB0A}Prefabs/Characters/Vests/Vest_PCGen_III/Plates/DestructibleArmorPlate_PCGenIII_ESAPIrevJ_Front.et",
			"{5F7EF7FEBC39B874}Prefabs/Items/Equipment/Nightvision/HelstarStrobe/Helstar.et"};
		if (s_Instance && s_Instance.m_Options && s_Instance.m_Options.rhsFixturePrefabs)
		{
			foreach (string candidate : s_Instance.m_Options.rhsFixturePrefabs)
			{
				ResourceName prefab = candidate;
				if (!prefab.IsEmpty() && !fixtures.Contains(prefab)) fixtures.Insert(prefab);
			}
		}
		return fixtures;
	}
	protected bool InsertModFixtures()
	{
		m_ModFixtures.Clear(); m_ModDepositFailures = 0;
		array<ResourceName> fixtures = RequiredModFixtures();
		if (fixtures.Count() > 128) return Fail("RHS equipment probe exceeds its 128-item bound");
		PersistenceSystem persistence = PersistenceSystem.GetInstance();
		foreach (ResourceName prefab : fixtures)
		{
			IEntity item = Spawn(prefab, m_Stores[m_Index].GetOwner().GetOrigin() + "0 1 0");
			if (!item) { m_ModDepositFailures++; Print("[AWC_STORAGE] DEPOSIT_DIAG: spawn=false prefab=" + prefab); continue; }
			m_ModFixtures.Insert(item);
			InventoryItemComponent inventoryItem = InventoryItemComponent.Cast(item.FindComponent(InventoryItemComponent));
			bool tracked = persistence && persistence.IsTracked(item);
			PersistenceConfig config;
			if (tracked) config = persistence.GetConfig(item);
			bool configured = config != null;
			bool locked, parentSlot;
			float weight, volume;
			if (inventoryItem)
			{
				locked = inventoryItem.IsLocked(); parentSlot = inventoryItem.GetParentSlot() != null;
				weight = inventoryItem.GetTotalWeight(); volume = inventoryItem.GetTotalVolume();
			}
			bool canInsert = m_BoxInventory.CanInsertItemInStorage(item, m_BoxStorage);
			bool accepted = m_BoxInventory.TryInsertItemInStorage(item, m_BoxStorage);
			bool contained = m_BoxInventory.Contains(item);
			Print("[AWC_STORAGE] DEPOSIT_DIAG: prefab=" + prefab + " trackedNow=" + tracked.ToString() + " configNow=" + configured.ToString() + " locked=" + locked.ToString() + " parentSlot=" + parentSlot.ToString() + " weight=" + weight.ToString() + " volume=" + volume.ToString() + " canInsert=" + canInsert.ToString() + " accepted=" + accepted.ToString() + " containsNow=" + contained.ToString());
			// Actual retention is checked on the next tick; preserve return values for diagnosis.
			if (prefab.Contains("DestructibleArmorPlate"))
			{
				DamageManagerComponent armor = DamageManagerComponent.Cast(item.FindComponent(DamageManagerComponent));
				if (!armor || armor.GetHealthScaled() <= 0.75) { m_ModDepositFailures++; Print("[AWC_STORAGE] DEPOSIT_DIAG: armor has no positive initial health: " + prefab); }
				else armor.SetHealthScaled(0.5);
			}
		}
		return true;
	}
	protected bool MutateFixtureAmmo(IEntity item)
	{
		BaseMagazineComponent magazine = BaseMagazineComponent.Cast(item.FindComponent(BaseMagazineComponent));
		if (magazine && !magazine.IsUsed() && magazine.GetAmmoCount() > 0)
		{
			int before = magazine.GetAmmoCount();
			int remaining = Math.Min(7, before - 1);
			magazine.SetAmmoCount(remaining);
			if (magazine.GetAmmoCount() != remaining) return Fail("fixture magazine mutation did not commit: " + Prefab(item));
			m_Proof.changedFixtureMagazines++;
			Print("[AWC_STORAGE] MAGAZINE: prefab=" + Prefab(item) + " before=" + before.ToString() + " remaining=" + remaining.ToString());
		}
		BaseWeaponComponent weapon = BaseWeaponComponent.Cast(item.FindComponent(BaseWeaponComponent));
		if (!weapon) return true;
		array<BaseMuzzleComponent> muzzles = {}; weapon.GetMuzzlesList(muzzles);
		foreach (BaseMuzzleComponent muzzle : muzzles)
		{
			m_Proof.observedFixtureMuzzles++;
			// MuzzleInMag projectiles expose a magazine interface, but are not loose
			// magazines. Use the public chamber operation, never their ammo setter.
			for (int barrel = 0; barrel < muzzle.GetBarrelsCount(); barrel++)
			{
				if (!muzzle.IsBarrelChambered(barrel)) continue;
				muzzle.ClearChamber(barrel);
				if (!muzzle.IsBarrelChambered(barrel)) m_Proof.clearedFixtureChambers++;
				break;
			}
			string magazinePrefab;
			if (muzzle.GetMagazine()) magazinePrefab = Prefab(muzzle.GetMagazine().GetOwner());
			Print("[AWC_STORAGE] MUZZLE: prefab=" + Prefab(item) + " type=" + muzzle.Type().ToString() + " ammo=" + muzzle.GetAmmoCount().ToString() + " magazine=" + magazinePrefab + " chambered=" + muzzle.IsCurrentBarrelChambered().ToString());
		}
		return true;
	}
	protected bool VerifyModFixtures()
	{
		PersistenceSystem persistence = PersistenceSystem.GetInstance();
		int index;
		bool failed = m_ModDepositFailures > 0;
		foreach (IEntity item : m_ModFixtures)
		{
			if (!item) { failed = true; Print("[AWC_STORAGE] ITEM_CONFIG: spawned candidate disappeared"); continue; }
			bool retained = m_BoxInventory.Contains(item);
			if (!retained) failed = true;
			if (Prefab(item).Contains("DestructibleArmorPlate"))
			{
				DamageManagerComponent armor = DamageManagerComponent.Cast(item.FindComponent(DamageManagerComponent));
				if (!armor || Math.AbsFloat(armor.GetHealthScaled() - 0.5) > 0.0001) { failed = true; Print("[AWC_STORAGE] ITEM_CONFIG: armor health mutation did not take effect: " + Prefab(item)); }
			}
			if (retained && !MutateFixtureAmmo(item)) return false;
			bool tracked = persistence && persistence.IsTracked(item);
			PersistenceConfig config;
			if (tracked) config = persistence.GetConfig(item);
			bool configured = config != null;
			ESerializeResult result = ESerializeResult.ERROR;
			JsonSaveContext nativeRecord = new JsonSaveContext();
			if (tracked && configured) result = persistence.Serialize(item, nativeRecord);
			string filename = "$profile:AWC-equipment-native-before-" + index.ToString() + ".json";
			bool written = nativeRecord.SaveToFile(filename);
			Print("[AWC_STORAGE] ITEM_CONFIG: prefab=" + Prefab(item) + " retained=" + retained.ToString() + " tracked=" + tracked.ToString() + " configured=" + configured.ToString() + " serialize=" + result.ToString() + " wrote=" + written.ToString() + " file=" + filename);
			if (!tracked || !configured || result == ESerializeResult.ERROR || !written) failed = true;
			index++;
		}
		if (failed) return Fail("required equipment cannot be deposited or persisted; see all DEPOSIT_DIAG and ITEM_CONFIG records");
		m_Proof.dagrFixture = true;
		Print("[AWC_STORAGE] AMMO_PROOF: magazinesChanged=" + m_Proof.changedFixtureMagazines.ToString() + " muzzlesObserved=" + m_Proof.observedFixtureMuzzles.ToString() + " chambersCleared=" + m_Proof.clearedFixtureChambers.ToString());
		Print("[AWC_STORAGE] RHS_EQUIPMENT: actual candidates=" + m_ModFixtures.Count().ToString() + " retained by identity; mandatory armor health=0.5; ready for native roundtrip");
		return true;
	}
	protected void CaptureStore()
	{
		AROR_OutpostSupplyComponent store = m_Stores[m_Index];
		AWC_StorageRecord record = new AWC_StorageRecord();
		record.key = store.AWC_Location() + "/" + store.AWC_Category();
		record.contents = Signature(m_BoxStorage); record.remaining = Count(m_BoxStorage);
		record.stocked = store.AWC_WasStocked();
		if (!CaptureNativeIdentity(store, record)) return;
		m_Proof.stores.Insert(record); m_Index++; m_Stage = 10;
	}
	protected void BeginSave()
	{
		m_Proof.emptyCategories = m_EmptiedCategories.Count();
		if (!m_Options.quickReload && (m_Proof.emptyCategories != 4 || !m_Proof.nestedFixture || !m_Proof.existingContentFixture)) { Fail("empty/existing-container or nested-ammunition coverage incomplete"); return; }
		if (m_Options.dagrFixture && !m_Proof.dagrFixture) { Fail("required DAGR persistence regression was not deposited"); return; }
		if (m_Actor) SCR_EntityHelper.DeleteEntityAndChildren(m_Actor);
		m_Actor = null;
		if (!m_Options.nativePersistence) { Pass("inventory+finite-stock+zones only; native save/load not requested"); return; }
		SaveGameManager manager = SaveGameManager.Get();
		if (!manager || !manager.IsSavingEnabled()) { Fail("isolated native saving is not enabled"); return; }
		if (manager.GetActiveSave() && manager.GetActiveSave().GetPlaythroughName() != m_Proof.playthrough) { Fail("refusing to save over an unrelated playthrough"); return; }
		if (m_Proof.playthrough.IsEmpty())
		{
			m_Proof.playthrough = "AWC-QA-" + System.GetUnixTime().ToString();
			manager.StartPlaythrough(SaveGameManager.GetCurrentMissionResource(), m_Proof.playthrough, false);
		}
		m_Proof.phase = "saving";
		if (!m_Proof.SaveToFile("$profile:AWC-storage-proof.json")) { Fail("cannot save QA proof"); return; }
		manager.SetSavingAllowed(true);
		m_SaveCallback = new SaveGameOperationCallback(OnSaved);
		m_Stage = 20;
		Print("[AWC_STORAGE] SAVING: depleted physical inventories and native stock markers");
		manager.RequestSavePoint(ESaveGameType.SCRIPTED, m_Proof.playthrough, 0, m_SaveCallback);
	}
	protected void OnSaved(bool success, Managed context = null)
	{
		if (!success) { Fail("native save operation failed"); return; }
		Print("[AWC_STORAGE] SERIALIZED: real stock-marker callbacks=" + AWC_StorageRegistry.serializedStores.ToString());
		if (m_Options.legacyReload)
		{
			m_Proof.legacyOmitted = m_LegacyOmitted;
			Print("[AWC_LEGACY] OMITTED: native state records=" + m_LegacyOmitted.ToString());
			if (m_LegacyOmitted < m_Stores.Count()) { Fail("legacy fixture did not omit every native state record"); return; }
		}
		else if (AWC_StorageRegistry.serializedStores < m_Stores.Count()) { Fail("native save did not serialize every actual outpost stock marker"); return; }
		SaveGameManager manager = SaveGameManager.Get();
		SaveGame save = manager.GetActiveSave();
		if (!save || save.GetPlaythroughName() != m_Proof.playthrough || save.GetSavePointName() != m_Proof.playthrough) { Fail("native save identity does not match isolated QA playthrough"); return; }
		m_Proof.phase = "reload";
		if (!m_Proof.SaveToFile("$profile:AWC-storage-proof.json")) { Fail("cannot save reload proof"); return; }
		FileHandle marker = FileIO.OpenFile("$profile:AROR_LoadRequest.txt", FileMode.WRITE);
		if (!marker) { Fail("cannot authorize OR load of the QA save"); return; }
		marker.WriteLine(System.GetUnixTime().ToString()); marker.Close();
		GetGame().GetCallqueue().Remove(Tick);
		Print("[AWC_STORAGE] RELOADING: actual native save " + m_Proof.playthrough);
		manager.Load(save, true);
	}
	protected void VerifyReload()
	{
		SaveGameManager manager = SaveGameManager.Get();
		SaveGame active;
		if (manager) active = manager.GetActiveSave();
		if (!active || active.GetPlaythroughName() != m_Proof.playthrough) { Fail("expected native QA save was not restored"); return; }
		if (m_Proof.stores.Count() != m_Stores.Count()) { Fail("saved container population differs"); return; }
		if (!m_Options.quickReload && (m_Proof.emptyCategories != 4 || !m_Proof.nestedFixture || !m_Proof.existingContentFixture)) { Fail("saved full-fixture coverage differs"); return; }
		Print("[AWC_STORAGE] DESERIALIZED: real stock-marker callbacks=" + AWC_StorageRegistry.deserializedStores.ToString());
		int restoredEmpty;
		int mismatches;
		bool restoredNested;
		ref array<ResourceName> restoredModFixtures = {};
		for (int index = 0; index < m_Stores.Count(); index++)
		{
			if (!SelectStore(index)) return;
			AROR_OutpostSupplyComponent store = m_Stores[index];
			string key = store.AWC_Location() + "/" + store.AWC_Category();
			AWC_StorageRecord saved;
			foreach (AWC_StorageRecord record : m_Proof.stores) if (record.key == key) { saved = record; break; }
			if (!saved) { Fail("no saved store record for " + key); return; }
			AWC_StorageRecord currentIdentity = new AWC_StorageRecord();
			if (!CaptureNativeIdentity(store, currentIdentity)) return;
			if (key == m_Proof.stores[0].key)
			{
				WriteNativeRecord(store, "$profile:AWC-storage-native-after.json");
				Print("[AWC_STORAGE] IDENTITY: key=" + key + " savedId=" + saved.nativeId + " actualId=" + currentIdentity.nativeId + " savedComponent=" + saved.componentId + " actualComponent=" + currentIdentity.componentId);
			}
			if (currentIdentity.nativeId != saved.nativeId || currentIdentity.componentId != saved.componentId) { Fail("native persistent entity/component identity changed at " + key); return; }
			if (m_Options.legacyReload)
			{
				if (store.AWC_State().WasRestored() || store.AWC_State().IsAwaitingLoad()) { Fail("legacy migration did not handle an absent state record at " + key); return; }
			}
			else if (!store.AWC_State().WasRestored()) { Fail("native state component was not deserialized at " + key); return; }
			bool expectedStocked = saved.stocked;
			if (m_Options.legacyReload) expectedStocked = true;
			if (store.AWC_WasStocked() != expectedStocked || Count(m_BoxStorage) != saved.remaining || Signature(m_BoxStorage) != saved.contents)
			{
				PersistenceSystem persistence = PersistenceSystem.GetInstance();
				bool tracked = persistence && persistence.IsTracked(store.GetOwner());
				Print("[AWC_STORAGE] RESTORE_DIAG: key=" + key + " tracked=" + tracked.ToString() + " stocked=" + store.AWC_WasStocked().ToString() + " actualItems=" + Count(m_BoxStorage).ToString() + " expectedItems=" + saved.remaining.ToString() + " actual=" + Signature(m_BoxStorage) + " expected=" + saved.contents);
				WriteNativeRecord(store, "$profile:AWC-storage-mismatch-" + index.ToString() + ".json");
				mismatches++;
				continue;
			}
			if ((!m_Options.quickReload || m_Options.legacyReload) && (store.Stock_S(Role(store)) != 0 || Signature(m_BoxStorage) != saved.contents)) { Fail("restock duplicated saved contents at " + key); return; }
			if (saved.remaining == 0) restoredEmpty++;
			foreach (ResourceName required : RequiredModFixtures()) if (saved.contents.Contains(required) && !restoredModFixtures.Contains(required)) restoredModFixtures.Insert(required);
			if (saved.contents.Contains("Backpack_Medical_M5.et") && saved.contents.Contains("(ammo=7)")) restoredNested = true;
		}
		if (mismatches > 0) { Fail("native reload changed inventory/stock in " + mismatches.ToString() + " of " + m_Stores.Count().ToString() + " stores; see all RESTORE_DIAG and mismatch JSON records"); return; }
		if (m_Options.dagrFixture && (!m_Proof.dagrFixture || restoredModFixtures.Count() != RequiredModFixtures().Count())) { Fail("required deterministic RHS equipment did not survive the native roundtrip"); return; }
		if (m_Options.legacyReload && restoredEmpty != m_Stores.Count() - 1) { Fail("legacy fixture did not preserve 75 genuinely empty stores"); return; }
		if (m_Options.legacyReload) { Pass("native missing-state save/load; all 76 migrated stock flags, unchanged inventories, and no refill of 75 empty stores"); return; }
		if (m_Options.quickReload) { Pass("one stocked/looted container and all 76 native identities, signatures and flags after save/load; full fixture not executed"); return; }
		if (restoredEmpty < 4 || !restoredNested) { Fail("native reload did not prove empty inventories and nested partial magazine"); return; }
		Pass("inventory transfer, finite stock, actual zones and native save/load");
	}
}

modded class AROR_GameFlowComponent
{
	override void OnPostInit(IEntity owner)
	{
		super.OnPostInit(owner);
		if (GetGame().InPlayMode() && Replication.IsServer()) AWC_StorageSmoke.Start();
	}
	override void OnDelete(IEntity owner)
	{
		AWC_StorageSmoke.Stop();
		super.OnDelete(owner);
	}
}

// Opt-in test seam only: ordinary saves always execute the production serializer.
modded class AWC_OutpostStateSerializer
{
	override protected ESerializeResult Serialize(notnull IEntity owner, notnull GenericComponent component, notnull SaveContext context)
	{
		if (AWC_StorageSmoke.OmitLegacyStateForTest()) return ESerializeResult.DEFAULT;
		return super.Serialize(owner, component, context);
	}
}
