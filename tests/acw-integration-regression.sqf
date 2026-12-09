/* Executed by SQF-VM against a minimal configuration, using the production faction filter. */
BIS_fnc_inString={params["_needle","_haystack",["_caseSensitive",true]];if(!_caseSensitive)then{_needle=toLower _needle;_haystack=toLower _haystack;};_haystack find _needle>=0};
ACW_fnc_unitClassAllowed=compile preprocessFileLineNumbers "acw/fn_unitClassAllowed.sqf";
DCW_fnc_factionGetUnits=compile preprocessFileLineNumbers "DCW/functions/System/fn_FactionGetUnits.sqf";
CONFIG_VEHICLES="getNumber(_x >> 'scope')==2"configClasses(configFile>>"CfgVehicles");
private _units=["TEST_FACTION",["Man"],[]]call DCW_fnc_factionGetUnits;
if("pook_PUAZO_spawnerOPFOR"in _units)then{throw "REGRESSION: service spawner treated as recruit/loadout infantry";};
if(!("TEST_Rifleman"in _units))then{throw "REGRESSION: ordinary mod infantry disappeared";};
diag_log "ACW_INTEGRATION_PASS faction filter";
ACW_fnc_sanitizeLoadout=compile preprocessFileLineNumbers "acw/fn_sanitizeLoadout.sqf";
private _loadout=[["TEST_PrivateLauncher","","","",[],[],""],[],["TEST_PublicRifle","","","",[],[],""],[],[],[],"","",[],[]];
private _safe=[_loadout]call ACW_fnc_sanitizeLoadout;
if(count(_safe select 0)!=0 || {(_safe select 2 select 0)!="TEST_PublicRifle"})then{throw "REGRESSION: invalid weapon reached setUnitLoadout or valid weapon removed";};
diag_log "ACW_INTEGRATION_PASS loadout validation";
