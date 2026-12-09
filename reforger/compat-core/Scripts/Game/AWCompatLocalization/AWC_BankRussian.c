// The original bank labels are painted into English textures. Replace only
// their presentation; balances, account identity and native click targets stay
// in AROR's original widgets. This overlay never receives mouse/key input.
class AWC_RussianBankSkin
{
	protected Widget m_Root;
	protected bool m_Transfer;
	protected float m_Scale = -1;
	protected ref array<Widget> m_Widgets = {};
	protected ref array<vector> m_Positions = {};
	protected ref array<vector> m_Sizes = {};
	protected ref array<int> m_FontSizes = {};
	void Init(Widget parent, bool transfer)
	{
		m_Transfer = transfer;
		m_Root = GetGame().GetWorkspace().CreateWidget(WidgetType.FrameWidgetTypeID, WidgetFlags.VISIBLE | WidgetFlags.IGNORE_CURSOR, null, -10, parent);
		if (!m_Root) return;
		m_Root.SetName("AWC_RussianBankSkin");
		Box(0, 0, 900, 1700, 0xFF0B1524);
		Box(60, 270, 780, 3, 0xFFFDB813);
		Label("БАНК СОПРОТИВЛЕНИЯ", 60, 135, 780, 90, 52, 0xFFFDB813);
		if (transfer)
		{
			Label("ПЕРЕВОД СРЕДСТВ", 60, 292, 780, 55, 32, 0xFFA8B4C4);
			Box(60, 1480, 370, 120, 0xFF26384F);
			Box(470, 1480, 370, 120, 0xFF365C57);
			Label("НАЗАД", 90, 1516, 310, 60, 36);
			Label("ПЕРЕВЕСТИ", 495, 1516, 320, 60, 36);
		}
		else
		{
			Box(60, 345, 780, 185, 0xFF152238);
			Label("ВЛАДЕЛЕЦ СЧЁТА", 100, 370, 700, 45, 28, 0xFFA8B4C4);
			Box(60, 555, 780, 245, 0xFF152238);
			Label("ЛИЧНЫЙ СЧЁТ", 100, 590, 700, 50, 32, 0xFFA8B4C4);
			Box(60, 885, 780, 245, 0xFF152238);
			Label("ФОНД СОПРОТИВЛЕНИЯ", 100, 920, 700, 50, 32, 0xFFA8B4C4);
			Label("Средства фонда используются для общих закупок и поддержки сопротивления.", 100, 1180, 700, 180, 32, 0xFFA8B4C4);
			Box(60, 1480, 780, 120, 0xFF365C57);
			Label("ПЕРЕВЕСТИ СРЕДСТВА", 110, 1516, 680, 60, 38);
		}
	}
	bool Ready() { return m_Root != null; }
	void Layout(float scale)
	{
		if (!m_Root || scale == m_Scale) return;
		m_Scale = scale;
		FrameSlot.SetSize(m_Root, 900 * scale, 1700 * scale);
		foreach (int i, Widget widget : m_Widgets)
		{
			FrameSlot.SetPos(widget, m_Positions[i][0] * scale, m_Positions[i][1] * scale);
			FrameSlot.SetSize(widget, m_Sizes[i][0] * scale, m_Sizes[i][1] * scale);
			TextWidget label = TextWidget.Cast(widget);
			if (label) label.SetExactFontSize(Math.Max(1, Math.Round(m_FontSizes[i] * scale)));
		}
	}
	protected Widget Add(WidgetType type, float x, float y, float width, float height, int color, int size = 0)
	{
		Widget widget = GetGame().GetWorkspace().CreateWidget(type, WidgetFlags.VISIBLE | WidgetFlags.BLEND | WidgetFlags.IGNORE_CURSOR, Color.FromInt(color), size > 0, m_Root);
		if (!widget) return null;
		m_Widgets.Insert(widget); m_Positions.Insert(Vector(x, y, 0)); m_Sizes.Insert(Vector(width, height, 0)); m_FontSizes.Insert(size);
		return widget;
	}
	protected void Box(float x, float y, float width, float height, int color)
	{
		Add(WidgetType.PanelWidgetTypeID, x, y, width, height, color);
	}
	protected void Label(string text, float x, float y, float width, float height, int size, int color = 0xFFF5F5F8)
	{
		TextWidget label = TextWidget.Cast(Add(WidgetType.TextWidgetTypeID, x, y, width, height, color, size));
		if (!label) return;
		label.SetFont("{3E7733BAC8C831F6}UI/Fonts/RobotoCondensed/RobotoCondensed_Regular.fnt");
		label.SetTextWrapping(true); label.SetText(text);
	}
}
modded class AROR_PhoneMenu
{
	protected ref AWC_RussianBankSkin m_AWCBankSkin;
	override protected void LayoutBank(float left, float top, float scale)
	{
		super.LayoutBank(left, top, scale);
		if (!m_AWCBankSkin)
		{
			m_AWCBankSkin = new AWC_RussianBankSkin(); m_AWCBankSkin.Init(m_wBankApp, false);
		}
		if (m_AWCBankSkin.Ready())
		{
			m_wBankBackground.SetVisible(false); m_AWCBankSkin.Layout(scale);
		}
	}
}
modded class AROR_BankTransferApp
{
	protected ref AWC_RussianBankSkin m_AWCTransferSkin;
	override void Layout(float left, float top, float scale)
	{
		super.Layout(left, top, scale);
		if (!m_AWCTransferSkin)
		{
			m_AWCTransferSkin = new AWC_RussianBankSkin(); m_AWCTransferSkin.Init(m_wRoot, true);
		}
		if (m_AWCTransferSkin.Ready())
		{
			m_wBackground.SetVisible(false); m_AWCTransferSkin.Layout(scale);
		}
	}
	override protected static string OptionName(int optionId)
	{
		if (optionId == RESISTANCE_SENTINEL) return "Фонд сопротивления";
		return super.OptionName(optionId);
	}
}
