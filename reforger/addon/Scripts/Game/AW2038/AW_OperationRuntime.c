// Local gameplay runtime. All prefab IDs below were read from the installed
// vanilla resourceDatabase.rdb and their PAK resources, not guessed.
class AW_OperationRuntime
{
	static ref AW_OperationRuntime s_Instance;
	static const ResourceName US_GROUP = "{EACD97CF4A702FAE}Prefabs/Groups/BLUFOR/Group_US_Base.et";
	static const ResourceName EAST_GROUP = "{8DE0C0830FE0C33D}Prefabs/Groups/OPFOR/Group_USSR_Base.et";
	static const ResourceName SERGEANT = "{85261D5B04BFA7EE}Prefabs/Characters/Factions/BLUFOR/US_Army/GreenBerets/Character_US_SF_SL.et";
	static const ResourceName RIFLEMAN = "{26A9756790131354}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Rifleman.et";
	static const ResourceName UNARMED = "{2F912ED6E399FF47}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Unarmed.et";
	static const ResourceName MARSOC_LEADER = "{EB4F847EEDFF4FCB}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_SL.et";
	static const ResourceName ENEMY = "{DCB41B3746FDD1BE}Prefabs/Characters/Factions/OPFOR/USSR_Army/Character_USSR_Rifleman.et";
	protected string m_MapId;
	protected vector m_BasePosition;
	protected vector m_ObjectivePosition;
	protected IEntity m_Player;
	protected IEntity m_Contact;
	protected SCR_AIGroup m_Squad;
	protected SCR_AIGroup m_EnemyGroup;
	protected SCR_AIGroup m_RescueGroup;
	protected IEntity m_Captive;
	protected IEntity m_Objective;
	protected IEntity m_LastPurchase;
	protected ref array<IEntity> m_Owned = {};
	protected ref array<IEntity> m_OperationOwned = {};
	protected ref array<IEntity> m_Enemies = {};
	protected string m_ActiveId;
	protected string m_ActiveKind;
	protected string m_CompletedId;
	protected string m_FailedId;
	protected string m_LastError;
	protected bool m_Ready;
	protected bool m_Disposed;
	protected bool m_RescueFollowing;
	protected int m_InitAttempts;
	protected int m_OperationSeconds;
	protected int m_HoldSeconds;
	protected int m_PurchaseSerial;
	protected int m_OperationCounter;
	protected ResourceName m_PlayerPrefab;
	protected IEntity m_Sapper;
	protected int m_SapperStage;
	protected int m_SapperTicks;
	protected ref SCR_MapMarkerBase m_BaseMarker;
	protected ref SCR_MapMarkerBase m_TaskMarker;

	static AW_OperationRuntime Start(string mapId, vector basePosition)
	{
		if (s_Instance) s_Instance.Dispose();
		s_Instance = new AW_OperationRuntime();
		s_Instance.m_MapId = mapId;
		s_Instance.m_BasePosition = basePosition;
		if (basePosition == vector.Zero) s_Instance.m_BasePosition = DefaultBase(mapId);
		GetGame().GetCallqueue().CallLater(s_Instance.Initialize, 500, false);
		return s_Instance;
	}

	static vector DefaultBase(string mapId)
	{
		switch (mapId)
		{
			case "everon": return "1288.60 37.46 6022.37";
			case "arland": return "1165.73 1.13 3322.01";
			case "kolguyev": return "3661.57 1.81 7931.24";
			case "takistan": return "1345.849 424.782 7780.194";
		}
		return vector.Zero;
	}

	protected vector DefaultObjective()
	{
		if (Math.Mod(m_OperationCounter, 2) == 1)
		{
			switch (m_MapId)
			{
				case "everon": return "2851.24 86.67 6345.23";
				case "arland": return "1214.72 12.90 1903.34";
				case "kolguyev": return "4365.18 55.19 3220.19";
				case "takistan": return "3720.253 180.720 8559.773";
			}
		}
		switch (m_MapId)
		{
			case "everon": return "2660.47 94.37 5392.98";
			case "arland": return "2094.17 53.80 2940.27";
			case "kolguyev": return "2639.04 24.22 5419.94";
			case "takistan": return "2029.350 301.886 7710.268";
		}
		return vector.Zero;
	}

	protected bool HasAuthority()
	{
		if (m_Disposed || !GetGame() || !GetGame().InPlayMode()) return false;
		SCR_BaseGameMode mode = SCR_BaseGameMode.Cast(GetGame().GetGameMode());
		if (!mode || !mode.IsMaster() || RplSession.Mode() == RplMode.Client) return false;
		array<int> players = {};
		GetGame().GetPlayerManager().GetPlayers(players);
		return players.Count() <= 1 && GetGame().GetPlayerController();
	}

