modded class AROR_PhonePooledApp
{
	override protected static string Upper(string text)
	{
		// Shop popup headings and category tabs are uppercased before Text().
		// Translate at this earlier presentation seam so case does not erase a match.
		return AWC_RussianText.Upper(AWC_RussianText.Translate(text));
	}
	override protected void Text(float x, float y, float width, float height, float size, string content, Color color, bool bold = false)
	{
		super.Text(x, y, width, height, size, AWC_RussianText.Translate(content), color, bold);
	}
	override protected void Button(float x, float y, float width, float height, string label, string action, Color fill, Color labelColor, float size, bool centred = true, bool bold = true)
	{
		super.Button(x, y, width, height, AWC_RussianText.Translate(label), action, fill, labelColor, size, centred, bold);
	}
}

modded class AROR_HiCommApp
{
	override protected void TextRight(float right, float y, float size, string content, Color color)
	{
		// Measure the translated caption, then use the existing pooled Text seam.
		super.TextRight(right, y, size, AWC_RussianText.Translate(content), color);
	}
	override protected void Text(float x, float y, float width, float height, float size, string content, Color color, bool bold = false)
	{
		super.Text(x, y, width, height, size, AWC_RussianText.Translate(content), color, bold);
	}
	override protected void Button(float x, float y, float width, float height, string label, string action, int style, float size, bool centred = true)
	{
		super.Button(x, y, width, height, AWC_RussianText.Translate(label), action, style, size, centred);
	}
	override protected void AddMapLabel(string text, vector canvasPoint, Color color, float size)
	{
		super.AddMapLabel(AWC_RussianText.Translate(text), canvasPoint, color, size);
	}
}

modded class AROR_PhoneMenu
{
	override protected static void StyleText(TextWidget text, string content, bool bold)
	{
		super.StyleText(text, AWC_RussianText.Translate(content), bold);
	}
}

modded class AROR_BankTransferApp
{
	override protected static void StyleText(TextWidget text, string content, bool bold, int color)
	{
		super.StyleText(text, AWC_RussianText.Translate(content), bold, color);
	}
}

modded class AROR_Notification
{
	override string GetText() { return AWC_RussianText.Translate(AWC_RussianLocations.Notification(super.GetText())); }
	override string GetKicker() { return AWC_RussianText.Translate(super.GetKicker()); }
	override string GetDetail() { return AWC_RussianText.Translate(super.GetDetail()); }
	override string GetIntercept() { return AWC_RussianText.Translate(super.GetIntercept()); }
	override string GetEffect() { return AWC_RussianText.Translate(super.GetEffect()); }
}

modded class AROR_NotificationDisplay
{
	override void ShowHint(string text, notnull Color color, ResourceName icon, string sound)
	{
		super.ShowHint(AWC_RussianText.Translate(text), color, icon, sound);
	}
	override protected void ShowNext()
	{
		super.ShowNext();
		AWC_RussianText.Text(m_wHeadlineSource);
	}
}

modded class AROR_ThreatLabelSet
{
	override string GetLabel(AROR_EThreatScale scale, int level) { return AWC_RussianText.Translate(super.GetLabel(scale, level)); }
	override string GetLine(AROR_EThreatScale scale, int level) { return AWC_RussianText.Translate(super.GetLine(scale, level)); }
	override string GetHeading(AROR_EThreatScale scale) { return AWC_RussianText.Translate(super.GetHeading(scale)); }
	override string GetHeadingLine(AROR_EThreatScale scale) { return AWC_RussianText.Translate(super.GetHeadingLine(scale)); }
	override string GetChangeHeadline(AROR_EThreatScale scale, bool raised) { return AWC_RussianText.Translate(super.GetChangeHeadline(scale, raised)); }
	override string GetIntercept(AROR_EThreatScale scale, bool raised) { return AWC_RussianText.Translate(super.GetIntercept(scale, raised)); }
}

modded class AROR_LocationInfoPopup
{
	static void AWC_TranslateTitle(TextWidget title)
	{
		if (title) title.SetText(AWC_RussianText.Upper(AWC_RussianLocations.Display(title.GetText())));
	}
	override void Refresh()
	{
		super.Refresh();
		AWC_TranslateTitle(m_wTitle);
		AWC_RussianText.Text(m_wSubtitle);
		AWC_RussianText.Text(m_wControl);
		AWC_RussianText.Text(m_wControlLabel);
		AWC_RussianText.Text(m_wPopulationLabel);
		AWC_RussianText.Text(m_wSupportHeading);
		foreach (TextWidget label : m_aSupportLabels) AWC_RussianText.Text(label);
	}
}

modded class AROR_RebIntelControl
{
	override void SetText(string text) { super.SetText(AWC_RussianText.Translate(text)); }
}

modded class AROR_RebIntelApp
{
	override protected static void Style(RichTextWidget widget, string text, int color, bool bold)
	{
		super.Style(widget, AWC_RussianText.Translate(text), color, bold);
	}
	override protected void Refresh()
	{
		super.Refresh();
		AWC_RussianText.Text(m_wSubtitle);
	}
	override protected void RefreshCard(AROR_RebIntelCard card, AROR_ThreatLabelSet labels)
	{
		super.RefreshCard(card, labels);
		AWC_RussianText.Text(card.m_wLine);
		AWC_RussianText.Text(card.m_wEffect);
	}
}

modded class AROR_RebIntelHud
{
	override protected void Draw(int now)
	{
		super.Draw(now);
		AWC_RussianText.Text(m_wTitle);
		foreach (RichTextWidget name : m_aNames) AWC_RussianText.Text(name);
	}
}

modded class SCR_InventoryOpenedStorageArsenalUI
{
	override protected void AROR_AddButton(notnull Widget list, string label, int category, int type, bool isSelected, bool isType)
	{
		super.AROR_AddButton(list, AWC_RussianText.Translate(label), category, type, isSelected, isType);
	}
}
