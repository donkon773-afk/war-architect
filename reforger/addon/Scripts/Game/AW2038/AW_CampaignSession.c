class AW_CampaignCallback : RestCallback
{
	AW_CampaignSession owner;
	bool finished;
	void AW_CampaignCallback() { SetOnSuccess(Succeeded); SetOnError(Failed); }
	void Succeeded(RestCallback callback)
	{
		finished = true;
		string data = callback.GetData();
		if (owner) owner.Receive(data, data.Length());
	}
	void Failed(RestCallback callback)
	{
		finished = true;
		if (!owner) return;
		string data = callback.GetData();
		int status = callback.GetHttpCode();
		if (status >= 400 && status < 500 && !data.IsEmpty()) owner.Receive(data, data.Length());
		else owner.NetworkError();
	}
}

class AW_CampaignSession
{
	static ref AW_CampaignSession s_Instance;
	static ref array<ref AW_CampaignCallback> s_Retired = {};
	ref AW_CampaignReply view;
	ref AW_CampaignPanel panel;
	protected string m_Map;
	protected string m_Run;
	protected int m_Serial;
	protected int m_CatalogOffset;
	protected int m_RetryTicks;
	protected bool m_Initialized;
	protected bool m_Bound;
	protected bool m_Disposed;
	protected bool m_Pending;
	protected bool m_RetryRequest;
	protected string m_StartedOperation;
	protected RestContext m_Context;
	protected ref AW_CampaignCallback m_Callback;
	protected ref AW_CampaignRequest m_Request;
	protected ref array<ref AW_CatalogRegistration> m_Catalog = {};
	protected ref AW_CampaignRequest m_Settlement;
	protected bool m_AwaitCheckpoint;
	protected int m_CheckpointRevision;
	protected int m_SaveTicks;

