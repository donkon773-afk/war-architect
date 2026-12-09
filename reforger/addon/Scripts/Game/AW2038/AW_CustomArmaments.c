class AW_CustomArmamentState : JsonApiStruct
{
	string type = "WCS_PROJECTILE_QUEUE";
	string ownerId; string prefab; int ordinal;
	ref array<string> projectiles = {};
	void AW_CustomArmamentState() { RegV("type"); RegV("ownerId"); RegV("prefab"); RegV("ordinal"); RegV("projectiles"); }
}

class AW_CustomArmamentBinding
{
	ScriptComponent weapon;
	Managed queue;
	ScriptInvoker ammoResolved;
	string dispenserProjectile;
	int dispenserCapacity;
	ref array<EntitySlotInfo> slots = {};
	ref AW_CustomArmamentState state;
}

// Optional adapter: no WCS type appears in a compiled type declaration. WCS
// projectiles are real entities in ordered slots, not native muzzle magazines.
class AW_CustomArmaments
{
	protected static string s_LastError;
	static string GetLastError() { return s_LastError; }
	protected static bool Fail(string message) { s_LastError = message; return false; }
	protected static string Prefab(IEntity entity)
	{
		if (!entity || !entity.GetPrefabData()) return "";
		return entity.GetPrefabData().GetPrefabName();
	}

	protected static bool Field(Class instance, string name, out IEntity entity)
	{
		if (!instance) return false;
		typename t = instance.Type();
		for (int i = 0; i < t.GetVariableCount(); i++)
			if (t.GetVariableName(i) == name) return t.GetVariableValue(instance, i, entity);
		return false;
	}

	protected static bool Collect(IEntity entity, typename weaponType, out array<ScriptComponent> weapons, int depth = 0)
	{
		if (!entity) return true;
		if (depth > 32) return Fail("WCS entity hierarchy exceeds 32 levels");
		if (depth > 0 && entity.FindComponent(CharacterControllerComponent)) return true;
		array<Managed> components = {};
		entity.FindComponents(weaponType, components);
		foreach (Managed component : components)
		{
			ScriptComponent weapon = ScriptComponent.Cast(component);
			if (weapon && !weapons.Contains(weapon)) weapons.Insert(weapon);
		}
		if (weapons.Count() > 64) return Fail("Too many WCS armament components");
		IEntity child = entity.GetChildren();
		while (child)
		{
			if (!Collect(child, weaponType, weapons, depth + 1)) return false;
			child = child.GetSibling();
		}
		return true;
	}

