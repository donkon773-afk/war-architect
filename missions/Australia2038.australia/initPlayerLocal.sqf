/*
    Client start. The server restores the player's stored state for his UID
    (A38_fnc_playerJoin -> A38_fnc_playerRestore). In singleplayer the death of the player
    ends the session; the Killed handler asks the server to save first, so the war
    continues from that point on the next start. In multiplayer the player respawns at the base.
*/
// The headless client owns the groups handed over by A38_fnc_physHandoff: their vehicles keep to the roads from there.
if (!hasInterface && {!isServer}) then { [] spawn { while { true } do { [] call A38_fnc_roadMarch; sleep 5; }; }; };
if (!hasInterface) exitWith {};
waitUntil { !isNil "A38_READY" && {A38_READY} };

[] call A38_fnc_briefing;

[player] call A38_fnc_sofClient;
[player] call A38_fnc_sofRadioClient;
[] call A38_fnc_sofLogisticsClient;
[] spawn A38_fnc_sofActClient;
[] spawn A38_fnc_flagClient;

// Conversations with NPCs (Multi-Agent Combat Simulator): with the mod loaded and the A38_MACS parameter on
if ((["A38_MACS", 1] call BIS_fnc_getParamValue) == 1 && {!isNil "JLC_fnc_rpClient"}) then { [] spawn JLC_fnc_rpClient; };

player addEventHandler ["Killed", {
    if (isMultiplayer) then {
        A38_SAVE_REQUEST = true;
        publicVariableServer "A38_SAVE_REQUEST";
    } else {
        [] call A38_fnc_save;
    };
}];
player addEventHandler ["Respawn", {
    [player] call A38_fnc_sofClient;
    [player] call A38_fnc_sofRadioClient;
    [] call A38_fnc_sofLogisticsClient;
    private _class = missionNamespace getVariable ["A38_PLAYER_CLASS", ""];
    // The deputy led the group while the player was down. A soldier of someone else's unit stays a soldier.
    private _uid = getPlayerUID player;
    private _mine = ((units group player) findIf { (_x getVariable ["A38_sofUid", ""]) == _uid }) >= 0;
    [player, missionNamespace getVariable ["A38_SOF_ORIGIN", ""], _class, true, _mine] call A38_fnc_sofApply;
}];

[] spawn A38_fnc_clientLoop;
[] spawn {
    sleep 3;
    [[
        ["Australia 2038 V3", "<t size='1.4' font='PuristaBold'>%1</t><br/>"],
        ["Перт, ноябрь 2038", "%1<br/>"],
        ["Меню действий → Планшет ССО: задания, закупка, базы", "<t size='0.8'>%1</t>"]
    ]] spawn BIS_fnc_typeText;
};
