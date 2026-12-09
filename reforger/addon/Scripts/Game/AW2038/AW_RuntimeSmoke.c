// Opt-in integration check for an isolated diagnostic profile only.
// Not enabled by any shipped scenario or normal player profile.
// Modes: "" (full runtime), "offline" (no bridge), "restore" (after runtime).
class AW_RuntimeSmokeOptions : JsonApiStruct
{
	bool enabled;
	string mode;
	void AW_RuntimeSmokeOptions() { RegV("enabled"); RegV("mode"); }
}
class AW_RuntimeSmoke
{
	static ref AW_RuntimeSmoke s_Instance;
	static const string RIFLEMAN_GUID = "{1FA45046DA1FC409}";
	protected ref AW_RuntimeSmokeOptions m_Options;
	protected int m_Stage;
	protected int m_Ticks;
	protected int m_StageTick;
	protected int m_PreReward;
	protected int m_Layout;
	protected string m_Operation;
	protected Widget m_ProbeRoot;
	protected SCR_ActionMenuElementComponent m_ProbeRow;
	protected SCR_SnackBarController m_ProbeBar;
	protected ref array<float> m_Scales = {0.6, 0.6, 0.8, 0.8, 0};
	protected ref array<int> m_Tabs = {0, 1, 2, 3, 1};
	static void Start()
	{
		if (!FileIO.FileExists("$profile:AW2038-smoke.json")) return;
		AW_RuntimeSmokeOptions options = new AW_RuntimeSmokeOptions();
		if (!options.LoadFromFile("$profile:AW2038-smoke.json") || !options.enabled) return;
		s_Instance = new AW_RuntimeSmoke();
		s_Instance.m_Options = options;
		GetGame().GetCallqueue().CallLater(s_Instance.Tick, 1000, true);
	}
	static void Stop()
	{
		if (s_Instance && GetGame()) GetGame().GetCallqueue().Remove(s_Instance.Tick);
		AW_CampaignPanel.s_TestScale = 0;
		if (s_Instance && s_Instance.m_ProbeRoot) s_Instance.m_ProbeRoot.RemoveFromHierarchy();
		s_Instance = null;
	}
	protected void Fail(string reason)
	{
		Print("[AW2038_SMOKE] FAIL: " + reason, LogLevel.ERROR);
		GetGame().GetCallqueue().Remove(Tick);
		AW_CampaignPanel.s_TestScale = 0;
	}
	protected void Next(int stage) { m_Stage = stage; m_StageTick = m_Ticks; }
	protected static SCR_CharacterControllerComponent Controller()
	{
		AW_OperationRuntime runtime = AW_OperationRuntime.s_Instance;
		if (!runtime || !runtime.GetPlayer()) return null;
		ChimeraCharacter character = ChimeraCharacter.Cast(runtime.GetPlayer());
		if (!character) return null;
		return SCR_CharacterControllerComponent.Cast(character.GetCharacterController());
	}
	protected static bool ControlsFree()
	{
		SCR_CharacterControllerComponent controller = Controller();
		return controller && !controller.GetDisableViewControls() && !controller.GetDisableWeaponControls() && !controller.GetDisableMovementControls();
	}
	// Fixed-role identity and kit of the nine original squad members.
	protected bool VerifySquad(bool restored)
	{
		AW_OperationRuntime runtime = AW_OperationRuntime.s_Instance;
		if (!AW_OperationRuntime.RhsSquadAvailable()) { Print("[AW2038_SMOKE] RHS MARSOC not installed: vanilla fallback in use"); return true; }
		string player = runtime.GetPlayerPrefab();
		if (!player.Contains("Character_RHS_USMC_MARSOC_SL")) { Fail("player is not the MARSOC leader: " + player); return false; }
		int rhsCount;
		IEntity sapper;
		foreach (AW_WorldTracked tracked : AW_WorldStore.s_Instance.objects)
		{
			if (tracked.data.kind != "squad" || !tracked.entity || !tracked.data.alive) continue;
			if (tracked.data.reservationId != "") continue;
			string prefab = tracked.entity.GetPrefabData().GetPrefabName();
			if (!prefab.Contains("RHS_USMC_MARSOC")) { Fail("original squad member is not RHS MARSOC: " + prefab); return false; }
			AIControlComponent control = AIControlComponent.Cast(tracked.entity.FindComponent(AIControlComponent));
			AIAgent agent;
			if (control) agent = control.GetControlAIAgent();
			if (!agent || agent.GetParentGroup() != runtime.GetSquad()) { Fail("member outside the player squad: " + tracked.data.name); return false; }
			InventoryStorageManagerComponent inv = InventoryStorageManagerComponent.Cast(tracked.entity.FindComponent(InventoryStorageManagerComponent));
			array<IEntity> items = {};
			if (inv) inv.GetItems(items);
			BaseWeaponManagerComponent weapons = BaseWeaponManagerComponent.Cast(tracked.entity.FindComponent(BaseWeaponManagerComponent));
			if (items.IsEmpty() || !weapons || !weapons.GetCurrentWeapon()) { Fail("MARSOC member without inventory or weapon: " + tracked.data.name); return false; }
			if (tracked.data.name.Contains("сапёр")) sapper = tracked.entity;
			rhsCount++;
		}
		if (rhsCount != 9) { Fail("original MARSOC squad count is " + rhsCount.ToString()); return false; }
		if (!sapper) { Fail("sapper role missing"); return false; }
		if (!AW_SapperKit.IsComplete(sapper)) { Fail("sapper has no full demolition kit: M112=" + AW_SapperKit.Count(sapper, AW_SapperKit.DEMO).ToString() + " M34=" + AW_SapperKit.Count(sapper, AW_SapperKit.DETONATOR).ToString()); return false; }
		Print("[AW2038_SMOKE] RHS MARSOC: leader + nine equipped members in squad, sapper kit complete, restored=" + restored.ToString());
		return true;
	}
	protected bool CheckLayout(string label)
	{
		AW_CampaignSession session = AW_CampaignSession.s_Instance;
		if (!session.panel.VerifyMenuCaptureAndGeometry()) { Fail(label + ": " + session.panel.GetLastReport()); return false; }
		return true;
	}
	protected void Tick()
	{
		m_Ticks++;
		if (m_Ticks > 240) { Fail("timeout stage " + m_Stage.ToString()); return; }
		AW_CampaignSession session = AW_CampaignSession.s_Instance;
		AW_OperationRuntime runtime = AW_OperationRuntime.s_Instance;
		if (!session || !runtime || !runtime.IsReady()) return;
		if (m_Options.mode == "offline") { Offline(session); return; }
		if (!session.view || session.IsBusy()) return;
		if (m_Options.mode == "restore") { Restore(session, runtime); return; }
		if (m_Stage == 0)
		{
			if (session.view.catalog.Count() < 100) return;
			if (runtime.GetSquad().GetAgentsCount() != 9) { Fail("initial squad is not nine"); return; }
			if (!ControlsFree()) { Fail("character controls locked before the panel opened"); return; }
			session.TogglePanel();
			Print("[AW2038_SMOKE] nine AI, controlled player, catalog=" + session.view.catalog.Count());
			Next(1);
			return;
		}
		if (m_Stage == 1)
		{
			if (!CheckLayout("initial panel")) return;
			Print("[AW2038_SMOKE] text metrics: " + session.panel.DescribeTextMetrics());
			System.MakeScreenshot("$profile:AW2038-panel-auto-tab0");
			array<string> tabs = {"tab:1", "tab:2", "tab:3", "tab:0"};
			foreach (string tab : tabs) if (!session.panel.Press(tab)) { Fail("tab button not clickable: " + tab); return; }
			if (!VerifySquad(false)) return;
			Print("[AW2038_SMOKE] menu: dialog, MenuContext, character view/weapon/movement locked, geometry valid");
			session.panel.Press("close");
			Next(2);
			return;
		}
		if (m_Stage == 2)
		{
			if (session.panel.IsOpen() || AW_CampaignPanel.IsAnyOpen() || GetGame().GetMenuManager().IsAnyDialogOpen()) { Fail("panel or dialog still open after close"); return; }
			if (!ControlsFree()) { Fail("character controls not restored after close"); return; }
			Print("[AW2038_SMOKE] close: dialog removed and character controls restored");
			session.TogglePanel();
			m_Layout = 0;
			Next(3);
			return;
		}
		if (m_Stage == 3)
		{
			// Each layout is drawn on one tick and measured on the next.
			if (m_Ticks == m_StageTick + 1)
			{
				AW_CampaignPanel.s_TestScale = m_Scales[m_Layout];
				session.panel.ShowTab(m_Tabs[m_Layout]);
				return;
			}
			if (!CheckLayout("scale " + m_Scales[m_Layout].ToString() + " tab " + m_Tabs[m_Layout].ToString())) return;
			Print("[AW2038_SMOKE] layout ok: scale=" + m_Scales[m_Layout].ToString() + " tab=" + m_Tabs[m_Layout].ToString());
			System.MakeScreenshot("$profile:AW2038-panel-" + m_Layout.ToString() + "-tab" + m_Tabs[m_Layout].ToString());
			m_Layout++;
			if (m_Layout < m_Scales.Count()) { Next(3); return; }
			AW_CampaignPanel.s_TestScale = 0;
			session.panel.Press("refresh");
			Next(4);
			return;
		}
		if (m_Stage == 4)
		{
			if (!CheckLayout("after refresh")) return;
			session.panel.Close();
			if (!ControlsFree()) { Fail("controls not restored after reopen/close"); return; }
			if (!StartInteractionProbe()) return;
			Next(5);
			return;
		}
		if (m_Stage == 5)
		{
			if (!FinishInteractionProbe()) return;
			foreach (AW_CatalogItem infantry : session.view.catalog)
			{
				if (infantry.category != "infantry" || !infantry.available) continue;
				session.Buy(infantry.id); Next(6); return;
			}
			Fail("no infantry purchase available");
		}
		else if (m_Stage == 6)
		{
			if (runtime.GetSquad().GetAgentsCount() != 10) { Fail("infantry not added"); return; }
			foreach (AW_CatalogItem vehicle : session.view.catalog)
			{
				if (vehicle.category != "cars" || !vehicle.available) continue;
				session.Buy(vehicle.id); Next(7); return;
			}
			Fail("no car purchase available");
		}
		else if (m_Stage == 7)
		{
			// The latest settled purchase, not a fixed serial: a stray pointer
			// click in an unfocused QA window may add another purchase earlier.
			IEntity car = runtime.GetLastPurchase();
			if (!car || !Vehicle.Cast(car)) { Fail("car spawn not confirmed"); return; }
			Print("[AW2038_SMOKE] infantry and car spawned; remaining supply=" + session.view.state.supplies);
			foreach (AW_OperationView operation : session.view.operations)
			{
				if (!operation.available || operation.objectiveType != "recon") continue;
				m_Operation = operation.id; m_PreReward = session.view.state.supplies;
				session.SelectOperation(operation.id); Next(8); return;
			}
			Fail("no recon task available");
		}
		else if (m_Stage == 8)
		{
			if (runtime.GetActiveOperationId() != m_Operation) { Fail("objective did not spawn"); return; }
			vector position;
			if (!SCR_WorldTools.FindEmptyTerrainPosition(position, runtime.GetObjectivePosition() + "-105 0 0", 5, 0.7, 2)) { Fail("no test observation position"); return; }
			position[1] = position[1] + 0.2;
			runtime.GetPlayer().SetOrigin(position);
			Print("[AW2038_SMOKE] entered recon area; waiting for real objective timer");
			Next(9);
		}
		else if (m_Stage == 9)
		{
			if (!session.view.state.activeOperationId.IsEmpty()) return;
			if (session.view.state.supplies <= m_PreReward) { Fail("objective completed without reward"); return; }
			// A final committed checkpoint is the input of the restore run.
			if (!AW_WorldStore.s_Instance.Save(true)) return;
			Next(10);
		}
		else if (m_Stage == 10)
		{
			if (AW_WorldStore.s_Instance.IsBusy()) return;
			Print("[AW2038_SMOKE] PASS: native spawn, panel input lock and geometry, interaction fit, MARSOC squad and sapper kit, exact purchases, recon condition and supply reward; revision=" + AW_WorldStore.s_Instance.revision.ToString());
			GetGame().GetCallqueue().Remove(Tick);
		}
	}
	// Real vanilla interaction layouts with long Russian text, measured after
	// layout passes (same widgets and handlers as the in-game action menu).
	protected bool StartInteractionProbe()
	{
		WorkspaceWidget workspace = GetGame().GetWorkspace();
		m_ProbeRoot = workspace.CreateWidget(WidgetType.FrameWidgetTypeID, WidgetFlags.VISIBLE | WidgetFlags.IGNORE_CURSOR, null, 0);
		FrameSlot.SetSize(m_ProbeRoot, 1920, 1080);
		Widget row = workspace.CreateWidgets("{C80DEB58AA948E59}UI/layouts/HUD/InteractionSystem/ActionMenuElement.layout", m_ProbeRoot);
		Widget bar = workspace.CreateWidgets("{1D3B10902C8F8FEA}UI/layouts/HUD/InteractionSystem/ActionMenuSnackBar.layout", m_ProbeRoot);
		if (!row || !bar) { Fail("vanilla interaction layouts unavailable"); return false; }
		m_ProbeRow = SCR_ActionMenuElementComponent.Cast(row.FindHandler(SCR_ActionMenuElementComponent));
		m_ProbeBar = SCR_SnackBarController.Cast(bar.FindHandler(SCR_SnackBarController));
		if (!m_ProbeRow || !m_ProbeBar) { Fail("vanilla interaction handlers missing"); return false; }
		m_ProbeRow.AWProbeSet("Сохранить текущий комплект снаряжения в ячейку быстрого доступа номер три (только для командира)", true);
		m_ProbeBar.SetText("Далее откроется карта. Укажите место для штаба Сопротивления: на суше, вне населённых пунктов и военных объектов, на свободном участке 10 × 10 м.");
		m_ProbeBar.SetVisibility(true);
		return true;
	}
	protected bool FinishInteractionProbe()
	{
		// Emulate the per-frame Set() a few more times with fresh metrics.
		if (m_Ticks < m_StageTick + 3)
		{
			m_ProbeRow.AWProbeSet("Сохранить текущий комплект снаряжения в ячейку быстрого доступа номер три (только для командира)", true);
			return false;
		}
		float rowWidth, rowHeight, textWidth, barWidth;
		m_ProbeRow.AWProbeSize(rowWidth, rowHeight);
		m_ProbeBar.AWGetBarGeometry(textWidth, barWidth);
		int rowFont = m_ProbeRow.AWGetFont();
		string metrics = "row font=" + rowFont.ToString() + " text=" + rowWidth.ToString() + "x" + rowHeight.ToString() + "; bar text=" + textWidth.ToString() + " bar=" + barWidth.ToString();
		m_ProbeRoot.RemoveFromHierarchy(); m_ProbeRoot = null; m_ProbeRow = null; m_ProbeBar = null;
		if (rowWidth > AW_InteractionFit.ROW_MAX_WIDTH + 2 || rowHeight > rowFont * AW_InteractionFit.ROW_MULTILINE) { Fail("action row still overflows: " + metrics); return false; }
		if (textWidth + AW_InteractionFit.BAR_CHROME > barWidth + 2 && barWidth < AW_InteractionFit.BAR_MAX_WIDTH - 1) { Fail("snack bar narrower than its text: " + metrics); return false; }
		Print("[AW2038_SMOKE] interaction fit: " + metrics);
		return true;
	}
	// The harness stops the QA bridge after READY_FOR_BRIDGE_STOP: the panel
	// must then show the offline state, keep a valid layout, lock and release
	// controls and keep the pending request on Refresh.
	protected void Offline(AW_CampaignSession session)
	{
		if (m_Stage == 0)
		{
			if (!session.view || session.IsBusy() || session.view.catalog.Count() < 100) return;
			Print("[AW2038_SMOKE] READY_FOR_BRIDGE_STOP");
			Next(1);
			return;
		}
		if (m_Stage == 1)
		{
			if (!session.IsOffline()) { if (!session.IsBusy()) session.Refresh(); return; }
			session.TogglePanel();
			Next(2);
			return;
		}
		if (m_Stage == 2)
		{
			if (!CheckLayout("offline panel")) return;
			if (!session.panel.Press("refresh")) { Fail("refresh button missing offline"); return; }
			session.panel.Press("tab:1");
			Next(3);
			return;
		}
		if (m_Stage == 3)
		{
			if (!CheckLayout("offline after refresh")) return;
			if (!session.IsOffline() && !session.IsBusy()) { Fail("offline state lost without a bridge"); return; }
			session.panel.Press("close");
			Next(4);
			return;
		}
		if (m_Stage == 4)
		{
			// The native dialog is removed by the menu manager on the next frame.
			if (session.panel.IsOpen() || !ControlsFree() || GetGame().GetMenuManager().IsAnyDialogOpen()) { Fail("offline close did not restore controls"); return; }
			Print("[AW2038_SMOKE] PASS offline: bridge lost mid-game, panel offline notice, refresh and layout valid, controls restored");
			GetGame().GetCallqueue().Remove(Tick);
		}
	}
	protected void Restore(AW_CampaignSession session, AW_OperationRuntime runtime)
	{
		if (!AW_WorldStore.s_Instance.worldExists) { Fail("restore fixture found no saved world"); return; }
		if (m_Ticks < 5) return;
		if (m_Stage == 0)
		{
			if (!VerifySquad(true)) return;
			session.TogglePanel();
			if (!session.panel.IsOpen()) { Fail("panel did not open after restore"); return; }
			session.panel.Close();
			// Commit the restored (now captured) MARSOC gear for the next restart.
			if (!AW_WorldStore.s_Instance.Save(true)) return;
			Next(1);
			return;
		}
		if (AW_WorldStore.s_Instance.IsBusy()) return;
		Print("[AW2038_SMOKE] PASS restore: saved MARSOC leader, squad and sapper kit restored after restart; revision=" + AW_WorldStore.s_Instance.revision.ToString());
		GetGame().GetCallqueue().Remove(Tick);
	}
}
