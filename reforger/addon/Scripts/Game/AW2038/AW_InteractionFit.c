// Display-only fit for translated interaction labels. Vanilla action rows
// (ActionMenuElement.layout) have a fixed 40 px height, a single unwrapped line
// and fonts 24/20; the "cannot perform" snack bar has a fixed 704 px
// background. Long Russian names and reasons overflowed both, so text drew
// over neighbouring rows or beyond its background. Action names, parameters
// and behaviour are untouched: only the font size and bar width change.
class AW_InteractionFit
{
	static const float ROW_MAX_WIDTH = 620;
	// A wrapped (two-line) row is taller than ~1.8 font sizes; one line is not.
	static const float ROW_MULTILINE = 1.8;
	static const float ROW_ONE_LINE = 1.4;
	static const int ROW_MIN_FONT = 14;
	static const float BAR_BASE_WIDTH = 704;
	static const float BAR_MAX_WIDTH = 1180;
	static const float BAR_CHROME = 56;
	static const int BAR_BASE_FONT = 18;
	static const int BAR_MIN_FONT = 14;

	// Pure size rule shared by the runtime and the isolated probe. Widths and
	// heights are TextWidget.GetTextSize reference units measured at font
	// 'current'; the result is the largest font <= base that fits the row.
	static int RowFont(int base, int current, float width, float height)
	{
		if (current <= 0 || width <= 0) return base;
		float widthAtBase = width * base / current;
		float heightAtBase = height * base / current;
		float scale = 1;
		if (widthAtBase > ROW_MAX_WIDTH) scale = ROW_MAX_WIDTH / widthAtBase;
		if (heightAtBase > base * ROW_MULTILINE) scale = Math.Min(scale, base * ROW_ONE_LINE / heightAtBase);
		float fitted = Math.Floor(base * scale);
		int font = fitted;
		if (font < ROW_MIN_FONT) font = ROW_MIN_FONT;
		if (font > base) font = base;
		return font;
	}
	// Plain strings only: a localisation key (#...) is resolved by the engine.
	static string SingleLine(string text)
	{
		if (text.IsEmpty() || text.StartsWith("#") || !text.Contains("\n")) return text;
		string line = text;
		line.Replace("\r", "");
		line.Replace("\n", " ");
		return line;
	}
}

modded class SCR_ActionMenuElementComponent
{
	protected int m_iAWFont;

	override bool Set(notnull BaseUserAction userAction, bool isSelected, bool isAvailable, SCR_ActionUIInfo actionUIInfo)
	{
		bool result = super.Set(userAction, isSelected, isAvailable, actionUIInfo);
		if (!result || !m_Widgets.m_wActionText) return result;
		int base = m_iFontSizeNotSelected;
		if (isSelected) base = m_iFontSizeSelected;
		AWFit(base);
		return result;
	}
	protected void AWFit(int base)
	{
		// The text itself is never rewritten here: vanilla formats it with
		// ActionNameParams, so only the font size adapts (also for 2 lines).
		// Metrics come from the previous layout pass, at the font applied then.
		float tw, th, cw, ch;
		m_Widgets.m_wActionText.GetTextSize(tw, th);
		if (m_Widgets.m_wActionContext && m_Widgets.m_wActionContext.IsVisible()) m_Widgets.m_wActionContext.GetTextSize(cw, ch);
		int current = m_iAWFont;
		if (current <= 0) current = base;
		int font = AW_InteractionFit.RowFont(base, current, tw + cw, Math.Max(th, ch));
		m_iAWFont = font;
		if (font != base)
		{
			m_Widgets.m_wActionText.SetExactFontSize(font);
			if (m_Widgets.m_wActionContext) m_Widgets.m_wActionContext.SetExactFontSize(font);
		}
	}
	// Probe hooks for the isolated fixture: the same text/font steps as Set().
	void AWProbeSet(string text, bool selected)
	{
		int base = m_iFontSizeNotSelected;
		if (selected) base = m_iFontSizeSelected;
		m_Widgets.m_wActionText.SetText(text);
		m_Widgets.m_wActionText.SetExactFontSize(base);
		if (m_Widgets.m_wActionContext) { m_Widgets.m_wActionContext.SetText(""); m_Widgets.m_wActionContext.SetVisible(false); }
		AWFit(base);
	}
	void AWProbeSize(out float width, out float height) { m_Widgets.m_wActionText.GetTextSize(width, height); }
	int AWGetFont() { return m_iAWFont; }
}

modded class SCR_SnackBarController
{
	override void SetText(string text)
	{
		super.SetText(AW_InteractionFit.SingleLine(text));
		if (!m_Widgets.m_wSnackBarText || !m_Widgets.m_wSnackBarOverlay) return;
		m_Widgets.m_wSnackBarText.SetExactFontSize(AW_InteractionFit.BAR_BASE_FONT);
		FrameSlot.SetSizeX(m_Widgets.m_wSnackBarOverlay, AW_InteractionFit.BAR_BASE_WIDTH);
		// Text metrics exist only after the next layout pass.
		GetGame().GetCallqueue().Remove(AWFitBar);
		GetGame().GetCallqueue().CallLater(AWFitBar, 0, false);
	}
	protected void AWFitBar()
	{
		if (!m_Widgets || !m_Widgets.m_wSnackBarText || !m_Widgets.m_wSnackBarOverlay) return;
		float tw, th;
		m_Widgets.m_wSnackBarText.GetTextSize(tw, th);
		float needed = tw + AW_InteractionFit.BAR_CHROME;
		if (needed <= AW_InteractionFit.BAR_BASE_WIDTH) return;
		float width = Math.Min(needed, AW_InteractionFit.BAR_MAX_WIDTH);
		FrameSlot.SetSizeX(m_Widgets.m_wSnackBarOverlay, width);
		if (needed <= AW_InteractionFit.BAR_MAX_WIDTH) return;
		float fitted = Math.Floor(AW_InteractionFit.BAR_BASE_FONT * (AW_InteractionFit.BAR_MAX_WIDTH - AW_InteractionFit.BAR_CHROME) / tw);
		int font = fitted;
		if (font < AW_InteractionFit.BAR_MIN_FONT) font = AW_InteractionFit.BAR_MIN_FONT;
		m_Widgets.m_wSnackBarText.SetExactFontSize(font);
	}
	// Probe hook for the isolated fixture: geometry of the bar after fitting.
	void AWGetBarGeometry(out float textWidth, out float barWidth)
	{
		float th;
		m_Widgets.m_wSnackBarText.GetTextSize(textWidth, th);
		barWidth = FrameSlot.GetSizeX(m_Widgets.m_wSnackBarOverlay);
	}
}
