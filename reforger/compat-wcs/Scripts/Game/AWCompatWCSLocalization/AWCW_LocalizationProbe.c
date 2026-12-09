// Optional native-render assertions. No core/OR compile-time dependency.
class AWCW_LocalizationProbe
{
	protected void Row(array<string> rows, string kind, string source, string expected, string actual)
	{
		rows.Insert(kind); rows.Insert(source); rows.Insert(expected); rows.Insert(actual);
	}
	array<string> Run(Widget parent)
	{
		ref array<string> rows = {};
		Resource resource = Resource.Load("{B70756E9489B011A}Prefabs/Items/Equipment/WeatherMeter/WeatherMeter_Kestrel4500/WeatherMeter_Kestrel4500.et");
		int validScreens;
		if (resource && resource.IsValid())
		{
			BaseContainer component = SCR_BaseContainerTools.FindComponentSource(resource, "ACE_Weather_KestrelGadgetComponent");
			if (component)
			{
				BaseContainerList screens = component.GetObjectArray("m_aScreenHandlers");
				if (screens) for (int i = 0; i < screens.Count(); i++)
				{
					Managed screen = BaseContainerTools.CreateInstanceFromContainer(screens[i]);
					if (screen) validScreens++;
				}
			}
		}
		Row(rows, "ACE native screen registration", "Kestrel prefab", "11", validScreens.ToString());
		Widget layout = GetGame().GetWorkspace().CreateWidgets("{C18AF5C57DAEB2E2}UI/layouts/Gadgets/WindMeter/ACE_Kestrel4500_Screen.layout", parent);
		if (!layout) { Row(rows, "ACE native layout", "Kestrel", "created", "missing"); return rows; }
		layout.SetVisible(false);
		Widget display = layout.FindAnyWidget("DisplayData");
		TextWidget footer;
		if (display) footer = TextWidget.Cast(display.FindAnyWidget("Footer"));
		if (!footer) { Row(rows, "ACE native footer", "Kestrel", "created", "missing"); layout.RemoveFromHierarchy(); return rows; }
		footer.SetText("Magnetic North\n— set mode"); AWCW_RussianText.Text(footer);
		Row(rows, "ACE native compass label", "Magnetic North", "Магнитный север\n— выбор режима", footer.GetText());
		footer.SetText("True N 3.5 E\n— set mode"); AWCW_RussianText.Text(footer);
		Row(rows, "ACE native compass variation", "True N 3.5 E", "Истинный север 3.5 E\n— выбор режима", footer.GetText());
		TextWidget title = TextWidget.Cast(display.FindAnyWidget("Title"));
		if (title) { title.SetText("WIND SPEED"); AWCW_RussianText.Text(title); Row(rows, "ACE native title", "WIND SPEED", "СКОРОСТЬ ВЕТРА", title.GetText()); }
		else Row(rows, "ACE native title", "Kestrel", "present", "missing");
		footer.SetText("AZ LIMIT"); AWCW_RussianText.Text(footer);
		Row(rows, "WCS limit render helper", "AZ LIMIT", "ПРЕДЕЛ ПО АЗИМУТУ", footer.GetText());
		footer.SetText("FLIR / 120 mm / M230"); AWCW_RussianText.Text(footer);
		Row(rows, "WCS models and units", "FLIR / 120 mm / M230", "FLIR / 120 mm / M230", footer.GetText());
		layout.RemoveFromHierarchy();
		return rows;
	}
}
