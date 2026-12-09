// Calls the installed REAPER AiHelicopters API. No REAPER implementation is
// copied here. Real vehicles, crews, weapons, collision and damage stay enabled.
class AW_AirFlight
{
	IEntity aircraft;
	SCR_AIGroup crew;
	REAPER_AiHelicopterControllerComponent controller;
	ref array<IEntity> waypoints = {};
	vector exitPosition;
	bool hostile;
	bool initialized;
	bool departing;
	int age;
}

class AW_AirEvents
{
	static ref AW_AirEvents s_Instance;
	static const ResourceName US_HELI = "{21E9A875C0A3C409}Prefabs/Vehicles/Helicopters/UH1H/UH1H_armed_gunship_HE.et";
	static const ResourceName EAST_HELI = "{3C6B3ED0C3AC30D5}Prefabs/Vehicles/Helicopters/Mi8MT/Mi8MT_armed_gunship_HE.et";
	static const ResourceName US_CREW = "{1F06EFF03F88E82D}Prefabs/Groups/BLUFOR/REAPER_US_Pilots.et";
	static const ResourceName EAST_CREW = "{A51DA72505E5860B}Prefabs/Groups/OPFOR/REAPER_USSR_Pilots.et";
	static const ResourceName MOVE = "{F6FB686B76E77E7D}Prefabs/AI/Waypoints/REAPER_AiHelicopterMoveWaypoint.et";
	protected ref array<ref AW_AirFlight> m_Flights = {};
	protected bool m_Disposed;
	protected string m_Map;
	protected int m_NextSeconds;
	protected int m_Awareness;
	protected int m_ReportSeconds;
	protected vector m_ReportedPosition;
	protected string m_Status = "Воздушные патрули: ожидание";

	static AW_AirEvents Start(string mapId)
	{
		if (s_Instance) return s_Instance;
		s_Instance = new AW_AirEvents(); s_Instance.m_Map = mapId;
		s_Instance.m_NextSeconds = Math.RandomInt(60, 120);
		if (AW_WorldStore.s_Instance && AW_WorldStore.s_Instance.initial && AW_WorldStore.s_Instance.worldExists)
			s_Instance.SetNextSeconds(AW_WorldStore.s_Instance.initial.airNextSeconds);
		GetGame().GetCallqueue().CallLater(s_Instance.Tick, 2000, true);
		Print("[AW2038_AIR] Real REAPER helicopter events scheduled for " + mapId);
		return s_Instance;
	}

	void SetAwareness(int awareness) { m_Awareness = Math.Clamp(awareness, 0, 100); }
	int GetNextSeconds() { return m_NextSeconds; }
	void SetNextSeconds(int seconds) { m_NextSeconds = Math.Clamp(seconds, 30, 900); }
	string GetStatus() { return m_Status; }
	int GetActiveFlightCount() { return m_Flights.Count(); }

	// This records an approximate sighting once. It does not track a moving player.
	void ReportSighting(vector observedPosition)
	{
		if (!AW_LivingWorld.HasAuthority()) return;
		float uncertainty = 450 - m_Awareness * 3;
		m_ReportedPosition = observedPosition + Vector(Math.RandomFloat(-uncertainty, uncertainty), 0, Math.RandomFloat(-uncertainty, uncertainty));
		m_ReportSeconds = 180; m_NextSeconds = Math.Min(m_NextSeconds, Math.RandomInt(30, 65));
		m_Status = "Противнику могли передать примерный район патруля";
		if (AW_CampaignSession.s_Instance) AW_CampaignSession.s_Instance.Say("В эфире обсуждают замеченный патруль. Смените позицию: противник пока знает только примерный район.");
	}

