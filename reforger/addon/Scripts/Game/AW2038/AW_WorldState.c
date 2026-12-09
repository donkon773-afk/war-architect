class AW_WorldEntityData : JsonApiStruct
{
	string id; string prefab; string kind; string name; string reservationId;
	ref array<float> position = {0, 0, 0};
	ref array<float> angles = {0, 0, 0};
	float health = 1; bool alive = true; int teamId;
	string orderAction = "NONE";
	ref array<float> orderPosition = {0, 0, 0};
	ref AW_EquipmentData equipment = new AW_EquipmentData();
	void AW_WorldEntityData()
	{
		RegV("id"); RegV("prefab"); RegV("kind"); RegV("name"); RegV("reservationId");
		RegV("position"); RegV("angles"); RegV("health"); RegV("alive"); RegV("teamId"); RegV("orderAction"); RegV("orderPosition");
		RegV("equipment");
	}
}
class AW_TownState : JsonApiStruct
{
	string id; int reputation; int reportedCooldown;
	void AW_TownState() { RegV("id"); RegV("reputation"); RegV("reportedCooldown"); }
}
class AW_WorldStock : JsonApiStruct
{
	string entityId; string itemPrefab; int quantity;
	void AW_WorldStock() { RegV("entityId"); RegV("itemPrefab"); RegV("quantity"); }
}
class AW_WorldSnapshot : JsonApiStruct
{
	int schemaVersion = 1;
	ref array<float> playerPosition = {0, 0, 0};
	ref array<float> playerAngles = {0, 0, 0};
	float playerHealth = 1;
	ref AW_EquipmentData playerEquipment = new AW_EquipmentData();
	string playerPrefab;
	ref array<ref AW_WorldEntityData> entities = {};
	string operationId; string operationKind; string operationResult;
	ref array<float> operationPosition = {0, 0, 0};
	int operationSeconds; int holdSeconds; bool rescueFollowing;
	ref array<float> basePosition = {0, 0, 0};
	float worldTime; int buildSerial; int campaignRevision; int airNextSeconds;
	ref array<ref AW_TownState> towns = {};
	ref array<ref AW_WorldStock> stocks = {};
	void AW_WorldSnapshot()
	{
		RegV("schemaVersion"); RegV("playerPosition"); RegV("playerAngles"); RegV("playerHealth"); RegV("entities");
		RegV("playerEquipment"); RegV("playerPrefab");
		RegV("operationId"); RegV("operationKind"); RegV("operationResult"); RegV("operationPosition"); RegV("operationSeconds"); RegV("holdSeconds"); RegV("rescueFollowing");
		RegV("basePosition"); RegV("worldTime"); RegV("buildSerial"); RegV("campaignRevision"); RegV("airNextSeconds"); RegV("towns"); RegV("stocks");
	}
}
class AW_WorldRequest : JsonApiStruct
{
	string requestId; string sessionId; string mapId; string action;
	int expectedRevision;
	ref AW_WorldSnapshot snapshot = new AW_WorldSnapshot();
	void AW_WorldRequest() { RegV("requestId"); RegV("sessionId"); RegV("mapId"); RegV("action"); RegV("expectedRevision"); RegV("snapshot"); }
}
class AW_WorldReply : JsonApiStruct
{
	string requestId; bool ok; string message; bool worldExists; int revision;
	ref AW_WorldSnapshot snapshot = new AW_WorldSnapshot();
	bool parsed;
	void AW_WorldReply() { RegV("requestId"); RegV("ok"); RegV("message"); RegV("worldExists"); RegV("revision"); RegV("snapshot"); }
	override void OnSuccess(int errorCode) { parsed = true; }
	override void OnError(int errorCode) { parsed = false; }
}
class AW_WorldTracked
{
	IEntity entity;
	ref AW_WorldEntityData data;
	bool virtualized;
	bool equipmentPending;
}
class AW_WorldCallback : RestCallback
{
	AW_WorldStore owner; bool finished;
	void AW_WorldCallback() { SetOnSuccess(Success); SetOnError(Failure); }
	void Success(RestCallback cb) { finished = true; if (owner) owner.Receive(cb.GetData()); }
	void Failure(RestCallback cb)
	{
		finished = true;
		if (!owner) return;
		int code = cb.GetHttpCode();
		if (code >= 400 && code < 500 && !cb.GetData().IsEmpty()) owner.Receive(cb.GetData());
		else owner.Retry();
	}
}
class AW_WorldStore
{
	static ref AW_WorldStore s_Instance;
	static ref array<ref AW_WorldCallback> s_Retired = {};
	bool loaded; bool worldExists; bool blocked; int revision; int saveCount;
	ref AW_WorldSnapshot initial;
	ref array<ref AW_WorldTracked> objects = {};
	protected string m_Map; protected string m_Run; protected int m_Serial; protected int m_ObjectSerial;
	protected bool m_Pending; protected bool m_Retry; protected bool m_Disposed; protected int m_RetryTicks;
	protected RestContext m_Context;
	protected ref AW_WorldRequest m_Request;
	protected ref AW_WorldCallback m_Callback;
	protected string m_Wire;
	protected bool m_Notify;

