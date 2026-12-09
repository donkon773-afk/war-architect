/* QA-copy preInit instrumentation only. Observes; never clicks/closes UI or changes simulation. */
diag_log format ["[ACW][WATCHDOG] PREINIT tick=%1 time=%2 paused=%3 displays=%4",diag_tickTime,time,isGamePaused,allDisplays apply {ctrlIDD _x}];
{
    private _units=getArray (_x >> "units");
    private _weapons=getArray (_x >> "weapons");
    if ((_units findIf {!(_x isEqualType "")}) >= 0 || {(_weapons findIf {!(_x isEqualType "")}) >= 0}) then {
        diag_log format ["[ACW][WATCHDOG] MALFORMED_PATCH name=%1 units=%2 weapons=%3",configName _x,_units,_weapons];
    };
} forEach ("true" configClasses (configFile >> "CfgPatches"));
ACW_qaWatchdogNext = -1;
addMissionEventHandler ["EachFrame", {
    if (diag_tickTime < ACW_qaWatchdogNext) exitWith {};
    ACW_qaWatchdogNext = diag_tickTime + 10;
    diag_log format ["[ACW][WATCHDOG] FRAME tick=%1 time=%2 frame=%3 paused=%4 displays=%5 player=%6 alive=%7 dcwReady=%8 acwReady=%9",
        diag_tickTime,time,diag_frameNo,isGamePaused,allDisplays apply {ctrlIDD _x},player,alive player,
        missionNamespace getVariable ["DCW_clientReady",false],missionNamespace getVariable ["ACW_ready",false]];
    if (time == 0 || {isGamePaused && {isNull player}}) then {
        {
            private _display = _x;
            private _texts = (allControls _display) select {ctrlType _x in [0,13] && {ctrlShown _x} && {ctrlText _x != ""}};
            _texts = (_texts select [0,6]) apply {[ctrlIDC _x,(ctrlText _x) select [0,160]]};
            if (count _texts > 0) then {diag_log format ["[ACW][WATCHDOG] DISPLAY id=%1 texts=%2",ctrlIDD _display,_texts];};
        } forEach allDisplays;
    };
}];