	protected void Tick()
	{
		if (m_Disposed || !AW_LivingWorld.HasAuthority() || !AW_OperationRuntime.s_Instance) return;
		IEntity player = AW_OperationRuntime.s_Instance.GetPlayer(); if (!player) return;
		m_ReportSeconds = Math.Max(0, m_ReportSeconds - 2);
		for (int i = m_Flights.Count() - 1; i >= 0; i--)
		{
			AW_AirFlight flight = m_Flights[i]; flight.age += 2;
			if (!flight.aircraft) { Cleanup(flight); m_Flights.Remove(i); continue; }
			if (!flight.initialized)
			{
				if (!InitializeFlight(flight) && flight.age >= 30)
				{
					m_Status = "Экипаж не смог занять вертолёт; вылет отменён";
					Print("[AW2038_AIR] Pilot initialization timed out", LogLevel.WARNING);
					Cleanup(flight); m_Flights.Remove(i); continue;
				}
			}
			DamageManagerComponent damage = DamageManagerComponent.Cast(flight.aircraft.FindComponent(DamageManagerComponent));
			bool destroyed = damage && damage.IsDestroyed();
			if (!destroyed && !flight.departing && flight.age > 240) Depart(flight);
			float distance = vector.Distance(player.GetOrigin(), flight.aircraft.GetOrigin());
			// A nearby wreck remains physical. A stuck nearby flight blocks new
			// events instead of being deleted in view or accumulating more AI.
			if ((destroyed && distance > 1400) || (flight.departing && flight.age > 260 && distance > 2000))
			{
				Cleanup(flight); m_Flights.Remove(i);
			}
		}
		if (m_Flights.Count() > 0) return;
		m_NextSeconds = Math.Max(0, m_NextSeconds - 2);
		if (m_NextSeconds > 0) return;
		BeginEvent(player);
		m_NextSeconds = Math.RandomInt(240, 480);
	}

	protected void BeginEvent(IEntity player)
	{
		bool reported = m_ReportSeconds > 0;
		bool hostile = reported || Math.RandomFloat01() < 0.15 + m_Awareness * 0.006;
		vector area = player.GetOrigin();
		if (reported) area = m_ReportedPosition;
		else
		{
			float errorRadius = 950 - m_Awareness * 7;
			area = area + Vector(Math.RandomFloat(-errorRadius, errorRadius), 0, Math.RandomFloat(-errorRadius, errorRadius));
		}
		array<vector> directions = {"1 0 0", "-1 0 0", "0 0 1", "0 0 -1"};
		vector direction = directions[Math.RandomInt(0, directions.Count())];
		if (!CreateFlight(area, direction, hostile))
		{
			m_Status = "Вылет отложен: ресурс вертолёта или экипажа недоступен"; return;
		}
		// At most two helicopters/four crew. The opposing aircraft uses ordinary
		// AI perception and its real armament; no scripted damage is applied.
		if (hostile && m_Awareness >= 50 && Math.RandomFloat01() < 0.35)
			CreateFlight(area + Vector(0, 0, 350), direction * -1, false);
		m_ReportSeconds = 0;
		if (hostile) m_Status = "В районе замечен вооружённый вертолёт восточного блока";
		else m_Status = "Над районом проходит патруль коалиции";
		if (AW_CampaignSession.s_Instance) AW_CampaignSession.s_Instance.Say(m_Status);
	}

	protected bool CreateFlight(vector area, vector direction, bool hostile)
	{
		if (m_Flights.Count() >= 2) return false;
		AW_AirFlight flight = new AW_AirFlight(); flight.hostile = hostile;
		vector entry = area - direction * 1500;
		entry[1] = SurfaceHeight(entry) + 180;
		ResourceName helicopter = US_HELI; ResourceName crew = US_CREW;
		if (hostile) { helicopter = EAST_HELI; crew = EAST_CREW; }
		flight.aircraft = AW_LivingWorld.Spawn(helicopter, entry);
		if (!flight.aircraft) return false;
		flight.aircraft.SetAngles(direction.VectorToAngles());
		// Pilots are created in the same airborne location and seated by the
		// mod's delayed-spawn-aware helper. REAPER stabilizes airborne spawns.
		flight.crew = SCR_AIGroup.Cast(AW_LivingWorld.Spawn(crew, entry));
		if (!flight.crew) { Cleanup(flight); return false; }
		flight.exitPosition = area + direction * 3000;
		if (!AddWaypoint(flight, area - direction * 400) || !AddWaypoint(flight, area + direction * 800) || !AddWaypoint(flight, flight.exitPosition))
		{
			Cleanup(flight); return false;
		}
		m_Flights.Insert(flight);
		Print("[AW2038_AIR] Spawned physical helicopter hostile=" + hostile.ToString());
		return true;
	}

