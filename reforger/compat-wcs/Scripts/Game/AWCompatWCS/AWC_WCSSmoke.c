// Explicit opt-in QA for disposable diagnostic profiles. No normal-game mutations.
class AWC_WCSSmokeOptions : JsonApiStruct
{
	bool enabled;
	int timeoutSeconds = 180;
	void AWC_WCSSmokeOptions() { RegV("enabled"); RegV("timeoutSeconds"); }
}

// Read-only access to the object created by the normal multipart deployment path.
modded class SCR_MultiPartDeployableItemComponent
{
	IEntity AWC_GetSmokeReplacementEntity() { return m_ReplacementEntity; }
	bool AWC_SmokeFoundMaterial(IEntity material)
	{
		if (!m_aFoundElements || !material) return false;
		foreach (SCR_RequiredDeployablePart requirement : m_aFoundElements)
			if (requirement.GetFoundEntities() && requirement.GetFoundEntities().Contains(material)) return true;
		return false;
	}
}

class AWC_WCSSmoke
{
	static ref AWC_WCSSmoke s_Instance;
	protected ref array<IEntity> m_Owned = {};
	protected ref array<IEntity> m_Items = {};
	protected ref array<IEntity> m_Actors = {};
	protected ref array<IEntity> m_SandParts = {};
	protected ref array<BaseInventoryStorageComponent> m_SandStores = {};
	protected ref array<InventoryStorageManagerComponent> m_SandManagers = {};
	protected ref array<int> m_SandCounts = {};
	protected ref array<string> m_Heads = {};
	protected ref array<IEntity> m_Barriers = {};
	protected ref array<IEntity> m_HescoMaterials = {};
	protected IEntity m_Player;
	protected IEntity m_Bradley;
	protected IEntity m_Rally;
	protected vector m_Base;
	protected vector m_RallyStart;
	protected int m_Stage;
	protected int m_Ticks;
	protected int m_StageTick;
	protected int m_MaxTicks;
	protected float m_PreHealing;
	protected bool m_RallyAllowed;
	protected bool m_Finished;
	protected const ResourceName RALLY = "{CC22252205B0DEEE}Prefabs/Vehicles/Wheeled/S105/S105_rally_WCS_M134_M261.et";
	protected ref array<ResourceName> m_Prefabs = {
		"{03CD53D0D754F6BE}Prefabs/Weapons/Magazines/Magazine_M242/Box_25x137_M242_70rnd_APDST.et",
		"{5AA09CEC155EF41F}Prefabs/Weapons/Magazines/Magazine_M242/Box_25x137_M242_230rnd_HEIT.et",
		"{25C084725870741B}Prefabs/Items/Misc/ACE_SandbagContainer_US.et",
		"{BD319DE81806E4A0}Prefabs/Items/Misc/ACE_SandbagContainer_USSR.et",
		"{B3F2B47340817ED6}Prefabs/Items/ACE_Facepaint_01_US.et",
		"{28FA34E692783ACB}Prefabs/Items/ACE_Facepaint_01_USSR.et",
		"{5B2FD067D70C1E8F}Prefabs/Items/Medicine/EpinephrineInjection/ACE_Medical_EpinephrineInjection.et",
		"{62F304402A707F68}Prefabs/Items/Equipment/TacticalLadder/ACE_TacticalLadder.et",
		"{452112928EC197AD}Prefabs/Items/Equipment/Periscope/ACE_TacticalPeriscope.et",
		"{B70756E9489B011A}Prefabs/Items/Equipment/WeatherMeter/WeatherMeter_Kestrel4500/WeatherMeter_Kestrel4500.et",
		"{148DB4FBDD327E27}Prefabs/Items/Misc/Hesco/Part_Hesco_Forest.et",
		"{21499477F71C63DE}Prefabs/Items/Misc/Hesco/Part_Hesco_Desert.et"
	};

