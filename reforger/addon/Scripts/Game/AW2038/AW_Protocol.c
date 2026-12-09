// Wire types shared with reforger/bridge. No game code is accepted from the model.
class AW_RosterEntry : JsonApiStruct
{
	string id;
	string name;
	string role;
	void AW_RosterEntry() { RegV("id"); RegV("name"); RegV("role"); }
}

class AW_TargetEntry : JsonApiStruct
{
	string id;
	string label;
	void AW_TargetEntry() { RegV("id"); RegV("label"); }
}

class AW_HistoryEntry : JsonApiStruct
{
	string player;
	string npc;
	void AW_HistoryEntry() { RegV("player"); RegV("npc"); }
}

class AW_DialogueContext : JsonApiStruct
{
	string mapId;
	string phase;
	string location;
	string speaker;
	ref array<ref AW_HistoryEntry> history = {};
	void AW_DialogueContext()
	{
		RegV("mapId"); RegV("phase"); RegV("location"); RegV("speaker"); RegV("history");
	}
}

class AW_InterpretRequest : JsonApiStruct
{
	int protocolVersion = 1;
	string requestId;
	string sessionId;
	string channel;
	string text;
	ref array<ref AW_RosterEntry> roster = {};
	ref array<ref AW_TargetEntry> targets = {};
	ref AW_DialogueContext context = new AW_DialogueContext();
	void AW_InterpretRequest()
	{
		RegV("protocolVersion"); RegV("requestId"); RegV("sessionId"); RegV("channel");
		RegV("text"); RegV("roster"); RegV("targets"); RegV("context");
	}
}

class AW_InterpretResponse : JsonApiStruct
{
	string requestId;
	string intent;
	string action;
	string targetId;
	string say;
	ref array<string> recipients = {};
	bool m_bParsed;
	void AW_InterpretResponse()
	{
		RegV("requestId"); RegV("intent"); RegV("action"); RegV("targetId");
		RegV("say"); RegV("recipients");
	}
	override void OnSuccess(int errorCode) { m_bParsed = true; }
	override void OnError(int errorCode) { m_bParsed = false; }
}

// Local profile only. This does not configure or change the existing Arma 3 bridge.
class AW_BootOptions : JsonApiStruct
{
	bool enabled;
	bool captureChat = true;
	string apiUrl = "http://127.0.0.1:8098/";
	string groupEntity = "AW_Squad";
	string npcEntity = "AW_NPC";
	string mapId;
	string phase = "hold";
	void AW_BootOptions()
	{
		RegV("enabled"); RegV("captureChat"); RegV("apiUrl"); RegV("groupEntity");
		RegV("npcEntity"); RegV("mapId"); RegV("phase");
	}
}