	protected static bool ReadWeapon(ScriptComponent weapon, AW_CustomArmamentBinding binding)
	{
		ScriptModule script = GetGame().GetScriptModule();
		Managed queue;
		int size; int amount; int maximum;
		if (!script.Call(weapon, "GetProjectileQueue", false, queue) || !queue) return Fail("WCS GetProjectileQueue unavailable");
		if (!script.Call(queue, "GetSize", false, size) || size < 0 || size > 128) return Fail("Unsupported WCS projectile queue size");
		if (!script.Call(weapon, "GetCurrentProjectileAmount", false, amount) || !script.Call(weapon, "GetMaxProjectileAmount", false, maximum)) return Fail("WCS projectile counters unavailable");
		if (maximum != size) return Fail("WCS queue capacity changed");
		typename slotType = "WCS_Armament_ProjectileSlotInfo".ToType();
		if (!slotType) return Fail("WCS projectile slot type unavailable");
		SlotManagerComponent manager = SlotManagerComponent.Cast(weapon.GetOwner().FindComponent(SlotManagerComponent));
		if (!manager) return Fail("WCS weapon has no SlotManagerComponent");
		array<EntitySlotInfo> allSlots = {};
		manager.GetSlotInfos(allSlots);
		foreach (EntitySlotInfo slot : allSlots)
			if (slot && slot.IsEnabled() && slot.IsInherited(slotType)) binding.slots.Insert(slot);
		// WCS InitSlots uses this same enabled-slot order. Do not guess when a
		// future mod version changes the queue/slot relationship.
		if (binding.slots.Count() != size) return Fail("WCS projectile slot layout differs from queue");
		int occupied;
		for (int i = 0; i < size; i++)
		{
			Managed info;
			if (!script.Call(queue, "GetAt", false, info, i)) return Fail("WCS queue inspection unavailable");
			IEntity attached = binding.slots[i].GetAttachedEntity();
			if (!attached)
			{
				if (info) return Fail("WCS empty slot disagrees with queue");
				binding.state.projectiles.Insert("");
				continue;
			}
			IEntity projectile;
			if (!info || !Field(info, "projectile", projectile) || projectile != attached || !Projectile.Cast(projectile)) return Fail("WCS projectile bookkeeping disagrees with slot");
			string prefab = Prefab(projectile);
			if (prefab.IsEmpty()) return Fail("WCS projectile has no prefab identity");
			binding.state.projectiles.Insert(prefab);
			occupied++;
		}
		if (occupied != amount) return Fail("WCS projectile amount disagrees with occupied slots");
		Managed resolvedInvoker;
		if (!script.Call(queue, "GetOnReplicatedAmmoResolved", false, resolvedInvoker)) return Fail("WCS ammo resolution event unavailable");
		binding.ammoResolved = ScriptInvoker.Cast(resolvedInvoker);
		if (!binding.ammoResolved) return Fail("Unsupported WCS ammo resolution event type");
		binding.weapon = weapon; binding.queue = queue;
		return true;
	}

	protected static bool ReadDispenser(ScriptComponent dispenser, AW_CustomArmamentBinding binding)
	{
		ScriptModule script = GetGame().GetScriptModule();
		int amount;
		if (!script.Call(dispenser, "GetCurrentProjectileAmount", false, amount) || !script.Call(dispenser, "GetMaxProjectileAmount", false, binding.dispenserCapacity)) return Fail("WCS dispenser counters unavailable");
		if (amount < 0 || amount > 128 || binding.dispenserCapacity < amount || binding.dispenserCapacity > 128) return Fail("Unsupported WCS dispenser capacity");
		if (!script.Call(dispenser, "AW_GetProjectilePrefab", false, binding.dispenserProjectile) || binding.dispenserProjectile.IsEmpty()) return Fail("WCS dispenser persistence extension unavailable");
		// Dispensers have a scalar stock, not the indexed projectile-slot queue.
		// Each entry represents one remaining charge of the configured prefab.
		for (int i = 0; i < amount; i++) binding.state.projectiles.Insert(binding.dispenserProjectile);
		binding.weapon = dispenser;
		return true;
	}

	protected static bool FindOwnerId(IEntity weaponOwner, IEntity root, AW_EquipmentData data, array<IEntity> items, out string ownerId)
	{
		ownerId = "ROOT";
		IEntity ancestor = weaponOwner;
		int depth;
		while (ancestor && ancestor != root)
		{
			if (depth++ > 32) return Fail("WCS inventory ancestor chain exceeds 32 levels");
			int itemIndex = items.Find(ancestor);
			if (itemIndex >= 0) { ownerId = data.items[itemIndex].id; return true; }
			ancestor = ancestor.GetParent();
		}
		return true;
	}

