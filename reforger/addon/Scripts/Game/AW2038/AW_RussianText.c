// Display-only Russian labels. Protocol IDs, prefab paths and save identities
// remain unchanged; model designations and user-authored names are preserved.
class AW_RussianText
{
	static string Display(string text)
	{
		switch (text)
		{
			case "Fractured Frontier 2038": return "Расколотый рубеж — 2038";
			case "Everon": return "Эверон";
			case "Arland": return "Арланд";
			case "Kolguyev": return "Колгуев";
			case "Kolgujev": return "Колгуев";
			case "Takistan": return "Такистан";
			case "hold": return "Удержание плацдарма";
			case "counteroffensive": return "Контрнаступление";
		}
		return text;
	}
	static string Faction(string key)
	{
		switch (key)
		{
			case "US": return "США";
			case "UK": return "Великобритания";
			case "AU": return "Австралия";
			case "LOCAL_ALLIED": return "Местные союзники";
			case "NATO": return "НАТО";
			case "USSR": return "СССР";
			case "RU": return "Россия";
			case "RHS_USAF": return "Вооружённые силы США (RHS)";
			case "RHS_USMC": return "Морская пехота США (RHS)";
		}
		return key;
	}
	static string Catalog(string name)
	{
		name = WidgetManager.Translate(name);
		name.Replace("Squad Leader", "Командир отделения");
		name.Replace("Team Leader", "Командир группы");
		name.Replace("Ammo Bearer", "Подносчик боеприпасов");
		name.Replace("Combat Medic", "Боевой медик");
		name.Replace("Special Forces", "Силы специальных операций");
		name.Replace("US Army", "Армия США");
		name.Replace("Russian Army", "Армия России");
		name.Replace("Attack Helicopter", "Ударный вертолёт");
		name.Replace("Infantry Fighting Vehicle", "Боевая машина пехоты");
		name.Replace("Main Battle Tank", "Основной боевой танк");
		string result, word;
		for (int index = 0; index < name.Length(); index++)
		{
			string character = name.Substring(index, 1);
			if (" ,()[]/-:;".Contains(character))
			{
				result += Word(word) + character; word = "";
			}
			else word += character;
		}
		return result + Word(word);
	}
	protected static string Word(string value)
	{
		string lower = value; lower.ToLower();
		switch (lower)
		{
			case "rifleman": return "Стрелок";
			case "machinegunner": return "Пулемётчик";
			case "autorifleman": return "Пулемётчик";
			case "grenadier": return "Гранатомётчик";
			case "medic": return "Медик";
			case "marksman": return "Снайпер отделения";
			case "sniper": return "Снайпер";
			case "engineer": return "Инженер";
			case "sapper": return "Сапёр";
			case "officer": return "Офицер";
			case "pilot": return "Пилот";
			case "crewman": return "Член экипажа";
			case "driver": return "Водитель";
			case "gunner": return "Наводчик";
			case "assistant": return "Помощник";
			case "leader": return "Командир";
			case "commander": return "Командир";
			case "civilian": return "Гражданский";
			case "unarmed": return "Без вооружения";
			case "armed": return "Вооружённый";
			case "transport": return "Транспортный";
			case "cargo": return "Грузовой";
			case "truck": return "Грузовик";
			case "tanker": return "Топливозаправщик";
			case "fuel": return "Топливо";
			case "repair": return "Ремонтный";
			case "medical": return "Медицинский";
			case "ambulance": return "Санитарная машина";
			case "recon": return "Разведка";
			case "scout": return "Разведчик";
			case "woodland": return "Лесной камуфляж";
			case "desert": return "Пустынный камуфляж";
			case "olive": return "Оливковый";
			case "green": return "Зелёный";
			case "black": return "Чёрный";
			case "tan": return "Песочный";
			case "us": return "США";
			case "ussr": return "СССР";
			case "nato": return "НАТО";
		}
		return value;
	}
}

modded class AW_RuntimeSmoke
{
	protected bool m_bAW_RussianChecked;
	override protected void Tick()
	{
		super.Tick();
		// Only the full runtime fixture has the panel open at stage 1.
		if (m_bAW_RussianChecked || m_Stage != 1 || !m_Options || !m_Options.mode.IsEmpty()) return;
		m_bAW_RussianChecked = true;
		bool passed = AW_RussianText.Display("Fractured Frontier 2038") == "Расколотый рубеж — 2038";
		passed = passed && AW_RussianText.Faction("RHS_USAF") == "Вооружённые силы США (RHS)";
		passed = passed && AW_RussianText.Catalog("M1A1 (Olive)") == "M1A1 (Оливковый)";
		passed = passed && AW_RussianText.Catalog("Rifleman (US)") == "Стрелок (США)";
		passed = passed && AW_RussianText.Catalog("M16A2 / 5.56x45 / M203") == "M16A2 / 5.56x45 / M203";
		AW_CampaignSession session = AW_CampaignSession.s_Instance;
		passed = passed && session && session.panel && session.panel.VerifyRussianUI();
		if (!passed) { Fail("Russian text/catalog/native panel regression"); return; }
		Print("[AW2038_RU] PASS: actual campaign title, catalog rows, faction labels and preserved model numbers");
	}
}
