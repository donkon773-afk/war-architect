// Physical, streamed CIV actors. Resource IDs and zone anchors are checked against
// the installed BI/Takistan resources; see docs/living-world-air-api.md.
class AW_CivilianSlot
{
	string townId;
	vector home;
	ref AW_WorldEntityData data;
	AW_WorldTracked tracked;
	IEntity entity;
	SCR_AIGroup group;
	SCR_AIWaypoint waypoint;
	int moveAfter;
	string equipmentError;
}

class AW_LivingWorld
{
	static ref AW_LivingWorld s_Instance;
	static const ResourceName GROUP = "{000CD338713F2B5A}Prefabs/AI/Groups/Group_Base.et";
	static const ResourceName MOVE = "{750A8D1695BD6998}Prefabs/AI/Waypoints/AIWaypoint_Move.et";
	protected ref array<ref AW_CivilianSlot> m_Slots = {};
	protected ref array<ref AW_TownState> m_Towns = {};
	protected ref array<vector> m_Anchors = {};
	protected ref array<int> m_Presence = {};
	protected bool m_Disposed;
	protected string m_Map;
	protected string m_Status = "Гражданское население: ожидание игрока";
	protected int m_Clock;

	static AW_LivingWorld Start(string mapId)
	{
		if (s_Instance) return s_Instance;
		s_Instance = new AW_LivingWorld();
		s_Instance.Configure(mapId);
		return s_Instance;
	}

	protected void Configure(string mapId)
	{
		m_Map = mapId;
		switch (mapId)
		{
			case "everon":
				AddTown("west_port", "1288.60 37.46 6022.37", 35);
				AddTown("central_market", "2851.24 86.67 6345.23", 0);
				AddTown("east_garrison", "2660.47 94.37 5392.98", -35);
				break;
			case "arland":
				AddTown("west_quay", "1165.73 1.13 3322.01", 25);
				AddTown("airfield_homes", "2094.17 53.80 2940.27", -20);
				AddTown("inland_farms", "1214.72 12.90 1903.34", 5);
				break;
			case "kolguyev":
				AddTown("west_workers", "3661.57 1.81 7931.24", 10);
				AddTown("ridge_village", "4365.18 55.19 3220.19", -10);
				AddTown("east_industry", "2639.04 24.22 5419.94", -40);
				break;
			case "takistan":
				AddTown("west_crossing", "1345.849 424.782 7780.194", 20);
				AddTown("central_valley", "2029.35 301.886 7710.268", 0);
				AddTown("east_compound", "3720.253 180.72 8559.773", -45);
				break;
		}
		if (AW_WorldStore.s_Instance && AW_WorldStore.s_Instance.initial) ReadState(AW_WorldStore.s_Instance.initial);
		foreach (AW_CivilianSlot slot : m_Slots) TrackSlot(slot);
		GetGame().GetCallqueue().CallLater(Tick, 5000, true);
		Print("[AW2038_CIV] Registered " + m_Slots.Count().ToString() + " persistent civilian slots on " + mapId);
	}

	protected void AddTown(string townId, vector anchor, int reputation)
	{
		AW_TownState town = new AW_TownState(); town.id = townId; town.reputation = reputation;
		m_Towns.Insert(town); m_Anchors.Insert(anchor); m_Presence.Insert(0);
		array<ResourceName> prefabs = {
			"{E024A74F8A4BC644}Prefabs/Characters/Factions/CIV/Businessman/Character_CIV_Businessman_1.et",
			"{6F5A71376479B353}Prefabs/Characters/Factions/CIV/ConstructionWorker/Character_CIV_ConstructionWorker_1.et",
			"{C6FAF52907A544AC}Prefabs/Characters/Factions/CIV/Dockworker/Character_CIV_Dockworker_1.et",
			"{8C7093AF368F496A}Prefabs/Characters/Factions/CIV/GenericCivilians/Character_CIV_CottonShirt_1.et",
			"{11EB9A0D2A5899EA}Prefabs/Characters/Factions/CIV/GenericCivilians/Character_CIV_DenimJacket_1.et",
			"{C943F3CC53D187B6}Prefabs/Characters/Factions/CIV/GenericCivilians/Character_CIV_Turtleneck_1.et"
		};
		for (int i = 0; i < 6; i++)
		{
			AW_CivilianSlot slot = new AW_CivilianSlot(); slot.townId = townId; slot.home = anchor;
			slot.data = new AW_WorldEntityData();
			slot.data.id = "CIV-" + m_Map + "-" + townId + "-" + i.ToString();
			slot.data.name = "AW_CIV_" + townId + "_" + i.ToString();
			slot.data.kind = "civilian"; slot.data.prefab = prefabs[i];
			slot.data.position = AW_WorldStore.ArrayFromVector(anchor + Vector(12 + i * 4, 0, 12));
			m_Slots.Insert(slot);
		}
	}

