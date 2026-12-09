class AW_BaseBuilding
{
	static void AddCatalog(array<ref AW_CatalogRegistration> catalog)
	{
		Add(catalog, "BUILD_CAMP", "Перевалочный лагерь", "camp", "{095874B519DCF161}Prefabs/Structures/Military/Camps/TentUS_01/TentUS_01_Assembled.et");
		Add(catalog, "BUILD_SANDBAG", "Укрепление из мешков", "building", "{21D83950DF36F250}Prefabs/Props/Military/Sandbags/Sandbag_01_long_burlap.et");
		Add(catalog, "BUILD_COMMS", "Полевая антенна RC-292", "building", "{B4F2701CBBE49C48}Prefabs/Props/Military/Antennas/Antenna_RC292_01.et");
		Add(catalog, "BUILD_ARSENAL", "Арсенал США", "building", "{BE99D77D1155B127}Prefabs/Props/Military/Arsenal/ArsenalBoxes/US/ArsenalBox_US.et");
		Add(catalog, "BUILD_M2", "Огневая позиция M2HB", "static", "{73530808E4B455BA}Prefabs/Weapons/Tripods/Tripod_M3_M2HB.et");
	}
	protected static void Add(array<ref AW_CatalogRegistration> catalog, string id, string name, string category, ResourceName prefab)
	{
		Resource resource = Resource.Load(prefab);
		if (!resource || !resource.IsValid()) return;
		AW_CatalogRegistration item = new AW_CatalogRegistration();
		item.id = id; item.name = name; item.category = category; item.factionId = "US"; item.prefab = prefab;
		catalog.Insert(item);
	}
	static bool IsSafe(IEntity player)
	{
		if (!player || !AW_WorldStore.s_Instance) return false;
		foreach (AW_WorldTracked item : AW_WorldStore.s_Instance.objects)
		{
			if (item.data.kind != "enemy" || !item.entity) continue;
			CharacterControllerComponent control = CharacterControllerComponent.Cast(item.entity.FindComponent(CharacterControllerComponent));
			if (control && !control.IsDead() && vector.DistanceXZ(player.GetOrigin(), item.entity.GetOrigin()) < 250) return false;
		}
		return true;
	}
	static bool Travel(string id)
	{
		AW_OperationRuntime runtime = AW_OperationRuntime.s_Instance;
		AW_WorldStore store = AW_WorldStore.s_Instance;
		if (!runtime || !store || store.IsBusy() || !IsSafe(runtime.GetPlayer())) return false;
		vector origin = runtime.GetPlayer().GetOrigin();
		bool nearOrigin = vector.DistanceXZ(origin, runtime.GetBasePosition()) < 50;
		IEntity destination;
		foreach (AW_WorldTracked camp : store.objects)
		{
			if (camp.data.kind != "camp" || !camp.data.alive || !camp.entity) continue;
			if (vector.DistanceXZ(origin, camp.entity.GetOrigin()) < 50) nearOrigin = true;
			if (camp.data.id == id) destination = camp.entity;
		}
		if (!nearOrigin || !destination || !IsSafe(destination)) return false;
		vector arrival;
		if (!SCR_WorldTools.FindEmptyTerrainPosition(arrival, destination.GetOrigin() + "12 0 0", 15, 0.7, 2)) return false;
		array<IEntity> squad = {};
		if (AW_BrainSession.s_Instance) AW_BrainSession.s_Instance.GetAssignedMembers(squad);
		// Only nearby teammates travel; a detached fireteam keeps its assigned job.
		foreach (IEntity soldier : squad)
		{
			if (!soldier || vector.DistanceXZ(origin, soldier.GetOrigin()) > 80) continue;
			vector spot;
			if (SCR_WorldTools.FindEmptyTerrainPosition(spot, arrival, 20, 0.7, 2)) { spot[1] = spot[1] + 0.15; soldier.SetOrigin(spot); }
		}
		arrival[1] = arrival[1] + 0.15; runtime.GetPlayer().SetOrigin(arrival);
		store.Save();
		return true;
	}
}
