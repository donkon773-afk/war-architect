// Temporary PC helper. Nothing runs without BOTH the compile define below and
// $profile:AW_TakistanDownload.json with enabled:true. No UI/input APIs are used.
#ifdef AW_TAKISTAN_DOWNLOAD

class AWTD_Options : JsonApiStruct
{
	bool enabled = false;
	bool enableDownloaded = true;
	bool verifyOnly = false;
	int maxSeconds = 3600;

	void AWTD_Options()
	{
		RegV("enabled");
		RegV("enableDownloaded");
		RegV("verifyOnly");
		RegV("maxSeconds");
	}
}

class AWTD_Entry : JsonApiStruct
{
	string id;
	string name;
	string version;
	string state = "waiting";
	float downloadProgress;
	float processProgress;
	int downloadedKiB;
	int totalKiB;
	bool complete;
	bool hasData;
	bool corrupted;

	void AWTD_Entry()
	{
		RegV("id");
		RegV("name");
		RegV("version");
		RegV("state");
		RegV("downloadProgress");
		RegV("processProgress");
		RegV("downloadedKiB");
		RegV("totalKiB");
		RegV("complete");
		RegV("hasData");
		RegV("corrupted");
	}
}

class AWTD_Status : JsonApiStruct
{
	int schemaVersion = 1;
	string stage = "starting";
	bool completed;
	bool failed;
	string errorCode;
	int httpCode;
	int apiCode;
	int enginePlatform;
	bool consoleApp;
	int elapsedSeconds;
	ref array<ref AWTD_Entry> entries = {};

	void AWTD_Status()
	{
		RegV("schemaVersion");
		RegV("stage");
		RegV("completed");
		RegV("failed");
		RegV("errorCode");
		RegV("httpCode");
		RegV("apiCode");
		RegV("enginePlatform");
		RegV("consoleApp");
		RegV("elapsedSeconds");
		RegV("entries");
	}
}

// Legacy search schema comes from Bohemia's SCR_ContentBrowser_AddonsSubMenu.
// Search is only discovery: a returned item must still match a fixed GUID.
class AWTD_PageParams : PageParams
{
	string searchText;
	override void OnPack()
	{
		StoreString("search", searchText);
		StoreString("orderBy", "name");
		StoreString("orderDirection", "asc");
		StoreBoolean("reported", false);
		StoreBoolean("hidden", false);
	}
}

class AWTD_Downloader
{
	static ref AWTD_Downloader s_Instance;
	protected ref AWTD_Options m_Options;
	protected ref AWTD_Status m_Status;
	protected ref AWTD_PageParams m_Params;
	protected WorkshopApi m_Workshop;
	protected WorkshopItem m_ActiveAsset;
	protected Revision m_TargetRevision;
	protected ref array<string> m_Ids = {"60B524F7A5AE96A8", "61F0D506562D9BC9", "615EEBD9BDFEEE9B"};
	protected ref array<string> m_SearchNames = {"ArmaTerrainCore", "Outside", "Takistan"};
	protected ref BackendCallback m_PageCallback;
	protected ref BackendCallback m_DetailsCallback;
	protected ref BackendCallback m_SubscribeCallback;
	protected ref BackendCallback m_DownloadCallback;
	protected ref BackendCallback m_VerifyCallback;
	protected ref BackendCallback m_PauseCallback;
	// Keep callbacks alive after a native completion until this helper is gone.
	// Identity checks prevent late callbacks from affecting the next asset.
	protected ref array<ref BackendCallback> m_RetiredCallbacks = {};
	protected int m_Index;
	protected int m_Started;
	protected int m_LastWrite;
	protected int m_SearchPage;
	protected bool m_Stopped;
	protected bool m_OwnDownload;
	protected bool m_VerificationDone;
	protected string m_LastLoggedStage;

	static void Bootstrap()
	{
		if (s_Instance || !FileIO.FileExists("$profile:AW_TakistanDownload.json")) return;
		AWTD_Options options = new AWTD_Options();
		if (!options.LoadFromFile("$profile:AW_TakistanDownload.json") || !options.enabled) return;
		s_Instance = new AWTD_Downloader();
		s_Instance.Start(options);
	}

