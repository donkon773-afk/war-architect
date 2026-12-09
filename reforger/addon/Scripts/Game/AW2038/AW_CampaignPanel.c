// Use the native menu stack while the panel is open so gameplay input is not
// processed alongside UI input. The proxy's ordinary dialog callback is empty.
class AW_PanelDialogCallbacks : SCR_ConfigurableDialogUi
{
	AW_CampaignPanel panel;
	override void OnMenuClose() { if (panel) panel.OnNativeMenuClosed(); }
}

class AW_PanelLabel
{
	Widget clip;
	TextWidget text;
	int size;
	int minSize;
}

// Vanilla SCR_PlayerController.UpdateControls() disables character input only
// for menus (IsAnyMenuOpen), not for dialogs. The panel lives on the dialog
// stack, so it holds the character controller's own view/weapon/movement locks
// while open and restores the exact previous values when it closes.
class AW_CampaignPanel : ScriptedWidgetEventHandler
{
	static AW_CampaignPanel s_Open;
	// Test-only override of the layout scale (0 = automatic fit to the screen).
	static float s_TestScale;
	AW_CampaignSession owner;
	protected Widget m_Root;
	protected SCR_ConfigurableDialogUiProxy m_Menu;
	protected ref AW_PanelDialogCallbacks m_MenuCallbacks;
	protected int m_Tab;
	protected int m_Page;
	protected int m_Filter;
	protected float m_Scale = 1;
	protected int m_FitPasses;
	protected string m_LastReport;
	protected ref array<ref AW_PanelLabel> m_Labels = {};
	protected ref map<string, Widget> m_Plates = new map<string, Widget>();
	protected ref map<string, int> m_PlateColors = new map<string, int>();
	protected SCR_CharacterControllerComponent m_HeldController;
	protected bool m_PrevView;
	protected bool m_PrevWeapon;
	protected bool m_PrevMovement;
	protected int m_HoldTicks;
	protected ref array<string> m_Categories = {"all", "infantry", "cars", "logistics", "armor", "artillery", "mlrs", "air_defence", "static", "helicopters", "planes", "uav", "building", "camp"};
	protected ref array<string> m_CategoryNames = {"Все", "Пехота", "Автомобили", "Снабжение", "Бронетехника", "Артиллерия", "РСЗО", "ПВО и РЛС", "Стационарное", "Вертолёты", "Самолёты", "БПЛА", "Постройки", "Лагеря"};
	// Full-screen layout grid in reference units (see FitScale/FitWidth).
	static const float DESIGN_H = 900;
	static const float MIN_DESIGN_W = 1280;
	static const float MAX_DESIGN_W = 2200;
	static const float SCREEN_GAP = 16;
	static const float MARGIN = 48;
	static const float BUTTON_H = 54;
	static const float ACTION_W = 230;
	static const float ROW_H = 150;
	static const float CONTENT_Y = 300;
	static const int PAGE_SIZE = 3;
	protected float m_W = 1280;

