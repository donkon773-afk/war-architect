// Recognise only the two formats authored by AROR_MissionBoard.NewCodename.
// Persistent codenames, operation IDs, player names and arbitrary callsigns are
// never rewritten. This helper is used only by the display translator.
class AWC_RussianCodename
{
	protected static const ref array<string> ADJECTIVES = {"GREY", "BROKEN", "QUIET", "DEAD", "BRIGHT", "OPEN", "SILENT", "IRON", "PALE", "HOLLOW", "COLD", "BLACK", "RED", "LONG", "LAST", "FALLEN", "WILD", "DEEP", "STILL", "BURNT"};
	protected static const ref array<string> MASCULINE = {"СЕРЫЙ", "РАЗБИТЫЙ", "ТИХИЙ", "МЁРТВЫЙ", "ЯРКИЙ", "ОТКРЫТЫЙ", "БЕЗМОЛВНЫЙ", "ЖЕЛЕЗНЫЙ", "БЛЕДНЫЙ", "ПОЛЫЙ", "ХОЛОДНЫЙ", "ЧЁРНЫЙ", "КРАСНЫЙ", "ДЛИННЫЙ", "ПОСЛЕДНИЙ", "ПАВШИЙ", "ДИКИЙ", "ГЛУБОКИЙ", "НЕПОДВИЖНЫЙ", "ОБГОРЕВШИЙ"};
	protected static const ref array<string> FEMININE = {"СЕРАЯ", "РАЗБИТАЯ", "ТИХАЯ", "МЁРТВАЯ", "ЯРКАЯ", "ОТКРЫТАЯ", "БЕЗМОЛВНАЯ", "ЖЕЛЕЗНАЯ", "БЛЕДНАЯ", "ПОЛАЯ", "ХОЛОДНАЯ", "ЧЁРНАЯ", "КРАСНАЯ", "ДЛИННАЯ", "ПОСЛЕДНЯЯ", "ПАВШАЯ", "ДИКАЯ", "ГЛУБОКАЯ", "НЕПОДВИЖНАЯ", "ОБГОРЕВШАЯ"};
	protected static const ref array<string> NOUNS = {"LARDER", "ROTOR", "ROAD", "HAND", "AIR", "NIGHT", "DOOR", "VAULT", "TRUTH", "VOICE", "HARBOUR", "LANTERN", "ORCHARD", "ANVIL", "SPARROW", "WINTER", "TIDE", "FURROW", "BELL", "CINDER"};
	protected static const ref array<string> RUSSIAN_NOUNS = {"ПОГРЕБ", "РОТОР", "ДОРОГА", "РУКА", "ВОЗДУХ", "НОЧЬ", "ДВЕРЬ", "ТАЙНИК", "ПРАВДА", "ГОЛОС", "ГАВАНЬ", "ФОНАРЬ", "САД", "НАКОВАЛЬНЯ", "ВОРОБЕЙ", "ЗИМА", "ПРИЛИВ", "БОРОЗДА", "КОЛОКОЛ", "УГОЛЬ"};
	protected static const ref array<int> FEMININE_NOUNS = {2, 3, 5, 6, 8, 10, 13, 15, 17};
	static bool TryTranslate(string source, out string translated)
	{
		if (!source.StartsWith("OP ")) return false;
		string body = source.Substring(3, source.Length() - 3);
		int space = body.IndexOf(" ");
		if (space <= 0 || space >= body.Length() - 1) return false;
		string first = body.Substring(0, space);
		string second = body.Substring(space + 1, body.Length() - space - 1);
		if (second.Contains(" ")) return false;
		int adjective = ADJECTIVES.Find(first);
		int noun = NOUNS.Find(second);
		if (adjective >= 0 && noun >= 0)
		{
			string qualifier = MASCULINE[adjective];
			if (FEMININE_NOUNS.Contains(noun)) qualifier = FEMININE[adjective];
			translated = "ОП «" + qualifier + " " + RUSSIAN_NOUNS[noun] + "»";
			return true;
		}
		noun = NOUNS.Find(first);
		if (noun < 0 || second.Length() > 10) return false;
		for (int i = 0; i < second.Length(); i++) if (!"0123456789".Contains(second.Substring(i, 1))) return false;
		int number = second.ToInt();
		if (number <= 0 || number.ToString() != second) return false;
		translated = "ОП «" + RUSSIAN_NOUNS[noun] + "-" + second + "»";
		return true;
	}
}