	void Start(AWTD_Options options)
	{
		m_Options = options;
		m_Status = new AWTD_Status();
		m_Status.enginePlatform = System.GetPlatform();
		m_Status.consoleApp = System.IsConsoleApp();
		m_Started = System.GetTickCount();
		foreach (string id : m_Ids)
		{
			AWTD_Entry entry = new AWTD_Entry();
			entry.id = id;
			m_Status.entries.Insert(entry);
		}
		if (m_Status.consoleApp) { Fail("PC_CLIENT_REQUIRED"); return; }
		if (m_Options.maxSeconds < 60 || m_Options.maxSeconds > 14400) { Fail("INVALID_TIMEOUT"); return; }
		SetStage("waiting_legacy_workshop");
		GetGame().GetCallqueue().CallLater(Tick, 1000, true);
	}

	protected void BeginNext()
	{
		if (m_Stopped) return;
		RetireCallbacks();
		m_ActiveAsset = null;
		m_TargetRevision = null;
		m_OwnDownload = false;
		m_VerificationDone = false;
		m_SearchPage = 0;
		if (m_Index >= m_Ids.Count())
		{
			m_Status.completed = true;
			SetStage("completed");
			m_Stopped = true;
			GetGame().GetCallqueue().Remove(Tick);
			return;
		}
		m_DetailsCallback = new BackendCallback();
		m_DetailsCallback.SetOnSuccess(OnDetailsReady);
		m_DetailsCallback.SetOnError(OnBackendError);
		m_SubscribeCallback = new BackendCallback();
		m_SubscribeCallback.SetOnSuccess(OnSubscribed);
		m_SubscribeCallback.SetOnError(OnBackendError);
		m_ActiveAsset = m_Workshop.FindItem(m_Ids[m_Index]);
		if (m_ActiveAsset) { LoadDetails(); return; }
		m_Params = new AWTD_PageParams();
		m_Params.limit = 50;
		if (m_Params.limit > m_Workshop.MaxPageSize()) m_Params.limit = m_Workshop.MaxPageSize();
		if (m_Params.limit < 2) { Fail("INVALID_CATALOGUE_PAGE_SIZE"); return; }
		m_Params.offset = 0;
		m_Params.type = "";
		m_Params.searchText = m_SearchNames[m_Index];
		m_Workshop.SetPageSize(m_Params.limit);
		RequestSearchPage();
	}

	protected void RetireCallbacks()
	{
		if (m_PageCallback) m_RetiredCallbacks.Insert(m_PageCallback);
		if (m_DetailsCallback) m_RetiredCallbacks.Insert(m_DetailsCallback);
		if (m_SubscribeCallback) m_RetiredCallbacks.Insert(m_SubscribeCallback);
		if (m_DownloadCallback) m_RetiredCallbacks.Insert(m_DownloadCallback);
		if (m_VerifyCallback) m_RetiredCallbacks.Insert(m_VerifyCallback);
		m_PageCallback = null;
		m_DetailsCallback = null;
		m_SubscribeCallback = null;
		m_DownloadCallback = null;
		m_VerifyCallback = null;
	}

	protected void RequestSearchPage()
	{
		if (m_Stopped) return;
		if (m_PageCallback) m_RetiredCallbacks.Insert(m_PageCallback);
		m_PageCallback = new BackendCallback();
		m_PageCallback.SetOnSuccess(OnPageReady);
		m_PageCallback.SetOnError(OnBackendError);
		m_Params.offset = m_SearchPage * m_Params.limit;
		SetStage("finding_fixed_asset");
		m_Workshop.RequestPage(m_PageCallback, m_Params, false);
	}

	protected void OnPageReady(BackendCallback callback)
	{
		if (m_Stopped || callback != m_PageCallback || m_Status.stage != "finding_fixed_asset") return;
		array<WorkshopItem> results = {};
		m_Workshop.GetPageItems(results);
		foreach (WorkshopItem item : results)
		{
			if (item && item.Id() == m_Ids[m_Index])
			{
				m_ActiveAsset = item;
				LoadDetails();
				return;
			}
		}
		m_SearchPage++;
		// Bounded, read-only discovery; unrelated search matches are never downloaded.
		if (m_SearchPage >= 5 || results.Count() < m_Params.limit) { Fail("FIXED_PUBLIC_ASSET_NOT_FOUND"); return; }
		GetGame().GetCallqueue().CallLater(RequestSearchPage, 250, false);
	}

	protected void LoadDetails()
	{
		if (!m_ActiveAsset || m_ActiveAsset.Id() != m_Ids[m_Index]) { Fail("ASSET_ID_MISMATCH"); return; }
		m_Status.entries[m_Index].name = m_ActiveAsset.Name();
		SetStage("loading_asset_details");
		m_ActiveAsset.AskDetail(m_DetailsCallback);
	}