	static void Start(string mapId)
	{
		if (s_Instance) return;
		s_Instance = new AW_CampaignSession();
		s_Instance.Configure(mapId);
	}
	static void Stop()
	{
		if (s_Instance) s_Instance.Dispose();
		s_Instance = null;
	}
	protected void Configure(string mapId)
	{
		m_Map = mapId;
		m_Run = Math.RandomInt(100000, 999999).ToString();
		m_Context = GetGame().GetRestApi().GetContext("http://127.0.0.1:8098/");
		if (m_Context) { m_Context.SetHeaders("Content-Type,application/json"); m_Context.SetTimeout(10); }
		AW_BootOptions options = new AW_BootOptions();
		options.enabled = true; options.mapId = mapId;
		AW_BrainSession.Start(options);
		AW_WorldStore.Start(mapId);
		AW_OperationRuntime.Start(mapId, vector.Zero);
		panel = new AW_CampaignPanel();
		panel.owner = this;
		GetGame().GetCallqueue().CallLater(Tick, 1000, true);
		AW_RuntimeSmoke.Start();
		AW_FeatureSmoke.Start();
		AW_LiveSmoke.Start();
		AW_ModEquipmentSmoke.Start();
		Say("Сержант, штаб на связи. Панель кампании: /aw в чате. Обычный текст — приказ или разговор с отрядом.");
	}
	bool IsOffline() { return m_RetryRequest; }
	bool IsBusy() { return m_Pending || m_Settlement != null || (AW_WorldStore.s_Instance && AW_WorldStore.s_Instance.IsBusy()); }
	void SaveWorld()
	{
		if (!IsBusy() && AW_WorldStore.s_Instance.Save(true)) Say("Сохраняю состояние мира…");
	}
	void Travel(string id)
	{
		if (IsBusy()) return;
		if (!AW_BaseBuilding.Travel(id)) Say("Перемещение доступно из базы или лагеря, когда рядом нет противника.");
	}
	void Say(string text)
	{
		text = AW_RussianText.Display(text);
		if (AW_BrainSession.s_Instance) AW_BrainSession.s_Instance.Say(text);
		else Print("[AW2038] " + text);
	}
	void TogglePanel() { if (panel) panel.Toggle(); }
	protected AW_CampaignRequest Request(string action)
	{
		AW_CampaignRequest request = new AW_CampaignRequest();
		m_Serial++;
		request.requestId = "AW-" + m_Run + "-" + m_Serial.ToString();
		request.sessionId = "AW2038-" + m_Map;
		request.mapId = m_Map;
		request.action = action;
		request.factionId = "US";
		return request;
	}
	protected void Send(AW_CampaignRequest request)
	{
		if (m_Disposed || m_Pending || !m_Context) return;
		m_Request = request;
		m_Request.Pack();
		m_Callback = new AW_CampaignCallback();
		m_Callback.owner = this;
		m_Pending = true;
		m_Context.POST(m_Callback, "v1/campaign", request.AsString());
	}
	void NetworkError()
	{
		if (m_Disposed) return;
		m_Pending = false;
		m_RetryRequest = true;
		m_RetryTicks = 10;
		Say("Нет связи со штабом. Запустите локальный мост кампании; запрос будет повторён.");
		if (panel) panel.Refresh();
	}
	void SelectOperation(string id)
	{
		if (IsBusy() || !m_Initialized) return;
		AW_CampaignRequest request = Request("SELECT_OPERATION");
		request.operationId = id;
		Send(request);
	}
	void Buy(string id)
	{
		if (IsBusy() || !m_Initialized) return;
		AW_CampaignRequest request = Request("RESERVE_PURCHASE");
		request.entryId = id; request.quantity = 1;
		Send(request);
	}
	// Manual refresh never replaces a request awaiting retry with the same key:
	// it only shortens the retry delay; STATE is sent once the campaign is live.
	void Refresh()
	{
		if (IsBusy()) return;
		if (m_RetryRequest && m_Request) { m_RetryTicks = 0; return; }
		if (!m_Initialized) { m_RetryTicks = 0; return; }
		Send(Request("STATE"));
	}
	protected void Tick()
	{
		if (m_Disposed || !AW_OperationRuntime.s_Instance) return;
		AW_OperationRuntime runtime = AW_OperationRuntime.s_Instance;
		if (!runtime.IsReady()) return;
		if (!m_Bound)
		{
			if (!AW_BrainSession.s_Instance || !AW_BrainSession.s_Instance.BindGroup(runtime.GetSquad())) return;
			m_Bound = true;
			foreach (AW_WorldTracked object : AW_WorldStore.s_Instance.objects)
				if (object.data.kind == "squad" && object.entity && object.data.alive) AW_BrainSession.s_Instance.RegisterMember(object.entity);
			foreach (AW_WorldTracked member : AW_WorldStore.s_Instance.objects)
				if (member.data.kind == "squad" && member.entity && member.data.alive) AW_BrainSession.s_Instance.RestoreMemberOrder(member.entity, member.data.teamId, member.data.orderAction, AW_WorldStore.VectorFromArray(member.data.orderPosition));
			m_Catalog = AW_Catalog.Build();
			AW_LivingWorld.Start(m_Map);
			AW_AirEvents.Start(m_Map);
			Print("[AW2038] Campaign native squad bound, ready for bridge INIT");
		}
		if (m_Pending) return;
		if (m_RetryTicks > 0) { m_RetryTicks--; return; }
		// Retry the SAME idempotency key after uncertain transport outcomes.
		if (m_RetryRequest && m_Request) { Send(m_Request); return; }
		if (m_Settlement)
		{
			if (AW_WorldStore.s_Instance.IsBusy()) return;
			if (m_AwaitCheckpoint && AW_WorldStore.s_Instance.revision <= m_CheckpointRevision) { AW_WorldStore.s_Instance.Save(); return; }
			m_AwaitCheckpoint = false; Send(m_Settlement); return;
		}
		if (!m_Initialized) { Send(Request("INIT")); return; }
		if (m_CatalogOffset < m_Catalog.Count())
		{
			AW_CampaignRequest catalogRequest = Request("REGISTER_CATALOG");
			for (int i = m_CatalogOffset; i < Math.Min(m_CatalogOffset + 32, m_Catalog.Count()); i++) catalogRequest.catalog.Insert(m_Catalog[i]);
			Send(catalogRequest);
			return;
		}
		if (AW_WorldStore.s_Instance.IsBusy()) return;
		foreach (AW_PurchaseView pending : view.purchases)
		{
			if (pending.status != "reserved") continue;
			m_Settlement = Settlement(pending, AW_WorldStore.s_Instance.HasReceipt(pending.id));
			Send(m_Settlement); return;
		}
		string completed = runtime.GetCompletedOperationId();
		string failed = runtime.GetFailedOperationId();
		if (!completed.IsEmpty()) ReportObjective(completed, true);
		else if (!failed.IsEmpty()) ReportObjective(failed, false);
		else if (++m_SaveTicks >= 30) { m_SaveTicks = 0; AW_WorldStore.s_Instance.Save(); }
	}
	protected AW_CampaignRequest Settlement(AW_PurchaseView purchase, bool spawned)
	{
		AW_CampaignRequest settle = Request("SETTLE_PURCHASE");
		settle.reservationId = purchase.id; settle.entryId = purchase.entryId; settle.prefab = purchase.prefab;
		settle.quantity = purchase.quantity; settle.spawned = spawned; settle.receiptId = "receipt-" + purchase.id;
		return settle;
	}
	protected void ReportObjective(string id, bool completed)
	{
		AW_CampaignRequest request = Request("WORLD_EVENT");
		request.operationId = id; request.eventId = request.requestId;
		request.eventType = "OBJECTIVE_FAILED";
		if (completed) request.eventType = "OBJECTIVE_COMPLETED";
		Send(request);
	}
	void Receive(string data, int size)
	{
		if (m_Disposed || !m_Pending) return;
		m_Pending = false;
		if (size <= 0 || size > 2097152) { NetworkError(); return; }
		AW_CampaignReply response = new AW_CampaignReply();
		response.ExpandFromRAW(data);
		if (!response.parsed || response.requestId != m_Request.requestId) { NetworkError(); return; }
		m_RetryRequest = false;
		string action = m_Request.action;
		if (!response.ok)
		{
			Say(response.message);
			m_RetryTicks = 10;
			if (action == "SETTLE_PURCHASE") m_RetryTicks = 10;
			else if (action == "REGISTER_CATALOG") m_CatalogOffset += m_Request.catalog.Count();
			if (panel) panel.Refresh();
			return;
		}
		if (AW_LivingWorld.s_Instance)
		{
			foreach (AW_TownState town : response.state.towns)
				// Campaign rewards are committed before a world checkpoint. Its
				// town reputation is authoritative even on the first restored INIT.
				AW_LivingWorld.s_Instance.SetTownReputation(town.id, town.reputation);
		}
		view = response;
		if (AW_BrainSession.s_Instance) AW_BrainSession.s_Instance.SetCampaignPhase(view.state.phase);
		if (AW_AirEvents.s_Instance) AW_AirEvents.s_Instance.SetAwareness(view.state.awareness);
		if (action == "INIT") AW_OperationRuntime.s_Instance.ReconcileOperation(view.state.activeOperationId);
		m_Initialized = true;
		if (action == "REGISTER_CATALOG") m_CatalogOffset += m_Request.catalog.Count();
		if (action == "WORLD_EVENT")
		{
			AW_OperationRuntime.s_Instance.ClearOperationResult();
			m_StartedOperation = string.Empty;
			if (m_Request.eventType == "OBJECTIVE_COMPLETED") Say("Операция завершена. Снабжение: " + response.state.supplies.ToString() + ". Штаб обновил список задач.");
			else Say("Операция не выполнена. Награда не начислена; задачу можно выбрать снова.");
		}
		if (action == "SETTLE_PURCHASE")
		{
			m_Settlement = null;
			if (response.reservation.status == "fulfilled") Say("Запрос выполнен. Подкрепление или техника доставлены на базу.");
			else Say("Разместить покупку не удалось. Очки снабжения возвращены.");
		}
		if (action == "RESERVE_PURCHASE")
		{
			AW_PurchaseView purchase = response.reservation;
			string category;
			bool trusted;
			foreach (AW_CatalogRegistration item : m_Catalog)
			{
				if (item.id == purchase.entryId && item.prefab == purchase.prefab) { trusted = true; category = item.category; break; }
			}
			bool spawned;
			bool building = purchase.entryId.StartsWith("BUILD_");
			if (trusted && purchase.quantity == 1 && purchase.status == "reserved")
			{
				if (building) spawned = AW_OperationRuntime.s_Instance.SpawnConstruction(purchase.prefab, category);
				else spawned = AW_OperationRuntime.s_Instance.SpawnPurchase(purchase.prefab, category);
			}
			if (spawned)
			{
				string kind = "purchase";
				if (category == "infantry") kind = "squad";
				if (building) kind = "building";
				if (category == "camp") kind = "camp";
				AW_WorldStore.s_Instance.Track(AW_OperationRuntime.s_Instance.GetLastPurchase(), kind, purchase.prefab, purchase.id);
				m_CheckpointRevision = AW_WorldStore.s_Instance.revision; m_AwaitCheckpoint = true;
				AW_WorldStore.s_Instance.Save();
			}
			m_Settlement = Settlement(purchase, spawned);
		}
		if (!view.state.activeOperationId.IsEmpty() && m_StartedOperation != view.state.activeOperationId)
		{
			foreach (AW_OperationView operation : view.operations)
			{
				if (operation.id != view.state.activeOperationId) continue;
				m_StartedOperation = operation.id;
				if (AW_OperationRuntime.s_Instance.GetCompletedOperationId() == operation.id || AW_OperationRuntime.s_Instance.GetFailedOperationId() == operation.id) break;
				if (!AW_OperationRuntime.s_Instance.BeginOperation(operation.id, operation.objectiveType))
				{
					ReportObjective(operation.id, false);
					break;
				}
				Say(operation.title + ". " + operation.description);
				AW_BrainSession.s_Instance.RegisterTarget("OBJECTIVE", operation.title, AW_OperationRuntime.s_Instance.GetObjectiveEntity());
				break;
			}
		}
		if (panel) panel.Refresh();
		Print("[AW2038] Campaign HTTP " + action + " OK revision=" + response.state.revision);
	}
	void Dispose()
	{
		m_Disposed = true;
		AW_RuntimeSmoke.Stop();
		AW_FeatureSmoke.Stop();
		AW_LiveSmoke.Stop();
		AW_ModEquipmentSmoke.Stop();
		AW_AirEvents.Stop();
		AW_LivingWorld.Stop();
		GetGame().GetCallqueue().Remove(Tick);
		if (m_Callback) { m_Callback.owner = null; if (!m_Callback.finished) s_Retired.Insert(m_Callback); }
		if (panel) panel.Close();
		if (AW_OperationRuntime.s_Instance) AW_OperationRuntime.s_Instance.Dispose();
		AW_WorldStore.Stop();
	}
}

[EntityEditorProps(category: "AW2038", description: "Fractured Frontier campaign")]
class AW_CampaignControllerClass : GenericEntityClass {}

class AW_CampaignController : GenericEntity
{
	[Attribute("everon", UIWidgets.EditBox, "Campaign map identifier")]
	protected string mapId;
	[Attribute("1", UIWidgets.CheckBox, "Enable campaign")]
	protected bool campaignEnabled;
	void AW_CampaignController(IEntitySource src, IEntity parent)
	{
		SetEventMask(EntityEvent.INIT);
	}
	override void EOnInit(IEntity owner)
	{
		if (campaignEnabled && GetGame().InPlayMode()) GetGame().GetCallqueue().CallLater(Begin, 2500, false);
	}
	protected void Begin()
	{
		SCR_BaseGameMode mode = SCR_BaseGameMode.Cast(GetGame().GetGameMode());
		if (mode && mode.IsMaster() && RplSession.Mode() != RplMode.Client) AW_CampaignSession.Start(mapId);
	}
}
