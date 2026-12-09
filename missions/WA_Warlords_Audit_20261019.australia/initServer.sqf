diag_log format ["[NeroWL Mission] WA_Warlords_Audit_20261019: world=%1 multiplayer=%2 server=%3", worldName, isMultiplayer, isServer];
NeroAI_maxEnemyArmyGroups=10;
NeroAI_maxEnemyGroups=3;
call compile preprocessFileLineNumbers "neroWL\fn_applySettings.sqf";
[] execVM "auditSmoke.sqf";
