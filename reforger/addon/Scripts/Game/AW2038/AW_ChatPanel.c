// Vanilla chat is used only when the authored/local profile explicitly enables
// this prototype. No exact command phrases or callsigns are required.
modded class SCR_ChatPanel
{
	override protected void SendMessage()
	{
		AW_BrainSession session = AW_BrainSession.s_Instance;
		if (!session || !session.CanCaptureChat() || !m_Widgets.m_MessageEditBox)
		{
			super.SendMessage();
			return;
		}
		string message = m_Widgets.m_MessageEditBox.GetText();
		message.TrimInPlace();
		if (message == "/aw" && AW_CampaignSession.s_Instance)
		{
			GetGame().GetCallqueue().CallLater(AW_CampaignSession.s_Instance.TogglePanel, 100, false);
			return;
		}
		string channel = "SQUAD";
		if (message.Length() > 5 && message.Substring(0, 5) == "/npc ")
		{
			channel = "NPC";
			message = message.Substring(5, message.Length() - 5);
		}
		else if (!message.IsEmpty() && message.Substring(0, 1) == "/")
		{
			// Native private messages and admin commands retain their behavior.
			super.SendMessage();
			return;
		}
		if (!session.SubmitText(message, channel)) super.SendMessage();
	}
}