	static void Start(string mapId)
	{
		if (s_Instance) return;
		s_Instance = new AW_WorldStore(); s_Instance.Configure(mapId);
	}
	protected void Configure(string mapId)
	{
		m_Map = mapId; m_Run = Math.RandomInt(100000, 999999).ToString();
		m_Context = GetGame().GetRestApi().GetContext("http://127.0.0.1:8098/");
		m_Context.SetHeaders("Content-Type,application/json"); m_Context.SetTimeout(10);
		Prepare("LOAD"); Send();
		GetGame().GetCallqueue().CallLater(Tick, 1000, true);
	}
	bool IsBusy()
	{
		if (m_Pending || m_Retry || blocked || !loaded) return true;
		foreach (AW_WorldTracked pending : objects) if (pending.equipmentPending) return true;
		return false;
	}
	protected void Prepare(string action)
	{
		m_Request = new AW_WorldRequest(); m_Serial++;
		m_Request.requestId = "world-" + m_Run + "-" + m_Serial.ToString();
		m_Request.sessionId = "AW2038-" + m_Map; m_Request.mapId = m_Map; m_Request.action = action;
		m_Request.expectedRevision = revision;
	}
	protected void Send()
	{
		if (m_Disposed || m_Pending) return;
		if (!m_Retry) { m_Request.Pack(); m_Wire = m_Request.AsString(); }
		m_Callback = new AW_WorldCallback(); m_Callback.owner = this;
		m_Pending = true; m_Context.POST(m_Callback, "v1/world", m_Wire);
	}
	void Retry()
	{
		m_Pending = false; m_Retry = true; m_RetryTicks = 5;
		Print("[AW2038_WORLD] Connection unavailable; keeping the same save request for retry", LogLevel.WARNING);
	}
	protected void Tick()
	{
		if (m_Disposed || blocked || m_Pending) return;
		if (m_Retry && --m_RetryTicks <= 0) { Send(); return; }
	}
	void Receive(string payload)
	{
		if (m_Disposed || !m_Pending) return;
		m_Pending = false;
		AW_WorldReply reply = new AW_WorldReply(); reply.ExpandFromRAW(payload);
		if (!reply.parsed || reply.requestId != m_Request.requestId) { Retry(); return; }
		m_Retry = false;
		if (!reply.ok)
		{
			blocked = true;
			Print("[AW2038_WORLD] Save/load rejected; existing save was preserved: " + reply.message, LogLevel.ERROR);
			if (AW_CampaignSession.s_Instance) AW_CampaignSession.s_Instance.Say("Сохранение мира отклонено. Предыдущая запись сохранена; новые покупки временно заблокированы.");
			return;
		}
		revision = Math.Max(revision, reply.revision);
		if (m_Request.action == "LOAD")
		{
			loaded = true; worldExists = reply.worldExists; initial = reply.snapshot;
			Print("[AW2038_WORLD] LOAD ready exists=" + worldExists.ToString() + " revision=" + revision.ToString());
		}
		else
		{
			worldExists = true; saveCount++;
			Print("[AW2038_WORLD] SAVE committed revision=" + revision.ToString() + " entities=" + m_Request.snapshot.entities.Count());
			if (m_Notify && AW_CampaignSession.s_Instance) AW_CampaignSession.s_Instance.Say("Мир сохранён. Постройки, техника, состав и приказы отряда будут восстановлены при следующем запуске этой карты.");
			m_Notify = false;
		}
	}
	bool Save(bool notify = false)
	{
		if (IsBusy() || !AW_OperationRuntime.s_Instance || !AW_OperationRuntime.s_Instance.IsReady()) return false;
		foreach (AW_WorldTracked pending : objects)
			if (pending.equipmentPending)
			{
				if (notify && AW_CampaignSession.s_Instance) AW_CampaignSession.s_Instance.Say("Подождите завершения восстановления снаряжения. Предыдущее сохранение мира остаётся на месте.");
				return false;
			}
		m_Notify = notify;
		Prepare("SAVE");
		if (!AW_OperationRuntime.s_Instance.CaptureWorld(m_Request.snapshot))
		{
			Print("[AW2038_WORLD] Snapshot deferred: " + AW_EquipmentState.GetLastError(), LogLevel.WARNING);
			if (notify && AW_CampaignSession.s_Instance) AW_CampaignSession.s_Instance.Say("Снаряжение игрока ещё не готово к сохранению. Запись не изменена; повторите сохранение после завершения действий с инвентарём.");
			return false;
		}
		foreach (AW_WorldTracked tracked : objects)
		{
			AW_WorldEntityData record = tracked.data;
			if (tracked.entity)
			{
				AW_EquipmentData captured;
				if (!AW_EquipmentState.Capture(tracked.entity, captured))
				{
					Print("[AW2038_WORLD] Equipment snapshot deferred for " + record.id + ": " + AW_EquipmentState.GetLastError(), LogLevel.WARNING);
					if (notify && AW_CampaignSession.s_Instance) AW_CampaignSession.s_Instance.Say("Не удалось сохранить снаряжение одного из объектов. Предыдущий снимок мира сохранён.");
					return false;
				}
				record.equipment = captured;
				record.position = ArrayFromVector(tracked.entity.GetOrigin());
				record.angles = ArrayFromVector(tracked.entity.GetAngles());
				DamageManagerComponent damage = DamageManagerComponent.Cast(tracked.entity.FindComponent(DamageManagerComponent));
				if (damage) { record.health = damage.GetHealthScaled(); record.alive = !damage.IsDestroyed(); }
				if (record.kind == "squad" && AW_BrainSession.s_Instance)
				{
					vector orderPosition;
					AW_BrainSession.s_Instance.GetMemberOrder(tracked.entity, record.teamId, record.orderAction, orderPosition);
					record.orderPosition = ArrayFromVector(orderPosition);
				}
			}
			else if (!tracked.virtualized) record.alive = false;
			m_Request.snapshot.entities.Insert(record);
		}
		Send(); return true;
	}
	void Track(IEntity entity, string kind, ResourceName prefab, string reservationId = "", AW_WorldEntityData restored = null)
	{
		if (!entity && !restored) return;
		foreach (AW_WorldTracked prior : objects)
		{
			if (entity && prior.entity == entity) { if (!reservationId.IsEmpty()) prior.data.reservationId = reservationId; prior.data.kind = kind; return; }
			if (restored && prior.data.id == restored.id) return;
		}
		AW_WorldTracked tracked = new AW_WorldTracked(); tracked.entity = entity;
		if (restored) tracked.data = restored;
		else
		{
			m_ObjectSerial++;
			tracked.data = new AW_WorldEntityData(); tracked.data.id = "E" + m_Run + "-" + m_ObjectSerial.ToString();
			tracked.data.prefab = prefab; tracked.data.kind = kind; tracked.data.reservationId = reservationId;
			tracked.data.name = entity.GetName(); tracked.data.position = ArrayFromVector(entity.GetOrigin()); tracked.data.angles = ArrayFromVector(entity.GetAngles());
		}
		objects.Insert(tracked);
	}
	void Forget(IEntity entity)
	{
		for (int i = objects.Count() - 1; i >= 0; i--) if (objects[i].entity == entity) objects.Remove(i);
	}
	void ForgetOperation()
	{
		// One operation exists at a time; include restored dead records whose
		// entities no longer exist, without losing purchase or squad receipts.
		for (int i = objects.Count() - 1; i >= 0; i--)
			if (objects[i].data.kind == "enemy" || objects[i].data.kind == "captive") objects.Remove(i);
	}
	bool HasReceipt(string id)
	{
		foreach (AW_WorldTracked tracked : objects) if (!id.IsEmpty() && tracked.data.reservationId == id) return true;
		return false;
	}
	static array<float> ArrayFromVector(vector point) { return {point[0], point[1], point[2]}; }
	static vector VectorFromArray(array<float> point)
	{
		if (!point || point.Count() != 3) return vector.Zero;
		return Vector(point[0], point[1], point[2]);
	}
	static void Stop()
	{
		if (!s_Instance) return;
		s_Instance.m_Disposed = true;
		GetGame().GetCallqueue().Remove(s_Instance.Tick);
		if (s_Instance.m_Callback) { s_Instance.m_Callback.owner = null; if (!s_Instance.m_Callback.finished) s_Retired.Insert(s_Instance.m_Callback); }
		s_Instance = null;
	}
}
