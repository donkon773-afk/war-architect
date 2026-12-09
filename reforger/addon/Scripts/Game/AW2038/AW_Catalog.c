// Enumerate installed faction catalogs, never substitute a random vehicle.
class AW_Catalog
{
	static array<ref AW_CatalogRegistration> Build()
	{
		array<ref AW_CatalogRegistration> result = {};
		// Additional coalition keys are opt-in in the local profile. An independent
		// or enemy faction is never inferred to be an ally from its display name.
		array<string> keys = {"US", "UK", "AU", "LOCAL_ALLIED"};
		AW_CatalogOptions config = new AW_CatalogOptions();
		if (FileIO.FileExists("$profile:AW2038-coalition.json") && config.LoadFromFile("$profile:AW2038-coalition.json") && !config.factionKeys.IsEmpty()) keys = config.factionKeys;
		foreach (string key : keys)
		{
			SCR_Faction faction = SCR_Faction.Cast(GetGame().GetFactionManager().GetFactionByKey(key));
			if (!faction) continue;
			Add(result, faction, key, EEntityCatalogType.CHARACTER);
			Add(result, faction, key, EEntityCatalogType.VEHICLE);
			Add(result, faction, key, EEntityCatalogType.WEAPONS_TRIPOD);
		}
		Print("[AW2038] Verified purchase catalog entries: " + result.Count());
		AW_BaseBuilding.AddCatalog(result);
		return result;
	}
	protected static void Add(array<ref AW_CatalogRegistration> result, SCR_Faction faction, string key, EEntityCatalogType type)
	{
		SCR_EntityCatalog catalog = faction.GetFactionEntityCatalogOfType(type);
		if (!catalog) return;
		array<SCR_EntityCatalogEntry> entries = {};
		catalog.GetEntityList(entries);
		foreach (SCR_EntityCatalogEntry entry : entries)
		{
			if (!entry || result.Count() >= 2048) continue;
			ResourceName prefab = entry.GetPrefab();
			bool duplicate;
			foreach (AW_CatalogRegistration existing : result) if (existing.prefab == prefab) duplicate = true;
			if (duplicate || prefab.IsEmpty()) continue;
			Resource resource = Resource.Load(prefab);
			if (!resource || !resource.IsValid()) continue;
			AW_CatalogRegistration item = new AW_CatalogRegistration();
			item.prefab = prefab;
			item.factionId = key;
			item.name = WidgetManager.Translate(entry.GetEntityName());
			array<string> pieces = {};
			prefab.Split("/", pieces, true);
			string leaf = pieces[pieces.Count() - 1];
			if (item.name.IsEmpty()) item.name = leaf;
			item.id = key + "-" + leaf;
			if (prefab.Length() > 18 && prefab.Substring(0, 1) == "{") item.id = "A" + prefab.Substring(1, 16);
			item.category = Category(entry, type, prefab + " " + item.name);
			item.name = AW_RussianText.Catalog(item.name);
			result.Insert(item);
		}
	}
	static string Category(SCR_EntityCatalogEntry entry, EEntityCatalogType type, string name)
	{
		if (type == EEntityCatalogType.CHARACTER) return "infantry";
		name.ToLower();
		// Specialist roles win over chassis labels (an MLRS may be tagged as truck).
		if (name.Contains("himars") || name.Contains("mlrs") || name.Contains("bm-21") || name.Contains("bm21") || name.Contains("grad") || name.Contains("рсзо")) return "mlrs";
		if (name.Contains("uav") || name.Contains("drone") || name.Contains("бпла")) return "uav";
		if (name.Contains("radar") || name.Contains("shilka") || name.Contains("zsu") || name.Contains("patriot") || name.Contains("avenger") || name.Contains("зенит")) return "air_defence";
		if (name.Contains("howitzer") || name.Contains("mortar") || name.Contains("m109") || entry.HasEditableEntityLabel(EEditableEntityLabel.TRAIT_MORTAR)) return "artillery";
		if (entry.HasEditableEntityLabel(EEditableEntityLabel.VEHICLE_HELICOPTER)) return "helicopters";
		if (entry.HasEditableEntityLabel(EEditableEntityLabel.VEHICLE_AIRPLANE)) return "planes";
		if (type == EEntityCatalogType.WEAPONS_TRIPOD || entry.HasEditableEntityLabel(EEditableEntityLabel.VEHICLE_TURRET)) return "static";
		if (entry.HasEditableEntityLabel(EEditableEntityLabel.VEHICLE_APC) || name.Contains("abrams") || name.Contains("bradley") || name.Contains("leopard") || name.Contains("tank")) return "armor";
		if (entry.HasEditableEntityLabel(EEditableEntityLabel.VEHICLE_TRUCK) || entry.HasEditableEntityLabel(EEditableEntityLabel.TRAIT_LOGISTICS) || entry.HasEditableEntityLabel(EEditableEntityLabel.TRAIT_REFUELING)) return "logistics";
		return "cars";
	}
}
class AW_CatalogOptions : JsonApiStruct
{
	ref array<string> factionKeys = {};
	void AW_CatalogOptions() { RegV("factionKeys"); }
}