	protected bool InitializeFlight(AW_AirFlight flight)
	{
		SCR_HelicopterControllerComponent helicopter = SCR_HelicopterControllerComponent.Cast(flight.aircraft.FindComponent(SCR_HelicopterControllerComponent));
		if (!helicopter) return false;
		flight.controller = helicopter.REAPER_GetAiControllerComponent(); if (!flight.controller) return false;
		flight.controller.REAPER_SetEnableFreeWorldRoaming(false);
		flight.controller.REAPER_SetHelicopterAndCrewDamageReduction(0);
		flight.controller.REAPER_SetWeaponAutoReloadMachineguns(false);
		flight.controller.REAPER_SetWeaponProperties(true, false, false, 35, false, 120);
		flight.controller.REAPER_SetEnableMainWeapons(true);
		flight.controller.REAPER_SetGameMasterDisabled(false);
		flight.controller.REAPER_SetAllowLightsControll(true);
		flight.controller.REAPER_SetOnlyAttackCloseToWaypoint(true, 700);
		flight.crew.REAPER_TeleportGroupInHelicopter(flight.aircraft, true);
		Vehicle vehicle = Vehicle.Cast(flight.aircraft);
		flight.initialized = vehicle && vehicle.GetPilot() && flight.crew.REAPER_IsGroupInHelicopterVehicle();
		if (flight.initialized) Print("[AW2038_AIR] REAPER crew seated; native flight and weapons active");
		return flight.initialized;
	}

	protected bool AddWaypoint(AW_AirFlight flight, vector position)
	{
		position[1] = SurfaceHeight(position);
		REAPER_AiHelicopterMoveWaypoint waypoint = REAPER_AiHelicopterMoveWaypoint.Cast(AW_LivingWorld.Spawn(MOVE, position));
		if (!waypoint) return false;
		waypoint.REAPER_SetMaxSpeed(120);
		waypoint.REAPER_SetHeightAboveTerrain(160);
		waypoint.REAPER_SetDeleteHelicopterAndCrew(false);
		flight.crew.AddWaypoint(waypoint); flight.waypoints.Insert(waypoint);
		return true;
	}

	protected void Depart(AW_AirFlight flight)
	{
		flight.departing = true;
		if (!flight.crew) return;
		foreach (IEntity oldEntity : flight.waypoints)
		{
			AIWaypoint old = AIWaypoint.Cast(oldEntity);
			if (old) { flight.crew.RemoveWaypoint(old); SCR_EntityHelper.DeleteEntityAndChildren(old); }
		}
		flight.waypoints.Clear();
		if (flight.controller) flight.controller.REAPER_SetEnableMainWeapons(false);
		AddWaypoint(flight, flight.exitPosition);
	}

	protected static float SurfaceHeight(vector point)
	{
		float height = GetGame().GetWorld().GetSurfaceY(point[0], point[2]);
		EWaterSurfaceType waterType; float area;
		float waterY = SCR_WorldTools.GetWaterSurfaceY(GetGame().GetWorld(), point, waterType, area);
		if (waterType != EWaterSurfaceType.WST_NONE) height = Math.Max(height, waterY);
		return height;
	}

	protected void Cleanup(AW_AirFlight flight)
	{
		if (flight.crew)
		{
			array<AIAgent> agents = {}; flight.crew.GetAgents(agents);
			foreach (AIAgent agent : agents)
			{
				IEntity member = agent.GetControlledEntity();
				if (member) SCR_EntityHelper.DeleteEntityAndChildren(member);
			}
		}
		foreach (IEntity waypoint : flight.waypoints) if (waypoint) SCR_EntityHelper.DeleteEntityAndChildren(waypoint);
		if (flight.crew) SCR_EntityHelper.DeleteEntityAndChildren(flight.crew);
		if (flight.aircraft) SCR_EntityHelper.DeleteEntityAndChildren(flight.aircraft);
	}

	void GetOwnedEntities(out array<IEntity> entities)
	{
		entities = {};
		foreach (AW_AirFlight flight : m_Flights)
		{
			if (flight.aircraft) entities.Insert(flight.aircraft);
			if (flight.crew)
			{
				entities.Insert(flight.crew);
				array<AIAgent> agents = {}; flight.crew.GetAgents(agents);
				foreach (AIAgent agent : agents) if (agent.GetControlledEntity()) entities.Insert(agent.GetControlledEntity());
			}
			foreach (IEntity waypoint : flight.waypoints) if (waypoint) entities.Insert(waypoint);
		}
	}
	static void Stop()
	{
		if (!s_Instance) return;
		s_Instance.m_Disposed = true;
		GetGame().GetCallqueue().Remove(s_Instance.Tick);
		foreach (AW_AirFlight flight : s_Instance.m_Flights) s_Instance.Cleanup(flight);
		s_Instance = null;
	}
}
