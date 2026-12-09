// Translation happens at the existing UI write seams. No widget-tree polling,
// network calls, resource replacement or gameplay identifiers are involved.
class AWC_RussianPattern
{
	ref array<string> literals = {};
	ref array<int> slots = {};
	ref array<string> output = {};
	ref array<int> outputSlots = {};
	protected bool m_NumericCount;
	string diagnosticTrace;
	void AWC_RussianPattern(string source, string target)
	{
		array<string> countedTabs = {"WEAPONS  %1", "ACCESSORIES  %1", "AMMUNITION  %1", "GEAR  %1", "EQUIPMENT  %1", "LIGHT VEHICLES  %1", "TRUCKS  %1", "ARMOURED  %1", "HELICOPTERS  %1"};
		m_NumericCount = countedTabs.Contains(source);
		// string.Format consumes %% before the display seam receives the text.
		source.Replace("%%", "%"); target.Replace("%%", "%");
		Parse(source, literals, slots);
		Parse(target, output, outputSlots);
	}
	protected static void Parse(string text, array<string> pieces, array<int> indices)
	{
		int start = 0;
		for (int i = 0; i < text.Length() - 1; i++)
		{
			if (text.Substring(i, 1) != "%") continue;
			int slot = text.Substring(i + 1, 1).ToInt();
			if (slot < 1 || slot > 9) continue;
			pieces.Insert(text.Substring(start, i - start));
			indices.Insert(slot);
			i++; start = i + 1;
		}
		pieces.Insert(text.Substring(start, text.Length() - start));
	}
	bool Match(string text, out string translated, int depth = 0, bool trace = false)
	{
		if (trace) diagnosticTrace = string.Format("input='%1' inputLength=%2 prefix='%3' prefixLength=%4 literalCount=%5 slotCount=%6 outputCount=%7 numeric=%8", text, text.Length(), literals[0], literals[0].Length(), literals.Count(), slots.Count(), output.Count(), m_NumericCount);
		if (!text.StartsWith(literals[0])) { if (trace) diagnosticTrace += " REJECT prefix"; return false; }
		int cursor = literals[0].Length();
		// Native reload trace showed an indexed-bool compound condition entering
		// its rejection branch even when seen[slot] was false. Keep captures in a
		// map and test presence/value in separate branches (at most nine slots).
		map<int, string> captures = new map<int, string>();
		for (int i = 0; i < slots.Count(); i++)
		{
			string tail = literals[i + 1];
			int end = text.Length();
			if (trace) diagnosticTrace += string.Format(" | iteration=%1 slot=%2 cursor=%3 tail='%4' tailLength=%5", i, slots[i], cursor, tail, tail.Length());
			if (!tail.IsEmpty())
			{
				int found = text.Substring(cursor, text.Length() - cursor).IndexOf(tail);
				if (trace) diagnosticTrace += string.Format(" remainder='%1' indexOf=%2", text.Substring(cursor, text.Length() - cursor), found);
				if (found < 0) { if (trace) diagnosticTrace += " REJECT tail not found"; return false; }
				end = cursor + found;
			}
			string value = text.Substring(cursor, end - cursor);
			if (trace) diagnosticTrace += string.Format(" end=%1 value='%2'", end, value);
			if (m_NumericCount)
			{
				if (value.IsEmpty()) { if (trace) diagnosticTrace += " REJECT empty numeric count"; return false; }
				for (int digit = 0; digit < value.Length(); digit++) if (!"0123456789".Contains(value.Substring(digit, 1))) { if (trace) diagnosticTrace += string.Format(" REJECT numeric char='%1' at=%2", value.Substring(digit, 1), digit); return false; }
			}
			int slot = slots[i];
			string previous;
			bool wasCaptured = captures.Find(slot, previous);
			if (trace)
			{
				if (slot < 0 || slot > 9) { diagnosticTrace += " REJECT invalid slot index"; return false; }
				diagnosticTrace += string.Format(" found=%1 previous='%2'", wasCaptured, previous);
			}
			if (wasCaptured)
			{
				if (previous != value) { if (trace) diagnosticTrace += " REJECT repeated slot mismatch"; return false; }
			}
			captures.Set(slot, value);
			cursor = end + tail.Length();
			if (trace) diagnosticTrace += string.Format(" nextCursor=%1", cursor);
		}
		if (trace) diagnosticTrace += string.Format(" | finalCursor=%1 inputLength=%2", cursor, text.Length());
		if (cursor != text.Length()) { if (trace) diagnosticTrace += " REJECT trailing text"; return false; }
		translated = output[0];
		for (int n = 0; n < outputSlots.Count(); n++)
		{
			string captured;
			if (!captures.Find(outputSlots[n], captured)) { if (trace) diagnosticTrace += " REJECT missing output slot"; return false; }
			// Descriptions/outcomes may themselves be translated phrases. Unknown
			// names, numbers and model designations are returned byte-for-byte.
			if (depth < 3 && !captured.Contains("{") && !captured.Contains(".et")) captured = AWC_RussianText.Translate(captured, depth + 1);
			translated += captured + output[n + 1];
		}
		if (trace) diagnosticTrace += " MATCH output='" + translated + "'";
		return true;
	}
}