	protected static bool Bind(IEntity owner, AW_EquipmentData data, array<IEntity> items, out array<ref AW_CustomArmamentBinding> bindings)
	{
		bindings = {};
		if (!owner || !data || !items || items.Count() != data.items.Count()) return Fail("WCS adapter inventory identity unavailable");
		typename weaponType = "WCS_Armament_WeaponComponent".ToType();
		typename dispenserType = "WCS_Armament_DispenserComponent".ToType();
		if (!weaponType && !dispenserType) return true;
		array<ScriptComponent> weapons = {};
		if (weaponType)
		{
			if (!Collect(owner, weaponType, weapons)) return false;
			foreach (IEntity item : items) if (!Collect(item, weaponType, weapons)) return false;
		}
		if (dispenserType)
		{
			if (!Collect(owner, dispenserType, weapons)) return false;
			foreach (IEntity item : items) if (!Collect(item, dispenserType, weapons)) return false;
		}
		foreach (ScriptComponent weapon : weapons)
		{
			AW_CustomArmamentBinding binding = new AW_CustomArmamentBinding();
			binding.state = new AW_CustomArmamentState();
			bool isDispenser = dispenserType && weapon.IsInherited(dispenserType);
			if (isDispenser) binding.state.type = "WCS_DISPENSER";
			if (!FindOwnerId(weapon.GetOwner(), owner, data, items, binding.state.ownerId)) return false;
			binding.state.prefab = Prefab(weapon.GetOwner());
			if (binding.state.prefab.IsEmpty()) return Fail("WCS weapon has no prefab identity");
			foreach (AW_CustomArmamentBinding previous : bindings)
				if (previous.state.type == binding.state.type && previous.state.ownerId == binding.state.ownerId && previous.state.prefab == binding.state.prefab) binding.state.ordinal++;
			if (isDispenser) { if (!ReadDispenser(weapon, binding)) return false; }
			else if (!ReadWeapon(weapon, binding)) return false;
			bindings.Insert(binding);
		}
		return true;
	}

	static bool CountCapturedType(IEntity owner, string type, out int components, out int projectiles)
	{
		components = 0; projectiles = 0;
		AW_EquipmentData data = new AW_EquipmentData();
		array<IEntity> items = {};
		if (!Capture(owner, data, items)) return false;
		foreach (AW_CustomArmamentState state : data.customArmaments)
		{
			if (state.type != type) continue;
			components++;
			foreach (string prefab : state.projectiles) if (!prefab.IsEmpty()) projectiles++;
		}
		return true;
	}

	static bool Capture(IEntity owner, AW_EquipmentData data, array<IEntity> items)
	{
		s_LastError = "";
		array<ref AW_CustomArmamentBinding> bindings = {};
		if (!Bind(owner, data, items, bindings)) return false;
		data.customArmaments.Clear();
		foreach (AW_CustomArmamentBinding binding : bindings) data.customArmaments.Insert(binding.state);
		data.customArmamentsCaptured = true;
		return true;
	}

	protected static bool Same(AW_CustomArmamentState left, AW_CustomArmamentState right)
	{
		if (left.projectiles.Count() != right.projectiles.Count()) return false;
		for (int i = 0; i < left.projectiles.Count(); i++)
			if (left.projectiles[i] != right.projectiles[i]) return false;
		return true;
	}

	protected static bool CancelFires(IEntity owner, array<IEntity> items)
	{
		typename loadoutType = "WCS_Armament_LoadoutComponent".ToType();
		typename queueType = "WCS_Armament_WeaponQueue".ToType();
		if (!loadoutType || !queueType) return true;
		array<ScriptComponent> loadouts = {};
		if (!Collect(owner, loadoutType, loadouts)) return false;
		foreach (IEntity item : items) if (!Collect(item, loadoutType, loadouts)) return false;
		ScriptModule script = GetGame().GetScriptModule();
		foreach (ScriptComponent loadout : loadouts)
		{
			Managed queues; int count;
			if (!script.Call(loadout, "GetWeaponQueues", false, queues) || !queues || !script.Call(queues, "Count", false, count) || count < 0 || count > 64) return Fail("WCS fire queue enumeration unavailable");
			for (int i = 0; i < count; i++)
			{
				Managed queue; int ignored;
				if (!script.Call(queues, "Get", false, queue, i)) return Fail("WCS fire queue inspection unavailable");
				if (queue && queue.IsInherited(queueType) && !script.Call(queue, "CancelPendingFires", false, ignored)) return Fail("WCS pending fire cancellation unavailable");
			}
		}
		return true;
	}