	protected void Initialize()
	{
		if (m_Disposed) return;
		if (!AW_WorldStore.s_Instance || !AW_WorldStore.s_Instance.loaded)
		{
			GetGame().GetCallqueue().CallLater(Initialize, 1000, false);
			return;
		}
		AW_WorldSnapshot saved;
		if (AW_WorldStore.s_Instance.worldExists) saved = AW_WorldStore.s_Instance.initial;
		if (saved) m_BasePosition = AW_WorldStore.VectorFromArray(saved.basePosition);
		m_InitAttempts++;
		if (!HasAuthority())
		{
			if (m_InitAttempts < 120) GetGame().GetCallqueue().CallLater(Initialize, 500, false);
			else m_LastError = "Не удалось получить локального игрока и полномочия сервера.";
			return;
		}
		if (m_BasePosition == vector.Zero)
		{
			m_LastError = "Для этой карты не задана проверенная начальная позиция.";
			return;
		}
		if (!SCR_WorldTools.FindEmptyTerrainPosition(m_BasePosition, m_BasePosition, 40, 0.7, 2))
		{
			m_LastError = "Не найдено безопасное место для начальной позиции.";
			return;
		}
		SCR_PlayerController controller = SCR_PlayerController.Cast(GetGame().GetPlayerController());
		if (!controller) { m_LastError = "Не найден SCR_PlayerController."; return; }
		m_Player = controller.GetControlledEntity();
		bool rhsAvailable = RhsSquadAvailable();
		if (!m_Player)
		{
			vector playerSpawn = m_BasePosition;
			if (saved && saved.playerHealth > 0) playerSpawn = AW_WorldStore.VectorFromArray(saved.playerPosition);
			// New worlds use the MARSOC leader when the full RHS set is present.
			// A save keeps its recorded body; saves from 0.4.1 and earlier have
			// none and keep the legacy sergeant their equipment was captured on.
			m_PlayerPrefab = SERGEANT;
			if (saved && !saved.playerPrefab.IsEmpty() && Loadable(saved.playerPrefab)) m_PlayerPrefab = saved.playerPrefab;
			else if (!saved && rhsAvailable) m_PlayerPrefab = MARSOC_LEADER;
			m_Player = SpawnAt(m_PlayerPrefab, playerSpawn, false);
			if (!m_Player) return;
			m_Player.SetName("AW_Player");
			controller.SetInitialMainEntity(m_Player);
			if (controller.GetControlledEntity() != m_Player)
			{
				m_LastError = "Не удалось передать управление персонажем игроку.";
				return;
			}
		}
		else if (m_Player.GetPrefabData()) m_PlayerPrefab = m_Player.GetPrefabData().GetPrefabName();
		if (m_Player && !Living(m_Player))
		{
			m_LastError = "Для старта кампании нужен живой персонаж игрока.";
			return;
		}
		SCR_CharacterRankComponent rank = SCR_CharacterRankComponent.Cast(m_Player.FindComponent(SCR_CharacterRankComponent));
		if (rank) rank.SetCharacterRank(SCR_ECharacterRank.SERGEANT, true);
		if (saved && saved.playerHealth > 0)
		{
			m_Player.SetAngles(AW_WorldStore.VectorFromArray(saved.playerAngles));
			DamageManagerComponent playerDamage = DamageManagerComponent.Cast(m_Player.FindComponent(DamageManagerComponent));
			if (playerDamage) playerDamage.SetHealthScaled(saved.playerHealth);
		}
		m_Squad = SCR_AIGroup.Cast(SpawnAt(US_GROUP, m_Player.GetOrigin(), false));
		if (!m_Squad) return;
		m_Squad.SetName("AW_Squad");
		m_Squad.SetDeleteWhenEmpty(false);
		if (saved)
		{
			if (!RestoreWorld(saved)) { Print("[AW2038_WORLD] Restore failed; save preserved: " + m_LastError, LogLevel.ERROR); return; }
			// A squad migrated to MARSOC (tools/migrate-squad-marsoc.js) has no
			// captured gear: its MARSOC rifleman in the sapper role gets the kit.
			foreach (AW_WorldTracked tracked : AW_WorldStore.s_Instance.objects)
			{
				if (tracked.data.kind != "squad" || !tracked.data.alive || !tracked.entity || tracked.data.equipment.captured) continue;
				if (!tracked.data.name.Contains("сапёр") || !tracked.data.prefab.StartsWith("{1FA45046DA1FC409}") || !AW_SapperKit.Available()) continue;
				m_Sapper = tracked.entity; m_SapperStage = 1;
				Print("[AW2038_RUNTIME] Migrated MARSOC sapper without saved gear: kit will be added");
			}
		}
		else
		{
		array<ResourceName> prefabs = {
			"{3726077BE60962FF}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_RTO.et",
			"{C9E4FEAF5AAC8D8C}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Medic.et",
			"{AE63E4B79FB45DD1}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Sapper.et",
			"{1623EA3AEFACA0E4}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_MG.et",
			"{84029128FA6F6BB9}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_GL.et",
			"{ADC2DE949F566202}Prefabs/Characters/Factions/BLUFOR/US_Army/GreenBerets/Character_US_SF_Sharpshooter.et",
			"{27BF1FF235DD6036}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_LAT.et",
			RIFLEMAN,
			"{371FD0F920B600DD}Prefabs/Characters/Factions/BLUFOR/US_Army/Character_US_Scout.et"
		};
		// Prefer the installed modern MARSOC roles only when the complete set
		// is available. Restored worlds keep their recorded prefabs/equipment.
		array<ResourceName> rhs = {
			"{C0FF3E29DD8E8D51}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_RTO.et",
			"{1CE48B40E06B1DEE}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_Medic.et",
			"{1FA45046DA1FC409}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_Rifleman.et",
			"{6BC95A05D1783577}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_MG.et",
			"{340BFA3E488048BE}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_GL.et",
			"{C5746D78F7E68FE6}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_Spotter.et",
			"{7269658016EE9DCA}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_LAT.et",
			"{1FA45046DA1FC409}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_Rifleman.et",
			"{E65AE41D857BDBC6}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_Scout.et"
		};
		if (rhsAvailable) prefabs = rhs;
		Print("[AW2038_RUNTIME] Initial squad source: " + rhsAvailable.ToString());
		array<string> names = {"Мартин — радист", "Льюис — медик", "Рид — сапёр", "Кларк — пулемётчик", "Уолш — гранатомётчик", "Хейз — стрелок-наблюдатель", "Коул — противотанковый стрелок", "Паркер — стрелок", "Брукс — разведчик"};
		for (int i = 0; i < 9; i++)
		{
			vector desired = m_Player.GetOrigin() + Vector(5 + Math.Mod(i, 3) * 3, 0, 5 + (i / 3) * 3);
			IEntity soldier = SpawnSafe(prefabs[i], desired, 12, 0.6, 2, false);
			if (!soldier || !m_Squad.AddAIEntityToGroup(soldier))
			{
				m_LastError = "Не удалось создать полный начальный отряд из девяти бойцов.";
				CleanupOwned();
				return;
			}
			soldier.SetName(names[i]);
			AW_WorldStore.s_Instance.Track(soldier, "squad", prefabs[i]);
			if (rhsAvailable && i == 2 && AW_SapperKit.Available()) { m_Sapper = soldier; m_SapperStage = 1; }
		}
		if (m_Squad.GetAgentsCount() != 9)
		{
			m_LastError = "Начальный отряд не прошёл проверку численности.";
			CleanupOwned();
			return;
		}
		Follow(m_Squad, m_Player, false);
		}
		m_Contact = GetGame().GetWorld().FindEntityByName("AW_NPC");
		if (!m_Contact)
		{
			m_Contact = SpawnSafe(UNARMED, m_BasePosition + "-4 0 2", 8, 0.6, 2, false);
			if (m_Contact)
			{
				m_Contact.SetName("AW_NPC");
				AW_WorldStore.s_Instance.Track(m_Contact, "civilian", UNARMED);
				AIControlComponent control = AIControlComponent.Cast(m_Contact.FindComponent(AIControlComponent));
				if (control) control.DeactivateAI();
			}
		}
		// Native default loadout is populated after entity initialization. Apply
		// saved equipment only after that step, before exposing a ready campaign.
		if (saved) GetGame().GetCallqueue().CallLater(FinishInitialize, 1000, false);
		else FinishInitialize();
	}

