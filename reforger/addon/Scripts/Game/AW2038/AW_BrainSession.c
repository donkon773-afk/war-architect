// All world mutations happen on an authoritative local host. Remote multiplayer
// requests need a separately authenticated player RPC and are deliberately refused.
class AW_BrainCallback : RestCallback
{
	AW_BrainSession m_Owner;
	int m_iSerial;
	bool m_bFinished;
	void AW_BrainCallback() { SetOnSuccess(Succeeded); SetOnError(Failed); }
	void Succeeded(RestCallback callback)
	{
		m_bFinished = true;
		string data = callback.GetData();
		if (m_Owner) m_Owner.Receive(m_iSerial, data, data.Length());
	}
	void Failed(RestCallback callback)
	{
		m_bFinished = true;
		if (!m_Owner) return;
		string reason = "Мост ИИ недоступен. Приказ не выполнен.";
		int code = callback.GetHttpCode();
		if (code == 504) reason = "Выбранная модель не успела ответить. Приказ не выполнен; можно повторить сообщение.";
		else if (code == 502) reason = "Мост работает, но ответ выбранной модели не получен или не прошёл проверку. Приказ не выполнен.";
		else if (code == 429) reason = "ИИ ещё обрабатывает предыдущие сообщения. Подождите и повторите приказ.";
		m_Owner.Fail(m_iSerial, reason);
	}
}

class AW_KnownTarget
{
	string m_sId;
	string m_sLabel;
	IEntity m_Entity;
}

class AW_BrainSession
{
	static ref AW_BrainSession s_Instance;
	// A REST callback must outlive its request, including during a world change.
	static ref array<ref AW_BrainCallback> s_RetiredCallbacks = {};
	protected ref AW_BootOptions m_Options;
	protected RestContext m_Context;
	protected ref array<ref AW_BrainCallback> m_Callbacks = {};
	protected ref array<ref AW_KnownTarget> m_Targets = {};
	protected ref array<ref AW_KnownTarget> m_Speakers = {};
	protected ref array<IEntity> m_SnapshotMembers = {};
	protected ref array<IEntity> m_SnapshotTargetEntities = {};
	protected ref array<vector> m_SnapshotPositions = {};
	protected ref array<ref AW_HistoryEntry> m_SquadHistory = {};
	protected ref array<ref AW_HistoryEntry> m_NpcHistory = {};
	protected ref AW_InterpretRequest m_Request;
	protected ref AW_SquadCommandManager m_Commands;
	protected SCR_AIGroup m_Group;
	protected IEntity m_Player;
	protected IEntity m_Npc;
	protected int m_iSerial;
	protected int m_iNextSpeaker;
	protected bool m_bPending;
	protected bool m_bDisposed;
	protected string m_sSessionId;
	protected ref AW_InterpretResponse m_LastReply;
	protected string m_LastError;
	bool IsPending() { return m_bPending; }
	AW_InterpretResponse GetLastReply() { return m_LastReply; }
	string GetLastError() { return m_LastError; }
	void SetCampaignPhase(string phase)
	{
		if (m_Options && !phase.IsEmpty()) m_Options.phase = phase;
	}

	static void Start(AW_BootOptions options)
	{
		if (!options || !options.enabled) return;
		if (s_Instance) s_Instance.Dispose();
		for (int retired = s_RetiredCallbacks.Count() - 1; retired >= 0; retired--)
			if (s_RetiredCallbacks[retired].m_bFinished) s_RetiredCallbacks.Remove(retired);
		s_Instance = new AW_BrainSession();
		s_Instance.Configure(options);
	}

	static void Stop()
	{
		if (s_Instance) s_Instance.Dispose();
		s_Instance = null;
	}

	void Configure(AW_BootOptions options)
	{
		m_Options = options;
		m_sSessionId = "AW-" + Math.RandomInt(100000, 999999).ToString();
		// No unrestricted remote endpoints or secrets in scenario assets.
		if (options.apiUrl != "http://127.0.0.1:8098/")
		{
			Print("[AW2038] Unsupported bridge endpoint: use http://127.0.0.1:8098/", LogLevel.ERROR);
			m_bDisposed = true;
			return;
		}
		m_Context = GetGame().GetRestApi().GetContext(options.apiUrl);
		if (m_Context)
		{
			m_Context.SetHeaders("Content-Type,application/json");
			m_Context.SetTimeout(40);
		}
		Print("[AW2038] Local prototype enabled. Natural text uses squad channel; /npc routes conversation.");
	}