	// Called before the first streaming tick. Only matching authored roster IDs
	// and allowlisted prefabs are accepted; arbitrary saved prefab strings aren't spawned.
	void ReadState(AW_WorldSnapshot snapshot)
	{
		if (!snapshot) return;
		foreach (AW_TownState savedTown : snapshot.towns)
		{
			foreach (AW_TownState town : m_Towns)
			{
				if (town.id != savedTown.id) continue;
				town.reputation = Math.Clamp(savedTown.reputation, -100, 100);
				town.reportedCooldown = Math.Clamp(savedTown.reportedCooldown, 0, 900);
			}
		}
		foreach (AW_CivilianSlot slot : m_Slots)
		{
			foreach (AW_WorldEntityData record : snapshot.entities)
			{
				if (record.id != slot.data.id || record.kind != "civilian" || record.prefab != slot.data.prefab) continue;
				if (vector.Distance(AW_WorldStore.VectorFromArray(record.position), slot.home) > 600) continue;
				slot.data = record; break;
			}
		}
	}

	void WriteState(AW_WorldSnapshot snapshot)
	{
		if (!snapshot) return;
		snapshot.towns.Clear();
		foreach (AW_TownState town : m_Towns)
		{
			AW_TownState copy = new AW_TownState(); copy.id = town.id;
			copy.reputation = town.reputation; copy.reportedCooldown = town.reportedCooldown;
			snapshot.towns.Insert(copy);
		}
	}

	static bool HasAuthority()
	{
		if (!GetGame() || !GetGame().InPlayMode() || RplSession.Mode() == RplMode.Client) return false;
		SCR_BaseGameMode mode = SCR_BaseGameMode.Cast(GetGame().GetGameMode());
		if (!mode || !mode.IsMaster()) return false;
		array<int> players = {}; GetGame().GetPlayerManager().GetPlayers(players);
		return players.Count() <= 1;
	}

	protected void TrackSlot(AW_CivilianSlot slot)
	{
		AW_WorldStore store = AW_WorldStore.s_Instance;
		if (!store || slot.tracked) return;
		store.Track(slot.entity, "civilian", slot.data.prefab, "", slot.data);
		foreach (AW_WorldTracked tracked : store.objects)
		{
			if (tracked.data.id != slot.data.id) continue;
			slot.tracked = tracked; tracked.virtualized = !slot.entity && slot.data.alive; return;
		}
	}