	protected void FinishInitialize()
	{
		if (m_Disposed || m_Ready || !m_Player || !AW_WorldStore.s_Instance) return;
		// The first save must already contain the sapper kit of a new world.
		if (m_SapperStage > 0 && !AdvanceSapperKit()) { GetGame().GetCallqueue().CallLater(FinishInitialize, 250, false); return; }
		bool restored = AW_WorldStore.s_Instance.worldExists;
		if (restored)
		{
			AW_WorldSnapshot saved = AW_WorldStore.s_Instance.initial;
			if (!AW_EquipmentState.Restore(m_Player, saved.playerEquipment))
			{
				if (AW_EquipmentState.IsPending(m_Player))
				{
					GetGame().GetCallqueue().CallLater(FinishInitialize, 100, false); return;
				}
				m_LastError = "Не восстановлено снаряжение игрока: " + AW_EquipmentState.GetLastError();
				Print("[AW2038_WORLD] " + m_LastError + "; save preserved", LogLevel.ERROR); return;
			}
			foreach (AW_WorldTracked item : AW_WorldStore.s_Instance.objects)
			{
				if (!item.entity || !item.data.alive) continue;
				if (!AW_EquipmentState.Restore(item.entity, item.data.equipment))
				{
					if (AW_EquipmentState.IsPending(item.entity))
					{
						GetGame().GetCallqueue().CallLater(FinishInitialize, 100, false); return;
					}
					m_LastError = "Не восстановлено снаряжение " + item.data.id + ": " + AW_EquipmentState.GetLastError();
					Print("[AW2038_WORLD] " + m_LastError + "; save preserved", LogLevel.ERROR); return;
				}
			}
			// Group AI must not reload or move factory gear while the saved item
			// graph is being restored. Resume only after every owner has finished.
			foreach (AW_WorldTracked resumed : AW_WorldStore.s_Instance.objects)
			{
				if (!resumed.entity || !resumed.data.alive || resumed.data.kind == "civilian") continue;
				AIControlComponent resumedControl = AIControlComponent.Cast(resumed.entity.FindComponent(AIControlComponent));
				if (resumedControl) resumedControl.ActivateAI();
			}
		}
		m_Ready = true;
		m_BaseMarker = CreateMarker(m_BasePosition, "База отряда / снабжение");
		m_LastError = "";
		GetGame().GetCallqueue().CallLater(Tick, 1000, true);
		Print("[AW2038_RUNTIME] ready: player controlled, squad=" + m_Squad.GetAgentsCount().ToString() + " restored=" + restored.ToString());
	}

