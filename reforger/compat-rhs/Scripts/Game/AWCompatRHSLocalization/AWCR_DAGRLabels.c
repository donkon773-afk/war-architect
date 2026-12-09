// DAGR's atlas has no Cyrillic glyphs. Keep raw data/bitmap rendering intact for
// coordinates, user names and models; known UI captions use a native text child.
modded class RHS_BitmapStringWidgetComponent
{
	override void UpdateText(float sizeTemp)
	{
		string translated = AWCR_RussianText.Bitmap(m_sText);
		if (!m_sFontImageSet.Contains("DAGR") || translated == m_sText)
		{
			super.UpdateText(sizeTemp);
			return;
		}
		m_fSizeTemp = sizeTemp;
		while (m_wRoot.GetChildren()) m_wRoot.RemoveChild(m_wRoot.GetChildren());
		TextWidget label = TextWidget.Cast(GetGame().GetWorkspace().CreateWidget(WidgetType.TextWidgetTypeID, WidgetFlags.IGNORE_CURSOR | WidgetFlags.VISIBLE | WidgetFlags.BLEND | WidgetFlags.NOWRAP, Color.FromInt(m_iColor), 0, m_wRoot));
		if (!label) return;
		label.SetName("AWCR_RussianCaption");
		label.SetForceFont(true);
		label.SetFont("{EABA4FE9D014CCEF}UI/Fonts/RobotoCondensed/RobotoCondensed_Bold.fnt");
		label.SetMinFontSize(1);
		label.SetExactFontSize(Math.Max(sizeTemp, 1));
		label.SetText(translated);
		label.SetColorInt(m_iColor);
		float width, height;
		label.GetTextSize(width, height);
		float available = m_fWidth;
		if (m_fSize > 0) available *= sizeTemp / m_fSize;
		if (available > 0 && width > available)
		{
			label.SetExactFontSize(Math.Max(1, sizeTemp * available / width));
			label.GetTextSize(width, height);
		}
		FrameSlot.SetPos(label, 0, 0);
		FrameSlot.SetSize(label, Math.Max(width, 1), Math.Max(height, sizeTemp));
	}
}
