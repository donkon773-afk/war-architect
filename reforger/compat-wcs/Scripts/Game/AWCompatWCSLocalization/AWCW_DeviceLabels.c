// Preserve the exact stock container annotations on every ACE screen extension.
[BaseContainerProps(), SCR_BaseContainerCustomTitleEnum(ACE_EGadgetScreenID, "m_eID")]
modded class ACE_Weather_IKestrelDataScreen
{
	override void OnOpen(Widget root)
	{
		super.OnOpen(root);
		Widget display = root.FindAnyWidget("DisplayData");
		if (!display) return;
		AWCW_RussianText.Text(TextWidget.Cast(display.FindAnyWidget("Title")));
		AWCW_RussianText.Text(TextWidget.Cast(display.FindAnyWidget("Footer")));
	}
}
[BaseContainerProps(), SCR_BaseContainerCustomTitleEnum(ACE_EGadgetScreenID, "m_eID")]
modded class ACE_Weather_KestrelCompassScreen
{
	override void OnOpen(Widget root)
	{
		super.OnOpen(root);
		Widget display = root.FindAnyWidget("DisplayData");
		if (display) AWCW_RussianText.Text(TextWidget.Cast(display.FindAnyWidget("Footer")));
	}
}
[BaseContainerProps(), SCR_BaseContainerCustomTitleEnum(ACE_EGadgetScreenID, "m_eID")]
modded class ACE_Weather_KestrelDirModeScreen
{
	override void OnRefreshScreen()
	{
		super.OnRefreshScreen();
		AWCW_RussianText.Text(m_wMode);
	}
}
[BaseContainerProps(), SCR_BaseContainerCustomTitleEnum(ACE_EGadgetScreenID, "m_eID")]
modded class ACE_Weather_IKestrelRefHeadingScreen
{
	override void OnOpen(Widget root)
	{
		super.OnOpen(root);
		Widget display = root.FindAnyWidget("DisplayRefHeading");
		if (!display) return;
		AWCW_RussianText.Text(TextWidget.Cast(display.FindAnyWidget("Title")));
		Widget navigation = display.FindAnyWidget("Navigation");
		if (!navigation) return;
		AWCW_RussianText.Text(TextWidget.Cast(navigation.FindAnyWidget("Command")));
		AWCW_RussianText.Text(TextWidget.Cast(navigation.FindAnyWidget("Power")));
	}
}
[BaseContainerProps(), SCR_BaseContainerCustomTitleEnum(ACE_EGadgetScreenID, "m_eID")]
modded class ACE_Weather_KestrelRefHeadingAutoSetScreen
{
	override void OnOpen(Widget root) { super.OnOpen(root); AWCW_RussianText.Text(m_wInstructions); }
}
[BaseContainerProps(), SCR_BaseContainerCustomTitleEnum(ACE_EGadgetScreenID, "m_eID")]
modded class ACE_Weather_KestrelRefHeadingManualSetScreen
{
	override void OnOpen(Widget root) { super.OnOpen(root); AWCW_RussianText.Text(m_wInstructions); }
}
modded class WCS_Armament_TADSSightDisplay
{
	override void UpdateLimitIndicators(int sightAxes, int gunAxes, float timeSlice)
	{
		super.UpdateLimitIndicators(sightAxes, gunAxes, timeSlice);
		AWCW_RussianText.Text(m_wWeaponInhibit);
	}
	override protected string FormatAmmoCount(int count) { return "ВЫСТРЕЛОВ " + count.ToString(); }
}
