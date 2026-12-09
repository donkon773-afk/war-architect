// Standalone RHS display mapping. No OR dependency or modification of action IDs.
class AWCR_RussianText
{
	static string Translate(string value)
	{
		switch (value)
		{
			case "Use Triplex": return "Смотреть через триплекс";
			case "Back": return "Назад";
			case "Go Back to Previous": return "Вернуться к предыдущему меню";
			case "Ramp is open": return "Аппарель открыта";
			case "Rear door is open": return "Задняя дверь открыта";
			case "Detach Tow Cable": return "Отсоединить буксировочный трос";
			case "Attach Tow Cable": return "Прикрепить буксировочный трос";
			case "Attaches or detaches the tow cable on this vehicle": return "Прикрепить или отсоединить буксировочный трос машины";
			case "Cancel Tow Cable": return "Убрать буксировочный трос";
			case "Prepare Tow Cable": return "Подготовить буксировочный трос";
			case "Arms the tow cable so it can be attached to another vehicle": return "Подготовить трос для соединения с другой машиной";
			case "Ballistic Computer [ON]": return "Баллистический вычислитель [ВКЛ]";
			case "Ballistic Computer [OFF]": return "Баллистический вычислитель [ВЫКЛ]";
			case "Toggle Ballistic Computer": return "Включить или выключить баллистический вычислитель";
			case "Close Hatches": return "Закрыть люки";
			case "Close all open hatches and doors": return "Закрыть все открытые люки и двери";
			case "Disconnects the tow cable from this vehicle": return "Отсоединить буксировочный трос от этой машины";
			case "Eject Passengers": return "Высадить пассажиров";
			case "Eject all passengers from the vehicle": return "Высадить всех пассажиров машины";
			case "Engine: OFF": return "Двигатель: ВЫКЛ";
			case "Engine: ON": return "Двигатель: ВКЛ";
			case "Toggle Engine": return "Запустить или заглушить двигатель";
			case "Engine Smoke Generating System": return "Термодымовая аппаратура";
			case "FCS [ON]": return "СУО [ВКЛ]";
			case "FCS [OFF]": return "СУО [ВЫКЛ]";
			case "Toggle Fire Control System": return "Включить или выключить систему управления огнём";
			case "Fire Suppression": return "Пожаротушение";
			case "Fire Suppression: Cooldown": return "Пожаротушение: восстановление";
			case "Hardkill": return "Активная защита";
			case "Hardkill: Need Reload": return "Активная защита: нужна перезарядка";
			case "Hardkill: ON": return "Активная защита: ВКЛ";
			case "Hardkill: OFF": return "Активная защита: ВЫКЛ";
			case "Toggle hardkill APS interceptors": return "Включить или выключить перехватчики активной защиты";
			case "HK: Mark (full)": return "Целеуказание: список заполнен";
			case "HK: Add Mark": return "Добавить отметку цели";
			case "Mark target at camera crosshair for gunner": return "Отметить цель под перекрестием камеры для наводчика";
			case "Invoicer": return "Речевой информатор";
			case "Invoicer: ON": return "Речевой информатор: ВКЛ";
			case "Invoicer: OFF": return "Речевой информатор: ВЫКЛ";
			case "Toggle Invoicer": return "Включить или выключить речевой информатор";
			case "Light": return "Освещение";
			case "Toggle light": return "Включить или выключить освещение";
			case "Softkill": return "Постановка помех";
			case "Softkill: Need Reload": return "Постановка помех: нужна перезарядка";
			case "Softkill: ON": return "Постановка помех: ВКЛ";
			case "Softkill: OFF": return "Постановка помех: ВЫКЛ";
			case "Toggle softkill smoke countermeasures": return "Включить или выключить постановку дымовых помех";
			case "Vision: Normal": return "Прицел: дневной режим";
			case "Switch to normal vision": return "Переключить на дневной режим";
			case "Vision: NVG [ON]": return "Прицел: ночной режим [ВКЛ]";
			case "Vision: NVG": return "Прицел: ночной режим";
			case "Switch to night vision": return "Переключить на ночной режим";
			case "Vision: Thermal": return "Прицел: тепловизор";
			case "Switch to thermal / cycle filters": return "Включить тепловизор или сменить фильтр";
			case "Fire Suppressor": return "Система пожаротушения";
			case "ON": return "ВКЛ";
			case "OFF": return "ВЫКЛ";
			case "on": return "вкл";
			case "off": return "выкл";
		}
		string translated;
		if (Frame(value, "Close Hatches (", ")", "Закрыть люки (", ")", translated)) return translated;
		if (Frame(value, "Eject Passengers (", ")", "Высадить пассажиров (", ")", translated)) return translated;
		if (Frame(value, "Cooldown ", "", "Восстановление: ", "", translated)) return translated;
		if (Frame(value, "Fire Suppression: ", "", "Пожаротушение: ", "", translated)) return translated;
		if (Frame(value, "HK: Add Mark (", "/3)", "Отметить цель (", "/3)", translated)) return translated;
		if (Frame(value, "Switch to ", "", "Переключить на ", "", translated)) return translated;
		if (Frame(value, "Turn strobe ", "", "Стробоскоп: ", "", translated)) return translated;
		if (Frame(value, "Thermal: ", "", "Тепловизор: ", "", translated)) return translated;
		if (value.EndsWith(": ON")) return Translate(value.Substring(0, value.Length() - 4)) + ": ВКЛ";
		if (value.EndsWith(": OFF")) return Translate(value.Substring(0, value.Length() - 5)) + ": ВЫКЛ";
		return value;
	}
	protected static bool Frame(string value, string prefix, string suffix, string before, string after, out string result)
	{
		if (!value.StartsWith(prefix)) return false;
		if (!suffix.IsEmpty() && !value.EndsWith(suffix)) return false;
		int count = value.Length() - prefix.Length() - suffix.Length();
		if (count <= 0) return false;
		string captured = value.Substring(prefix.Length(), count);
		if (captured == "ON" || captured == "on") captured = "ВКЛ";
		else if (captured == "OFF" || captured == "off") captured = "ВЫКЛ";
		result = before + captured + after;
		return true;
	}
	static string Bitmap(string value)
	{
		switch (value)
		{
			case "DIRECT": return "ПРЯМО";
			case "To": return "К";
			case "To TARGET": return "К ЦЕЛИ";
			case "NAV OFF": return "НАВ. ВЫКЛ.";
			case "ARRIVED": return "ПРИБЫЛ";
			case "NO WP": return "НЕТ ТОЧКИ";
			case "TARGET": return "ЦЕЛЬ";
			case "UNKNOWN": return "НЕИЗВЕСТНО";
			case "Yes": return "Да";
			case "No": return "Нет";
		}
		if (value.StartsWith("UNKNOWN WP: ")) return "ТОЧКА: " + value.Substring(12, value.Length() - 12);
		if (value.StartsWith("ASIMUTH: ")) return "АЗИМУТ: " + value.Substring(9, value.Length() - 9);
		if (value.StartsWith("RANGE: ")) return "ДАЛЬН.: " + value.Substring(7, value.Length() - 7);
		if (value.StartsWith("LEG ")) return "ЭТАП " + value.Substring(4, value.Length() - 4);
		int ofIndex = value.IndexOf(" OF ");
		int zoomIndex = value.IndexOf(" X");
		if (ofIndex > 0 && zoomIndex > ofIndex)
		{
			string imageNumber = value.Substring(0, ofIndex);
			if (imageNumber.ToInt() > 0) return imageNumber + " ИЗ " + value.Substring(ofIndex + 4, zoomIndex - ofIndex - 4) + " ×" + value.Substring(zoomIndex + 2, value.Length() - zoomIndex - 2);
		}
		return value;
	}
}