	protected void Tick()
	{
		if (m_Disposed || !HasAuthority() || !AW_OperationRuntime.s_Instance) return;
		IEntity player = AW_OperationRuntime.s_Instance.GetPlayer(); if (!player) return;
		m_Clock += 5;
		int active;
		foreach (AW_CivilianSlot slot : m_Slots)
		{
			TrackSlot(slot);
			if (slot.tracked && slot.tracked.equipmentPending)
			{
				if (slot.entity) { active++; continue; }
				// The actor disappeared before/during restoration. Preserve its
				// last equipment snapshot as a tombstone, without blocking saves.
				slot.tracked.equipmentPending = false;
				slot.tracked.virtualized = false;
				slot.data.alive = false;
				slot.equipmentError = "";
			}
			if (slot.entity)
			{
				DamageManagerComponent damage = DamageManagerComponent.Cast(slot.entity.FindComponent(DamageManagerComponent));
				if (damage) { slot.data.health = damage.GetHealthScaled(); slot.data.alive = !damage.IsDestroyed(); }
				slot.data.position = AW_WorldStore.ArrayFromVector(slot.entity.GetOrigin());
				if (vector.Distance(player.GetOrigin(), slot.entity.GetOrigin()) > 1500 && vector.Distance(player.GetOrigin(), slot.home) > 1500)
				{
					if (Deactivate(slot)) continue;
				}
				if (slot.data.alive && m_Clock >= slot.moveAfter) Walk(slot);
				active++;
			}
			else if (slot.tracked && !slot.tracked.virtualized && slot.data.alive)
			{
				// An actor removed by combat or another world system is not a
				// streamed-out living resident and must not silently respawn.
				slot.data.alive = false;
			}
			else if (slot.data.alive && vector.Distance(player.GetOrigin(), slot.home) < 1000)
			{
				if (Activate(slot)) active++;
			}
		}
		for (int i = 0; i < m_Towns.Count(); i++)
		{
			AW_TownState town = m_Towns[i]; town.reportedCooldown = Math.Max(0, town.reportedCooldown - 5);
			if (vector.Distance(player.GetOrigin(), m_Anchors[i]) < 200) m_Presence[i] = m_Presence[i] + 5;
			else m_Presence[i] = 0;
			if (town.reputation <= -20 && m_Presence[i] >= 180 && town.reportedCooldown == 0 && HasWitness(town.id, player))
			{
				m_Presence[i] = 0; town.reportedCooldown = 600;
				if (Math.RandomFloat01() < 0.35 && AW_AirEvents.s_Instance)
					AW_AirEvents.s_Instance.ReportSighting(player.GetOrigin());
			}
		}
		m_Status = "Гражданские поблизости: " + active.ToString() + "/18";
	}

	protected bool HasWitness(string townId, IEntity player)
	{
		foreach (AW_CivilianSlot slot : m_Slots)
			if (slot.townId == townId && slot.entity && slot.data.alive && vector.Distance(slot.entity.GetOrigin(), player.GetOrigin()) < 90) return true;
		return false;
	}

	protected bool Activate(AW_CivilianSlot slot)
	{
		Faction faction = GetGame().GetFactionManager().GetFactionByKey("CIV");
		if (!faction) { m_Status = "Фракция CIV отсутствует в мире"; return false; }
		vector place;
		if (!FindDryPosition(place, AW_WorldStore.VectorFromArray(slot.data.position), 35)) return false;
		slot.group = SCR_AIGroup.Cast(Spawn(GROUP, place));
		if (!slot.group) return false;
		if (!slot.group.SetFaction(faction)) { SCR_EntityHelper.DeleteEntityAndChildren(slot.group); slot.group = null; return false; }
		slot.entity = Spawn(slot.data.prefab, place);
		if (!slot.entity || !slot.group.AddAIEntityToGroup(slot.entity)) { Deactivate(slot, false); return false; }
		slot.entity.SetName(slot.data.name);
		DamageManagerComponent damage = DamageManagerComponent.Cast(slot.entity.FindComponent(DamageManagerComponent));
		if (damage) damage.SetHealthScaled(Math.Clamp(slot.data.health, 0.01, 1));
		TrackSlot(slot);
		if (slot.tracked) { slot.tracked.entity = slot.entity; slot.tracked.virtualized = false; }
		slot.equipmentError = "";
		if (slot.data.equipment && slot.data.equipment.captured)
		{
			// Keep the authored/default loadout out of any world snapshot until
			// the saved inventory graph has replaced it successfully.
			if (!slot.tracked) { Deactivate(slot, false); return false; }
			slot.tracked.equipmentPending = true;
			AIControlComponent restoringControl = AIControlComponent.Cast(slot.entity.FindComponent(AIControlComponent));
			if (restoringControl) restoringControl.DeactivateAI();
			GetGame().GetCallqueue().CallLater(RestoreEquipment, 1000, false, slot, slot.entity);
		}
		else Walk(slot);
		return true;
	}