	bool CanCaptureChat()
	{
		return !m_bDisposed && m_Options && m_Options.captureChat && IsLocalAuthority();
	}

	protected bool IsLocalAuthority()
	{
		if (!GetGame() || !GetGame().InPlayMode()) return false;
		SCR_BaseGameMode mode = SCR_BaseGameMode.Cast(GetGame().GetGameMode());
		if (!mode || !mode.IsMaster()) return false;
		if (RplSession.Mode() == RplMode.Client) return false;
		PlayerController pc = GetGame().GetPlayerController();
		if (!pc || !pc.GetControlledEntity()) return false;
		array<int> players = {};
		GetGame().GetPlayerManager().GetPlayers(players);
		return players.Count() == 1;
	}

	protected bool IsLiving(IEntity entity)
	{
		if (!entity) return false;
		CharacterControllerComponent controller = CharacterControllerComponent.Cast(entity.FindComponent(CharacterControllerComponent));
		return controller && !controller.IsDead();
	}

	// Bind a designer-authored group, never an arbitrary nearby group.
	bool BindGroup(SCR_AIGroup group)
	{
		if (!group || !IsLocalAuthority()) return false;
		RplComponent replication = RplComponent.Cast(group.FindComponent(RplComponent));
		if (replication && replication.Role() != RplRole.Authority) return false;
		if (m_Group == group && m_Commands) { m_Commands.AdoptHomeMembers(); return true; }
		if (m_bPending) Fail(m_iSerial, "Состав отряда изменился. Повторите приказ.");
		if (m_Commands) m_Commands.Dispose();
		m_Commands = new AW_SquadCommandManager();
		if (!m_Commands.Bind(group)) { m_Commands = null; return false; }
		m_Group = group;
		return true;
	}

	int GetAssignedMembers(out array<IEntity> members)
	{
		if (!members) members = {};
		else members.Clear();
		if (!m_Commands || m_bDisposed) return 0;
		return m_Commands.GetAssignedMembers(members);
	}

	bool RegisterMember(IEntity entity)
	{
		return !m_bDisposed && IsLocalAuthority() && m_Commands && m_Commands.RegisterMember(entity);
	}

	bool GetMemberOrder(IEntity entity, out int teamId, out string action, out vector position)
	{
		if (!m_Commands || m_bDisposed) return false;
		return m_Commands.GetMemberOrder(entity, teamId, action, position);
	}

	bool RestoreMemberOrder(IEntity entity, int teamId, string action, vector position)
	{
		if (!m_Commands || m_bDisposed || !IsLocalAuthority()) return false;
		return m_Commands.RestoreMemberOrder(entity, teamId, action, position, GetGame().GetPlayerController().GetControlledEntity());
	}

