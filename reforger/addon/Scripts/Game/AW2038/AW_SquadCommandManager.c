// The roster is independent of AI group membership. Splitting a fireteam must
// never make its soldiers disappear from the next natural-language request.
class AW_AssignedSoldier
{
	IEntity m_Entity;
	string m_sId;
}

class AW_CommandTeam
{
	int m_iId;
	SCR_AIGroup m_Group;
	AIWaypoint m_Waypoint;
	string m_sAction = "FOLLOW";
	vector m_vPosition;
}

class AW_SquadCommandManager
{
	protected ref array<ref AW_AssignedSoldier> m_Members = {};
	protected ref array<ref AW_CommandTeam> m_Teams = {};
	protected int m_iNextMember;
	protected int m_iNextTeam = 1;
	protected SCR_AIGroup m_Home;

	static bool Living(IEntity entity)
	{
		if (!entity) return false;
		CharacterControllerComponent controller = CharacterControllerComponent.Cast(entity.FindComponent(CharacterControllerComponent));
		return controller && !controller.IsDead();
	}

	protected bool Authoritative(SCR_AIGroup group)
	{
		if (!group || RplSession.Mode() == RplMode.Client) return false;
		RplComponent rpl = RplComponent.Cast(group.FindComponent(RplComponent));
		return !rpl || rpl.Role() == RplRole.Authority;
	}

	protected AIAgent Agent(IEntity entity)
	{
		if (!entity) return null;
		AIControlComponent control = AIControlComponent.Cast(entity.FindComponent(AIControlComponent));
		if (!control) return null;
		return control.GetControlAIAgent();
	}

	protected AW_CommandTeam FindTeam(SCR_AIGroup group)
	{
		if (!group) return null;
		foreach (AW_CommandTeam team : m_Teams)
			if (team.m_Group == group) return team;
		return null;
	}

	protected AW_CommandTeam FindTeamId(int id)
	{
		foreach (AW_CommandTeam team : m_Teams)
			if (team.m_iId == id && team.m_Group) return team;
		return null;
	}

	bool Bind(SCR_AIGroup group)
	{
		if (!Authoritative(group)) return false;
		m_Home = group;
		// OnEmpty schedules group deletion. Disable it before any RemoveAgent.
		group.SetDeleteWhenEmpty(false);
		group.SetCanDeleteIfNoPlayer(false);
		AW_CommandTeam home = new AW_CommandTeam();
		home.m_Group = group;
		m_Teams.Insert(home);
		AdoptHomeMembers();
		return true;
	}

	protected void PruneMembers()
	{
		for (int i = m_Members.Count() - 1; i >= 0; i--)
			if (!Living(m_Members[i].m_Entity)) m_Members.Remove(i);
	}

	void AdoptHomeMembers()
	{
		PruneMembers();
		if (!Authoritative(m_Home)) return;
		array<AIAgent> agents = {};
		m_Home.GetAgents(agents);
		foreach (AIAgent agent : agents)
			if (agent) RegisterMember(agent.GetControlledEntity());
	}

	bool RegisterMember(IEntity entity)
	{
		if (!Living(entity) || !Authoritative(m_Home)) return false;
		PlayerController player = GetGame().GetPlayerController();
		if (player && player.GetControlledEntity() == entity) return false;
		foreach (AW_AssignedSoldier existing : m_Members)
			if (existing.m_Entity == entity) return true;
		PruneMembers();
		if (m_Members.Count() >= 32) return false;
		AIAgent agent = Agent(entity);
		if (!agent) return false;
		SCR_AIGroup parent = SCR_AIGroup.Cast(agent.GetParentGroup());
		if (parent && !FindTeam(parent)) return false;
		if (!parent && (!m_Home.AddAIEntityToGroup(entity) || agent.GetParentGroup() != m_Home)) return false;
		AW_AssignedSoldier member = new AW_AssignedSoldier();
		member.m_Entity = entity;
		member.m_sId = "R" + m_iNextMember.ToString();
		m_iNextMember++;
		m_Members.Insert(member);
		return true;
	}

	int GetAssignedMembers(out array<IEntity> members)
	{
		if (!members) members = {};
		else members.Clear();
		AdoptHomeMembers();
		foreach (AW_AssignedSoldier soldier : m_Members)
			members.Insert(soldier.m_Entity);
		return members.Count();
	}

	string GetMemberId(IEntity entity)
	{
		foreach (AW_AssignedSoldier member : m_Members)
			if (member.m_Entity == entity) return member.m_sId;
		return string.Empty;
	}

