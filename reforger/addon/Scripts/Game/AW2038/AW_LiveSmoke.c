// Only an explicitly enabled isolated profile can invoke this paid-model check.
// Requests use the ordinary native chat transport and actual order executor.
class AW_LiveSmokeOptions : JsonApiStruct
{
	bool enabled;
	void AW_LiveSmokeOptions() { RegV("enabled"); }
}
class AW_LiveSmoke
{
	static ref AW_LiveSmoke s_Instance;
	protected int m_Stage;
	protected int m_Ticks;
	protected bool m_Waiting;
	protected bool m_Done;
	protected ref array<IEntity> m_Members = {};
	protected ref array<int> m_Teams = {};
	protected ref array<string> m_Actions = {};
	protected IEntity m_Civilian;

	static void Start()
	{
		if (s_Instance || !FileIO.FileExists("$profile:AW2038-live-smoke.json")) return;
		AW_LiveSmokeOptions options = new AW_LiveSmokeOptions();
		if (!options.LoadFromFile("$profile:AW2038-live-smoke.json") || !options.enabled) return;
		s_Instance = new AW_LiveSmoke();
		GetGame().GetCallqueue().CallLater(s_Instance.Tick, 1000, true);
	}
	static void Stop()
	{
		if (s_Instance && GetGame()) GetGame().GetCallqueue().Remove(s_Instance.Tick);
		s_Instance = null;
	}
	protected void Fail(string reason)
	{
		m_Done = true;
		Print("[AW2038_LIVE] FAIL stage=" + m_Stage.ToString() + ": " + reason, LogLevel.ERROR);
		GetGame().GetCallqueue().Remove(Tick);
	}
	protected bool Snapshot()
	{
		m_Teams.Clear(); m_Actions.Clear();
		foreach (IEntity member : m_Members)
		{
			int team; string action; vector position;
			if (!AW_BrainSession.s_Instance.GetMemberOrder(member, team, action, position)) return false;
			m_Teams.Insert(team); m_Actions.Insert(action);
		}
		return true;
	}
	protected bool OrdersUnchanged(int exceptIndex = -1)
	{
		for (int i = 0; i < m_Members.Count(); i++)
		{
			if (i == exceptIndex) continue;
			int team; string action; vector position;
			if (!AW_BrainSession.s_Instance.GetMemberOrder(m_Members[i], team, action, position)) return false;
			if (team != m_Teams[i] || action != m_Actions[i]) return false;
		}
		return true;
	}
	protected bool CheckReply(AW_InterpretResponse reply)
	{
		if (m_Stage == 0 || m_Stage == 1)
		{
			int index = 1; string expected = "HOLD";
			if (m_Stage == 1) { index = 0; expected = "FOLLOW"; }
			if (reply.intent != "order" || reply.action != expected || reply.recipients.Count() != 1) return false;
			int team; string action; vector position;
			if (!AW_BrainSession.s_Instance.GetMemberOrder(m_Members[index], team, action, position)) return false;
			return action == expected && team != m_Teams[index] && OrdersUnchanged(index);
		}
		if (m_Stage == 4)
		{
			if (reply.intent != "order" || reply.action != "FOLLOW" || reply.recipients.Count() != 9) return false;
			foreach (IEntity member : m_Members)
			{
				int team; string action; vector position;
				if (!AW_BrainSession.s_Instance.GetMemberOrder(member, team, action, position) || team != 0 || action != "FOLLOW") return false;
			}
			return true;
		}
		if (reply.action != "NONE" || !reply.recipients.IsEmpty() || !OrdersUnchanged()) return false;
		if (m_Stage == 3) return reply.intent == "conditional";
		if (reply.intent != "conversation") return false;
		if (m_Stage == 6)
		{
			string answer = reply.say; answer.ToLower();
			return answer.Contains("пирог") || answer.Contains("яблоч");
		}
		return true;
	}
	protected bool ApproachCivilian()
	{
		if (!AW_LivingWorld.s_Instance) return false;
		array<IEntity> people = {};
		AW_LivingWorld.s_Instance.GetOwnedEntities(people);
		IEntity player = AW_OperationRuntime.s_Instance.GetPlayer();
		foreach (IEntity person : people)
		{
			if (!AW_SquadCommandManager.Living(person) || AW_LivingWorld.s_Instance.GetCivilianTownId(person).IsEmpty()) continue;
			vector place;
			if (!SCR_WorldTools.FindEmptyTerrainPosition(place, person.GetOrigin() + "1 0 1", 2, 0.7, 2)) continue;
			place[1] = place[1] + 0.1; player.SetOrigin(place);
			IEntity chosen = AW_BrainSession.s_Instance.GetNearbyConversationPartner();
			if (!chosen || AW_LivingWorld.s_Instance.GetCivilianTownId(chosen).IsEmpty()) continue;
			m_Civilian = chosen;
			AW_LivingWorld.s_Instance.HoldForConversation(chosen, 120);
			return true;
		}
		return false;
	}
	protected void Tick()
	{
		if (m_Done) return;
		if (++m_Ticks > 260) { Fail("timeout"); return; }
		AW_BrainSession brain = AW_BrainSession.s_Instance;
		AW_CampaignSession campaign = AW_CampaignSession.s_Instance;
		if (!brain || !campaign || !campaign.view || campaign.IsBusy() || campaign.view.catalog.Count() < 100) return;
		if (m_Members.IsEmpty() && brain.GetAssignedMembers(m_Members) != 9) { Fail("expected fresh nine-member squad"); return; }
		if (m_Waiting)
		{
			if (brain.IsPending()) return;
			if (!brain.GetLastError().IsEmpty()) { Fail(brain.GetLastError()); return; }
			AW_InterpretResponse reply = brain.GetLastReply();
			if (!reply) { Fail("request completed without a parsed response"); return; }
			Print("[AW2038_LIVE] reply stage=" + m_Stage.ToString() + " intent=" + reply.intent + " action=" + reply.action + " recipients=" + reply.recipients.Count().ToString() + " say=" + reply.say);
			if (!CheckReply(reply)) { Fail("reply or actual squad assignment failed acceptance"); return; }
			m_Stage++; m_Waiting = false;
			if (m_Stage == 7)
			{
				Print("[AW2038_LIVE] PASS: selected LLM native transport, individual medic/signals orders, unchanged nonrecipients, squad dialogue, conditional no-op, full merge, civilian conversation and remembered fact");
				m_Done = true; GetGame().GetCallqueue().Remove(Tick); return;
			}
		}
		if (!Snapshot()) { Fail("cannot snapshot assigned squad"); return; }
		string text; string channel = "SQUAD";
		if (m_Stage == 0) text = "Медик, останься здесь, пожалуйста. Остальным приказов не меняю.";
		else if (m_Stage == 1) text = "Радист, подойди ко мне и дальше держись за мной. Остальные продолжают свои задачи.";
		else if (m_Stage == 2) text = "Чего тебе больше всего не хватает из обычной жизни? Просто хочу поговорить.";
		else if (m_Stage == 3) text = "Если начнётся обстрел, тогда все отходите ко мне.";
		else if (m_Stage == 4) text = "Все, собираемся у меня и дальше идём за мной.";
		else
		{
			channel = "NPC";
			if (m_Stage == 5 && !ApproachCivilian()) return;
			if (brain.GetNearbyConversationPartner() != m_Civilian) { Fail("civilian interlocutor changed"); return; }
			if (m_Stage == 5) text = "Мы с братом по воскресеньям печём яблочный пирог с корицей. А у тебя есть любимая домашняя еда?";
			else text = "А ты запомнил, что мы с братом готовим с корицей?";
		}
		Print("[AW2038_LIVE] request stage=" + m_Stage.ToString() + " channel=" + channel);
		if (!brain.SubmitText(text, channel)) { Fail("native SubmitText refused the request"); return; }
		m_Waiting = true;
	}
}
