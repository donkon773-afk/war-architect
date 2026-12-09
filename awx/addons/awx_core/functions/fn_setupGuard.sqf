/*
    AWX_fnc_setupGuard  (client, spawned by AWX_fnc_postInit)
    In a scenario with autoStart = 1 the game is chosen on the server (AWX_fnc_autoStart),
    so the A3U setup dialog (gui\functions\SetupGUI\fn_setupDialog.sqf) must not stay open.
    Once AWX_autoStarted is public, a dialog that arrives anyway (A3A_setup_saveData set by
    its "sendData" mode) is closed with A3U's own "serverClose" mode, which also clears
    A3A_setup_saveData so the dialog's onUnload does not reopen it.
    Runs until the A3U client init is done, at most 10 minutes.
*/
if (!hasInterface) exitWith {};
if (([["autoStart"], 0] call AWX_fnc_cfg) != 1) exitWith {};
private _until = time + 600;
while { time < _until && {isNil "initClientDone"} } do {
    sleep 0.5;
    if (!isNil "AWX_autoStarted" && {!isNil "A3A_setup_saveData"}) then {
        ["serverClose"] call A3A_fnc_setupDialog;
        ["setupGuard: closed the A3U setup dialog, the scenario starts the game itself"] call AWX_fnc_log;
        ["Antistasi Architect", "Игра запускается по сценарию AWX: фракции и параметры уже выбраны, настраивать ничего не нужно."] call A3A_fnc_customHint;
    };
};