	protected static bool CancelDispenserFires(IEntity owner, array<IEntity> items)
	{
		typename managerType = "WCS_Armament_DispenserManagerComponent".ToType();
		if (!managerType) return true;
		array<ScriptComponent> managers = {};
		if (!Collect(owner, managerType, managers)) return false;
		foreach (IEntity item : items) if (!Collect(item, managerType, managers)) return false;
		foreach (ScriptComponent manager : managers)
		{
			bool stopped;
			if (!GetGame().GetScriptModule().Call(manager, "AW_StopPersistenceFires", false, stopped) || !stopped) return Fail("WCS dispenser fire cancellation unavailable");
		}
		return true;
	}

	static bool Restore(IEntity owner, AW_EquipmentData data, array<IEntity> items)
	{
		s_LastError = "";
		if (!data || !data.customArmamentsCaptured) return true;
		if (!owner || owner.IsDeleted()) return Fail("Custom armament root no longer exists");
		RplComponent rootRpl = RplComponent.Cast(owner.FindComponent(RplComponent));
		if (rootRpl && rootRpl.IsProxy()) return Fail("Cannot restore custom armaments on proxy root");
		array<ref AW_CustomArmamentBinding> bindings = {};
		if (!Bind(owner, data, items, bindings)) return false;
		int liveQueues; int liveDispensers; int savedQueues; int savedDispensers;
		foreach (AW_CustomArmamentBinding present : bindings)
		{
			if (present.state.type == "WCS_DISPENSER") liveDispensers++;
			else liveQueues++;
		}
		foreach (AW_CustomArmamentState saved : data.customArmaments)
		{
			if (!saved) return Fail("Missing custom armament record");
			if (saved.type == "WCS_DISPENSER") savedDispensers++;
			else if (saved.type == "WCS_PROJECTILE_QUEUE") savedQueues++;
			else return Fail("Unsupported custom armament schema");
		}
		// Older snapshots captured WCS queues before dispenser support existed.
		// Zero smoke is represented by an explicit record with an empty stock;
		// no records of this type means leave the legacy dispenser defaults alone.
		if (liveQueues != savedQueues || (savedDispensers > 0 && liveDispensers != savedDispensers)) return Fail("Saved WCS armament layout is unavailable");
		array<ref AW_CustomArmamentBinding> matched = {};
		// Complete every layout/resource/authority check before clearing a queue.
		foreach (AW_CustomArmamentState state : data.customArmaments)
		{
			AW_CustomArmamentBinding found;
			foreach (AW_CustomArmamentBinding binding : bindings)
				if (binding.state.type == state.type && binding.state.ownerId == state.ownerId && binding.state.prefab == state.prefab && binding.state.ordinal == state.ordinal) found = binding;
			if (!found || matched.Contains(found)) return Fail("Saved WCS armament component is missing");
			if (state.type == "WCS_PROJECTILE_QUEUE" && state.projectiles.Count() != found.slots.Count()) return Fail("Saved WCS projectile slots are missing");
			if (state.type == "WCS_DISPENSER")
			{
				foreach (string charge : state.projectiles)
					if (charge.IsEmpty() || charge != found.dispenserProjectile) return Fail("Saved WCS dispenser projectile type is incompatible");
				bool allowed;
				if (!GetGame().GetScriptModule().Call(found.weapon, "AW_ValidateAmmunitionRestore", false, allowed, state.projectiles.Count(), found.dispenserProjectile) || !allowed) return Fail("WCS dispenser restore preflight failed");
			}
			RplComponent rpl = RplComponent.Cast(found.weapon.GetOwner().FindComponent(RplComponent));
			if (rpl && rpl.IsProxy()) return Fail("Cannot restore proxy WCS weapon");
			SCR_DamageManagerComponent damage = SCR_DamageManagerComponent.Cast(owner.FindComponent(SCR_DamageManagerComponent));
			if (damage && damage.GetState() == EDamageState.DESTROYED && !Same(found.state, state)) return Fail("Cannot alter WCS projectile state on a wreck");
			foreach (string prefab : state.projectiles)
			{
				if (prefab.IsEmpty()) continue;
				Resource resource = Resource.Load(prefab);
				if (!resource || !resource.IsValid()) return Fail("Saved WCS projectile resource unavailable: " + prefab);
			}
			matched.Insert(found);
		}
		if (!CancelFires(owner, items)) return false;
		if (savedDispensers > 0 && !CancelDispenserFires(owner, items)) return false;
		ScriptModule script = GetGame().GetScriptModule();
		for (int w = 0; w < matched.Count(); w++)
		{
			AW_CustomArmamentBinding binding = matched[w];
			AW_CustomArmamentState state = data.customArmaments[w];
			if (Same(binding.state, state)) continue;
			if (state.type == "WCS_DISPENSER")
			{
				bool restored;
				if (!script.Call(binding.weapon, "AW_RestoreAmmunition", false, restored, state.projectiles.Count(), binding.dispenserProjectile) || !restored) return Fail("WCS dispenser restore failed; keep saved snapshot");
				AW_CustomArmamentBinding dispenserCheck = new AW_CustomArmamentBinding();
				dispenserCheck.state = new AW_CustomArmamentState();
				if (!ReadDispenser(binding.weapon, dispenserCheck) || !Same(dispenserCheck.state, state)) return Fail("WCS dispenser stock read-back mismatch");
				continue;
			}
			int ignored; int remaining;
			if (!script.Call(binding.weapon, "ClearAllProjectiles", false, ignored)) return Fail("WCS queue clear unavailable");
			if (!script.Call(binding.weapon, "GetCurrentProjectileAmount", false, remaining) || remaining != 0) return Fail("WCS queue refused clearing (wreck or unsupported authority)");
			array<int> indices = {}; array<RplId> ids = {};
			for (int i = 0; i < state.projectiles.Count(); i++)
			{
				if (state.projectiles[i].IsEmpty()) continue;
				EntitySpawnParams params = new EntitySpawnParams();
				params.TransformMode = ETransformMode.WORLD;
				binding.slots[i].GetWorldTransform(params.Transform);
				IEntity spawned = GetGame().SpawnEntityPrefab(Resource.Load(state.projectiles[i]), owner.GetWorld(), params);
				Projectile projectile = Projectile.Cast(spawned);
				RplComponent rpl = null;
				if (projectile) rpl = RplComponent.Cast(projectile.FindComponent(RplComponent));
				Managed info;
				if (!projectile || !rpl || !script.Call(binding.queue, "LoadProjectileIntoSlot", false, info, i, projectile) || !info)
				{
					if (spawned) RplComponent.DeleteRplEntity(spawned, false);
					return Fail("WCS projectile spawn/slot attachment failed; keep saved snapshot");
				}
				indices.Insert(i); ids.Insert(rpl.Id());
			}
			// Public WCS notification path sends explicit slot indices to proxies.
			if (!script.Call(binding.weapon, "ResupplyProjectilesDelayed", false, ignored, ids, indices)) return Fail("WCS projectile replication unavailable");
			AW_CustomArmamentBinding check = new AW_CustomArmamentBinding();
			check.state = new AW_CustomArmamentState();
			if (!ReadWeapon(binding.weapon, check) || !Same(check.state, state)) return Fail("WCS exact projectile read-back mismatch");
			// This public queue event is an ordinary vanilla ScriptInvoker. Its
			// WCS subscriber derives the HUD values from the actual loaded slots.
			// Direct Invoke avoids reflection's unsupported variadic void args.
			binding.ammoResolved.Invoke();
		}
		return true;
	}

