// Display-only lookup of the installed OR location names. Stable location IDs,
// stored m_sName values, player names, brands and model names are untouched.
class AWC_RussianLocations
{
	static string Display(string value)
	{
		string key = value; key.ToUpper();
		string translated;
		switch (key)
		{
			case "ENTRE-DEUX": translated = "Антр-Дё"; break;
			case "MEAUX": translated = "Мо"; break;
			case "FIGARI": translated = "Фигари"; break;
			case "DURRAS": translated = "Дюрас"; break;
			case "CAMURAC": translated = "Камюрак"; break;
			case "PROVINS": translated = "Провен"; break;
			case "KERMOVAN": translated = "Кермован"; break;
			case "GRAVETTE": translated = "Граветт"; break;
			case "REGINA": translated = "Регина"; break;
			case "VILLENEUVE": translated = "Вильнёв"; break;
			case "TYRONE": translated = "Тайрон"; break;
			case "SAINT-PHILIPPE": translated = "Сен-Филипп"; break;
			case "MONTIGNAC": translated = "Монтинак"; break;
			case "SAINT-PIERRE": translated = "Сен-Пьер"; break;
			case "MORTON": translated = "Мортон"; break;
			case "LAMENTIN": translated = "Ламантен"; break;
			case "CHOTAIN": translated = "Шотен"; break;
			case "LEVIE": translated = "Леви"; break;
			case "USSR SUPPORT CORRIDOR": translated = "КОРИДОР СНАБЖЕНИЯ СССР"; break;
			case "IRONWORKS OUTPOST": translated = "Аванпост «Металлургический завод»"; break;
			case "WOLF WOOD OUTPOST": translated = "Аванпост «Волчий лес»"; break;
			case "BEACON POINT OUTPOST": translated = "Аванпост «Мыс Маяка»"; break;
			case "GREY QUARRY OUTPOST": translated = "Аванпост «Серый карьер»"; break;
			case "SEAWATCH BASE": translated = "База «Морской дозор»"; break;
			case "EAGLE HILL BASE": translated = "База «Орлиный холм»"; break;
			case "MORTON BLUFF BASE": translated = "База «Мортонский обрыв»"; break;
			case "STRONGHOLD DELAWARE": translated = "Опорный пункт «Делавэр»"; break;
			case "MERCY HILL FIELD HOSPITAL": translated = "Полевой госпиталь «Холм Милосердия»"; break;
			case "STONE RIDGE BASE": translated = "База «Каменный хребет»"; break;
			case "FORTRESS VOSTOK": translated = "Крепость «Восток»"; break;
			case "NORTH RIDGE WORKS": translated = "Завод «Северный хребет»"; break;
			case "LAMENTIN PORT": translated = "Порт Ламантен"; break;
			case "SAINT-PHILIPPE PORT": translated = "Порт Сен-Филипп"; break;
			case "MORTON PORT": translated = "Порт Мортон"; break;
			case "ENTRE-DEUX RIDGE DEPOT": translated = "Склад на хребте Антр-Дё"; break;
			case "MONTIGNAC RIDGE DEPOT": translated = "Склад на хребте Монтинак"; break;
			case "BARLEY FIELD OUTPOST": translated = "Аванпост «Ячменное поле»"; break;
			case "GULL POINT OUTPOST": translated = "Аванпост «Чаячий мыс»"; break;
			case "RAVEN RIDGE OUTPOST": translated = "Аванпост «Вороний хребет»"; break;
			case "PINEWOOD LAKE OUTPOST": translated = "Аванпост «Сосновое озеро»"; break;
			case "STAG HILL OUTPOST": translated = "Аванпост «Олений холм»"; break;
			case "OLD SAWMILL OUTPOST": translated = "Аванпост «Старая лесопилка»"; break;
			case "REGINA HEIGHTS OUTPOST": translated = "Аванпост «Регинские высоты»"; break;
			case "FOX VALLEY OUTPOST": translated = "Аванпост «Лисья долина»"; break;
			case "HAWK RIDGE OUTPOST": translated = "Аванпост «Ястребиный хребет»"; break;
			case "CROW HILL OUTPOST": translated = "Аванпост «Вороний холм»"; break;
			case "EVERON INTERNATIONAL AIRPORT": translated = "Международный аэропорт Эверон"; break;
			case "RESISTANCE HQ": translated = "Штаб Сопротивления"; break;
			case "FORTRESS": translated = "Крепость"; break;
			case "MILITARYOUTPOST COASTALFORTIFIED": translated = "Укреплённый прибрежный военный аванпост"; break;
			case "MILITARYOUTPOST COMPACTFORTIFIED": translated = "Малый укреплённый военный аванпост"; break;
			case "FORTIFIED MILITARY OUTPOST": translated = "Укреплённый военный аванпост"; break;
			case "OUTPOST CHECKPOINTFORTIFIED": translated = "Укреплённый блокпост"; break;
			case "OUTPOST COMPACTFORTIFIED": translated = "Малый укреплённый аванпост"; break;
			case "FORTIFIED OUTPOST": translated = "Укреплённый аванпост"; break;
			default: return value;
		}
		if (value == key) return AWC_RussianText.Upper(translated);
		return translated;
	}
	static string Notification(string text)
	{
		// This native event bypasses GetName and formats the raw backing field.
		// Restrict the rewrite to its exact prefix; arbitrary player messages do not enter here.
		int divider = text.IndexOf(" captured by ");
		if (divider <= 0) return text;
		string location = text.Substring(0, divider);
		return Display(location) + text.Substring(divider, text.Length() - divider);
	}
}
modded class AROR_LocationComponent
{
	override string GetName()
	{
		return AWC_RussianLocations.Display(super.GetName());
	}
}
