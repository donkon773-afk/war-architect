// BI 1.9's support-station destructor calls InitValidSetup again. Item stations
// require the game-mode catalog there, which may already be destroyed on load.
// Release this station's subscriptions without revalidating gameplay services.
// Startup validation and every resupply action remain on the native path.
modded class SCR_BaseItemSupportStationComponent
{
	override void OnDelete(IEntity owner)
	{
		if (GetGame()) GetGame().GetCallqueue().Remove(DelayedInit);
		if (!owner || SCR_Global.IsEditMode()) return;

		AddRemoveOnDamageStateChanged(owner, false);
		if (UsesRange() && m_eCurrentDamageState != EDamageState.DESTROYED)
		{
			SCR_SupportStationManagerComponent manager = SCR_SupportStationManagerComponent.GetInstance();
			if (manager) manager.RemoveSupportStation(this);
		}

		// Unsubscribe even when the station manager disappeared before this entity.
		// Removing an unregistered callback is safe, including partial initialization.
		SCR_ResourceComponent resource = SCR_ResourceComponent.FindResourceComponent(owner);
		if (!resource && owner.GetParent()) resource = SCR_ResourceComponent.FindResourceComponent(owner.GetParent());
		if (resource) resource.TEMP_GetOnInteractorReplicated().Remove(TEMP_OnInteractorReplicated);
	}
}