	protected AW_CommandTeam CreateTeam(int id, vector position)
	{
		if (id < 1 || id > 65535) return null;
		Resource resource = Resource.Load("{EACD97CF4A702FAE}Prefabs/Groups/BLUFOR/Group_US_Base.et");
		if (!resource || !resource.IsValid()) return null;
		EntitySpawnParams spawn = new EntitySpawnParams();
		spawn.TransformMode = ETransformMode.WORLD;
		spawn.Transform[3] = position;
		SCR_AIGroup group = SCR_AIGroup.Cast(GetGame().SpawnEntityPrefab(resource, null, spawn));
		if (!group) return null;
		group.SetDeleteWhenEmpty(false);
		group.SetCanDeleteIfNoPlayer(false);
		group.SetMaxMembers(32);
		if (m_Home.GetFaction()) group.SetFaction(m_Home.GetFaction());
		group.SetName("AW_Fireteam_" + id.ToString());
		AW_CommandTeam team = new AW_CommandTeam();
		team.m_iId = id;
		team.m_Group = group;
		m_Teams.Insert(team);
		if (id >= m_iNextTeam) m_iNextTeam = id + 1;
		return team;
	}

	protected SCR_AIWaypoint CreateWaypoint(string action, vector position, IEntity player)
	{
		ResourceName prefab;
		if (action == "MOVE") prefab = "{750A8D1695BD6998}Prefabs/AI/Waypoints/AIWaypoint_Move.et";
		else if (action == "FOLLOW")
		{
			if (!Living(player)) return null;
			prefab = "{A0509D3C4DD4475E}Prefabs/AI/Waypoints/AIWaypoint_Follow.et";
			position = player.GetOrigin();
		}
		// Defend searches for observation/cover posts and can walk away from a
		// saved position. HOLD means remain here: use the ordinary infinite Wait.
		else if (action == "HOLD") prefab = "{531EC45063C1F57B}Prefabs/AI/Waypoints/AIWaypoint_Wait.et";
		else return null;
		Resource resource = Resource.Load(prefab);
		if (!resource || !resource.IsValid()) return null;
		EntitySpawnParams spawn = new EntitySpawnParams();
		spawn.TransformMode = ETransformMode.WORLD;
		spawn.Transform[3] = position;
		SCR_AIWaypoint waypoint = SCR_AIWaypoint.Cast(GetGame().SpawnEntityPrefabLocal(resource, null, spawn));
		if (!waypoint) return null;
		if (action == "FOLLOW")
		{
			SCR_EntityWaypoint follow = SCR_EntityWaypoint.Cast(waypoint);
			if (!follow) { delete waypoint; return null; }
			follow.SetEntity(player);
		}
		if (action == "HOLD")
		{
			SCR_TimedWaypoint hold = SCR_TimedWaypoint.Cast(waypoint);
			if (!hold) { delete waypoint; return null; }
			hold.SetHoldingTime(-1);
		}
		waypoint.SetPriorityLevel(SCR_AIActionBase.PRIORITY_LEVEL_PLAYER);
		if (action == "HOLD") waypoint.SetCompletionRadius(2);
		else waypoint.SetCompletionRadius(8);
		return waypoint;
	}

	protected bool Transfer(IEntity entity, SCR_AIGroup destination)
	{
		AIAgent agent = Agent(entity);
		if (!agent || !Authoritative(destination)) return false;
		SCR_AIGroup previous = SCR_AIGroup.Cast(agent.GetParentGroup());
		if (previous == destination) return true;
		if (previous && (!FindTeam(previous) || !Authoritative(previous))) return false;
		if (previous) previous.RemoveAgent(agent);
		// AddAIEntityToGroup deliberately does not remove a previous parent.
		if (destination.AddAIEntityToGroup(entity) && agent.GetParentGroup() == destination) return true;
		if (agent.GetParentGroup() == destination) destination.RemoveAgent(agent);
		if (previous) previous.AddAIEntityToGroup(entity);
		return false;
	}

	protected bool OnlySelected(SCR_AIGroup group, array<IEntity> selected)
	{
		array<AIAgent> agents = {};
		group.GetAgents(agents);
		foreach (AIAgent agent : agents)
			if (agent && Living(agent.GetControlledEntity()) && !selected.Contains(agent.GetControlledEntity())) return false;
		return true;
	}

	protected void ApplyWaypoint(AW_CommandTeam team, SCR_AIWaypoint waypoint, string action, vector position)
	{
		array<AIWaypoint> old = {};
		team.m_Group.GetWaypoints(old);
		foreach (AIWaypoint previous : old) team.m_Group.RemoveWaypoint(previous);
		// Authored waypoints are detached, never deleted by this controller.
		if (team.m_Waypoint) delete team.m_Waypoint;
		team.m_Waypoint = waypoint;
		team.m_sAction = action;
		team.m_vPosition = position;
		team.m_Group.AddWaypoint(waypoint);
	}

