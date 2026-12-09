class AWC_RussianTableCase : JsonApiStruct
{
	string source;
	string expected;
	void AWC_RussianTableCase() { RegV("source"); RegV("expected"); }
}
class AWC_RussianSmokeOptions : JsonApiStruct
{
	bool enabled;
	ref array<ref AWC_RussianTableCase> tables = {};
	void AWC_RussianSmokeOptions() { RegV("enabled"); RegV("tables"); }
}
class AWC_RussianProofRow : JsonApiStruct
{
	string kind;
	string source;
	string expected;
	string actual;
	bool passed;
	void AWC_RussianProofRow() { RegV("kind"); RegV("source"); RegV("expected"); RegV("actual"); RegV("passed"); }
}
class AWC_RussianProof : JsonApiStruct
{
	bool passed = true;
	int worldGeneration;
	string translatorState;
	string directPatternState;
	string directPatternTrace;
	ref array<ref AWC_RussianProofRow> rows = {};
	void AWC_RussianProof() { RegV("passed"); RegV("worldGeneration"); RegV("translatorState"); RegV("directPatternState"); RegV("directPatternTrace"); RegV("rows"); }
	void Check(string kind, string source, string expected, string actual)
	{
		AWC_RussianProofRow row = new AWC_RussianProofRow();
		row.kind = kind; row.source = source; row.expected = expected; row.actual = actual;
		row.passed = expected == actual;
		if (!row.passed) passed = false;
		rows.Insert(row);
	}
}
// Exercise the installed OR rendering seam with a real, hidden native widget.
// No menu opening, mouse/keyboard events, characters or save data are involved.
class AWC_RussianPooledProbe : AROR_PhonePooledApp
{
	void Bind(RichTextWidget widget)
	{
		m_aTexts.Insert(widget);
		m_aTextCache.Insert("");
		m_aTextCaches.Insert(new AROR_HiCommWidgetCache());
	}
	void Write(string text)
	{
		m_iTextCount = 0;
		Text(0, 0, 4000, 200, 18, text, Color.FromInt(0xFFFFFFFF));
	}
	void WriteUpper(string text) { Write(Upper(text)); }
}
class AWC_RussianHiCommProbe : AROR_HiCommApp
{
	void Bind(RichTextWidget widget)
	{
		m_aTexts.Insert(widget);
		m_aTextCache.Insert("");
		m_aTextCaches.Insert(new AROR_HiCommWidgetCache());
	}
	void Write(string text)
	{
		m_iTextCount = 0;
		Text(0, 0, 4000, 200, 18, text, Color.FromInt(0xFFFFFFFF));
	}
}
class AWC_RussianBankProbe : AWC_RussianBankSkin
{
	string FindLabel(string expected)
	{
		foreach (Widget widget : m_Widgets)
		{
			TextWidget label = TextWidget.Cast(widget);
			if (label && label.GetText() == expected && (label.GetFlags() & WidgetFlags.IGNORE_CURSOR)) return label.GetText();
		}
		return "missing or intercepting input";
	}
}
// Loads native preset containers and creates their real layouts/buttons while
// remaining hidden. No menu proxy, action activation or user input is involved.
class AWC_RussianDialogProbe : SCR_ConfigurableDialogUi
{
	void Prepare(Widget root, SCR_ConfigurableDialogUiPreset preset)
	{
		InitAttributedVariables();
		Init(root, preset, null);
	}
	string RenderedButton(string tag)
	{
		SCR_InputButtonComponent button = FindButton(tag);
		if (!button || !button.GetRootWidget()) return "missing native button";
		TextWidget text = TextWidget.Cast(button.GetRootWidget().FindAnyWidget("TextHint"));
		if (!text) return "missing native TextHint";
		return WidgetManager.Translate(text.GetText());
	}
}
class AWC_LocalizationSmoke
{
	protected static void CheckOptionalAdapter(AWC_RussianProof proof, Widget parent, string ownerClass, string probeClass)
	{
		// Preserve core-only compilation. Adapter fixtures are owned by their
		// optional packages and expose only a flat array of native proof rows.
		if (!ownerClass.ToType()) return;
		typename probeType = probeClass.ToType();
		if (!probeType) { proof.Check("optional localization adapter", probeClass, "present", "missing"); return; }
		Managed probe = probeType.Spawn();
		array<string> rows;
		if (!probe || !GetGame().GetScriptModule().Call(probe, "Run", false, rows, parent) || !rows || rows.Count() % 4 != 0)
		{
			proof.Check("optional native adapter", probeClass, "valid result", "failed"); return;
		}
		for (int row = 0; row < rows.Count(); row += 4) proof.Check(rows[row], rows[row + 1], rows[row + 2], rows[row + 3]);
	}
	protected static void CheckDialog(AWC_RussianProof proof, Widget parent, ResourceName name, string cancelKey)
	{
		Resource resource = BaseContainerTools.LoadContainer(name);
		if (!resource || !resource.IsValid()) { proof.Check("native dialog resource", name, "loaded", "missing"); return; }
		BaseContainer container = resource.GetResource().ToBaseContainer();
		if (!container) { proof.Check("native dialog resource", name, "container", "missing"); return; }
		SCR_ConfigurableDialogUiPreset preset = SCR_ConfigurableDialogUiPreset.Cast(BaseContainerTools.CreateInstanceFromContainer(container));
		if (!preset || !preset.m_aButtons) { proof.Check("native dialog resource", name, "typed buttons", "missing"); return; }
		proof.Check("native dialog loaded button count", name, "2", preset.m_aButtons.Count().ToString());
		Widget root = GetGame().GetWorkspace().CreateWidgets(preset.m_sLayout, parent);
		if (!root) { proof.Check("native dialog layout", name, "created", "missing"); return; }
		root.SetVisible(false);
		AWC_RussianDialogProbe dialog = new AWC_RussianDialogProbe();
		root.AddHandler(dialog);
		dialog.Prepare(root, preset);
		string confirm = WidgetManager.Translate("#AR-Button_Confirm-UC");
		string cancel = WidgetManager.Translate(cancelKey);
		proof.Check("native dialog confirm label", name, confirm, dialog.RenderedButton("confirm"));
		proof.Check("native dialog cancel label", name, cancel, dialog.RenderedButton("cancel"));
		proof.Check("native dialog confirm tag", name, "confirm", dialog.GetButtonTag(dialog.FindButton("confirm")));
		proof.Check("native dialog cancel tag", name, "cancel", dialog.GetButtonTag(dialog.FindButton("cancel")));
		string language = "missing Russian translation";
		if (AWC_RussianText.Upper(confirm).Contains("ПОДТВЕРД") && (AWC_RussianText.Upper(cancel).Contains("ОТМЕН") || AWC_RussianText.Upper(cancel).Contains("ЗАКР"))) language = "Russian";
		proof.Check("native dialog language", name, "Russian", language);
		root.RemoveFromHierarchy();
	}
	protected static string ActionLabel(ResourceName prefab, string contextName, bool retrieveTitle = false)
	{
		Resource resource = Resource.Load(prefab);
		if (!resource || !resource.IsValid()) return "missing resource";
		BaseContainer component = SCR_BaseContainerTools.FindComponentSource(resource, "ActionsManagerComponent");
		if (!component) return "missing actions component";
		BaseContainerList entries;
		if (retrieveTitle) entries = component.GetObjectArray("additionalActions");
		else entries = component.GetObjectArray("ActionContexts");
		if (!entries) return "missing entries";
		for (int i = 0; i < entries.Count(); i++)
		{
			BaseContainer entry = entries[i]; string name, value;
			if (retrieveTitle)
			{
				if (entry.GetClassName() != "AROR_GarageRetrieveAction") continue;
				entry.Get("ActionTitle", value); return value;
			}
			entry.Get("ContextName", name);
			if (name != contextName) continue;
			BaseContainer info = entry.GetObject("UIInfo");
			if (!info) return "missing context UIInfo";
			info.Get("Name", value); return value;
		}
		return "entry not found";
	}
	protected static string FactionLabel(string factionKey)
	{
		Resource resource = Resource.Load("{906843134C8EF19C}Prefabs/Managers/AROR_FactionManager.et");
		if (!resource || !resource.IsValid()) return "missing resource";
		BaseContainer entity = SCR_BaseContainerTools.FindEntitySource(resource);
		if (!entity) return "missing entity source";
		BaseContainerList factions = entity.GetObjectArray("Factions");
		if (!factions) return "missing factions";
		for (int i = 0; i < factions.Count(); i++)
		{
			string key, name; factions[i].Get("FactionKey", key);
			if (key != factionKey) continue;
			BaseContainer info = factions[i].GetObject("UIInfo");
			if (!info) return "missing faction UIInfo";
			info.Get("Name", name); return name;
		}
		return "faction not found";
	}
	static void Run()
	{
		if (!FileIO.FileExists("$profile:AWC-localization-smoke.json")) return;
		AWC_RussianSmokeOptions options = new AWC_RussianSmokeOptions();
		if (!options.LoadFromFile("$profile:AWC-localization-smoke.json") || !options.enabled) return;
		AWC_RussianProof proof = new AWC_RussianProof();
		proof.worldGeneration = AWC_RussianText.GetWorldGeneration();
		proof.Check("native prefab flag context", "capture UIInfo", "Флаг", ActionLabel("{AE9B75D00D75366B}Prefabs/Props/Locations/AROR_Prop_CaptureFlag.et", "capture"));
		proof.Check("native prefab garage context", "garage UIInfo", "Гараж", ActionLabel("{BC5B93CA37752CF6}Prefabs/Props/Locations/AROR_Prop_Garage.et", "garage"));
		proof.Check("native prefab garage title", "retrieve ActionTitle", "Открыть гараж", ActionLabel("{BC5B93CA37752CF6}Prefabs/Props/Locations/AROR_Prop_Garage.et", "", true));
		proof.Check("native prefab faction label", "civilian UIInfo", "Мирные жители", FactionLabel("AROR_CIVILIANS"));
		proof.Check("native prefab faction label", "resistance UIInfo", "Сопротивление", FactionLabel("AROR_RESISTANCE"));
		proof.Check("native prefab faction label", "occupier UIInfo", "Оккупационные силы", FactionLabel("AROR_OCCUPIERS"));
		proof.Check("native prefab faction label", "invader UIInfo", "Силы вторжения", FactionLabel("AROR_INVADERS"));
		proof.Check("location display", "Lamentin Port", "Порт Ламантен", AWC_RussianLocations.Display("Lamentin Port"));
		proof.Check("location display", "Ironworks Outpost", "Аванпост «Металлургический завод»", AWC_RussianLocations.Display("Ironworks Outpost"));
		proof.Check("location display", "Morton", "Мортон", AWC_RussianLocations.Display("Morton"));
		proof.Check("player name identity", "Morton", "Morton", AWC_RussianText.Translate("Morton"));
		proof.Check("default notification label", "Campaign update", "Новости кампании", AWC_RussianText.Translate("Campaign update"));
		AROR_Notification captureNotice = new AROR_Notification(AROR_ENotificationType.NOTIFICATION, "Morton captured by Resistance");
		proof.Check("location capture notification", "Morton captured by Resistance", "Мортон — контролирующая фракция: Сопротивление", captureNotice.GetText());
		proof.Check("exact", "NEW CAMPAIGN", "НОВАЯ КАМПАНИЯ", AWC_RussianText.Translate("NEW CAMPAIGN"));
		proof.Check("template", "PAGE 2 OF 9", "СТРАНИЦА 2 ИЗ 9", AWC_RussianText.Translate("PAGE 2 OF 9"));
		proof.Check("template", "YOUR SQUADS  4 / 7", "ВАШИ ОТРЯДЫ  4 / 7", AWC_RussianText.Translate("YOUR SQUADS  4 / 7"));
		proof.Check("template", "18 MEN  //  CALLSIGN Eagle-%2", "18 БОЙЦОВ  //  ПОЗЫВНОЙ Eagle-%2", AWC_RussianText.Translate("18 MEN  //  CALLSIGN Eagle-%2"));
		proof.Check("paragraph", "WEAPONS\nAMMUNITION", "ОРУЖИЕ\nБОЕПРИПАСЫ", AWC_RussianText.Translate("WEAPONS\nAMMUNITION"));
		proof.Check("nested outcome", "the truck was destroyed", "грузовик уничтожен", AWC_RussianText.Translate("the truck was destroyed"));
		proof.Check("double separator", "WEAPONS  ·  AMMUNITION", "ОРУЖИЕ  ·  БОЕПРИПАСЫ", AWC_RussianText.Translate("WEAPONS  ·  AMMUNITION"));
		proof.Check("garage tail", "M16A2\n… +12 more", "M16A2\n… ещё 12", AWC_RussianText.Translate("M16A2\n… +12 more"));
		proof.Check("HICOMM tooltip", "Morton\n3 KM FROM HQ\nRESISTANCE HQ", "Morton\n3 КМ ОТ ШТАБА\nШТАБ СОПРОТИВЛЕНИЯ", AWC_RussianText.Translate("Morton\n3 KM FROM HQ\nRESISTANCE HQ"));
		proof.Check("HICOMM funds", "CR 1200    MP 9", "СРЕДСТВА: 1200    БОЙЦЫ: 9", AWC_RussianText.Translate("CR 1200    MP 9"));
		proof.Check("MARS nested status", "operation_7 | target Morton | ACTIVE | Operation timed out", "operation_7 | цель Morton | АКТИВНО | Время операции истекло", AWC_RussianText.Translate("operation_7 | target Morton | ACTIVE | Operation timed out"));
		string cargo = string.Format("%1 (ammo %2) (hp %3%%)", "M16A2", 7, 65);
		proof.Check("formatted cargo condition", cargo, string.Format("%1 (боезапас: %2) (состояние: %3%%)", "M16A2", 7, 65), AWC_RussianText.Translate(cargo));
		proof.Check("operation caption", "Eagle  ·  SUPPLY THEFT  ·  Morton  ·  SEARCH AREA 250 M", "Eagle  ·  ЗАХВАТ СНАБЖЕНИЯ  ·  Morton  ·  ОБЛАСТЬ ПОИСКА: 250 М", AWC_RussianText.Translate("Eagle  ·  SUPPLY THEFT  ·  Morton  ·  SEARCH AREA 250 M"));
		proof.Check("identity", "M1A1 TUSK / 120 mm / 7.62", "M1A1 TUSK / 120 mm / 7.62", AWC_RussianText.Translate("M1A1 TUSK / 120 mm / 7.62"));
		proof.Check("generated feminine codename", "OP RED ROAD", "ОП «КРАСНАЯ ДОРОГА»", AWC_RussianText.Translate("OP RED ROAD"));
		proof.Check("generated numbered codename", "OP LARDER 12", "ОП «ПОГРЕБ-12»", AWC_RussianText.Translate("OP LARDER 12"));
		proof.Check("unrelated callsign", "OP EAGLE ONE", "OP EAGLE ONE", AWC_RussianText.Translate("OP EAGLE ONE"));
		proof.Check("unrelated player name", "Captain Grey", "Captain Grey", AWC_RussianText.Translate("Captain Grey"));
		proof.Check("generated codename caption", "OP RED ROAD  ·  SUPPLY THEFT  ·  Morton", "ОП «КРАСНАЯ ДОРОГА»  ·  ЗАХВАТ СНАБЖЕНИЯ  ·  Morton", AWC_RussianText.Translate("OP RED ROAD  ·  SUPPLY THEFT  ·  Morton"));
		AROR_Notification namedOperation = new AROR_Notification(AROR_ENotificationType.HEADLINE, "OP GREY LARDER failed: the truck was destroyed");
		proof.Check("generated codename notification", "OP GREY LARDER failed: the truck was destroyed", "ОП «СЕРЫЙ ПОГРЕБ»: провал — грузовик уничтожен", namedOperation.GetText());
		AROR_Notification notification = new AROR_Notification(AROR_ENotificationType.HEADLINE, "PURCHASE SUCCESSFUL");
		notification.SetDetail("YOUR SQUADS  4 / 7");
		proof.Check("notification", "PURCHASE SUCCESSFUL", "ПОКУПКА ВЫПОЛНЕНА", notification.GetText());
		proof.Check("notification detail", "YOUR SQUADS  4 / 7", "ВАШИ ОТРЯДЫ  4 / 7", notification.GetDetail());
		WorkspaceWidget workspace = GetGame().GetWorkspace();
		if (!workspace) { proof.Check("native widget", "workspace", "available", "missing"); }
		else
		{
			Widget parent = workspace.CreateWidget(WidgetType.FrameWidgetTypeID, 0, null, 0);
			if (parent)
			{
				parent.SetVisible(false);
				CheckDialog(proof, parent, "{A1A24C0D7D3A7EF0}Configs/ConfigurableDialogs/DialogPrefabs/MessageOkCancel.conf", "#AR-Workshop_ButtonCancel");
				CheckDialog(proof, parent, "{ED803ED06B8442D8}Configs/ServerBrowser/DialogPresets/ServerBrowserKickDialog.conf", "#AR-QuickMenu_Close");
				CheckOptionalAdapter(proof, parent, "RHS_ItemAction", "AWCR_LocalizationProbe");
				CheckOptionalAdapter(proof, parent, "ACE_Weather_KestrelGadgetComponent", "AWCW_LocalizationProbe");
			}
			RichTextWidget widget = RichTextWidget.Cast(workspace.CreateWidget(WidgetType.RichTextWidgetTypeID, 0, null, 0, parent));
			if (!widget) proof.Check("native widget", "TextWidget", "available", "missing");
			else
			{
				AWC_RussianPooledProbe pooled = new AWC_RussianPooledProbe(); pooled.Bind(widget);
				pooled.Write("NEW CAMPAIGN"); proof.Check("pooled native text", "NEW CAMPAIGN", "НОВАЯ КАМПАНИЯ", widget.GetText());
				pooled.Write("PAGE 2 OF 9"); proof.Check("pooled dynamic refresh", "PAGE 2 OF 9", "СТРАНИЦА 2 ИЗ 9", widget.GetText());
				pooled.Write("PAGE 3 OF 9"); proof.Check("pooled changed value", "PAGE 3 OF 9", "СТРАНИЦА 3 ИЗ 9", widget.GetText());
				pooled.Write("OP GREY LARDER"); proof.Check("generated native heading", "OP GREY LARDER", "ОП «СЕРЫЙ ПОГРЕБ»", widget.GetText());
				pooled.Write("WEAPONS  42"); proof.Check("shop counted category", "WEAPONS  42", "ОРУЖИЕ  42", widget.GetText());
				pooled.WriteUpper("Cart not accepted"); proof.Check("shop uppercase failure", "Cart not accepted", "ЗАКАЗ ОТКЛОНЁН", widget.GetText());
				pooled.WriteUpper("M16A2 delivered"); proof.Check("shop uppercase success", "M16A2 delivered", "M16A2 ДОСТАВЛЕНО", widget.GetText());
				widget.SetText("RESISTANCE HQ"); AROR_LocationInfoPopup.AWC_TranslateTitle(widget);
				proof.Check("native location title", "RESISTANCE HQ", "ШТАБ СОПРОТИВЛЕНИЯ", widget.GetText());
				widget.SetText("MORTON"); AROR_LocationInfoPopup.AWC_TranslateTitle(widget);
				proof.Check("native location title", "MORTON", "МОРТОН", widget.GetText());
				AWC_RussianHiCommProbe highCommand = new AWC_RussianHiCommProbe(); highCommand.Bind(widget);
				highCommand.Write("YOUR SQUADS  4 / 7"); proof.Check("HICOMM native text", "YOUR SQUADS  4 / 7", "ВАШИ ОТРЯДЫ  4 / 7", widget.GetText());
				AWC_RussianBankProbe bank = new AWC_RussianBankProbe(); bank.Init(parent, false); bank.Layout(0.5);
				proof.Check("bank native skin", "baked English labels", "ЛИЧНЫЙ СЧЁТ", bank.FindLabel("ЛИЧНЫЙ СЧЁТ"));
				bank.Layout(0.75);
				proof.Check("bank resized skin", "baked transfer button", "ПЕРЕВЕСТИ СРЕДСТВА", bank.FindLabel("ПЕРЕВЕСТИ СРЕДСТВА"));
				AWC_RussianBankProbe transfer = new AWC_RussianBankProbe(); transfer.Init(parent, true); transfer.Layout(0.5);
				proof.Check("bank transfer skin", "baked confirm button", "ПЕРЕВЕСТИ", transfer.FindLabel("ПЕРЕВЕСТИ"));
			}
			if (parent) parent.RemoveFromHierarchy();
		}
		if (options.tables.Count() > 64) proof.Check("table fixture", "count", "at most 64", "too many");
		else foreach (AWC_RussianTableCase entry : options.tables)
		{
			if (!entry || !entry.source.StartsWith("#") || entry.expected.IsEmpty()) { proof.Check("table fixture", "entry", "valid", "invalid"); continue; }
			proof.Check("native StringTable", entry.source, entry.expected, WidgetManager.Translate(entry.source));
		}
		// Fresh inputs ensure this exercises matching, not pre-existing cache hits.
		// Keep stress/direct diagnostics after the ordinary rendering assertions.
		bool changingValues = true;
		for (int page = 10; page < 138; page++)
		{
			string pageSource = string.Format("PAGE %1 OF %2", page, page + 200);
			string pageExpected = string.Format("СТРАНИЦА %1 ИЗ %2", page, page + 200);
			if (AWC_RussianText.Translate(pageSource) != pageExpected) changingValues = false;
		}
		string changingResult = "failed";
		if (changingValues) changingResult = "passed";
		proof.Check("uncached changing placeholders", "128 unique page pairs", "passed", changingResult);
		AWC_RussianPattern repeated = new AWC_RussianPattern("PAIR %1 / %1", "ПАРА %1 / %1");
		bool repeatedValues = true; string repeatedText;
		for (int pair = 10; pair < 74; pair++)
		{
			if (repeated.Match(string.Format("PAIR %1 / %2", pair, pair + 1), repeatedText)) repeatedValues = false;
			if (!repeated.Match(string.Format("PAIR %1 / %1", pair), repeatedText) || repeatedText != string.Format("ПАРА %1 / %1", pair)) repeatedValues = false;
		}
		string repeatedResult = "failed";
		if (repeatedValues) repeatedResult = "passed";
		proof.Check("reused pattern after mismatch", "64 rejected/matched repeated-slot pairs", "passed", repeatedResult);
		proof.translatorState = AWC_RussianText.DiagnosticState();
		AWC_RussianPattern direct = new AWC_RussianPattern("PAGE %1 OF %2", "СТРАНИЦА %1 ИЗ %2");
		string directText;
		bool directMatch = direct.Match("PAGE 2 OF 9", directText);
		proof.directPatternState = string.Format("match=%1 parts=%2 slots=%3 output=%4 text=%5", directMatch, direct.literals.Count(), direct.slots.Count(), direct.output.Count(), directText);
		string tracedText;
		bool tracedMatch = direct.Match("PAGE 2 OF 9", tracedText, 0, true);
		proof.directPatternTrace = string.Format("tracedMatch=%1 ", tracedMatch) + direct.diagnosticTrace;
		Print("[AWC_RU_DIAG] " + proof.translatorState + " direct=" + proof.directPatternState);
		Print("[AWC_RU_TRACE] " + proof.directPatternTrace);
		if (!proof.SaveToFile("$profile:AWC-localization-proof.json")) { Print("[AWC_RU] FAIL: proof write failed", LogLevel.ERROR); return; }
		if (proof.passed) Print("[AWC_RU] PASS: native OR rendered text, dynamic placeholders, paragraph, notification and requested StringTables");
		else Print("[AWC_RU] FAIL: actual native text differs; see AWC-localization-proof.json", LogLevel.ERROR);
	}
}
modded class AROR_GameFlowComponent
{
	override void OnPostInit(IEntity owner)
	{
		AWC_RussianText.ResetForWorld();
		super.OnPostInit(owner);
		if (GetGame().InPlayMode()) GetGame().GetCallqueue().CallLater(AWC_LocalizationSmoke.Run, 1000, false);
	}
}
