/*
    AWX_fnc_missionTypes
    Mission kinds the officer NPC of the player side hands out (CfgWarArchitectAWX >> Missions, doc section 5g).

    capture   take a hostile zone with the flag action (AWX_fnc_buildCapture)
    recon     stay within Missions.reconRadius of a hostile zone for Missions.reconSeconds
    hunt      kill Missions.huntKills hostile soldiers around a hostile zone
    delivery  drive a supply truck to an own zone or forward base

    Return: <ARRAY> of [id, label, BIS task icon, default reward]
*/
[
    ["capture",  "Захват зоны",     "attack", 400],
    ["recon",    "Разведка зоны",   "scout",  150],
    ["hunt",     "Зачистка района", "kill",   250],
    ["delivery", "Доставка груза",  "truck",  200]
]