	// Used only by the explicitly enabled isolated-profile integration test.
	// It exercises the same typed executor without manufacturing a model reply.
	bool RunSelectionSmoke(out string failure)
	{
		failure = "";
		if (!AW_FeatureSmoke.s_Instance || !m_Commands || !IsLocalAuthority()) { failure = "selection test has no local authority"; return false; }
		array<IEntity> members = {};
		GetAssignedMembers(members);
		if (members.Count() != 9) { failure = "selection test requires nine original members"; return false; }
		IEntity medic = members[1];
		array<AIGroup> initialGroups = {};
		array<string> ids = {};
		foreach (IEntity member : members)
		{
			AIControlComponent control = AIControlComponent.Cast(member.FindComponent(AIControlComponent));
			if (!control || !control.GetControlAIAgent()) { failure = "missing AI agent"; return false; }
			initialGroups.Insert(control.GetControlAIAgent().GetParentGroup());
			ids.Insert(m_Commands.GetMemberId(member));
		}
		IEntity player = GetGame().GetPlayerController().GetControlledEntity();
		array<IEntity> selected = {medic};
		if (!m_Commands.Execute(selected, "HOLD", medic.GetOrigin(), player)) { failure = "individual HOLD rejected"; return false; }
		for (int i = 0; i < members.Count(); i++)
		{
			AIControlComponent memberControl = AIControlComponent.Cast(members[i].FindComponent(AIControlComponent));
			AIGroup current = memberControl.GetControlAIAgent().GetParentGroup();
			if (members[i] == medic && current == initialGroups[i]) { failure = "selected soldier was not detached"; return false; }
			if (members[i] != medic && current != initialGroups[i]) { failure = "non-recipient group changed"; return false; }
			if (m_Commands.GetMemberId(members[i]) != ids[i]) { failure = "roster ID changed during split"; return false; }
		}
		array<IEntity> afterSplit = {};
		if (GetAssignedMembers(afterSplit) != 9) { failure = "detached member disappeared from roster"; return false; }
		if (!m_Commands.Execute(members, "FOLLOW", player.GetOrigin(), player)) { failure = "full FOLLOW rejected"; return false; }
		foreach (IEntity merged : members)
		{
			AIControlComponent mergedControl = AIControlComponent.Cast(merged.FindComponent(AIControlComponent));
			if (mergedControl.GetControlAIAgent().GetParentGroup() != m_Group) { failure = "full order did not reunite squad"; return false; }
		}
		if (!m_Commands.Execute(selected, "HOLD", medic.GetOrigin(), player)) { failure = "second split rejected"; return false; }
		Print("[AW2038_FEATURE] selection PASS: one recipient split, eight groups unchanged, stable roster, full merge, split restored");
		return true;
	}

	// Called by map adapter / mission controller on the authority. Position and
	// entity stay in the engine; the model receives only this short opaque ID.
	bool RegisterTarget(string id, string label, IEntity entity)
	{
		if (!entity || id.IsEmpty() || id == "PLAYER" || m_Targets.Count() >= 31) return false;
		foreach (AW_KnownTarget known : m_Targets)
			if (known.m_sId == id) { known.m_sLabel = label; known.m_Entity = entity; return true; }
		AW_KnownTarget target = new AW_KnownTarget();
		target.m_sId = id;
		target.m_sLabel = label;
		target.m_Entity = entity;
		m_Targets.Insert(target);
		return true;
	}

	void Say(string text)
	{
		Print("[AW2038] " + text);
		SCR_ChatPanelManager chat = SCR_ChatPanelManager.GetInstance();
		if (chat) chat.OnNewMessage("[AW2038] " + text);
	}

	protected IEntity FindConversationPartner()
	{
		IEntity authored = GetGame().GetWorld().FindEntityByName(m_Options.npcEntity);
		array<IEntity> members = {};
		GetAssignedMembers(members);
		IEntity nearest;
		float distance = 7;
		if (IsLiving(authored))
		{
			float authoredDistance = vector.Distance(m_Player.GetOrigin(), authored.GetOrigin());
			if (authoredDistance <= distance) { nearest = authored; distance = authoredDistance; }
		}
		foreach (IEntity person : members)
		{
			if (person == m_Player || !IsLiving(person)) continue;
			float candidate = vector.Distance(m_Player.GetOrigin(), person.GetOrigin());
			if (candidate <= distance) { nearest = person; distance = candidate; }
		}
		if (AW_LivingWorld.s_Instance)
		{
			IEntity civilian = AW_LivingWorld.s_Instance.FindNearbyCivilian(m_Player, distance);
			if (IsLiving(civilian)) nearest = civilian;
		}
		return nearest;
	}

	IEntity GetNearbyConversationPartner()
	{
		if (m_bDisposed || !IsLocalAuthority()) return null;
		m_Player = GetGame().GetPlayerController().GetControlledEntity();
		if (!IsLiving(m_Player)) return null;
		return FindConversationPartner();
	}

	protected string SpeakerId(IEntity person)
	{
		for (int i = m_Speakers.Count() - 1; i >= 0; i--)
		{
			AW_KnownTarget known = m_Speakers[i];
			if (known.m_Entity == person) return known.m_sId;
			if (!IsLiving(known.m_Entity)) m_Speakers.Remove(i);
		}
		AW_KnownTarget speaker = new AW_KnownTarget();
		speaker.m_Entity = person;
		speaker.m_sId = "N" + m_iNextSpeaker.ToString();
		m_iNextSpeaker++;
		m_Speakers.Insert(speaker);
		return speaker.m_sId;
	}