	static bool Loadable(ResourceName prefab)
	{
		Resource resource = Resource.Load(prefab);
		return resource && resource.IsValid();
	}
	static bool RhsSquadAvailable()
	{
		array<ResourceName> required = {MARSOC_LEADER,
			"{C0FF3E29DD8E8D51}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_RTO.et",
			"{1CE48B40E06B1DEE}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_Medic.et",
			"{1FA45046DA1FC409}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_Rifleman.et",
			"{6BC95A05D1783577}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_MG.et",
			"{340BFA3E488048BE}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_GL.et",
			"{C5746D78F7E68FE6}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_Spotter.et",
			"{7269658016EE9DCA}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_LAT.et",
			"{E65AE41D857BDBC6}Prefabs/Characters/Factions/BLUFOR/RHS_USAF/RHS_USAF_MARSOC/Character_RHS_USMC_MARSOC_Scout.et"};
		foreach (ResourceName prefab : required) if (!Loadable(prefab)) return false;
		return true;
	}
	// Returns true once the kit is complete or definitively given up (logged).
	protected bool AdvanceSapperKit()
	{
		if (!m_Sapper || !Living(m_Sapper)) { m_SapperStage = 0; return true; }
		m_SapperTicks++;
		if (m_SapperStage == 1)
		{
			// Let the native default loadout settle before adding equipment.
			if (m_SapperTicks < 4) return false;
			if (AW_SapperKit.EquipBackpack(m_Sapper)) { m_SapperStage = 2; m_SapperTicks = 0; }
			else if (m_SapperTicks > 12) { m_SapperStage = 2; m_SapperTicks = 0; }
			return false;
		}
		if (m_SapperStage == 2)
		{
			if (AW_SapperKit.Count(m_Sapper, AW_SapperKit.BACKPACK) < 1 && m_SapperTicks < 8) return false;
			AW_SapperKit.AddItems(m_Sapper);
			m_SapperStage = 3; m_SapperTicks = 0;
			return false;
		}
		if (AW_SapperKit.IsComplete(m_Sapper))
		{
			Print("[AW2038_RUNTIME] Sapper kit applied: backpack, M112 x" + AW_SapperKit.Count(m_Sapper, AW_SapperKit.DEMO).ToString() + ", M34, wrench");
			m_SapperStage = 0; return true;
		}
		if (m_SapperTicks == 6) AW_SapperKit.AddItems(m_Sapper);
		if (m_SapperTicks < 16) return false;
		Print("[AW2038_RUNTIME] Sapper kit incomplete: backpack=" + AW_SapperKit.Count(m_Sapper, AW_SapperKit.BACKPACK).ToString() + " M112=" + AW_SapperKit.Count(m_Sapper, AW_SapperKit.DEMO).ToString() + " M34=" + AW_SapperKit.Count(m_Sapper, AW_SapperKit.DETONATOR).ToString() + " wrench=" + AW_SapperKit.Count(m_Sapper, AW_SapperKit.WRENCH).ToString(), LogLevel.WARNING);
		m_SapperStage = 0; return true;
	}
	IEntity GetSapper() { return m_Sapper; }
	ResourceName GetPlayerPrefab() { return m_PlayerPrefab; }
	bool IsReady() { return m_Ready && !m_Disposed; }
	IEntity GetPlayer() { return m_Player; }
	IEntity GetContact() { return m_Contact; }
	IEntity GetLastPurchase() { return m_LastPurchase; }
	SCR_AIGroup GetSquad() { return m_Squad; }
	IEntity GetObjectiveEntity() { return m_Objective; }
	vector GetObjectivePosition() { return m_ObjectivePosition; }
	vector GetBasePosition() { return m_BasePosition; }
	string GetActiveOperationId() { return m_ActiveId; }
	string GetCompletedOperationId() { return m_CompletedId; }
	string GetFailedOperationId() { return m_FailedId; }
	string GetLastError() { return m_LastError; }
	int GetHoldSeconds() { return m_HoldSeconds; }
	void ClearOperationResult() { m_CompletedId = ""; m_FailedId = ""; }