	protected void RestoreEquipment(AW_CivilianSlot slot, IEntity expectedEntity)
	{
		if (m_Disposed || !slot || slot.entity != expectedEntity || !slot.tracked) return;
		if (!slot.entity)
		{
			slot.tracked.equipmentPending = false;
			slot.tracked.virtualized = false;
			slot.data.alive = false;
			slot.equipmentError = "";
			return;
		}
		if (!slot.tracked.equipmentPending) return;
		if (!AW_EquipmentState.Restore(slot.entity, slot.data.equipment))
		{
			if (AW_EquipmentState.IsPending(slot.entity))
			{
				GetGame().GetCallqueue().CallLater(RestoreEquipment, 100, false, slot, expectedEntity);
				return;
			}
			slot.equipmentError = "Не восстановлено снаряжение жителя " + slot.data.name + ": " + AW_EquipmentState.GetLastError();
			Print("[AW2038_CIV] " + slot.equipmentError + "; saved equipment retained, autosave deferred", LogLevel.ERROR);
			return;
		}
		slot.tracked.equipmentPending = false;
		slot.equipmentError = "";
		AIControlComponent restoredControl = AIControlComponent.Cast(slot.entity.FindComponent(AIControlComponent));
		if (restoredControl) restoredControl.ActivateAI();
		Walk(slot);
	}

	protected void Walk(AW_CivilianSlot slot)
	{
		if (slot.tracked && slot.tracked.equipmentPending) return;
		slot.moveAfter = m_Clock + Math.RandomInt(35, 85);
		if (!slot.group || !slot.entity) return;
		vector destination;
		vector desired = slot.home + Vector(Math.RandomFloat(-70, 70), 0, Math.RandomFloat(-70, 70));
		if (!FindDryPosition(destination, desired, 15)) return;
		if (slot.waypoint) { slot.group.RemoveWaypoint(slot.waypoint); SCR_EntityHelper.DeleteEntityAndChildren(slot.waypoint); }
		slot.waypoint = SCR_AIWaypoint.Cast(Spawn(MOVE, destination));
		if (!slot.waypoint) return;
		slot.waypoint.AddSetting(SCR_AIGroupCharactersMovementSpeedSetting.Create(SCR_EAISettingOrigin.WAYPOINT, EMovementType.WALK));
		slot.group.AddWaypoint(slot.waypoint);
	}

	protected bool Deactivate(AW_CivilianSlot slot, bool captureEquipment = true)
	{
		if (!m_Disposed && captureEquipment && slot.entity)
		{
			if (slot.tracked && slot.tracked.equipmentPending) return false;
			AW_EquipmentData captured;
			if (!AW_EquipmentState.Capture(slot.entity, captured))
			{
				string failure = "Не сохранено снаряжение жителя " + slot.data.name + ": " + AW_EquipmentState.GetLastError();
				if (slot.equipmentError != failure) Print("[AW2038_CIV] " + failure + "; streaming deferred, actor retained", LogLevel.WARNING);
				slot.equipmentError = failure;
				return false;
			}
			// Commit only a complete capture; failure must not replace the saved
			// graph with a partial DTO or delete the player's changed/looted NPC.
			slot.data.equipment = captured;
			slot.equipmentError = "";
		}
		if (slot.entity) slot.data.position = AW_WorldStore.ArrayFromVector(slot.entity.GetOrigin());
		if (slot.tracked) { slot.tracked.entity = null; slot.tracked.virtualized = slot.data.alive; slot.tracked.equipmentPending = false; }
		if (slot.waypoint) SCR_EntityHelper.DeleteEntityAndChildren(slot.waypoint);
		if (slot.entity) SCR_EntityHelper.DeleteEntityAndChildren(slot.entity);
		if (slot.group) SCR_EntityHelper.DeleteEntityAndChildren(slot.group);
		slot.entity = null; slot.group = null; slot.waypoint = null;
		return true;
	}

