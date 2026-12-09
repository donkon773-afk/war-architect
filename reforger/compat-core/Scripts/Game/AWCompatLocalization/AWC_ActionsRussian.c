// Display getters only: action identifiers, requirements and RPC payloads keep
// their original values. These hooks also cover dynamically changed reasons.
modded class AROR_CaptureLocationAction
{
	override bool CanBePerformedScript(IEntity user)
	{
		bool result = super.CanBePerformedScript(user); SetCannotPerformReason(AWC_RussianText.Translate(GetCannotPerformReason())); return result;
	}
	override bool GetActionNameScript(out string outName)
	{
		bool result = super.GetActionNameScript(outName); outName = AWC_RussianText.Translate(outName); return result;
	}
}
modded class AROR_GarageRetrieveAction
{
	override bool GetActionNameScript(out string outName)
	{
		bool result = super.GetActionNameScript(outName); outName = AWC_RussianText.Translate(outName); return result;
	}
}
modded class AROR_GarageStoreAction
{
	override bool GetActionNameScript(out string outName)
	{
		bool result = super.GetActionNameScript(outName); outName = AWC_RussianText.Translate(outName); return result;
	}
}
modded class AROR_RecruitRiflemanAction
{
	override bool CanBePerformedScript(IEntity user)
	{
		bool result = super.CanBePerformedScript(user); SetCannotPerformReason(AWC_RussianText.Translate(GetCannotPerformReason())); return result;
	}
	override bool GetActionNameScript(out string outName)
	{
		bool result = super.GetActionNameScript(outName); outName = AWC_RussianText.Translate(outName); return result;
	}
}
modded class AROR_LoadLoadoutSlotAction
{
	override bool CanBePerformedScript(IEntity user)
	{
		bool result = super.CanBePerformedScript(user); SetCannotPerformReason(AWC_RussianText.Translate(GetCannotPerformReason())); return result;
	}
	override bool GetActionNameScript(out string outName)
	{
		bool result = super.GetActionNameScript(outName); outName = AWC_RussianText.Translate(outName); return result;
	}
}
modded class AROR_SaveLoadoutSlotAction
{
	override bool GetActionNameScript(out string outName)
	{
		bool result = super.GetActionNameScript(outName); outName = AWC_RussianText.Translate(outName); return result;
	}
}
modded class SCR_ConfigurableDialogUi
{
	override void SetTitle(string text) { super.SetTitle(AWC_RussianText.Translate(text)); }
	override void SetMessage(string text) { super.SetMessage(AWC_RussianText.Translate(text)); }
	override protected SCR_InputButtonComponent CreateButton(SCR_ConfigurableDialogUiButtonPreset buttonPreset)
	{
		// Leave the registered config class untouched. Translate the actual native
		// button after its layout, actions, sounds and tag have been initialized.
		SCR_InputButtonComponent button = super.CreateButton(buttonPreset);
		if (button && buttonPreset) button.SetLabel(AWC_RussianText.Translate(buttonPreset.GetLabel()));
		return button;
	}
}
modded class AROR_TextUtils
{
	override static string FormatEnumName(string enumName) { return AWC_RussianText.Translate(super.FormatEnumName(enumName)); }
}
modded class AROR_MissionMapMarkers
{
	override protected static string Caption(AROR_MissionBoardComponent board, AROR_MissionInfo info, bool destination)
	{
		return AWC_RussianText.Translate(super.Caption(board, info, destination));
	}
}
modded class AROR_OperationMapMarkers
{
	override static string Caption(notnull AROR_OperationThreatInfo info, int etaRemaining)
	{
		return AWC_RussianText.Translate(super.Caption(info, etaRemaining));
	}
}
modded class AROR_QRFMapIntel
{
	override static string Label(int kind) { return AWC_RussianText.Translate(super.Label(kind)); }
}