	protected string DescribeRole(IEntity member)
	{
		string descriptor = member.GetName();
		// Purchased characters keep their actual prefab identity in the world
		// registry. This supplies role context, never a text-command parser.
		if (AW_WorldStore.s_Instance)
			foreach (AW_WorldTracked tracked : AW_WorldStore.s_Instance.objects)
				if (tracked.entity == member && tracked.data) descriptor = descriptor + " " + tracked.data.prefab;
		descriptor.ToLower();
		if (descriptor.Contains("medic") || descriptor.Contains("медик")) return "Боевой медик отделения";
		if (descriptor.Contains("machinegunner") || descriptor.Contains("пулем")) return "Пулемётчик отделения";
		if (descriptor.Contains("antitank") || descriptor.Contains("rifleman_at") || descriptor.Contains("противотанк")) return "Противотанковый стрелок";
		if (descriptor.Contains("grenadier") || descriptor.Contains("гранатом")) return "Гранатомётчик отделения";
		if (descriptor.Contains("engineer") || descriptor.Contains("sapper") || descriptor.Contains("сапёр") || descriptor.Contains("сапер")) return "Сапёр отделения";
		if (descriptor.Contains("radio") || descriptor.Contains("_rto.") || descriptor.Contains("радист") || descriptor.Contains("связист")) return "Связист отделения";
		if (descriptor.Contains("sniper") || descriptor.Contains("marksman") || descriptor.Contains("sharpshooter") || descriptor.Contains("наблюдатель") || descriptor.Contains("снайпер")) return "Снайпер отделения";
		if (descriptor.Contains("scout") || descriptor.Contains("развед")) return "Разведчик отделения";
		if (descriptor.Contains("leader") || descriptor.Contains("заместитель")) return "Заместитель командира отделения";
		return "Стрелок отделения";
	}