	static bool IsAnyOpen() { return s_Open && s_Open.m_Root && s_Open.m_Menu && s_Open.m_Menu.IsOpen(); }
	bool IsOpen() { return m_Root != null; }
	string GetLastReport() { return m_LastReport; }
	void Toggle() { if (m_Root) Close(); else Open(); }
	void Open()
	{
		if (m_Root || !owner || !GetGame().GetWorkspace()) return;
		if (GetGame().GetMenuManager().IsAnyDialogOpen()) return;
		m_Menu = SCR_ConfigurableDialogUiProxy.Cast(GetGame().GetMenuManager().OpenDialog(ChimeraMenuPreset.ConfigurableDialog));
		if (!m_Menu) return;
		m_MenuCallbacks = new AW_PanelDialogCallbacks();
		m_MenuCallbacks.panel = this;
		m_Menu.Init(m_MenuCallbacks);
		m_Menu.SetActionContext("MenuContext");
		Draw();
		if (!m_Root) { Close(); return; }
		s_Open = this;
		HoldControls();
		GetGame().GetCallqueue().CallLater(UpdateInput, 16, true);
		GetGame().GetInputManager().AddActionListener("MenuBack", EActionTrigger.DOWN, OnMenuBack);
		Print("[AW2038] Campaign panel opened");
	}
	protected string m_CloseReason;
	protected void OnMenuBack() { m_CloseReason = "Esc (MenuBack)"; Close(); }
	void Close()
	{
		if (m_Root)
		{
			if (m_CloseReason.IsEmpty()) m_CloseReason = "panel";
			Print("[AW2038] Campaign panel closed: " + m_CloseReason);
		}
		m_CloseReason = "";
		if (GetGame())
		{
			GetGame().GetCallqueue().Remove(UpdateInput);
			GetGame().GetCallqueue().Remove(FitTexts);
			GetGame().GetInputManager().RemoveActionListener("MenuBack", EActionTrigger.DOWN, OnMenuBack);
		}
		ReleaseControls();
		if (s_Open == this) s_Open = null;
		DestroyWidgets();
		if (m_MenuCallbacks) m_MenuCallbacks.panel = null;
		if (m_Menu) { GetGame().GetMenuManager().CloseMenu(m_Menu); m_Menu = null; }
		m_MenuCallbacks = null;
	}
	void OnNativeMenuClosed() { m_Menu = null; m_CloseReason = "native dialog closed"; Close(); }
	protected void DestroyWidgets()
	{
		m_Labels.Clear();
		m_Plates.Clear();
		m_PlateColors.Clear();
		if (!m_Root) return;
		GetGame().GetWorkspace().RemoveModal(m_Root);
		m_Root.RemoveFromHierarchy();
		m_Root = null;
	}
	protected static SCR_CharacterControllerComponent LocalController()
	{
		PlayerController player = GetGame().GetPlayerController();
		if (!player) return null;
		ChimeraCharacter character = ChimeraCharacter.Cast(player.GetControlledEntity());
		if (!character) return null;
		return SCR_CharacterControllerComponent.Cast(character.GetCharacterController());
	}
	protected void HoldControls()
	{
		SCR_CharacterControllerComponent controller = LocalController();
		if (controller != m_HeldController)
		{
			ReleaseControls();
			if (!controller) return;
			m_HeldController = controller;
			m_PrevView = controller.GetDisableViewControls();
			m_PrevWeapon = controller.GetDisableWeaponControls();
			m_PrevMovement = controller.GetDisableMovementControls();
		}
		if (!m_HeldController) return;
		m_HeldController.SetDisableViewControls(true);
		m_HeldController.SetDisableWeaponControls(true);
		m_HeldController.SetDisableMovementControls(true);
	}
	protected void ReleaseControls()
	{
		if (!m_HeldController) return;
		// A vanilla menu opened above the dialog owns the lock until it closes.
		if (!GetGame().GetMenuManager().IsAnyMenuOpen())
		{
			m_HeldController.SetDisableViewControls(m_PrevView);
			m_HeldController.SetDisableWeaponControls(m_PrevWeapon);
			m_HeldController.SetDisableMovementControls(m_PrevMovement);
		}
		m_HeldController = null;
	}
	protected void UpdateInput()
	{
		if (!m_Root) return;
		if (!m_Menu || !m_Menu.IsOpen()) { m_CloseReason = "dialog no longer open"; Close(); return; }
		GetGame().GetInputManager().ActivateContext("MenuContext", 2);
		HoldControls();
		m_HoldTicks++;
	}
	void Refresh() { if (m_Root) { DestroyWidgets(); Draw(); } }
	// Called only by the existing opt-in isolated runtime fixture.
	bool VerifyRussianUI()
	{
		if (!m_Root || !HasText(m_Root, "Расколотый рубеж — 2038")) return false;
		ShowTab(1);
		bool passed = HasText(m_Root, "Категория: Все");
		// The supply tab lists available entries first, in catalogue order.
		if (owner.view)
		{
			foreach (AW_CatalogItem first : owner.view.catalog)
			{
				if (!first.available) continue;
				passed = passed && HasText(m_Root, AW_RussianText.Catalog(first.name));
				break;
			}
		}
		ShowTab(0);
		return passed && HasText(m_Root, "Операции");
	}
	// The character controller must report every gameplay lock while the dialog
	// is the active menu; MenuContext alone does not stop CharacterContext.
	bool VerifyMenuCaptureAndGeometry()
	{
		if (!m_Root || !m_Menu || !m_Menu.IsOpen() || !GetGame().GetMenuManager().IsAnyDialogOpen()) { m_LastReport = "dialog not open"; return false; }
		if (!GetGame().GetInputManager().IsContextActive("MenuContext")) { m_LastReport = "MenuContext inactive"; return false; }
		SCR_CharacterControllerComponent controller = LocalController();
		if (!controller || !controller.GetDisableViewControls() || !controller.GetDisableWeaponControls() || !controller.GetDisableMovementControls())
		{
			m_LastReport = "character view/weapon/movement not locked";
			if (controller) m_LastReport += " view=" + controller.GetDisableViewControls().ToString() + " weapon=" + controller.GetDisableWeaponControls().ToString() + " move=" + controller.GetDisableMovementControls().ToString();
			m_LastReport += " held=" + (controller == m_HeldController).ToString() + " ticks=" + m_HoldTicks.ToString() + " open=" + (s_Open == this).ToString();
			return false;
		}
		return VerifyLayout();
	}
	// Real screen geometry: the panel fits on screen, buttons stay inside the
	// panel without overlapping each other, and every label fits its frame.
	bool VerifyLayout()
	{
		m_LastReport = "";
		if (!m_Root) { m_LastReport = "no root"; return false; }
		WorkspaceWidget workspace = GetGame().GetWorkspace();
		float sw = workspace.GetWidth();
		float sh = workspace.GetHeight();
		float rx, ry, rw, rh;
		m_Root.GetScreenPos(rx, ry); m_Root.GetScreenSize(rw, rh);
		if (rw <= 0 || rh <= 0 || rx < -1 || ry < -1 || rx + rw > sw + 1 || ry + rh > sh + 1)
			m_LastReport += "panel off screen " + rx.ToString() + "," + ry.ToString() + " " + rw.ToString() + "x" + rh.ToString() + " of " + sw.ToString() + "x" + sh.ToString() + "; ";
		array<Widget> buttons = {};
		Widget child = m_Root.GetChildren();
		while (child)
		{
			if (ButtonWidget.Cast(child)) buttons.Insert(child);
			child = child.GetSibling();
		}
		foreach (int i, Widget a : buttons)
		{
			float ax, ay, aw, ah;
			a.GetScreenPos(ax, ay); a.GetScreenSize(aw, ah);
			if (aw <= 0 || ah <= 0 || ax < rx - 1 || ay < ry - 1 || ax + aw > rx + rw + 1 || ay + ah > ry + rh + 1) m_LastReport += "button outside " + a.GetName() + "; ";
			for (int j = i + 1; j < buttons.Count(); j++)
			{
				float bx, by, bw, bh;
				buttons[j].GetScreenPos(bx, by); buttons[j].GetScreenSize(bw, bh);
				if (ax + 1 < bx + bw && bx + 1 < ax + aw && ay + 1 < by + bh && by + 1 < ay + ah) m_LastReport += "overlap " + a.GetName() + "/" + buttons[j].GetName() + "; ";
			}
		}
		int overflow;
		foreach (AW_PanelLabel label : m_Labels)
		{
			if (Overflows(label))
			{
				overflow++;
				string shown = label.text.GetText();
				if (shown.Length() > 40) shown = shown.Substring(0, 40);
				if (overflow <= 3) m_LastReport += "text overflow '" + shown + "'; ";
			}
		}
		return m_LastReport.IsEmpty();
	}
	// TextWidget.GetTextSize reports reference units (vanilla SCR_GearShiftInfo
	// uses it as a font size); screen sizes are physical pixels.
	protected static bool Overflows(AW_PanelLabel label)
	{
		if (!label || !label.text || !label.clip) return false;
		float tw, th, cw, ch;
		label.text.GetTextSize(tw, th);
		label.clip.GetScreenSize(cw, ch);
		WorkspaceWidget workspace = GetGame().GetWorkspace();
		return th > workspace.DPIUnscale(ch) + 1 || tw > workspace.DPIUnscale(cw) + 1;
	}
	string DescribeTextMetrics()
	{
		string result;
		foreach (int i, AW_PanelLabel label : m_Labels)
		{
			if (i > 2) break;
			float tw, th, cw, ch;
			label.text.GetTextSize(tw, th); label.clip.GetScreenSize(cw, ch);
			result += label.size.ToString() + "px text=" + tw.ToString() + "x" + th.ToString() + " clip=" + cw.ToString() + "x" + ch.ToString() + "; ";
		}
		return result + "dpi=" + GetGame().GetWorkspace().DPIScale(1).ToString();
	}
	// Shrink fonts until each label fits its bounded frame (a few frames, since
	// text metrics are available only after layout).
	protected void FitTexts()
	{
		if (!m_Root) return;
		bool changed;
		foreach (AW_PanelLabel label : m_Labels)
		{
			if (label.size <= label.minSize || !Overflows(label)) continue;
			label.size--;
			label.text.SetExactFontSize(label.size);
			changed = true;
		}
		m_FitPasses++;
		if (changed && m_FitPasses < 12) GetGame().GetCallqueue().CallLater(FitTexts, 0, false);
	}
	protected static bool HasText(Widget widget, string expected)
	{
		TextWidget label = TextWidget.Cast(widget);
		if (label && label.GetText() == expected) return true;
		Widget child = widget.GetChildren();
		while (child)
		{
			if (HasText(child, expected)) return true;
			child = child.GetSibling();
		}
		return false;
	}
	void ShowTab(int tab)
	{
		if (tab < 0 || tab > 3) return;
		m_Tab = tab; m_Page = 0;
		Refresh();
	}
	// Distinguishes catalogue entries that share a display name (paint variants).
	static string VariantLabel(string prefab)
	{
		string stem = prefab;
		int slash = stem.LastIndexOf("/");
		if (slash >= 0) stem = stem.Substring(slash + 1, stem.Length() - slash - 1);
		stem.Replace(".et", "");
		array<string> tokens = {};
		stem.Split("_", tokens, true);
		array<string> keys = {"Tan", "MERDC", "Woodland", "Olive", "OD", "Black", "Desert", "Cage", "Covered", "Camo", "Long", "Conflict", "S"};
		array<string> names = {"песочный", "камуфляж MERDC", "лесной камуфляж", "оливковый", "оливковый", "чёрный", "пустынный", "с решётками", "с тентом", "камуфляж", "удлинённый", "Conflict", "вариант S"};
		string result;
		foreach (string token : tokens)
		{
			int index = keys.Find(token);
			if (index < 0) continue;
			if (!result.IsEmpty()) result += ", ";
			result += names[index];
		}
		if (result.IsEmpty()) result = "базовый";
		return result;
	}
	protected Widget Box(WidgetType type, string name, float x, float y, float width, float height, int color, Widget parent, bool passive = false)
	{
		WidgetFlags flags = WidgetFlags.VISIBLE | WidgetFlags.BLEND;
		if (passive) flags = flags | WidgetFlags.IGNORE_CURSOR;
		// A script-created PanelWidget has no style and draws nothing (seen on
		// native screenshots); an untextured stretched ImageWidget is a solid fill.
		if (type == WidgetType.PanelWidgetTypeID) { type = WidgetType.ImageWidgetTypeID; flags = flags | WidgetFlags.STRETCH; }
		// Untextured image fills are shaded in linear space (an sRGB #182632 showed
		// as #5D7383 on native screenshots): convert the sRGB palette like vanilla.
		Color tint = Color.FromInt(color);
		if (type == WidgetType.ImageWidgetTypeID) tint = Color.FromIntSRGB(color);
		Widget widget = GetGame().GetWorkspace().CreateWidget(type, flags, tint, 0, parent);
		if (!widget) return null;
		widget.SetName(name);
		FrameSlot.SetPos(widget, x * m_Scale, y * m_Scale);
		FrameSlot.SetSize(widget, width * m_Scale, height * m_Scale);
		return widget;
	}
	static const ResourceName TEXT_LEFT = "{1B5FAEB09B020DB1}UI/layouts/AW2038/AW_TextLeft.layout";
	static const ResourceName TEXT_CENTER = "{5BFDCA50E801CA2E}UI/layouts/AW2038/AW_TextCenter.layout";
	protected void Label(string value, float x, float y, float width, float height, int size = 18, int color = 0xFFE8EDF2, Widget parent = null, bool centered = false)
	{
		if (!parent) parent = m_Root;
		Widget clip = Box(WidgetType.FrameWidgetTypeID, "", x, y, width, height, 0xFFFFFFFF, parent, true);
		if (!clip) return;
		clip.SetFlags(WidgetFlags.CLIPCHILDREN);
		// Text alignment and wrapping exist only as layout properties.
		ResourceName layout = TEXT_LEFT;
		if (centered) layout = TEXT_CENTER;
		TextWidget label = TextWidget.Cast(GetGame().GetWorkspace().CreateWidgets(layout, clip));
		if (!label) return;
		label.SetFlags(WidgetFlags.IGNORE_CURSOR);
		label.SetColor(Color.FromInt(color));
		FrameSlot.SetPos(label, 0, 0);
		FrameSlot.SetSize(label, width * m_Scale, height * m_Scale);
		AW_PanelLabel entry = new AW_PanelLabel();
		entry.clip = clip; entry.text = label;
		// Font sizes are reference units and scale with the panel, so a panel
		// shrunk for a large interface scale keeps the same physical text size.
		float scaled = Math.Round(size * m_Scale);
		entry.size = scaled;
		if (entry.size < 6) entry.size = 6;
		float smallest = Math.Round(entry.size * 0.7);
		entry.minSize = smallest;
		if (entry.minSize < 5) entry.minSize = 5;
		label.SetTextWrapping(true);
		label.SetExactFontSize(entry.size);
		label.SetText(AW_RussianText.Display(value));
		m_Labels.Insert(entry);
	}
	protected void Button(string id, string text, float x, float y, float width, bool enabled = true, int color = 0xFF354A5C)
	{
		// Visible plate (solid image), transparent click target, centred caption.
		if (!enabled) color = 0xFF27313A;
		Widget plate = Box(WidgetType.PanelWidgetTypeID, "plate:" + id, x, y, width, BUTTON_H, color, m_Root, true);
		Widget button = Box(WidgetType.ButtonWidgetTypeID, id, x, y, width, BUTTON_H, 0x00000000, m_Root);
		if (!button) return;
		button.SetEnabled(enabled);
		if (plate) { m_Plates.Set(id, plate); m_PlateColors.Set(id, color); }
		int textColor = 0xFFF3F5F7;
		if (!enabled) textColor = 0xFF7C8A96;
		// Button children use ButtonWidgetSlot, not FrameSlot. The passive sibling
		// label keeps the frame layout and passes pointer events to this button.
		Label(text, x + 10, y + 8, width - 20, BUTTON_H - 16, 21, textColor, m_Root, true);
	}
	// Full-screen layout: the panel height is DESIGN_H reference units scaled
	// to the screen; its width is the whole remaining screen width (capped for
	// very wide monitors), so long Russian texts get the full line length.
	protected float FitScale(WorkspaceWidget workspace)
	{
		if (s_TestScale > 0) return s_TestScale;
		float availableW = workspace.DPIUnscale(workspace.GetWidth()) - 2 * SCREEN_GAP;
		float availableH = workspace.DPIUnscale(workspace.GetHeight()) - 2 * SCREEN_GAP;
		return Math.Clamp(Math.Min(availableH / DESIGN_H, availableW / MIN_DESIGN_W), 0.45, 1.3);
	}
	protected float FitWidth(WorkspaceWidget workspace)
	{
		float availableW = workspace.DPIUnscale(workspace.GetWidth()) - 2 * SCREEN_GAP;
		return Math.Clamp(availableW / m_Scale, MIN_DESIGN_W, MAX_DESIGN_W);
	}
	// Right edge helpers: x of a control of the given width aligned to the right.
	protected float Right(float width) { return m_W - MARGIN - width; }
	protected float TextWidth() { return m_W - 2 * MARGIN - ACTION_W - 40; }
	protected void Draw()
	{
		WorkspaceWidget workspace = GetGame().GetWorkspace();
		m_Scale = FitScale(workspace);
		m_W = FitWidth(workspace);
		if (s_TestScale > 0) m_W = MIN_DESIGN_W;
		m_Labels.Clear();
		m_Root = workspace.CreateWidget(WidgetType.FrameWidgetTypeID, WidgetFlags.VISIBLE, null, 1000);
		if (!m_Root) return;
		FrameSlot.SetAnchor(m_Root, 0.5, 0.5);
		FrameSlot.SetAlignment(m_Root, 0.5, 0.5);
		FrameSlot.SetSize(m_Root, m_W * m_Scale, DESIGN_H * m_Scale);
		Box(WidgetType.PanelWidgetTypeID, "Background", 0, 0, m_W, DESIGN_H, 0xF0111B24, m_Root, true);
		Box(WidgetType.PanelWidgetTypeID, "Header", 0, 0, m_W, 124, 0xFF1A2B38, m_Root, true);
		Box(WidgetType.PanelWidgetTypeID, "Footer", 0, DESIGN_H - 70, m_W, 70, 0xFF16232E, m_Root, true);
		Label("Fractured Frontier 2038", MARGIN, 20, m_W - 2 * MARGIN - 420, 46, 36);
		Button("refresh", "Обновить", Right(380), 30, 180, !owner.IsBusy());
		Button("close", "Закрыть", Right(180), 30, 180);
		string status = "Устанавливается связь со штабом…";
		int statusColor = 0xFFB8CBD8;
		if (owner.view)
		{
			AW_CampaignView state = owner.view.state;
			status = AW_RussianText.Display(state.mapTitle) + "    |    Сержант ССО    |    Снабжение: " + state.supplies.ToString() + "    |    Угроза: " + state.awareness.ToString();
			if (owner.IsOffline())
			{
				// The notice replaces the rank text, not the numbers.
				status = "НЕТ СВЯЗИ СО ШТАБОМ (данные устарели)    |    Снабжение: " + state.supplies.ToString() + "    |    Угроза: " + state.awareness.ToString();
				statusColor = 0xFFE8B04A;
			}
		}
		Label(status, MARGIN, 76, m_W - 2 * MARGIN - 420, 32, 21, statusColor);
		float tabX = MARGIN;
		// Four tabs share the row with the right-aligned save button and a gap.
		float tabW = Math.Min(230, (m_W - 2 * MARGIN - 240 - 32 - 3 * 16) / 4);
		array<string> tabNames = {"Операции", "Снабжение", "База и лагеря", "Связь"};
		foreach (int i, string tabName : tabNames)
		{
			int tabColor = 0xFF354A5C;
			if (i == m_Tab) tabColor = 0xFF2F6E9E;
			Button("tab:" + i.ToString(), tabName, tabX, 148, tabW, true, tabColor);
			tabX += tabW + 16;
		}
		Button("save", "Сохранить мир", Right(240), 148, 240, !owner.IsBusy() && owner.view != null);
		if (!owner.view)
		{
			Label("Штаб пока недоступен. Запустите мост кампании, затем нажмите «Обновить». Отряд остаётся в игровом мире.", MARGIN, 250, m_W - 2 * MARGIN, 140, 26);
		}
		else if (m_Tab == 0) DrawOperations();
		else if (m_Tab == 1) DrawCatalog();
		else if (m_Tab == 2) DrawBuilding();
		else DrawBriefing();
		Label("Панель: /aw в чате, закрыть — Esc. Пока панель открыта, персонаж не двигается и не стреляет.", MARGIN, DESIGN_H - 50, m_W - 2 * MARGIN, 32, 19, 0xFFB8CBD8);
		m_Root.AddHandler(this);
		workspace.AddModal(m_Root, null);
		m_FitPasses = 0;
		GetGame().GetCallqueue().Remove(FitTexts);
		GetGame().GetCallqueue().CallLater(FitTexts, 0, false);
	}
	protected void DrawOperations()
	{
		array<ref AW_OperationView> items = {};
		foreach (AW_OperationView operation : owner.view.operations)
			if (operation.available || operation.selected) items.Insert(operation);
		Label("Выберите основную или побочную задачу. Награда выдаётся после выполнения.", MARGIN, 226, m_W - 2 * MARGIN, 34, 21, 0xFFB8CBD8);
		int start = m_Page * PAGE_SIZE;
		for (int i = start; i < Math.Min(start + PAGE_SIZE, items.Count()); i++)
		{
			AW_OperationView item = items[i];
			float y = CONTENT_Y + (i - start) * ROW_H;
			string tag = "Побочная";
			if (item.kind == "main") tag = "Сюжетная";
			if (item.selected) tag = "Выполняется";
			Box(WidgetType.PanelWidgetTypeID, "", MARGIN - 12, y - 10, m_W - 2 * MARGIN + 24, ROW_H - 16, 0x30314A5E, m_Root, true);
			Label(item.title, MARGIN, y, TextWidth(), 36, 27);
			Label(tag + " · " + item.reward.ToString() + " снабжения. " + item.description, MARGIN, y + 44, TextWidth(), 72, 20, 0xFFB8CBD8);
			Button("op:" + item.id, "Принять", Right(ACTION_W), y + 30, ACTION_W, !owner.IsBusy() && !item.selected && owner.view.state.activeOperationId.IsEmpty());
		}
		if (items.IsEmpty()) Label("Доступных задач сейчас нет. Обновите сводку штаба.", MARGIN, CONTENT_Y, m_W - 2 * MARGIN, 60, 24);
		Paging(items.Count());
	}
	protected void DrawCatalog()
	{
		Button("filter", "Категория: " + m_CategoryNames[m_Filter], MARGIN, 222, 460);
		Label("Стоимость указана в очках снабжения.", MARGIN + 500, 236, m_W - 2 * MARGIN - 500, 32, 21, 0xFFB8CBD8);
		// Available entries first; the original order is kept inside each group.
		array<ref AW_CatalogItem> items = {};
		for (int pass = 0; pass < 2; pass++)
			foreach (AW_CatalogItem item : owner.view.catalog)
				if ((m_Filter == 0 || item.category == m_Categories[m_Filter]) && item.available == (pass == 0)) items.Insert(item);
		map<string, int> nameCount = new map<string, int>();
		foreach (AW_CatalogItem counted : items)
		{
			int seen;
			nameCount.Find(counted.name, seen);
			nameCount.Set(counted.name, seen + 1);
		}
		int start = m_Page * PAGE_SIZE;
		for (int i = start; i < Math.Min(start + PAGE_SIZE, items.Count()); i++)
		{
			AW_CatalogItem asset = items[i];
			float y = CONTENT_Y + (i - start) * ROW_H;
			Box(WidgetType.PanelWidgetTypeID, "", MARGIN - 12, y - 10, m_W - 2 * MARGIN + 24, ROW_H - 16, 0x30314A5E, m_Root, true);
			Label(AW_RussianText.Catalog(asset.name), MARGIN, y, TextWidth(), 36, 27);
			int catIndex = m_Categories.Find(asset.category);
			string categoryName = asset.category;
			if (catIndex >= 0) categoryName = m_CategoryNames[catIndex];
			string hint = AW_RussianText.Faction(asset.factionId) + "  ·  " + categoryName + "  ·  " + asset.cost.ToString() + " снабжения";
			int sameName;
			nameCount.Find(asset.name, sameName);
			if (sameName > 1) hint += "  ·  " + VariantLabel(asset.prefab);
			if (!asset.available) hint += "  ·  пока недоступно";
			Label(hint, MARGIN, y + 46, TextWidth(), 60, 21, 0xFFB8CBD8);
			Button("buy:" + asset.id, "Запросить", Right(ACTION_W), y + 30, ACTION_W, asset.available && !owner.IsBusy());
		}
		if (items.IsEmpty()) Label("В этой категории пока нет доступных ресурсов союзных фракций.", MARGIN, CONTENT_Y, m_W - 2 * MARGIN, 70, 24);
		Paging(items.Count());
	}
	protected void Paging(int total)
	{
		float y = DESIGN_H - 140;
		Button("prev", "Предыдущие", MARGIN, y, 240, m_Page > 0);
		Button("next", "Следующие", MARGIN + 256, y, 240, (m_Page + 1) * PAGE_SIZE < total);
		int pages = (total + PAGE_SIZE - 1) / PAGE_SIZE;
		if (pages < 1) pages = 1;
		Label("Страница " + (m_Page + 1).ToString() + " из " + pages.ToString(), MARGIN + 540, y + 13, 400, 32, 21);
	}
	protected void DrawBriefing()
	{
		float width = m_W - 2 * MARGIN;
		Label(owner.view.state.lore, MARGIN, 230, width, 190, 23);
		Label("Отряд", MARGIN, 440, 400, 40, 29);
		Label("Откройте чат и говорите обычными фразами: обсуждайте обстановку или отдавайте приказ. Приказ и разговор различает модель, выбранная в настройках ИИ.", MARGIN, 492, width, 100, 22);
		Label("Разговор рядом: /npc ваш текст. Для беседы нужен живой собеседник в пределах семи метров. В тестовом режиме моста ответы помечаются как тестовые, приказы не исполняются.", MARGIN, 606, width, 100, 22, 0xFFB8CBD8);
		if (AW_LivingWorld.s_Instance) Label(AW_LivingWorld.s_Instance.GetStatus(), MARGIN, 722, width, 40, 20, 0xFFB8CBD8);
	}
	protected void DrawBuilding()
	{
		Label("Постройки размещаются впереди вас, на свободном участке. Перемещение между лагерями доступно вне боя, из базы или другого лагеря.", MARGIN, 226, m_W - 2 * MARGIN, 34, 21, 0xFFB8CBD8);
		array<ref AW_CatalogItem> blueprints = {};
		foreach (AW_CatalogItem item : owner.view.catalog) if (item.id.StartsWith("BUILD_")) blueprints.Insert(item);
		array<ref AW_WorldTracked> camps = {};
		foreach (AW_WorldTracked camp : AW_WorldStore.s_Instance.objects) if (camp.data.kind == "camp" && camp.data.alive && camp.entity) camps.Insert(camp);
		int total = blueprints.Count() + camps.Count();
		int first = m_Page * PAGE_SIZE;
		for (int i = first; i < Math.Min(first + PAGE_SIZE, total); i++)
		{
			float y = CONTENT_Y + (i - first) * ROW_H;
			Box(WidgetType.PanelWidgetTypeID, "", MARGIN - 12, y - 10, m_W - 2 * MARGIN + 24, ROW_H - 16, 0x30314A5E, m_Root, true);
			if (i < blueprints.Count())
			{
				AW_CatalogItem asset = blueprints[i];
				Label(AW_RussianText.Catalog(asset.name), MARGIN, y, TextWidth(), 36, 27);
				Label(asset.cost.ToString() + " очков снабжения", MARGIN, y + 46, TextWidth(), 32, 21, 0xFFB8CBD8);
				Button("buy:" + asset.id, "Построить", Right(ACTION_W), y + 30, ACTION_W, asset.available && !owner.IsBusy());
			}
			else
			{
				AW_WorldTracked destination = camps[i - blueprints.Count()];
				Label(destination.data.name, MARGIN, y, TextWidth(), 36, 27);
				Button("travel:" + destination.data.id, "Переместиться", Right(ACTION_W), y + 30, ACTION_W, !owner.IsBusy());
			}
		}
		Paging(total);
	}
	override bool OnMouseEnter(Widget w, int x, int y)
	{
		Widget plate;
		if (w && w.IsEnabled() && m_Plates.Find(w.GetName(), plate) && plate) plate.SetColor(Color.FromIntSRGB(0xFF4E7FA6));
		return false;
	}
	override bool OnMouseLeave(Widget w, Widget enterW, int x, int y)
	{
		Widget plate;
		int color;
		if (w && m_Plates.Find(w.GetName(), plate) && plate && m_PlateColors.Find(w.GetName(), color)) plate.SetColor(Color.FromIntSRGB(color));
		return false;
	}
	override bool OnClick(Widget w, int x, int y, int button)
	{
		if (!w || !w.IsEnabled()) return true;
		string id = w.GetName();
		Print("[AW2038] Campaign panel click: " + id);
		if (id == "close") { Close(); return true; }
		if (id == "refresh") { owner.Refresh(); Refresh(); return true; }
		if (id == "save") { owner.SaveWorld(); return true; }
		if (id.StartsWith("travel:")) { owner.Travel(id.Substring(7, id.Length() - 7)); return true; }
		if (id == "prev") m_Page = Math.Max(0, m_Page - 1);
		else if (id == "next") m_Page++;
		else if (id == "filter") { m_Filter++; if (m_Filter >= m_Categories.Count()) m_Filter = 0; m_Page = 0; }
		else if (id.Length() > 4 && id.Substring(0, 4) == "tab:") { ShowTab(id.Substring(4, 1).ToInt()); return true; }
		else if (id.Length() > 3 && id.Substring(0, 3) == "op:") { owner.SelectOperation(id.Substring(3, id.Length() - 3)); return true; }
		else if (id.Length() > 4 && id.Substring(0, 4) == "buy:") { owner.Buy(id.Substring(4, id.Length() - 4)); return true; }
		else return false;
		Refresh();
		return true;
	}
	// Test hook: emulate a click through the same handler the pointer uses.
	bool Press(string id)
	{
		if (!m_Root) return false;
		Widget w = m_Root.FindAnyWidget(id);
		if (!w) return false;
		return OnClick(w, 0, 0, 0);
	}
}

// Vanilla SCR_BaseGameMode re-applies weapon/movement locks every frame from
// GetAllowControls() (SetLocalControls), which re-enabled firing and walking
// under the dialog. GetAllowControls() has no other consumer in the game or
// installed mods, so the open panel is folded into that per-frame decision.
modded class SCR_BaseGameMode
{
	override bool GetAllowControls()
	{
		return super.GetAllowControls() && !AW_CampaignPanel.IsAnyOpen();
	}
}