	bool BeginOperation(string id, string kind, vector position = vector.Zero)
	{
		if (!IsReady() || !HasAuthority() || !Living(m_Player) || id.IsEmpty()) return false;
		if (!m_ActiveId.IsEmpty()) return m_ActiveId == id && m_ActiveKind == kind;
		if (kind != "recon" && kind != "clear" && kind != "defend" && kind != "rescue")
		{
			m_LastError = "Неподдерживаемый тип игровой операции: " + kind;
			return false;
		}
		if (position == vector.Zero) position = DefaultObjective();
		if (kind == "defend") position = m_BasePosition;
		if (position == vector.Zero) return false;
		CleanupOperation();
		ClearOperationResult();
		if (!SCR_WorldTools.FindEmptyTerrainPosition(m_ObjectivePosition, position, 60, 1, 3))
		{
			m_LastError = "На месте операции не найдено безопасное пространство.";
			return false;
		}
		EntitySpawnParams anchorParams = new EntitySpawnParams();
		anchorParams.TransformMode = ETransformMode.WORLD;
		anchorParams.Transform[3] = m_ObjectivePosition;
		m_Objective = GetGame().SpawnEntity(GenericEntity, null, anchorParams);
		if (!m_Objective) return false;
		m_Objective.SetName("AW_Objective");
		m_OperationOwned.Insert(m_Objective);
		m_EnemyGroup = SCR_AIGroup.Cast(SpawnAt(EAST_GROUP, m_ObjectivePosition, true));
		if (!m_EnemyGroup) { CleanupOperation(); return false; }
		int enemyCount = 4;
		if (kind == "clear") enemyCount = 6;
		if (kind == "recon") enemyCount = 2;
		for (int i = 0; i < enemyCount; i++)
		{
			vector enemyPosition = m_ObjectivePosition + Vector(12 + Math.Mod(i, 3) * 6, 0, 12 + (i / 3) * 6);
			if (kind == "defend") enemyPosition = enemyPosition + "100 0 80";
			IEntity enemy = SpawnSafe(ENEMY, enemyPosition, 25, 0.6, 2, true);
			if (!enemy || !m_EnemyGroup.AddAIEntityToGroup(enemy))
			{
				m_LastError = "Не удалось разместить противника для операции.";
				CleanupOperation();
				return false;
			}
			m_Enemies.Insert(enemy);
			AW_WorldStore.s_Instance.Track(enemy, "enemy", ENEMY);
		}
		IssuePositionWaypoint(m_EnemyGroup, m_ObjectivePosition, kind == "defend", true);
		if (kind == "rescue")
		{
			m_Captive = SpawnSafe(UNARMED, m_ObjectivePosition + "-8 0 -6", 15, 0.6, 2, true);
			m_RescueGroup = SCR_AIGroup.Cast(SpawnAt(US_GROUP, m_ObjectivePosition, true));
			if (!m_Captive || !m_RescueGroup || !m_RescueGroup.AddAIEntityToGroup(m_Captive))
			{
				m_LastError = "Не удалось создать персонажа для эвакуации.";
				CleanupOperation();
				return false;
			}
			m_Captive.SetName("Эванс — эвакуируемый связист");
			AW_WorldStore.s_Instance.Track(m_Captive, "captive", UNARMED);
			IssuePositionWaypoint(m_RescueGroup, m_Captive.GetOrigin(), false, true);
		}
		m_ActiveId = id;
		m_OperationCounter++;
		m_TaskMarker = CreateMarker(m_ObjectivePosition, "Операция: " + id);
		m_ActiveKind = kind;
		m_OperationSeconds = 0;
		m_HoldSeconds = 0;
		m_RescueFollowing = false;
		m_LastError = "";
		Print("[AW2038_RUNTIME] operation started: " + id + " / " + kind);
		return true;
	}

	int GetLivingEnemyCount()
	{
		int count;
		foreach (IEntity enemy : m_Enemies) if (Living(enemy)) count++;
		return count;
	}

	protected void Tick()
	{
		if (!HasAuthority() || !m_Ready || m_ActiveId.IsEmpty()) return;
		m_OperationSeconds++;
		if (!Living(m_Player) || m_OperationSeconds >= 1800)
		{
			FinishOperation(false);
			return;
		}
		float distance = vector.DistanceXZ(m_Player.GetOrigin(), m_ObjectivePosition);
		if (m_ActiveKind == "recon")
		{
			if (distance <= 120) m_HoldSeconds++;
			else m_HoldSeconds = 0;
			if (m_HoldSeconds >= 25) FinishOperation(true);
		}
		else if (m_ActiveKind == "clear")
		{
			if (distance <= 120 && GetLivingEnemyCount() == 0) FinishOperation(true);
		}
		else if (m_ActiveKind == "defend")
		{
			if (distance <= 65) m_HoldSeconds++;
			else if (distance > 100) m_HoldSeconds = 0;
			if (m_HoldSeconds >= 90 && GetLivingEnemyCount() == 0) FinishOperation(true);
		}
		else if (m_ActiveKind == "rescue")
		{
			if (!Living(m_Captive)) { FinishOperation(false); return; }
			if (!m_RescueFollowing && vector.DistanceXZ(m_Player.GetOrigin(), m_Captive.GetOrigin()) <= 12)
				m_RescueFollowing = Follow(m_RescueGroup, m_Player, true);
			if (m_RescueFollowing && vector.DistanceXZ(m_Player.GetOrigin(), m_BasePosition) <= 45 && vector.DistanceXZ(m_Captive.GetOrigin(), m_BasePosition) <= 45)
				FinishOperation(true);
		}
	}

	protected void FinishOperation(bool success)
	{
		if (success) m_CompletedId = m_ActiveId;
		else m_FailedId = m_ActiveId;
		Print("[AW2038_RUNTIME] operation result: " + m_ActiveId + " success=" + success.ToString());
		m_ActiveId = "";
	}