	protected void CleanupEmptyTeams()
	{
		for (int i = m_Teams.Count() - 1; i >= 0; i--)
		{
			AW_CommandTeam team = m_Teams[i];
			if (team.m_iId == 0 || (team.m_Group && team.m_Group.GetAgentsCount() > 0)) continue;
			if (team.m_Waypoint) delete team.m_Waypoint;
			if (team.m_Group) SCR_EntityHelper.DeleteEntityAndChildren(team.m_Group);
			m_Teams.Remove(i);
		}
	}

	bool Execute(array<IEntity> selected, string action, vector position, IEntity player)
	{
		if (!Authoritative(m_Home) || selected.IsEmpty() || selected.Count() > 32) return false;
		array<IEntity> all = {};
		GetAssignedMembers(all);
		array<SCR_AIGroup> previous = {};
		array<IEntity> unique = {};
		foreach (IEntity entity : selected)
		{
			if (!Living(entity) || !all.Contains(entity) || unique.Contains(entity)) return false;
			AIAgent agent = Agent(entity);
			if (!agent) return false;
			SCR_AIGroup parent = SCR_AIGroup.Cast(agent.GetParentGroup());
			if (!FindTeam(parent) || !Authoritative(parent)) return false;
			unique.Insert(entity);
			previous.Insert(parent);
		}
		SCR_AIWaypoint waypoint = CreateWaypoint(action, position, player);
		if (!waypoint) return false;
		AW_CommandTeam destination;
		// A newcomer registered while HTTP was pending must not be silently added.
		if (selected.Count() == all.Count() && OnlySelected(m_Home, selected)) destination = FindTeam(m_Home);
		else
		{
			AW_CommandTeam current = FindTeam(previous[0]);
			bool sameGroup = true;
			foreach (SCR_AIGroup oldGroup : previous)
				if (oldGroup != current.m_Group) sameGroup = false;
			if (sameGroup && OnlySelected(current.m_Group, selected)) destination = current;
		}
		if (!destination) destination = CreateTeam(m_iNextTeam, selected[0].GetOrigin());
		if (!destination) { delete waypoint; return false; }
		for (int i = 0; i < selected.Count(); i++)
		{
			if (Transfer(selected[i], destination.m_Group)) continue;
			for (int rollback = i - 1; rollback >= 0; rollback--) Transfer(selected[rollback], previous[rollback]);
			delete waypoint;
			CleanupEmptyTeams();
			return false;
		}
		ApplyWaypoint(destination, waypoint, action, position);
		CleanupEmptyTeams();
		return true;
	}

	bool GetMemberOrder(IEntity entity, out int teamId, out string action, out vector position)
	{
		if (GetMemberId(entity).IsEmpty()) return false;
		AIAgent agent = Agent(entity);
		if (!agent) return false;
		AW_CommandTeam team = FindTeam(SCR_AIGroup.Cast(agent.GetParentGroup()));
		if (!team) return false;
		teamId = team.m_iId;
		action = team.m_sAction;
		position = team.m_vPosition;
		return true;
	}

	// Restore after registering every saved soldier. Identical positive IDs share
	// a fireteam; 0 denotes the original squad. No model-generated group ID is used.
	bool RestoreMemberOrder(IEntity entity, int teamId, string action, vector position, IEntity player)
	{
		if (!Authoritative(m_Home) || teamId < 0 || teamId > 65535 || GetMemberId(entity).IsEmpty()) return false;
		if (teamId > 0 && FileIO.FileExists("$profile:AW2038-feature-smoke.json"))
			Print("[AW2038_FEATURE] restore team=" + teamId.ToString() + " action=" + action + " actual=" + entity.GetOrigin().ToString() + " target=" + position.ToString());
		SCR_AIWaypoint waypoint = CreateWaypoint(action, position, player);
		if (!waypoint) return false;
		AW_CommandTeam team = FindTeamId(teamId);
		if (!team) team = CreateTeam(teamId, entity.GetOrigin());
		if (!team || !Transfer(entity, team.m_Group))
		{
			delete waypoint;
			CleanupEmptyTeams();
			return false;
		}
		ApplyWaypoint(team, waypoint, action, position);
		return true;
	}

	void Dispose()
	{
		// A session restart returns surviving fireteams to the assigned group.
		if (Authoritative(m_Home))
			foreach (AW_AssignedSoldier member : m_Members)
				if (Living(member.m_Entity)) Transfer(member.m_Entity, m_Home);
		foreach (AW_CommandTeam team : m_Teams)
		{
			if (team.m_Waypoint)
			{
				if (team.m_Group) team.m_Group.RemoveWaypoint(team.m_Waypoint);
				delete team.m_Waypoint;
			}
			if (team.m_iId != 0 && team.m_Group && team.m_Group.GetAgentsCount() == 0)
				SCR_EntityHelper.DeleteEntityAndChildren(team.m_Group);
		}
		m_Teams.Clear();
		m_Members.Clear();
		m_Home = null;
	}
}
