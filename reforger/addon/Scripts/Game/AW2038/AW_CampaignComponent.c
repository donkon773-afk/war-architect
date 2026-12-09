// Optional editor component for an authored scenario. The local profile boot is
// useful for a prototype; a published campaign should place this component once.
[ComponentEditorProps(category: "AW2038", description: "Local LLM campaign controller")]
class AW_CampaignComponentClass : ScriptComponentClass {}

class AW_CampaignComponent : ScriptComponent
{
	[Attribute("0", UIWidgets.CheckBox, "Enable local prototype")]
	protected bool m_bEnabled;
	[Attribute("http://127.0.0.1:8098/", UIWidgets.EditBox, "Local bridge URL")]
	protected string m_sApiUrl;
	[Attribute("AW_Squad", UIWidgets.EditBox, "Authored squad entity name")]
	protected string m_sGroupEntity;
	[Attribute("AW_NPC", UIWidgets.EditBox, "Conversation character entity name")]
	protected string m_sNpcEntity;
	[Attribute("", UIWidgets.EditBox, "everon, arland or takistan; empty detects world filename")]
	protected string m_sMapId;
	[Attribute("", UIWidgets.ResourceNamePicker, "Optional authored group prefab with exactly nine AI", "et")]
	protected ResourceName m_sInitialSquadPrefab;
	[Attribute("", UIWidgets.EditBox, "Known world entity names registered as move destinations")]
	protected ref array<string> m_aTargetEntityNames;
	protected SCR_AIGroup m_SpawnedGroup;
	protected bool m_bOwnsSession;
	protected int m_iBindAttempts;

	override void OnPostInit(IEntity owner)
	{
		super.OnPostInit(owner);
		if (GetGame().InPlayMode()) SetEventMask(owner, EntityEvent.INIT);
	}

	override void EOnInit(IEntity owner)
	{
		if (!m_bEnabled || !GetGame().InPlayMode()) return;
		SCR_BaseGameMode mode = SCR_BaseGameMode.Cast(GetGame().GetGameMode());
		if (!mode || !mode.IsMaster()) return;
		RplComponent rpl = RplComponent.Cast(owner.FindComponent(RplComponent));
		if (rpl && rpl.Role() != RplRole.Authority) return;
		GetGame().GetCallqueue().CallLater(Initialize, 1000, false);
	}

	protected void Initialize()
	{
		AW_BootOptions options = new AW_BootOptions();
		options.enabled = true;
		options.apiUrl = m_sApiUrl;
		options.groupEntity = m_sGroupEntity;
		options.npcEntity = m_sNpcEntity;
		options.mapId = m_sMapId;
		AW_BrainSession.Start(options);
		m_bOwnsSession = true;
		if (m_aTargetEntityNames)
		{
			int targetIndex;
			foreach (string entityName : m_aTargetEntityNames)
			{
				IEntity target = GetGame().GetWorld().FindEntityByName(entityName);
				if (target) AW_BrainSession.s_Instance.RegisterTarget("T" + targetIndex.ToString(), entityName, target);
				targetIndex++;
			}
		}
		// This prefab is an explicit map-adapter input. No random selection or
		// fabricated vanilla class is substituted if its dependency is missing.
		if (!m_sInitialSquadPrefab.IsEmpty() && !GetGame().GetWorld().FindEntityByName(m_sGroupEntity))
		{
			Resource resource = Resource.Load(m_sInitialSquadPrefab);
			if (!resource || !resource.IsValid())
			{
				Print("[AW2038] Initial squad prefab could not be loaded", LogLevel.ERROR);
				return;
			}
			EntitySpawnParams spawn = new EntitySpawnParams();
			spawn.TransformMode = ETransformMode.WORLD;
			spawn.Transform[3] = GetOwner().GetOrigin();
			m_SpawnedGroup = SCR_AIGroup.Cast(GetGame().SpawnEntityPrefab(resource, null, spawn));
			if (m_SpawnedGroup) GetGame().GetCallqueue().CallLater(CheckInitialSquad, 3000, false);
		}
	}

	protected void CheckInitialSquad()
	{
		if (!m_SpawnedGroup || !AW_BrainSession.s_Instance) return;
		m_iBindAttempts++;
		if (m_SpawnedGroup.IsInitializing() && m_iBindAttempts < 60)
		{
			GetGame().GetCallqueue().CallLater(CheckInitialSquad, 1000, false);
			return;
		}
		if (m_SpawnedGroup.GetAgentsCount() != 9)
		{
			Print("[AW2038] Initial squad must contain exactly nine AI; binding refused", LogLevel.ERROR);
			return;
		}
		if (AW_BrainSession.s_Instance.BindGroup(m_SpawnedGroup))
			AW_BrainSession.s_Instance.Say("Назначено девять подчинённых. Приказы можно писать обычными фразами в чате.");
		else if (m_iBindAttempts < 60)
			GetGame().GetCallqueue().CallLater(CheckInitialSquad, 1000, false);
		else
			Print("[AW2038] Initial squad waits for an authoritative local player; binding timed out", LogLevel.WARNING);
	}

	// A later menu can call this entry point without replacing the transport.
	bool SubmitText(string text, string channel = "SQUAD")
	{
		if (!AW_BrainSession.s_Instance) return false;
		return AW_BrainSession.s_Instance.SubmitText(text, channel);
	}

	override void OnDelete(IEntity owner)
	{
		if (GetGame())
		{
			GetGame().GetCallqueue().Remove(Initialize);
			GetGame().GetCallqueue().Remove(CheckInitialSquad);
		}
		if (m_bOwnsSession) AW_BrainSession.Stop();
		super.OnDelete(owner);
	}
}