	// Native fixture helper: keep a chosen count of the existing real rounds;
	// deliberately leave holes in their original slots to exercise exact restore.
	static bool MutateForTest(IEntity owner, int rounds, out int changed)
	{
		changed = 0;
		AW_EquipmentData data = new AW_EquipmentData();
		array<IEntity> items = {};
		if (!Capture(owner, data, items)) return false;
		foreach (AW_CustomArmamentState state : data.customArmaments)
		{
			if (state.type == "WCS_DISPENSER")
			{
				int stock = state.projectiles.Count();
				if (stock > 0)
				{
					int keep = Math.Max(0, Math.Min(rounds, stock - 1));
					while (state.projectiles.Count() > keep) state.projectiles.Remove(state.projectiles.Count() - 1);
					changed++;
				}
				continue;
			}
			int left = Math.Max(rounds, 0); bool modified;
			for (int i = state.projectiles.Count() - 1; i >= 0; i--)
			{
				if (state.projectiles[i].IsEmpty()) continue;
				if (left > 0) left--;
				else { state.projectiles[i] = ""; modified = true; }
			}
			if (modified) changed++;
		}
		return Restore(owner, data, items);
	}
}

// The upstream addon publishes this feature define. The extension is omitted
// completely when WCS is absent; the campaign has no mandatory WCS dependency.
// It exposes a small persistence API because the upstream public counter API
// can only add a charge or fire a real grenade. Restoring must never fire.
#ifdef WCS_DEFINES_ARMAMENTS
modded class WCS_Armament_DispenserComponent
{
	ResourceName AW_GetProjectilePrefab() { return m_Projectile; }

	bool AW_ValidateAmmunitionRestore(int count, string projectilePrefab)
	{
		ResourceName requestedPrefab = projectilePrefab;
		if (count < 0 || count > m_iNumProjectiles || count > 128 || requestedPrefab != m_Projectile) return false;
		if (!m_RplComponent || m_RplComponent.IsProxy() || !GetOwner() || GetOwner().GetWorld() != GetGame().GetWorld()) return false;
		Resource resource = Resource.Load(m_Projectile);
		return resource && resource.IsValid();
	}

	bool AW_RestoreAmmunition(int count, string projectilePrefab)
	{
		if (!AW_ValidateAmmunitionRestore(count, projectilePrefab)) return false;
		array<Projectile> replacement = {};
		if (m_IdlePosition)
		{
			int visibleCount = Math.Min(count, MAX_STOWED_PROJECTILES);
			for (int i = 0; i < visibleCount; i++)
			{
				Projectile fresh = SpawnStowedProjectile();
				if (!fresh)
				{
					foreach (Projectile staged : replacement) if (staged) RplComponent.DeleteRplEntity(staged, false);
					return false;
				}
				replacement.Insert(fresh);
			}
		}
		// Stage all required visible charges before removing the old stock.
		GetGame().GetCallqueue().Remove(SpawnInitialStowedProjectiles);
		foreach (Projectile previous : m_aStowedProjectiles) if (previous) RplComponent.DeleteRplEntity(previous, false);
		m_aStowedProjectiles = replacement;
		m_iRemainingNumProjectiles = count;
		Replication.BumpMe();
		OnProjectileCountChanged();
		return GetCurrentProjectileAmount() == count;
	}
}

modded class WCS_Armament_DispenserManagerComponent
{
	bool AW_StopPersistenceFires()
	{
		if (!IsAuthority()) return false;
		GetGame().GetCallqueue().Remove(UpdateHeldPrograms_S);
		for (int i = 0; i < m_aHeldProgramPlayerIds.Count(); i++) m_aHeldProgramPlayerIds[i] = 0;
		for (int k = 0; k < m_aHeldProgramKeys.Count(); k++) m_aHeldProgramKeys[k] = false;
		for (int type = 0; type < 3; type++)
		{
			WCS_Armament_DispenserInfo info = GetInfo(type);
			if (info) info.StopFireModes();
		}
		return true;
	}
}
#endif
