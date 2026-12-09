// Fixed JSON fields: engine DTOs never interpret model-provided script or coordinates.
class AW_CatalogItem : JsonApiStruct
{
	string id; string name; string factionId; string category; string prefab;
	int cost; bool available;
	void AW_CatalogItem() { RegV("id"); RegV("name"); RegV("factionId"); RegV("category"); RegV("prefab"); RegV("cost"); RegV("available"); }
}
class AW_CatalogRegistration : JsonApiStruct
{
	string id; string name; string factionId; string category; string prefab;
	void AW_CatalogRegistration() { RegV("id"); RegV("name"); RegV("factionId"); RegV("category"); RegV("prefab"); }
}
class AW_OperationView : JsonApiStruct
{
	string id; string title; string kind; string description; string objectiveType; string targetId;
	string status; string availability; int reward; bool available; bool selected;
	void AW_OperationView()
	{
		RegV("id"); RegV("title"); RegV("kind"); RegV("description"); RegV("objectiveType"); RegV("targetId");
		RegV("status"); RegV("availability"); RegV("reward"); RegV("available"); RegV("selected");
	}
}
class AW_CampaignView : JsonApiStruct
{
	string sessionId; string mapId; string factionId; string phase; string activeOperationId;
	string rank; string service; string mapTitle; string lore;
	int supplies; int awareness; int completedCount; int revision;
	ref array<ref AW_TownState> towns = {};
	void AW_CampaignView()
	{
		RegV("sessionId"); RegV("mapId"); RegV("factionId"); RegV("phase"); RegV("activeOperationId");
		RegV("rank"); RegV("service"); RegV("mapTitle"); RegV("lore");
		RegV("supplies"); RegV("awareness"); RegV("completedCount"); RegV("revision");
		RegV("towns");
	}
}
class AW_PurchaseView : JsonApiStruct
{
	string id; string entryId; string prefab; string category; string status; int quantity; int cost;
	void AW_PurchaseView() { RegV("id"); RegV("entryId"); RegV("prefab"); RegV("category"); RegV("status"); RegV("quantity"); RegV("cost"); }
}
class AW_CampaignRequest : JsonApiStruct
{
	string requestId; string sessionId; string mapId; string action; string factionId;
	string operationId; string eventId; string eventType; string targetId;
	string entryId; string prefab; string reservationId; string receiptId;
	int quantity; bool spawned;
	ref array<ref AW_CatalogRegistration> catalog = {};
	void AW_CampaignRequest()
	{
		RegV("requestId"); RegV("sessionId"); RegV("mapId"); RegV("action"); RegV("factionId");
		RegV("operationId"); RegV("eventId"); RegV("eventType"); RegV("targetId");
		RegV("entryId"); RegV("prefab"); RegV("reservationId"); RegV("receiptId"); RegV("quantity"); RegV("spawned"); RegV("catalog");
	}
}
class AW_CampaignReply : JsonApiStruct
{
	string requestId; bool ok; string message;
	ref AW_CampaignView state = new AW_CampaignView();
	ref array<ref AW_OperationView> operations = {};
	ref array<ref AW_CatalogItem> catalog = {};
	ref AW_PurchaseView reservation = new AW_PurchaseView();
	ref array<ref AW_PurchaseView> purchases = {};
	bool parsed;
	void AW_CampaignReply() { RegV("requestId"); RegV("ok"); RegV("message"); RegV("state"); RegV("operations"); RegV("catalog"); RegV("reservation"); RegV("purchases"); }
	override void OnSuccess(int errorCode) { parsed = true; }
	override void OnError(int errorCode) { parsed = false; }
}