	protected void OnDetailsReady(BackendCallback callback)
	{
		if (m_Stopped || callback != m_DetailsCallback || !m_ActiveAsset) return;
		if (m_ActiveAsset.IsUnlisted()) { Fail("ASSET_NOT_PUBLIC"); return; }
		SCR_AddonManager manager = SCR_AddonManager.GetInstance();
		if (!manager) { Fail("ADDON_MANAGER_UNAVAILABLE"); return; }
		SCR_WorkshopItem wrapper = manager.Register(m_ActiveAsset);
		if (!wrapper || wrapper.GetRestricted()) { Fail("ASSET_RESTRICTED"); return; }
		m_TargetRevision = m_ActiveAsset.GetLatestRevision();
		if (!m_TargetRevision) { Fail("LATEST_REVISION_UNAVAILABLE"); return; }
		m_Status.entries[m_Index].version = m_TargetRevision.GetVersion();
		m_Status.entries[m_Index].totalKiB = m_TargetRevision.GetSizeBytes() / 1024;
		if (CurrentRevisionDownloaded()) { BeginVerification(); return; }
		if (m_Options.verifyOnly) { Fail("VERIFY_ONLY_REVISION_NOT_INSTALLED"); return; }
		// Do not take over pending or paused work started by another actor.
		if (m_ActiveAsset.GetPendingDownload() || m_ActiveAsset.IsProcessed()) { Fail("ASSET_ALREADY_HAS_DOWNLOAD"); return; }
		if (!m_ActiveAsset.EnoughLocalSpace()) { Fail("INSUFFICIENT_DISK_SPACE"); return; }
		if (m_ActiveAsset.IsSubscribed()) { OnSubscribed(null); return; }
		SetStage("subscribing");
		m_ActiveAsset.Subscribe(m_SubscribeCallback);
	}

	protected void OnSubscribed(BackendCallback callback)
	{
		if (m_Stopped || !m_ActiveAsset || !m_TargetRevision) return;
		if (callback && callback != m_SubscribeCallback) return;
		if (!m_ActiveAsset.IsSubscribed()) { Fail("SUBSCRIPTION_NOT_CONFIRMED"); return; }
		m_DownloadCallback = new BackendCallback();
		// Official SCR_WorkshopItemActionDownload polls active/pending revisions;
		// success callback alone does not mean the downloaded revision is installed.
		m_DownloadCallback.SetOnError(OnBackendError);
		m_OwnDownload = true;
		SetStage("downloading");
		m_ActiveAsset.Download(m_DownloadCallback, m_TargetRevision);
	}

	protected bool CurrentRevisionDownloaded()
	{
		if (!m_ActiveAsset || !m_TargetRevision || m_ActiveAsset.GetPendingDownload()) return false;
		Revision current = m_ActiveAsset.GetActiveRevision();
		return current && Revision.AreEqual(current, m_TargetRevision) && current.IsDownloaded() && !current.IsProcessing();
	}

	protected void BeginVerification()
	{
		if (m_Stopped || !CurrentRevisionDownloaded()) return;
		if (m_ActiveAsset.IsVerificationRunning()) { Fail("ASSET_ALREADY_VERIFYING"); return; }
		m_OwnDownload = false;
		m_VerificationDone = false;
		m_VerifyCallback = new BackendCallback();
		m_VerifyCallback.SetOnSuccess(OnVerified);
		m_VerifyCallback.SetOnError(OnBackendError);
		SetStage("verifying_integrity");
		m_ActiveAsset.VerifyIntegrity(m_VerifyCallback);
	}

	protected void OnVerified(BackendCallback callback)
	{
		if (m_Stopped || callback != m_VerifyCallback || m_Status.stage != "verifying_integrity") return;
		m_VerificationDone = true;
	}

	protected void CompleteEntry()
	{
		if (m_Stopped || !m_VerificationDone || !CurrentRevisionDownloaded()) return;
		Revision current = m_ActiveAsset.GetActiveRevision();
		if (current.IsCorrupted()) { Fail("VERIFIED_FILES_CORRUPTED"); return; }
		AWTD_Entry entry = m_Status.entries[m_Index];
		entry.complete = true;
		entry.hasData = true;
		entry.corrupted = false;
		entry.downloadProgress = 1;
		entry.processProgress = 1;
		entry.downloadedKiB = entry.totalKiB;
		entry.state = "complete";
		if (m_Options.enableDownloaded) m_ActiveAsset.Enable(true);
		Print(string.Format("[AWTD] verified %1 version %2", entry.id, entry.version));
		m_Status.stage = "between_assets";
		SaveStatus();
		m_Index++;
		GetGame().GetCallqueue().CallLater(BeginNext, 250, false);
	}

