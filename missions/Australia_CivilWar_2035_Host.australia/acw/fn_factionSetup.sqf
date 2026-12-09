ACW_factionCache=createHashMap;
ACW_factionPools=createHashMap;
// Reuse DCW's already selected infantry; inspect only the three selected factions
// for specialist vehicles. Do not scan every installed class once for every role.
ACW_enemyInfantry=ENEMY_LIST_UNITS select {[_x]call ACW_fnc_unitClassAllowed};
ACW_friendlyInfantry=FRIENDLY_LIST_UNITS select {[_x]call ACW_fnc_unitClassAllowed};
private _factions=[FACTION_PLAYER,FACTION_ENEMY,FACTION_CIV];
{ACW_factionPools set[_x,[]];}forEach _factions;
private _configs=(format["getNumber(_x >> 'scope')==2 && {getText(_x >> 'faction') in %1}",str _factions])configClasses(configFile>>"CfgVehicles");
{(ACW_factionPools get getText(_x>>"faction"))pushBack(configName _x);if(canSuspend && {_forEachIndex mod 200==0})then{uiSleep 0.001;};}forEach _configs;
if(count ACW_enemyInfantry==0)then{ACW_enemyInfantry=+ENEMY_LIST_UNITS;};
if(count ACW_friendlyInfantry==0)then{ACW_friendlyInfantry=+FRIENDLY_LIST_UNITS;};
ACW_truckClass=[FACTION_PLAYER,"truck","B_Truck_01_box_F"]call ACW_fnc_factionClass;
ACW_carClass=[FACTION_PLAYER,"car","B_MRAP_01_F"]call ACW_fnc_factionClass;
ACW_officerClass=[FACTION_ENEMY,"officer",ACW_enemyInfantry select 0]call ACW_fnc_factionClass;
ACW_enemyArmor=[FACTION_ENEMY,"armor","O_MBT_02_cannon_F"]call ACW_fnc_factionClass;
ACW_enemyAA=[FACTION_ENEMY,"aa","O_APC_Tracked_02_AA_F"]call ACW_fnc_factionClass;
ACW_enemyStaticAA=[FACTION_ENEMY,"staticAA","O_static_AA_F"]call ACW_fnc_factionClass;
ACW_enemyPlane=[FACTION_ENEMY,"plane","O_Plane_CAS_02_dynamicLoadout_F"]call ACW_fnc_factionClass;
ACW_friendlyMedic=[FACTION_PLAYER,"medic",ACW_friendlyInfantry select 0]call ACW_fnc_factionClass;
ACW_friendlyPilot=[FACTION_PLAYER,"pilot",ACW_friendlyInfantry select 0]call ACW_fnc_factionClass;
ACW_civilianClass=[FACTION_CIV,"rifle","C_man_polo_1_F"]call ACW_fnc_factionClass;
diag_log format["[ACW] Factions player=%1 enemy=%2 civilians=%3 allies=%4 friendlySide=%5 enemySide=%6 cachedClasses=%7",FACTION_PLAYER,FACTION_ENEMY,FACTION_CIV,FACTION_FRIENDLY,SIDE_FRIENDLY,SIDE_ENEMY,count _configs];
