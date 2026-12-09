// Standalone WCS/ACE display strings. No Open Resistance dependency.
class AWCW_RussianText
{
	static string Translate(string value)
	{
		switch (value)
		{
			case "Magnetic North\n— set mode": return "Магнитный север\n— выбор режима";
			case "True": return "Истинный";
			case "Magnetic": return "Магнитный";
			case "TRUE DIRECTION": return "ИСТИННЫЙ АЗИМУТ";
			case "MAGNETIC DIRECTION": return "МАГНИТНЫЙ АЗИМУТ";
			case "DIRECTION": return "НАПРАВЛЕНИЕ";
			case "WIND SPEED": return "СКОРОСТЬ ВЕТРА";
			case "CROSSWIND": return "БОКОВОЙ ВЕТЕР";
			case "HEADWIND": return "ВСТРЕЧНЫЙ ВЕТЕР";
			case "TEMPERATURE": return "ТЕМПЕРАТУРА";
			case "ALTITUDE": return "ВЫСОТА";
			case "— set heading": return "— задать азимут";
			case "— select": return "— выбрать";
			case "(|) exit": return "(|) выйти";
			case "(|) back": return "(|) назад";
			case "Point Down theRange or Runway": return "Направьте вдоль\nстрельбища или полосы";
			case "Point Down the\nRange or Runway": return "Направьте вдоль\nстрельбища или полосы";
			case "LIMITS": return "ПРЕДЕЛ НАВЕДЕНИЯ";
			case "AZ LIMIT": return "ПРЕДЕЛ ПО АЗИМУТУ";
			case "EL LIMIT": return "ПРЕДЕЛ ПО ВЫСОТЕ";
		}
		if (value.StartsWith("True N ") && value.EndsWith("\n— set mode")) return "Истинный север " + value.Substring(7, value.Length() - 7 - "\n— set mode".Length()) + "\n— выбор режима";
		if (value.StartsWith("Press ") && value.EndsWith("to Adjust")) return "Нажимайте влево/вправо\nдля настройки";
		return value;
	}
	static void Text(TextWidget widget)
	{
		if (!widget) return;
		string current = widget.GetText();
		string translated = Translate(current);
		if (current != translated) widget.SetText(translated);
	}
}