class AWC_RussianText
{
	protected static ref map<string, string> s_Exact;
	protected static ref array<ref AWC_RussianPattern> s_Patterns;
	protected static ref map<string, string> s_Cache;
	protected static int s_WorldGeneration;
	// Enfusion may retain primitive static maps across native world loading while
	// script pattern objects no longer retain their members. Never use a surviving
	// exact-map handle as proof that a previous world's full translator is valid.
	static void ResetForWorld()
	{
		s_Exact = null; s_Patterns = null; s_Cache = null;
		s_WorldGeneration++;
	}
	static int GetWorldGeneration() { return s_WorldGeneration; }
	static string DiagnosticState()
	{
		int exactCount = -1, patternCount = -1, cacheCount = -1;
		if (s_Exact) exactCount = s_Exact.Count();
		if (s_Patterns) patternCount = s_Patterns.Count();
		if (s_Cache) cacheCount = s_Cache.Count();
		string state = string.Format("exact=%1 patterns=%2 cache=%3", exactCount, patternCount, cacheCount);
		if (s_Patterns && !s_Patterns.IsEmpty())
		{
			AWC_RussianPattern first = s_Patterns[0];
			if (!first) return state + " first=null";
			int literalsCount = -1, slotsCount = -1, outputCount = -1;
			if (first.literals) literalsCount = first.literals.Count();
			if (first.slots) slotsCount = first.slots.Count();
			if (first.output) outputCount = first.output.Count();
			state += string.Format(" firstParts=%1 firstSlots=%2 firstOutput=%3", literalsCount, slotsCount, outputCount);
		}
		return state;
	}
	static string Upper(string text)
	{
		text.ToUpper();
		// Native ToUpper handles ASCII but leaves Cyrillic unchanged in 1.9.0.37.
		array<string> lower = {"а", "б", "в", "г", "д", "е", "ё", "ж", "з", "и", "й", "к", "л", "м", "н", "о", "п", "р", "с", "т", "у", "ф", "х", "ц", "ч", "ш", "щ", "ъ", "ы", "ь", "э", "ю", "я"};
		array<string> upper = {"А", "Б", "В", "Г", "Д", "Е", "Ё", "Ж", "З", "И", "Й", "К", "Л", "М", "Н", "О", "П", "Р", "С", "Т", "У", "Ф", "Х", "Ц", "Ч", "Ш", "Щ", "Ъ", "Ы", "Ь", "Э", "Ю", "Я"};
		foreach (int index, string letter : lower) text.Replace(letter, upper[index]);
		return text;
	}
	static void Add(string source, string target)
	{
		if (source.Contains("%")) s_Patterns.Insert(new AWC_RussianPattern(source, target));
		else s_Exact.Set(source, target);
	}
	static string Translate(string text, int depth = 0)
	{
		if (text.IsEmpty()) return text;
		if (!s_Exact)
		{
			s_Exact = new map<string, string>();
			s_Patterns = new array<ref AWC_RussianPattern>();
			s_Cache = new map<string, string>();
			AWC_RussianDictionary.Load();
		}
		string translated;
		if (AWC_RussianCodename.TryTranslate(text, translated)) return translated;
		if (s_Exact.Find(text, translated) || s_Cache.Find(text, translated)) return translated;
		foreach (AWC_RussianPattern pattern : s_Patterns)
		{
			if (pattern.Match(text, translated, depth)) { if (depth == 0) Cache(text, translated); return translated; }
		}
		// Split only UI separators; never replace arbitrary words inside names.
		if (depth < 2)
		{
			array<string> separators = {"\n", "  ·  ", " · ", "  //  ", "; "};
			foreach (string separator : separators)
			{
				if (!text.Contains(separator)) continue;
				array<string> parts = {};
				string remainder = text;
				int boundary = remainder.IndexOf(separator);
				while (boundary >= 0)
				{
					parts.Insert(remainder.Substring(0, boundary));
					remainder = remainder.Substring(boundary + separator.Length(), remainder.Length() - boundary - separator.Length());
					boundary = remainder.IndexOf(separator);
				}
				parts.Insert(remainder);
				translated = "";
				foreach (int index, string part : parts)
				{
					if (index > 0) translated += separator;
					translated += Translate(part, depth + 1);
				}
				if (translated != text) { if (depth == 0) Cache(text, translated); return translated; }
			}
		}
		if (depth == 0) Cache(text, text); return text;
	}
	protected static void Cache(string source, string translated)
	{
		if (s_Cache.Count() >= 1024) s_Cache.Clear();
		s_Cache.Set(source, translated);
	}
	static void Text(TextWidget widget)
	{
		if (!widget) return;
		string before = widget.GetText();
		string after = Translate(before);
		if (before != after) widget.SetText(after);
	}
}
