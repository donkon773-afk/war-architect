class AW_Bootstrap
{
	static void LoadProfile()
	{
		if (!GetGame() || !GetGame().InPlayMode()) return;
		if (!FileIO.FileExists("$profile:AW2038.json")) return;
		if (AW_BrainSession.s_Instance) return;
		AW_BootOptions options = new AW_BootOptions();
		if (!options.LoadFromFile("$profile:AW2038.json") || !options.enabled) return;
		AW_BrainSession.Start(options);
	}
}

modded class ArmaReforgerScripted
{
	override bool OnGameStart()
	{
		bool result = super.OnGameStart();
		Print("[AW2038] Fractured Frontier script module loaded (protocol 1; local prototype)");
		GetCallqueue().CallLater(AW_Bootstrap.LoadProfile, 1500, false);
		return result;
	}

	override void OnGameEnd()
	{
		GetCallqueue().Remove(AW_Bootstrap.LoadProfile);
		AW_CampaignSession.Stop();
		AW_BrainSession.Stop();
		super.OnGameEnd();
	}
}