	bool SubmitText(string text, string channel = "SQUAD")
	{
		if (m_bDisposed || !IsLocalAuthority() || !m_Context) return false;
		text.TrimInPlace();
		if (text.IsEmpty() || text.Length() > 1200) return false;
		if (channel != "SQUAD" && channel != "NPC") return false;
		if (m_bPending)
		{
			Say("Ожидаю ответ на предыдущее сообщение.");
			return true;
		}
		for (int old = m_Callbacks.Count() - 1; old >= 0; old--)
			if (m_Callbacks[old].m_bFinished) m_Callbacks.Remove(old);
		if (m_Callbacks.Count() >= 4)
		{
			Say("Мост ещё завершает предыдущие запросы. Подождите восстановления связи.");
			return true;
		}
		m_Player = GetGame().GetPlayerController().GetControlledEntity();
		if (!IsLiving(m_Player)) return false;
		if (!m_Group)
			BindGroup(SCR_AIGroup.Cast(GetGame().GetWorld().FindEntityByName(m_Options.groupEntity)));
		if (channel == "SQUAD" && !m_Group)
		{
			Say("Отряд не назначен: в сценарии нужна группа " + m_Options.groupEntity + ".");
			return true;
		}
		if (channel == "NPC")
		{
			IEntity npc = FindConversationPartner();
			if (!IsLiving(npc) || vector.Distance(m_Player.GetOrigin(), npc.GetOrigin()) > 7)
			{
				Say("Подойдите к живому бойцу своего отряда или назначенному собеседнику ближе семи метров.");
				return true;
			}
			if (npc != m_Npc) m_NpcHistory.Clear();
			m_Npc = npc;
			if (AW_LivingWorld.s_Instance) AW_LivingWorld.s_Instance.HoldForConversation(npc, 30);
		}
		m_iSerial++;
		m_LastReply = null; m_LastError = "";
		m_Request = new AW_InterpretRequest();
		m_Request.sessionId = m_sSessionId;
		m_Request.requestId = m_sSessionId + "-" + m_iSerial.ToString();
		m_Request.text = text;
		m_Request.channel = channel;
		m_Request.context.mapId = m_Options.mapId;
		if (m_Request.context.mapId.IsEmpty()) m_Request.context.mapId = DetectMap();
		m_Request.context.phase = m_Options.phase;
		m_Request.context.location = "Полевая позиция";
		m_Request.context.speaker = "Командир отделения";
		m_Request.context.history = m_SquadHistory;
		if (channel == "NPC")
		{
			m_Request.context.speaker = m_Npc.GetName();
			if (m_Request.context.speaker.IsEmpty()) m_Request.context.speaker = "Собеседник рядом";
			if (AW_LivingWorld.s_Instance)
			{
				string townId = AW_LivingWorld.s_Instance.GetCivilianTownId(m_Npc);
				if (!townId.IsEmpty())
				{
					m_Request.context.speaker = "Местный житель";
					m_Request.context.location = "Населённый пункт " + townId + "; отношение к коалиции: " + AW_LivingWorld.s_Instance.GetTownReputation(townId).ToString();
				}
			}
			// The bridge keys history by session/channel/speaker. Keep distinct
			// residents (or recruits with the same display name) in separate threads.
			m_Request.context.speaker = m_Request.context.speaker + " [" + SpeakerId(m_Npc) + "]";
			m_Request.context.history = m_NpcHistory;
		}
		m_SnapshotMembers.Clear();
		if (channel == "SQUAD")
		{
			array<IEntity> assigned = {};
			GetAssignedMembers(assigned);
			foreach (IEntity member : assigned)
			{
				if (!IsLiving(member) || member == m_Player) continue;
				if (m_SnapshotMembers.Count() >= 32) break;
				AW_RosterEntry entry = new AW_RosterEntry();
				int memberIndex = m_SnapshotMembers.Count();
				entry.id = m_Commands.GetMemberId(member);
				entry.name = member.GetName();
				memberIndex++;
				if (entry.name.IsEmpty()) entry.name = "Боец " + memberIndex.ToString();
				entry.role = DescribeRole(member);
				m_Request.roster.Insert(entry);
				m_SnapshotMembers.Insert(member);
			}
		}
		m_SnapshotPositions.Clear();
		m_SnapshotTargetEntities.Clear();
		AddSnapshotTarget("PLAYER", "Позиция командира в момент приказа", m_Player);
		foreach (AW_KnownTarget target : m_Targets)
			if (target.m_Entity) AddSnapshotTarget(target.m_sId, target.m_sLabel, target.m_Entity);
		m_Request.Pack();
		AW_BrainCallback callback = new AW_BrainCallback();
		callback.m_Owner = this;
		callback.m_iSerial = m_iSerial;
		m_Callbacks.Insert(callback);
		m_bPending = true;
		Say("Вы: " + text);
		GetGame().GetCallqueue().CallLater(Expire, 45000, false, m_iSerial);
		m_Context.POST(callback, "v1/interpret", m_Request.AsString());
		return true;
	}

	protected void AddSnapshotTarget(string id, string label, IEntity entity)
	{
		AW_TargetEntry target = new AW_TargetEntry();
		target.id = id;
		target.label = label;
		m_Request.targets.Insert(target);
		m_SnapshotTargetEntities.Insert(entity);
		m_SnapshotPositions.Insert(entity.GetOrigin());
	}

	string DetectMap()
	{
		string world = GetGame().GetWorldFile();
		world.ToLower();
		if (world.Contains("takistan")) return "takistan";
		if (world.Contains("arland")) return "arland";
		if (world.Contains("cain") || world.Contains("kolgujev") || world.Contains("kolguyev")) return "kolguyev";
		if (world.Contains("eden") || world.Contains("everon")) return "everon";
		return "custom";
	}

	void Expire(int serial)
	{
		Fail(serial, "Ответ ИИ устарел. Приказ не выполнен; можно повторить сообщение.");
	}

	void Fail(int serial, string reason)
	{
		if (m_bDisposed || serial != m_iSerial || !m_bPending) return;
		m_bPending = false;
		m_LastError = reason;
		Say(reason);
	}