	// The caller reserves supplies and passes an exact entry from its validated
	// faction catalog. Return false means the reservation must be refunded.
	bool SpawnPurchase(ResourceName prefab, string category)
	{
		if (!IsReady() || !HasAuthority() || !Living(m_Player) || prefab.IsEmpty()) return false;
		category.ToUpper();
		bool infantry = category == "INF" || category == "INFANTRY" || category == "CHARACTER";
		float radius = 4;
		float height = 5;
		if (infantry) { radius = 0.7; height = 2; }
		else if (category == "HELICOPTERS" || category == "PLANES" || category == "UAV") { radius = 12; height = 10; }
		array<IEntity> assigned = {};
		if (AW_BrainSession.s_Instance) AW_BrainSession.s_Instance.GetAssignedMembers(assigned);
		if (infantry && (!m_Squad || assigned.Count() >= 32))
		{
			m_LastError = "В отделении уже 32 бойца; сначала освободите место.";
			return false;
		}
		IEntity purchase = SpawnSafe(prefab, m_BasePosition + "20 0 15", 60, radius, height, false);
		if (!purchase) return false;
		bool valid = false;
		if (infantry) valid = ChimeraCharacter.Cast(purchase) && m_Squad.AddAIEntityToGroup(purchase);
		else valid = Vehicle.Cast(purchase) || category == "STATIC" || category == "ARTILLERY" || category == "AA";
		if (!valid)
		{
			m_Owned.RemoveItem(purchase);
			SCR_EntityHelper.DeleteEntityAndChildren(purchase);
			m_LastError = "Категория покупки не соответствует созданному объекту.";
			return false;
		}
		m_PurchaseSerial++;
		purchase.SetName("AW_Purchase_" + m_PurchaseSerial.ToString());
		m_LastPurchase = purchase;
		if (infantry && AW_BrainSession.s_Instance) AW_BrainSession.s_Instance.RegisterMember(purchase);
		m_LastError = "";
		return true;
	}

	protected IEntity SpawnSafe(ResourceName prefab, vector desired, float searchRadius, float objectRadius, float height, bool operation)
	{
		vector position;
		if (!SCR_WorldTools.FindEmptyTerrainPosition(position, desired, searchRadius, objectRadius, height))
		{
			m_LastError = "Недостаточно свободного места для объекта.";
			return null;
		}
		position[1] = position[1] + 0.1;
		return SpawnAt(prefab, position, operation);
	}

	protected IEntity SpawnAt(ResourceName prefab, vector position, bool operation)
	{
		Resource resource = Resource.Load(prefab);
		if (!resource || !resource.IsValid())
		{
			m_LastError = "Ресурс недоступен: " + prefab;
			return null;
		}
		EntitySpawnParams spawn = new EntitySpawnParams();
		spawn.TransformMode = ETransformMode.WORLD;
		spawn.Transform[3] = position;
		IEntity entity = GetGame().SpawnEntityPrefab(resource, null, spawn);
		if (!entity) { m_LastError = "Движок не смог создать ресурс: " + prefab; return null; }
		if (operation) m_OperationOwned.Insert(entity);
		else m_Owned.Insert(entity);
		return entity;
	}

	protected bool Follow(SCR_AIGroup group, IEntity target, bool operation)
	{
		if (!group || !target) return false;
		SCR_EntityWaypoint waypoint = SCR_EntityWaypoint.Cast(SpawnAt("{A0509D3C4DD4475E}Prefabs/AI/Waypoints/AIWaypoint_Follow.et", target.GetOrigin(), operation));
		if (!waypoint) return false;
		waypoint.SetEntity(target);
		waypoint.SetCompletionRadius(8);
		waypoint.SetPriorityLevel(SCR_AIActionBase.PRIORITY_LEVEL_PLAYER);
		array<AIWaypoint> previous = {};
		group.GetWaypoints(previous);
		foreach (AIWaypoint old : previous) group.RemoveWaypoint(old);
		group.AddWaypoint(waypoint);
		return true;
	}

	protected void IssuePositionWaypoint(SCR_AIGroup group, vector position, bool move, bool operation)
	{
		ResourceName prefab = "{93291E72AC23930F}Prefabs/AI/Waypoints/AIWaypoint_Defend.et";
		if (move) prefab = "{750A8D1695BD6998}Prefabs/AI/Waypoints/AIWaypoint_Move.et";
		AIWaypoint waypoint = AIWaypoint.Cast(SpawnAt(prefab, position, operation));
		if (!waypoint || !group) return;
		waypoint.SetCompletionRadius(15);
		SCR_TimedWaypoint timed = SCR_TimedWaypoint.Cast(waypoint);
		if (timed) timed.SetHoldingTime(-1);
		group.AddWaypoint(waypoint);
	}

	protected bool Living(IEntity entity)
	{
		if (!entity) return false;
		CharacterControllerComponent controller = CharacterControllerComponent.Cast(entity.FindComponent(CharacterControllerComponent));
		return controller && !controller.IsDead();
	}