	protected void Tick()
	{
		if (m_Stopped) return;
		m_Status.elapsedSeconds = (System.GetTickCount() - m_Started) / 1000;
		if (m_Status.elapsedSeconds >= m_Options.maxSeconds)
		{
			if (m_OwnDownload && m_ActiveAsset && m_ActiveAsset.GetDownloadingRevision())
			{
				m_PauseCallback = new BackendCallback();
				m_ActiveAsset.PauseDownload(m_PauseCallback);
			}
			Fail("DOWNLOAD_TIMEOUT");
			return;
		}
		if (m_Status.stage == "waiting_legacy_workshop")
		{
			SCR_AddonManager manager = SCR_AddonManager.GetInstance();
			if (BackendAuthenticatorApi.IsAuthenticated() && manager && manager.GetReady())
			{
				m_Workshop = GetGame().GetBackendApi().GetWorkshop();
				if (!m_Workshop) { Fail("LEGACY_WORKSHOP_UNAVAILABLE"); return; }
				BeginNext();
			}
			else if (m_Status.elapsedSeconds >= 180) { Fail("LEGACY_WORKSHOP_NOT_READY"); return; }
		}
		else if (m_Status.stage != "between_assets" && m_Index < m_Status.entries.Count() && m_ActiveAsset)
		{
			AWTD_Entry entry = m_Status.entries[m_Index];
			entry.hasData = CurrentRevisionDownloaded();
			entry.downloadProgress = m_ActiveAsset.GetProgress();
			entry.processProgress = m_ActiveAsset.GetProcessingProgress();
			entry.downloadedKiB = entry.totalKiB * entry.downloadProgress;
			if (m_Status.stage == "downloading" && CurrentRevisionDownloaded()) BeginVerification();
			if (m_Status.stage == "verifying_integrity" && m_VerificationDone && !m_ActiveAsset.IsVerificationRunning())
			{
				if (!CurrentRevisionDownloaded()) { Fail("LOCAL_REVISION_NOT_CONFIRMED"); return; }
				CompleteEntry();
				return;
			}
		}
		if (System.GetTickCount() - m_LastWrite > 5000) SaveStatus();
	}

	protected void OnBackendError(BackendCallback callback)
	{
		if (m_Stopped) return;
		if (callback != m_PageCallback && callback != m_DetailsCallback && callback != m_SubscribeCallback && callback != m_DownloadCallback && callback != m_VerifyCallback) return;
		m_Status.httpCode = callback.GetHttpCode();
		m_Status.apiCode = callback.GetApiCode();
		Fail("BACKEND_REQUEST_FAILED");
	}

	protected void Fail(string code)
	{
		if (m_Stopped) return;
		m_Status.failed = true;
		m_Status.errorCode = code;
		m_Stopped = true;
		SetStage("failed");
		GetGame().GetCallqueue().Remove(Tick);
		Print(string.Format("[AWTD] failed %1 http=%2 api=%3", code, m_Status.httpCode, m_Status.apiCode), LogLevel.ERROR);
	}

	protected void SetStage(string stage)
	{
		m_Status.stage = stage;
		if (m_Index < m_Status.entries.Count() && !m_Status.entries[m_Index].complete) m_Status.entries[m_Index].state = stage;
		if (m_LastLoggedStage != stage)
		{
			Print(string.Format("[AWTD] %1", stage));
			m_LastLoggedStage = stage;
		}
		SaveStatus();
	}

	protected void SaveStatus()
	{
		m_LastWrite = System.GetTickCount();
		m_Status.elapsedSeconds = (m_LastWrite - m_Started) / 1000;
		if (!m_Status.PackToFile("$profile:AW_TakistanDownload.status.json")) Print("[AWTD] Could not write profile status JSON", LogLevel.ERROR);
	}
}

// OnAfterInit is a game lifecycle hook, so a player does not need to open a
// Workshop menu or launch a scenario. The native main-menu world can remain idle.
modded class ArmaReforgerScripted
{
	override void OnAfterInit(BaseWorld world)
	{
		super.OnAfterInit(world);
		GetCallqueue().CallLater(AWTD_Downloader.Bootstrap, 1500, false);
	}
}

#endif