	void Receive(int serial, string data, int dataSize)
	{
		if (m_bDisposed || !m_bPending || serial != m_iSerial) return;
		if (!IsLocalAuthority() || !IsLiving(m_Player) || GetGame().GetPlayerController().GetControlledEntity() != m_Player)
		{
			Fail(serial, "Игрок или режим сессии изменился. Приказ отменён.");
			return;
		}
		if (dataSize <= 0 || dataSize > 16384)
		{
			Fail(serial, "Некорректный ответ моста. Приказ не выполнен.");
			return;
		}
		AW_InterpretResponse response = new AW_InterpretResponse();
		response.ExpandFromRAW(data);
		if (!response.m_bParsed || response.requestId != m_Request.requestId || response.say.IsEmpty() || response.say.Length() > 2000)
		{
			Fail(serial, "Ответ ИИ не прошёл проверку запроса.");
			return;
		}
		if (response.intent != "order" && response.intent != "conversation" && response.intent != "report" && response.intent != "conditional" && response.intent != "unclear")
		{
			Fail(serial, "ИИ вернул неизвестное намерение.");
			return;
		}
		if (response.action != "NONE" && response.action != "MOVE" && response.action != "FOLLOW" && response.action != "HOLD")
		{
			Fail(serial, "ИИ вернул неподдерживаемый приказ.");
			return;
		}
		if (response.action != "NONE" && (response.intent != "order" || m_Request.channel != "SQUAD"))
		{
			Fail(serial, "Обычный разговор не может менять приказы отряда.");
			return;
		}
		if (m_Request.channel == "NPC" && (!IsLiving(m_Npc) || vector.Distance(m_Player.GetOrigin(), m_Npc.GetOrigin()) > 7))
		{
			Fail(serial, "Разговор завершён: собеседник больше не рядом.");
			return;
		}
		if (response.action != "NONE" && !Execute(response))
		{
			Fail(serial, "Приказ не выполнен: выбранный боец или цель больше недоступны либо перегруппирование не удалось. Повторите приказ.");
			return;
		}
		m_bPending = false;
		m_LastReply = response;
		Say(response.say);
		AW_HistoryEntry history = new AW_HistoryEntry();
		history.player = m_Request.text;
		history.npc = response.say;
		m_Request.context.history.Insert(history);
		while (m_Request.context.history.Count() > 6) m_Request.context.history.Remove(0);
	}

	protected bool Execute(AW_InterpretResponse response)
	{
		if (!m_Commands || !IsLocalAuthority() || m_SnapshotMembers.IsEmpty()) return false;
		if (!response.recipients || response.recipients.IsEmpty() || response.recipients.Count() > 32) return false;
		array<IEntity> selected = {};
		vector position = vector.Zero;
		// Resolve only IDs from this exact request. Names and wording are interpreted
		// by the model, while execution remains bound to immutable entity snapshots.
		foreach (string recipient : response.recipients)
		{
			int memberIndex = -1;
			for (int i = 0; i < m_Request.roster.Count(); i++)
				if (m_Request.roster[i].id == recipient) memberIndex = i;
			if (memberIndex < 0 || memberIndex >= m_SnapshotMembers.Count()) return false;
			IEntity member = m_SnapshotMembers[memberIndex];
			if (!IsLiving(member) || selected.Contains(member)) return false;
			selected.Insert(member);
			position = position + member.GetOrigin();
		}
		position = position / selected.Count();
		if (response.action == "MOVE")
		{
			int targetIndex = -1;
			for (int t = 0; t < m_Request.targets.Count(); t++)
				if (m_Request.targets[t].id == response.targetId) targetIndex = t;
			if (targetIndex < 0 || !m_SnapshotTargetEntities[targetIndex]) return false;
			position = m_SnapshotPositions[targetIndex];
		}
		else if (response.action == "FOLLOW")
			position = m_Player.GetOrigin();
		else if (response.action != "HOLD") return false;
		return m_Commands.Execute(selected, response.action, position, m_Player);
	}

	void Dispose()
	{
		m_bDisposed = true;
		m_bPending = false;
		foreach (AW_BrainCallback callback : m_Callbacks)
		{
			callback.m_Owner = null;
			if (!callback.m_bFinished && !s_RetiredCallbacks.Contains(callback)) s_RetiredCallbacks.Insert(callback);
		}
		if (GetGame()) GetGame().GetCallqueue().Remove(Expire);
		if (m_Commands) m_Commands.Dispose();
		m_Commands = null;
	}
}