	static void Start()
	{
		if (s_Instance || !GetGame() || !GetGame().InPlayMode()) return;
		if (!FileIO.FileExists("$profile:AWC-wcs-smoke.json")) return;
		AWC_WCSSmokeOptions options = new AWC_WCSSmokeOptions();
		if (!options.LoadFromFile("$profile:AWC-wcs-smoke.json") || !options.enabled) return;
		s_Instance = new AWC_WCSSmoke();
		s_Instance.m_MaxTicks = Math.ClampInt(options.timeoutSeconds, 30, 300) * 2;
		GetGame().GetCallqueue().CallLater(s_Instance.Tick, 500, true);
		Print("[AWC_WCS] enabled: disposable QA actors; ordinary DLC checks retained");
	}
	static void Stop()
	{
		if (!s_Instance) return;
		if (GetGame()) GetGame().GetCallqueue().Remove(s_Instance.Tick);
		s_Instance.Cleanup();
		s_Instance = null;
	}
	protected void Cleanup()
	{
		for (int i = m_Owned.Count() - 1; i >= 0; i--)
			if (m_Owned[i]) SCR_EntityHelper.DeleteEntityAndChildren(m_Owned[i]);
		m_Owned.Clear();
	}
	protected bool Fail(string reason)
	{
		if (m_Finished) return false;
		m_Finished = true;
		Print("[AWC_WCS] FAIL: stage=" + m_Stage.ToString() + " " + reason, LogLevel.ERROR);
		GetGame().GetCallqueue().Remove(Tick);
		Cleanup();
		return false;
	}
	protected void Next(int stage) { m_Stage = stage; m_StageTick = m_Ticks; }
	protected string Prefab(IEntity entity)
	{
		if (!entity || !entity.GetPrefabData()) return "";
		return entity.GetPrefabData().GetPrefabName();
	}
	protected IEntity Spawn(ResourceName name, vector offset, float radius = 0.4, float searchRadius = 15)
	{
		Resource resource = Resource.Load(name);
		if (!resource || !resource.IsValid()) { Fail("resource not loadable " + name); return null; }
		vector position;
		if (!SCR_WorldTools.FindEmptyTerrainPosition(position, m_Base + offset, searchRadius, radius, 3)) { Fail("no clear terrain " + name); return null; }
		EntitySpawnParams params = new EntitySpawnParams();
		params.TransformMode = ETransformMode.WORLD;
		params.Transform[3] = position + "0 0.15 0";
		IEntity entity = GetGame().SpawnEntityPrefab(resource, GetGame().GetWorld(), params);
		if (!entity) { Fail("spawn failed " + name); return null; }
		m_Owned.Insert(entity);
		if (Prefab(entity) != name) { Fail("spawn identity mismatch " + name + " actual=" + Prefab(entity)); return null; }
		AIControlComponent ai = AIControlComponent.Cast(entity.FindComponent(AIControlComponent));
		if (ai) ai.DeactivateAI();
		return entity;
	}
	protected CharacterControllerComponent Controller(int index)
	{
		ChimeraCharacter character = ChimeraCharacter.Cast(m_Actors[index]);
		if (!character) return null;
		return character.GetCharacterController();
	}
	protected SCR_ConsumableEffectBase Effect(int index)
	{
		SCR_ConsumableItemComponent component = SCR_ConsumableItemComponent.Cast(m_Items[index].FindComponent(SCR_ConsumableItemComponent));
		if (!component) return null;
		return component.GetConsumableEffect();
	}
	protected string Head(int index)
	{
		CharacterIdentityComponent identity = CharacterIdentityComponent.Cast(m_Actors[index].FindComponent(CharacterIdentityComponent));
		if (!identity || !identity.GetIdentity() || !identity.GetIdentity().GetVisualIdentity()) return "";
		return identity.GetIdentity().GetVisualIdentity().GetHead();
	}
	protected BaseMagazineComponent FindLoadedMagazine(IEntity entity, ResourceName prefab, int depth = 0)
	{
		if (!entity || depth > 32) return null;
		array<Managed> components = {}; entity.FindComponents(BaseWeaponComponent, components);
		foreach (Managed component : components)
		{
			BaseWeaponComponent weapon = BaseWeaponComponent.Cast(component);
			array<BaseMuzzleComponent> muzzles = {}; weapon.GetMuzzlesList(muzzles);
			foreach (BaseMuzzleComponent muzzle : muzzles)
			{
				BaseMagazineComponent magazine = muzzle.GetMagazine();
				if (magazine && Prefab(magazine.GetOwner()) == prefab) return magazine;
			}
		}
		IEntity child = entity.GetChildren();
		while (child)
		{
			BaseMagazineComponent found = FindLoadedMagazine(child, prefab, depth + 1);
			if (found) return found;
			child = child.GetSibling();
		}
		return null;
	}
	protected bool CheckMagazine(int index, int expectedCapacity)
	{
		BaseMagazineComponent loose = BaseMagazineComponent.Cast(m_Items[index].FindComponent(BaseMagazineComponent));
		BaseMagazineComponent loaded = FindLoadedMagazine(m_Bradley, m_Prefabs[index]);
		if (!loose || !loaded) return Fail("M242 magazine missing on loose item or actual weapon muzzle " + index.ToString());
		if (loose.GetMaxAmmoCount() != expectedCapacity || loaded.GetMaxAmmoCount() != expectedCapacity) return Fail("M242 capacity changed " + index.ToString());
		loose.SetAmmoCount(0); loaded.SetAmmoCount(11);
		if (loose.GetAmmoCount() != 0 || loaded.GetAmmoCount() != 11) return Fail("M242 real magazine counter did not commit");
		Print("[AWC_WCS] case PASS M242 capacity=" + expectedCapacity.ToString() + " actual muzzle loaded=11 loose=0");
		return true;
	}
	protected bool PrepareSandbags()
	{
		InventoryStorageManagerComponent fallback = InventoryStorageManagerComponent.Cast(m_Actors[0].FindComponent(InventoryStorageManagerComponent));
		if (!fallback) return Fail("QA actor has no inventory manager");
		for (int i = 2; i <= 3; i++)
		{
			ACE_Trenches_ContainerInventoryStorageComponent storage = ACE_Trenches_ContainerInventoryStorageComponent.Cast(m_Items[i].FindComponent(ACE_Trenches_ContainerInventoryStorageComponent));
			if (!storage) return Fail("sandbag container functional storage missing");
			array<IEntity> parts = {}; storage.GetAll(parts, false);
			if (parts.IsEmpty() || !parts[0].FindComponent(SCR_MultiPartDeployableItemComponent)) return Fail("sandbag factory contents missing");
			if (storage.CanStoreItem(m_Items[0], -1)) return Fail("sandbag storage incorrectly accepts ammunition");
			InventoryStorageManagerComponent manager = storage.GetHierarchyManager();
			if (!manager) { manager = fallback; manager.AddStorage(storage); }
			m_SandStores.Insert(storage); m_SandParts.Insert(parts[0]); m_SandManagers.Insert(manager); m_SandCounts.Insert(parts.Count());
			manager.TryRemoveItemFromStorage(parts[0], storage);
		}
		return true;
	}
	protected bool DeployHescos()
	{
		array<string> expected = {"{940D6C4D2DA1B51A}PrefabsEditable/Auto/Props/Military/Fortifications/Hesco/Deployable/E_Hesco_1x1_Forest_Deployable.et", "{B9B8BF05F1B030B5}PrefabsEditable/Auto/Props/Military/Fortifications/Hesco/Deployable/E_Hesco_1x1_Desert_Deployable.et"};
		for (int i = 10; i <= 11; i++)
		{
			SCR_MultiPartDeployableItemComponent deployable = SCR_MultiPartDeployableItemComponent.Cast(m_Items[i].FindComponent(SCR_MultiPartDeployableItemComponent));
			if (!deployable || !deployable.FetchVariantData(0)) return Fail("HESCO assembly variant unavailable");
			string reason;
			ChimeraCharacter builder = ChimeraCharacter.Cast(m_Actors[i - 10]);
			IEntity material = m_HescoMaterials[i - 10];
			if (!material || material.GetParent()) return Fail("HESCO required material is not a real ground item");
			if (!deployable.FindRequiredElements(reason, m_Items[i].GetOrigin(), builder) || !deployable.AWC_SmokeFoundMaterial(material)) return Fail("HESCO real ground recipe missing its separate material " + reason);
			// Use the same terrain, tilt, space and surface checks as the native
			// ground user action. The visual preview is not a recipe component.
			vector transform[4];
			TraceParam trace = new TraceParam();
			array<IEntity> excluded = {m_Items[i], builder};
			trace.ExcludeArray = excluded;
			trace.LayerMask = EPhysicsLayerPresets.Projectile;
			SCR_TerrainHelper.GetTerrainBasis(m_Items[i].GetOrigin() + vector.Up * 0.1, transform, GetGame().GetWorld(), false, trace);
			if (!deployable.CheckSurfaceTilt(transform[1])) return Fail("HESCO ground placement exceeds authored tilt");
			if (!deployable.IsSurfaceValid(trace.TraceEnt, transform[3], trace.TraceNorm, trace.NodeIndex, trace.ColliderIndex, trace.SurfaceProps, trace.TraceMaterial, trace.ColliderName)) return Fail("HESCO ground surface rejected");
			if (!deployable.CheckAvailableSpace(transform, vector.Zero, reason)) return Fail("HESCO ground placement obstructed " + reason);
			deployable.VisualizeReplacementEntity(transform);
			SCR_MultiPartDeployableItemComponentClass data = SCR_MultiPartDeployableItemComponentClass.Cast(deployable.GetComponentData(m_Items[i]));
			if (!data || !data.GetPreviewEntity()) return Fail("HESCO native placement preview did not spawn");
			m_Owned.Insert(data.GetPreviewEntity());
			deployable.Deploy(0, builder);
			IEntity built = deployable.AWC_GetSmokeReplacementEntity();
			if (!built) return Fail("HESCO authored deployment produced no physical entity");
			m_Owned.Insert(built); m_Barriers.Insert(built);
			if (Prefab(built) != expected[i - 10] || !built.GetPhysics()) return Fail("HESCO deployed identity/physics mismatch");
			Print("[AWC_WCS] HESCO physical result created; awaiting ground owner+material consumption " + Prefab(built));
		}
		return true;
	}
	protected bool PrepareHescoGroundMaterials()
	{
		for (int i = 10; i <= 11; i++)
		{
			SCR_MultiPartDeployableItemComponent deployable = SCR_MultiPartDeployableItemComponent.Cast(m_Items[i].FindComponent(SCR_MultiPartDeployableItemComponent));
			if (!deployable || !deployable.FetchVariantData(0)) return Fail("HESCO ground variant unavailable");
			string reason;
			if (deployable.FindRequiredElements(reason)) return Fail("HESCO negative recipe guard unexpectedly accepted no separate material");
			// The published HESCO recipe on BI 1.9 counts a separate ground bundle
			// and also deletes its assembly owner. Preserve that real cost; never
			// fabricate an inventory slot or alter the authored requirements.
			IEntity material = Spawn(m_Prefabs[i], m_Items[i].GetOrigin() - m_Base + "2 0 0", 0.4, 1);
			if (!material) return false;
			m_HescoMaterials.Insert(material);
		}
		return true;
	}
	protected bool ValidateRallyResources()
	{
		array<ResourceName> resources = {
			"{0987AB1696B79FCD}Prefabs/Vehicles/Core/Engines/Engine_S105_rally.conf", "{FFEE3AE0A6EC42A4}Prefabs/Vehicles/Core/Transmissions/Transmission_S105Rally.conf",
			"{E940E84F1043AA3F}Prefabs/Vehicles/Wheeled/S105/Configs/VehicleSimulationSuspensionFront_S105Rally.conf", "{4425F71A7EAAF19C}Prefabs/Vehicles/Wheeled/S105/Configs/VehicleSimulationWheelFront_S105_rally.conf",
			"{1A7AD8C902F59BA3}Prefabs/Vehicles/Wheeled/S105/Configs/VehicleSimulationSuspensionRear_S105Rally.conf", "{24405A6325C2C321}Prefabs/Vehicles/Wheeled/S105/Configs/VehicleSimulationWheelRear_S105_rally.conf",
			"{59E550EBE7DD6B61}Prefabs/Vehicles/Wheeled/S105/Configs/VehicleSimulationTire_S105Rear_rally.conf", "{39BAA0E415CA230F}Prefabs/Vehicles/Core/Configs/Pacejka/Pacejka2002_Car_80s_RallyGravel.conf",
			"{14B6D1D9A4961A43}Sounds/Vehicles/Wheeled/S105/Vehicles_S105_Rally_Engine.acp", "{6062902CDF857798}Prefabs/Vehicles/Wheeled/S105/VehParts/Wheels/S105_wheel_01_Rally_L.et", "{1D7A7CD4BA164B01}Prefabs/Vehicles/Wheeled/S105/VehParts/Wheels/S105_wheel_01_Rally_R.et"
		};
		foreach (ResourceName name : resources)
		{
			Resource resource = Resource.Load(name);
			if (!resource || !resource.IsValid()) return Fail("Rally nested resource missing " + name);
		}
		return true;
	}
	protected void Tick()
	{
		if (m_Finished) return;
		m_Ticks++;
		if (m_Ticks > m_MaxTicks) { Fail("timeout"); return; }
		if (m_Stage == 0)
		{
			if (!GetGame().GetPlayerController()) return;
			m_Player = GetGame().GetPlayerController().GetControlledEntity();
			if (!ChimeraCharacter.Cast(m_Player)) return;
			m_Base = m_Player.GetOrigin() + "45 0 45";
			m_Actors.Insert(Spawn("{26A9756790131354}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Rifleman.et", "0 0 0"));
			if (m_Finished) return;
			m_Actors.Insert(Spawn("{DCB41B3746FDD1BE}Prefabs/Characters/Factions/OPFOR/USSR_Army/Character_USSR_Rifleman.et", "0 0 4"));
			if (m_Finished) return;
			m_Actors.Insert(Spawn("{26A9756790131354}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Rifleman.et", "0 0 8"));
			if (m_Finished) return;
			for (int i = 0; i < m_Prefabs.Count(); i++)
			{
				vector offset = Vector(8 + Math.Mod(i, 4) * 6, 0, (i / 4) * 7);
				if (i >= 10) offset = Vector(45 + (i - 10) * 40, 0, 0);
				m_Items.Insert(Spawn(m_Prefabs[i], offset));
				if (m_Finished) return;
			}
			m_Bradley = Spawn("{24223D0679CDD612}Prefabs/Vehicles/Tracked/M2A2/M2A2_OD.et", "-15 0 5", 4);
			if (m_Finished || !ValidateRallyResources()) return;
			m_Rally = Spawn(RALLY, "-15 0 25", 3);
			if (m_Finished) return;
			Next(1); return;
		}
		if (m_Stage == 1)
		{
			if (m_Ticks - m_StageTick < 6) return;
			if (!PrepareHescoGroundMaterials()) return;
			Next(10); return;
		}
		if (m_Stage == 10)
		{
			if (m_Ticks - m_StageTick < 4) return;
			if (!DeployHescos()) return;
			Next(11); return;
		}
		if (m_Stage == 11)
		{
			for (int consumed = 10; consumed <= 11; consumed++)
			{
				if (m_Items[consumed] || m_HescoMaterials[consumed - 10]) { if (m_Ticks - m_StageTick > 20) Fail("HESCO ground deployment did not consume assembly owner and required material"); return; }
			}
			Print("[AWC_WCS] case PASS HESCO forest+desert native ground recipe/preview/deployment/physics; each consumed owner + 1 separate ground bundle");
			if (!CheckMagazine(0, 70) || !CheckMagazine(1, 230) || !PrepareSandbags()) return;
			for (int f = 0; f < 2; f++)
			{
				SCR_ConsumableEffectBase face = Effect(f + 4);
				SCR_EConsumableFailReason faceReason;
				m_Heads.Insert(Head(f));
				if (!face || m_Heads[f].IsEmpty() || !face.CanApplyEffect(m_Actors[f], m_Actors[f], faceReason)) { Fail("facepaint cannot apply to valid QA actor"); return; }
				face.ApplyEffect(m_Actors[f], m_Actors[f], m_Items[f + 4], null);
				if (Head(f) == m_Heads[f]) { Fail("facepaint did not change actual visual identity"); return; }
			}
			SCR_ConsumableEffectBase epi = Effect(6);
			SCR_EConsumableFailReason epiReason;
			if (!epi || epi.CanApplyEffect(m_Actors[2], m_Actors[0], epiReason)) { Fail("epinephrine healthy-patient guard missing"); return; }
			SCR_CharacterDamageManagerComponent medical = SCR_CharacterDamageManagerComponent.Cast(m_Actors[2].FindComponent(SCR_CharacterDamageManagerComponent));
			if (!medical || !medical.GetResilienceHitZone()) { Fail("QA casualty resilience missing"); return; }
			medical.GetResilienceHitZone().SetHealthScaled(0);
			Controller(2).SetUnconscious(true);
			ACE_TacticalLadderEntity ladder = ACE_TacticalLadderEntity.Cast(m_Items[7]);
			SignalsManagerComponent signals = SignalsManagerComponent.Cast(m_Items[7].FindComponent(SignalsManagerComponent));
			if (!ladder || !signals || signals.FindSignal("extend") < 0) { Fail("ladder functional entity/signal missing"); return; }
			signals.SetSignalValue(signals.FindSignal("extend"), 9); ladder.UpdateScriptedServer();
			Next(2); return;
		}
		if (m_Stage == 2)
		{
			for (int s = 0; s < 2; s++)
			{
				InventoryItemComponent part = InventoryItemComponent.Cast(m_SandParts[s].FindComponent(InventoryItemComponent));
				if (!part) { Fail("sandbag inventory component disappeared"); return; }
				if (part.GetParentSlot()) { if (m_Ticks - m_StageTick > 10) Fail("sandbag removal did not commit"); return; }
			}
			for (int si = 0; si < 2; si++) m_SandManagers[si].TryInsertItemInStorage(m_SandParts[si], m_SandStores[si]);
			for (int f2 = 0; f2 < 2; f2++)
			{
				Effect(f2 + 4).ApplyEffect(m_Actors[f2], m_Actors[f2], m_Items[f2 + 4], null);
				if (Head(f2) != m_Heads[f2]) { Fail("facepaint removal did not restore identity"); return; }
				Print("[AWC_WCS] case PASS facepaint apply/remove faction=" + f2.ToString());
			}
			SCR_EConsumableFailReason healReason;
			if (!Effect(6).CanApplyEffect(m_Actors[2], m_Actors[0], healReason)) { Fail("epinephrine valid unconscious patient rejected reason=" + healReason.ToString()); return; }
			SCR_CharacterDamageManagerComponent damage = SCR_CharacterDamageManagerComponent.Cast(m_Actors[2].FindComponent(SCR_CharacterDamageManagerComponent));
			m_PreHealing = damage.GetResilienceHitZone().GetHealth();
			Effect(6).ApplyEffect(m_Actors[2], m_Actors[0], m_Items[6], null);
			ACE_TacticalLadderEntity extended = ACE_TacticalLadderEntity.Cast(m_Items[7]);
			if (extended.GetCurrentLadderComponentIdx() != 3) { Fail("ladder extension did not select real ladder segment"); return; }
			SignalsManagerComponent retract = SignalsManagerComponent.Cast(m_Items[7].FindComponent(SignalsManagerComponent));
			retract.SetSignalValue(retract.FindSignal("extend"), 6); extended.UpdateScriptedServer();
			Next(3); return;
		}
		if (m_Stage == 3)
		{
			if (m_Ticks - m_StageTick < 4) return;
			for (int j = 0; j < 2; j++)
			{
				InventoryItemComponent returned = InventoryItemComponent.Cast(m_SandParts[j].FindComponent(InventoryItemComponent));
				array<IEntity> contents = {}; m_SandStores[j].GetAll(contents, false);
				if (!returned.GetParentSlot() || returned.GetParentSlot().GetStorage() != m_SandStores[j] || contents.Count() != m_SandCounts[j]) { Fail("sandbag actual inventory roundtrip failed"); return; }
				Print("[AWC_WCS] case PASS sandbag remove/reinsert contents=" + contents.Count().ToString());
			}
			SCR_CharacterDamageManagerComponent healed = SCR_CharacterDamageManagerComponent.Cast(m_Actors[2].FindComponent(SCR_CharacterDamageManagerComponent));
			if (!healed.FindDamageEffectOfType(ACE_Medical_EpinephrineDamageEffect) || healed.GetResilienceHitZone().GetHealth() <= m_PreHealing) { Fail("epinephrine actual healing effect missing"); return; }
			Print("[AWC_WCS] case PASS epinephrine healthy rejected, unconscious treated, resilience increased");
			if (ACE_TacticalLadderEntity.Cast(m_Items[7]).GetCurrentLadderComponentIdx() != 0) { Fail("ladder retraction did not commit"); return; }
			Print("[AWC_WCS] case PASS ladder native extend/retract segment3->0");
			ACE_TacticalPeriscope_GadgetComponent periscope = ACE_TacticalPeriscope_GadgetComponent.Cast(m_Items[8].FindComponent(ACE_TacticalPeriscope_GadgetComponent));
			ACE_Weather_KestrelGadgetComponent kestrel = ACE_Weather_KestrelGadgetComponent.Cast(m_Items[9].FindComponent(ACE_Weather_KestrelGadgetComponent));
			if (!periscope || !kestrel) { Fail("functional periscope/Kestrel component missing"); return; }
			Controller(1).TakeGadgetInLeftHand(m_Items[8], periscope.GetType(), false, true);
			Controller(0).TakeGadgetInLeftHand(m_Items[9], kestrel.GetType(), false, true);
			Next(4); return;
		}
		if (m_Stage == 4)
		{
			if (Controller(1).GetAttachedGadgetAtLeftHandSlot() != m_Items[8] || Controller(0).GetAttachedGadgetAtLeftHandSlot() != m_Items[9]) { if (m_Ticks - m_StageTick > 20) Fail("native gadget equip did not attach item"); return; }
			ACE_Weather_KestrelGadgetComponent meter = ACE_Weather_KestrelGadgetComponent.Cast(m_Items[9].FindComponent(ACE_Weather_KestrelGadgetComponent));
			meter.SetRefHeading(123);
			if (meter.GetRefHeading() != 123 || meter.GetAltitude() != Math.Round(m_Items[9].GetOrigin()[1])) { Fail("Kestrel real heading/altitude state mismatch"); return; }
			float temperature = meter.GetTemperature();
			if (temperature < -100 || temperature > 100) { Fail("Kestrel environment temperature invalid"); return; }
			Print("[AWC_WCS] case PASS Kestrel equipped heading=123 altitude=" + meter.GetAltitude().ToString() + " temperature=" + temperature.ToString());
			Print("[AWC_WCS] case PASS periscope native gadget equipped; camera interaction not exercised");
			Controller(0).RemoveGadgetFromHand(true); Controller(1).RemoveGadgetFromHand(true);
			CarControllerComponent car = CarControllerComponent.Cast(m_Rally.FindComponent(CarControllerComponent));
			if (!car || !car.GetSimulation() || car.GetSimulation().WheelCount() != 4 || car.GetSimulation().GearboxForwardGearsCount() < 5) { Fail("Rally native simulation incomplete"); return; }
			DlcManager dlc = DlcManager.Get();
			if (!dlc) { Fail("native DLC manager missing"); return; }
			m_RallyAllowed = dlc.HasOwnership(EDlc.RALLY) && dlc.CanUseEntity(m_Player, m_Rally);
			Print("[AWC_WCS] Rally ownership=" + dlc.HasOwnership(EDlc.RALLY).ToString() + " entityAllowed=" + dlc.CanUseEntity(m_Player, m_Rally).ToString());
			if (m_RallyAllowed)
			{
				m_RallyStart = m_Rally.GetOrigin(); car.SetPersistentHandBrake(false); car.StartEngine();
				Next(5); return;
			}
			Print("[AWC_WCS] SKIP Rally driving: no ordinary entitlement; native configs, physical vehicle and 4 wheels verified");
			Complete(); return;
		}
		if (m_Stage == 5)
		{
			CarControllerComponent drive = CarControllerComponent.Cast(m_Rally.FindComponent(CarControllerComponent));
			if (!drive || !drive.GetSimulation()) { Fail("Rally vanished"); return; }
			VehicleWheeledSimulation simulation = drive.GetSimulation();
			simulation.SetClutch(0); simulation.SetBreak(0, false); simulation.SetGear(2); simulation.SetThrottle(0.5);
			if (m_Ticks - m_StageTick < 20) return;
			float distance = vector.Distance(m_Rally.GetOrigin(), m_RallyStart);
			simulation.SetThrottle(0); simulation.SetBreak(1, true);
			if (!drive.IsEngineOn() || distance < 5) { Fail("entitled Rally failed actual engine/drive distance=" + distance.ToString()); return; }
			Print("[AWC_WCS] case PASS entitled Rally engine on and travelled=" + distance.ToString());
			Complete();
		}
	}
	protected void Complete()
	{
		m_Finished = true;
		GetGame().GetCallqueue().Remove(Tick);
		Print("[AWC_WCS] PASS: 12 exact items, M242 loaded ammo, sandbag inventory, facepaint, medical healing, ladder, gadgets, deployed HESCO, Rally resources; DLC driving result reported separately");
		Cleanup();
	}
}

modded class ArmaReforgerScripted
{
	override bool OnGameStart()
	{
		bool started = super.OnGameStart();
		GetCallqueue().CallLater(AWC_WCSSmoke.Start, 2000, false);
		return started;
	}
	override void OnGameEnd()
	{
		GetCallqueue().Remove(AWC_WCSSmoke.Start);
		AWC_WCSSmoke.Stop();
		super.OnGameEnd();
	}
}