	bool CaptureWorld(AW_WorldSnapshot snapshot)
	{
		if (!AW_EquipmentState.Capture(m_Player, snapshot.playerEquipment)) return false;
		snapshot.playerPrefab = m_PlayerPrefab;
		snapshot.playerPosition = AW_WorldStore.ArrayFromVector(m_Player.GetOrigin());
		snapshot.playerAngles = AW_WorldStore.ArrayFromVector(m_Player.GetAngles());
		DamageManagerComponent damage = DamageManagerComponent.Cast(m_Player.FindComponent(DamageManagerComponent));
		if (damage) snapshot.playerHealth = damage.GetHealthScaled();
		snapshot.basePosition = AW_WorldStore.ArrayFromVector(m_BasePosition);
		snapshot.operationId = m_ActiveId; snapshot.operationKind = m_ActiveKind;
		if (!m_CompletedId.IsEmpty()) { snapshot.operationId = m_CompletedId; snapshot.operationResult = "COMPLETED"; }
		if (!m_FailedId.IsEmpty()) { snapshot.operationId = m_FailedId; snapshot.operationResult = "FAILED"; }
		snapshot.operationPosition = AW_WorldStore.ArrayFromVector(m_ObjectivePosition);
		snapshot.operationSeconds = m_OperationSeconds; snapshot.holdSeconds = m_HoldSeconds;
		snapshot.rescueFollowing = m_RescueFollowing; snapshot.buildSerial = m_PurchaseSerial;
		if (AW_CampaignSession.s_Instance && AW_CampaignSession.s_Instance.view) snapshot.campaignRevision = AW_CampaignSession.s_Instance.view.state.revision;
		if (AW_LivingWorld.s_Instance) AW_LivingWorld.s_Instance.WriteState(snapshot);
		if (AW_AirEvents.s_Instance) snapshot.airNextSeconds = AW_AirEvents.s_Instance.GetNextSeconds();
		return true;
	}

	protected bool RestoreWorld(AW_WorldSnapshot saved)
	{
		foreach (AW_WorldEntityData check : saved.entities)
		{
			if (!check.alive) continue;
			Resource resource = Resource.Load(check.prefab);
			if (!resource || !resource.IsValid()) { m_LastError = "Нет ресурса из сохранения: " + check.prefab; return false; }
		}
		m_PurchaseSerial = saved.buildSerial;
		m_ActiveId = saved.operationId; m_ActiveKind = saved.operationKind;
		m_ObjectivePosition = AW_WorldStore.VectorFromArray(saved.operationPosition);
		m_OperationSeconds = saved.operationSeconds; m_HoldSeconds = saved.holdSeconds; m_RescueFollowing = saved.rescueFollowing;
		if (saved.operationResult == "COMPLETED") { m_CompletedId = m_ActiveId; m_ActiveId = ""; }
		if (saved.operationResult == "FAILED") { m_FailedId = m_ActiveId; m_ActiveId = ""; }
		foreach (AW_WorldEntityData data : saved.entities)
		{
			if (data.kind == "civilian" && data.name != "AW_NPC") continue;
			if (!data.alive) { AW_WorldStore.s_Instance.Track(null, data.kind, data.prefab, data.reservationId, data); continue; }
			bool operation = data.kind == "enemy" || data.kind == "captive";
			IEntity entity = SpawnAt(data.prefab, AW_WorldStore.VectorFromArray(data.position), operation);
			if (!entity) return false;
			AIControlComponent restoringControl = AIControlComponent.Cast(entity.FindComponent(AIControlComponent));
			if (restoringControl) restoringControl.DeactivateAI();
			entity.SetName(data.name); entity.SetAngles(AW_WorldStore.VectorFromArray(data.angles));
			DamageManagerComponent damage = DamageManagerComponent.Cast(entity.FindComponent(DamageManagerComponent));
			if (damage) damage.SetHealthScaled(data.health);
			AW_WorldStore.s_Instance.Track(entity, data.kind, data.prefab, data.reservationId, data);
			if (data.kind == "squad") m_Squad.AddAIEntityToGroup(entity);
			else if (data.kind == "enemy")
			{
				if (!m_EnemyGroup) m_EnemyGroup = SCR_AIGroup.Cast(SpawnAt(EAST_GROUP, m_ObjectivePosition, true));
				if (!m_EnemyGroup) return false;
				m_EnemyGroup.AddAIEntityToGroup(entity); m_Enemies.Insert(entity);
			}
			else if (data.kind == "captive")
			{
				m_Captive = entity; m_RescueGroup = SCR_AIGroup.Cast(SpawnAt(US_GROUP, entity.GetOrigin(), true));
				if (m_RescueGroup) m_RescueGroup.AddAIEntityToGroup(entity);
			}
			else if (data.kind == "camp") CreateMarker(entity.GetOrigin(), "Лагерь отряда");
			if (restoringControl) restoringControl.DeactivateAI();
		}
		if (!m_ActiveId.IsEmpty())
		{
			EntitySpawnParams anchor = new EntitySpawnParams(); anchor.TransformMode = ETransformMode.WORLD; anchor.Transform[3] = m_ObjectivePosition;
			m_Objective = GetGame().SpawnEntity(GenericEntity, null, anchor); m_OperationOwned.Insert(m_Objective);
			m_TaskMarker = CreateMarker(m_ObjectivePosition, "Операция: " + m_ActiveId);
			if (m_EnemyGroup) IssuePositionWaypoint(m_EnemyGroup, m_ObjectivePosition, m_ActiveKind == "defend", true);
			if (m_RescueGroup && m_RescueFollowing) Follow(m_RescueGroup, m_Player, true);
		}
		Print("[AW2038_WORLD] Restored entities=" + saved.entities.Count().ToString() + " squad=" + m_Squad.GetAgentsCount());
		return true;
	}