	static bool FindDryPosition(out vector position, vector desired, float radius)
	{
		if (!SCR_WorldTools.FindEmptyTerrainPosition(position, desired, radius, 0.6, 2)) return false;
		EWaterSurfaceType waterType; float lakeArea;
		float waterY = SCR_WorldTools.GetWaterSurfaceY(GetGame().GetWorld(), position, waterType, lakeArea);
		return waterType == EWaterSurfaceType.WST_NONE || waterY < position[1] - 0.1;
	}

	static IEntity Spawn(ResourceName prefab, vector position)
	{
		Resource resource = Resource.Load(prefab); if (!resource || !resource.IsValid()) return null;
		EntitySpawnParams params = new EntitySpawnParams(); params.TransformMode = ETransformMode.WORLD; params.Transform[3] = position;
		return GetGame().SpawnEntityPrefab(resource, GetGame().GetWorld(), params);
	}

	IEntity FindNearbyCivilian(IEntity player, float maxDistance = 7)
	{
		if (!player) return null;
		IEntity nearest; float distance = maxDistance;
		foreach (AW_CivilianSlot slot : m_Slots)
		{
			if (!slot.entity || !slot.data.alive) continue;
			float current = vector.Distance(slot.entity.GetOrigin(), player.GetOrigin());
			if (current < distance) { nearest = slot.entity; distance = current; }
		}
		return nearest;
	}
	string GetCivilianTownId(IEntity civilian)
	{
		foreach (AW_CivilianSlot slot : m_Slots) if (slot.entity == civilian) return slot.townId;
		return "";
	}
	void HoldForConversation(IEntity civilian, int seconds = 30)
	{
		foreach (AW_CivilianSlot slot : m_Slots)
		{
			if (slot.entity != civilian) continue;
			slot.moveAfter = m_Clock + Math.Clamp(seconds, 5, 120);
			if (slot.group && slot.waypoint) slot.group.RemoveWaypoint(slot.waypoint);
			if (slot.waypoint) SCR_EntityHelper.DeleteEntityAndChildren(slot.waypoint);
			slot.waypoint = null;
		}
	}
	int GetTownReputation(string id)
	{
		foreach (AW_TownState town : m_Towns) if (town.id == id) return town.reputation;
		return 0;
	}
	void SetTownReputation(string id, int reputation)
	{
		foreach (AW_TownState town : m_Towns) if (town.id == id) town.reputation = Math.Clamp(reputation, -100, 100);
	}
	string GetStatus()
	{
		foreach (AW_CivilianSlot slot : m_Slots) if (!slot.equipmentError.IsEmpty()) return slot.equipmentError;
		return m_Status;
	}
	void GetRosterSnapshot(out array<ref AW_WorldEntityData> records)
	{
		records = {};
		foreach (AW_CivilianSlot slot : m_Slots) records.Insert(slot.data);
	}
	void GetOwnedEntities(out array<IEntity> entities)
	{
		entities = {};
		foreach (AW_CivilianSlot slot : m_Slots)
		{
			if (slot.entity) entities.Insert(slot.entity);
			if (slot.group) entities.Insert(slot.group);
			if (slot.waypoint) entities.Insert(slot.waypoint);
		}
	}
	static void Stop()
	{
		if (!s_Instance) return;
		s_Instance.m_Disposed = true;
		GetGame().GetCallqueue().Remove(s_Instance.Tick);
		GetGame().GetCallqueue().Remove(s_Instance.RestoreEquipment);
		foreach (AW_CivilianSlot slot : s_Instance.m_Slots) s_Instance.Deactivate(slot);
		s_Instance = null;
	}
}
