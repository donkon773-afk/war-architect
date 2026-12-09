// Called only by an explicitly enabled core smoke test, through reflection.
// This adapter never depends on core/OR types and does not spawn game entities.
class AWCR_RadialLabelProbe : RHS_RadialMenuEntryPreviewComponent
{
	void Bind(TextWidget label) { m_wTextLabel = label; }
}
class AWCR_LocalizationProbe
{
	protected void Row(array<string> rows, string kind, string source, string expected, string actual)
	{
		rows.Insert(kind); rows.Insert(source); rows.Insert(expected); rows.Insert(actual);
	}
	array<string> Run(Widget parent)
	{
		ref array<string> rows = {};
		TextWidget text = TextWidget.Cast(GetGame().GetWorkspace().CreateWidget(WidgetType.TextWidgetTypeID, WidgetFlags.IGNORE_CURSOR, Color.White, 0, parent));
		AWCR_RadialLabelProbe radial = new AWCR_RadialLabelProbe(); radial.Bind(text);
		radial.SetName("Close Hatches (3)"); Row(rows, "RHS radial native label", "Close Hatches (3)", "Закрыть люки (3)", text.GetText());
		radial.SetName("Engine: OFF"); Row(rows, "RHS radial changed label", "Engine: OFF", "Двигатель: ВЫКЛ", text.GetText());
		radial.SetName("M1A1 TUSK"); Row(rows, "RHS model identity", "M1A1 TUSK", "M1A1 TUSK", text.GetText());
		RHS_BackMenuEntry back = new RHS_BackMenuEntry(null, null);
		Row(rows, "RHS back entry", "Back", "Назад", back.GetName());
		Row(rows, "RHS back description", "Go Back to Previous", "Вернуться к предыдущему меню", back.GetDescription());
		Widget root = GetGame().GetWorkspace().CreateWidget(WidgetType.FrameWidgetTypeID, WidgetFlags.IGNORE_CURSOR, null, 0, parent);
		FrameSlot.SetSize(root, 240, 30);
		RHS_BitmapStringWidgetComponent bitmap = new RHS_BitmapStringWidgetComponent();
		bitmap.m_sFontImageSet = "{A89407F647ADB65E}UI/layouts/GPS/DAGR/DAGRFontBitmap2.imageset";
		bitmap.m_sText = "NAV OFF"; bitmap.m_fSize = 14;
		root.AddHandler(bitmap);
		TextWidget caption = TextWidget.Cast(root.FindAnyWidget("AWCR_RussianCaption"));
		string actual = "missing native caption";
		if (caption) actual = caption.GetText();
		Row(rows, "DAGR native Cyrillic caption", "NAV OFF", "НАВ. ВЫКЛ.", actual);
		Row(rows, "DAGR raw state identity", "NAV OFF", "NAV OFF", bitmap.GetText());
		float width, height;
		if (caption) caption.GetTextSize(width, height);
		string font = "missing glyph metrics";
		if (width > 0 && height > 0) font = "rendered";
		Row(rows, "DAGR native font metrics", "Cyrillic", "rendered", font);
		bitmap.SetText("UNKNOWN WP: 7-Eagle");
		caption = TextWidget.Cast(root.FindAnyWidget("AWCR_RussianCaption"));
		actual = "missing native caption"; if (caption) actual = caption.GetText();
		Row(rows, "DAGR dynamic label", "UNKNOWN WP: 7-Eagle", "ТОЧКА: 7-Eagle", actual);
		bitmap.SetText("15T XG 12345e");
		string renderer = "wrong renderer";
		if (!root.FindAnyWidget("AWCR_RussianCaption") && ImageWidget.Cast(root.GetChildren())) renderer = "original bitmap";
		Row(rows, "DAGR coordinate identity", "15T XG 12345e", "15T XG 12345e", bitmap.GetText());
		Row(rows, "DAGR original renderer", "coordinates", "original bitmap", renderer);
		root.RemoveFromHierarchy(); text.RemoveFromHierarchy();
		return rows;
	}
}