	void ReconcileOperation(string campaignActive)
	{
		string localId = m_ActiveId;
		if (!m_CompletedId.IsEmpty()) localId = m_CompletedId;
		if (!m_FailedId.IsEmpty()) localId = m_FailedId;
		if (!localId.IsEmpty() && localId != campaignActive)
		{
			CleanupOperation(); ClearOperationResult(); m_ActiveId = ""; m_ActiveKind = "";
		}
	}

	bool SpawnConstruction(ResourceName prefab, string category)
	{
		m_LastPurchase = null;
		if (!IsReady() || !HasAuthority() || !Living(m_Player) || !AW_BaseBuilding.IsSafe(m_Player)) return false;
		int built;
		foreach (AW_WorldTracked object : AW_WorldStore.s_Instance.objects)
			if ((object.data.kind == "building" || object.data.kind == "camp") && object.data.alive) built++;
		if (built >= 64) { m_LastError = "Достигнут предел 64 построек."; return false; }
		vector transform[4]; m_Player.GetTransform(transform);
		float radius = 2;
		if (category == "camp") radius = 7;
		IEntity building = SpawnSafe(prefab, m_Player.GetOrigin() + transform[2] * 12, 25, radius, 5, false);
		if (!building) return false;
		m_PurchaseSerial++; building.SetName("AW_Base_" + m_PurchaseSerial.ToString()); building.SetAngles(m_Player.GetAngles());
		m_LastPurchase = building;
		if (category == "camp") CreateMarker(building.GetOrigin(), "Лагерь отряда");
		return true;
	}

	protected void CleanupOperation()
	{
		SCR_MapMarkerManagerComponent markerManager = SCR_MapMarkerManagerComponent.GetInstance();
		if (m_TaskMarker && markerManager) markerManager.RemoveStaticMarker(m_TaskMarker);
		m_TaskMarker = null;
		for (int i = m_OperationOwned.Count() - 1; i >= 0; i--)
			if (m_OperationOwned[i])
			{
				if (AW_WorldStore.s_Instance) AW_WorldStore.s_Instance.Forget(m_OperationOwned[i]);
				SCR_EntityHelper.DeleteEntityAndChildren(m_OperationOwned[i]);
			}
		m_OperationOwned.Clear();
		if (AW_WorldStore.s_Instance) AW_WorldStore.s_Instance.ForgetOperation();
		m_Enemies.Clear();
		m_EnemyGroup = null;
		m_RescueGroup = null;
		m_Captive = null;
		m_Objective = null;
	}

	protected void CleanupOwned()
	{
		for (int i = m_Owned.Count() - 1; i >= 0; i--)
			if (m_Owned[i] && m_Owned[i] != m_Player) SCR_EntityHelper.DeleteEntityAndChildren(m_Owned[i]);
		m_Owned.Clear();
		m_Squad = null;
	}

	void Dispose()
	{
		m_Disposed = true;
		m_Ready = false;
		AW_EquipmentState.ResetRestores();
		if (GetGame())
		{
			GetGame().GetCallqueue().Remove(Initialize);
			GetGame().GetCallqueue().Remove(FinishInitialize);
			GetGame().GetCallqueue().Remove(Tick);
			CleanupOperation();
			CleanupOwned();
			SCR_MapMarkerManagerComponent markerManager = SCR_MapMarkerManagerComponent.GetInstance();
			if (m_BaseMarker && markerManager) markerManager.RemoveStaticMarker(m_BaseMarker);
			m_BaseMarker = null;
		}
		// The engine owns the controlled player at world shutdown; do not delete
		// that entity underneath PlayerController during a service reset.
		if (s_Instance == this) s_Instance = null;
	}

	protected SCR_MapMarkerBase CreateMarker(vector position, string label)
	{
		SCR_MapMarkerManagerComponent manager = SCR_MapMarkerManagerComponent.GetInstance();
		if (!manager) return null;
		SCR_MapMarkerBase marker = new SCR_MapMarkerBase();
		marker.SetType(SCR_EMapMarkerType.PLACED_CUSTOM);
		marker.SetMarkerConfigID(0);
		marker.SetIconEntry(0);
		marker.SetColorEntry(0);
		marker.SetCustomText(label);
		marker.SetWorldPos(position[0], position[2]);
		manager.InsertStaticMarker(marker, true);
		return marker;
	}
}

// Vanilla SpecialRankHandling dereferences Conflict's singleton even in GM.
// Scope the guard to this campaign; normal Conflict behavior still runs.
modded class SCR_CharacterRankComponent
{
	override protected void SpecialRankHandling(SCR_ECharacterRank newRank, SCR_ECharacterRank prevRank)
	{
		if (AW_OperationRuntime.s_Instance && !SCR_GameModeCampaign.GetInstance()) return;
		super.SpecialRankHandling(newRank, prevRank);
	}
}
