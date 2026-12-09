/* [id, category, label, class, cost, mode]. Only installed public classes. */
if(missionNamespace getVariable["ACW_catalogBuilding",false])exitWith{missionNamespace getVariable["ACW_catalog",[]]};
ACW_catalogBuilding=true;ACW_catalogLoading=true;ACW_catalogProcessed=0;
private _started=diag_tickTime;
if(isNil "ACW_publicVehicles" || {count ACW_publicVehicles==0})then{
 ACW_publicVehicles=("getNumber(_x >> 'scope')==2"configClasses(configFile>>"CfgVehicles"))apply{configName _x};
};
ACW_catalogTotal=count ACW_publicVehicles;
ACW_groupRecipes = [
 ["team_rifle",["B_Soldier_TL_F","B_Soldier_AR_F","B_Soldier_GL_F","B_medic_F","B_Soldier_LAT_F","B_Soldier_F"]],
 ["team_at",["B_Soldier_TL_F","B_Soldier_AT_F","B_Soldier_AAT_F","B_medic_F"]],
 ["team_recon",["B_recon_TL_F","B_recon_M_F","B_recon_LAT_F","B_recon_medic_F"]],
 ["team_support",["B_Soldier_TL_F","B_soldier_M_F","B_Soldier_AR_F","B_Soldier_AAR_F","B_Soldier_AA_F","B_medic_F"]],
 ["team_engineer",["B_Soldier_TL_F","B_engineer_F","B_soldier_repair_F"]]
];
private _rows = [
 ["quad","Наземная техника","Квадроцикл","B_Quadbike_01_F",50,"vehicle"],
 ["offroad","Наземная техника","Пикап","C_Offroad_01_F",100,"vehicle"],
 ["hunter","Наземная техника","Hunter — транспорт","B_MRAP_01_F",180,"vehicle"],
 ["hunter_hmg","Наземная техника","Hunter — пулемёт","B_MRAP_01_hmg_F",340,"vehicle"],
 ["hunter_gmg","Наземная техника","Hunter — гранатомёт","B_MRAP_01_gmg_F",420,"vehicle"],
 ["truck","Наземная техника","HEMTT — перевозка отделения","B_Truck_01_transport_F",260,"vehicle"],
 ["fuel","Наземная техника","HEMTT — топливо","B_Truck_01_fuel_F",350,"vehicle"],
 ["repair","Наземная техника","HEMTT — ремонт","B_Truck_01_Repair_F",450,"vehicle"],
 ["ammo","Наземная техника","HEMTT — боеприпасы","B_Truck_01_ammo_F",500,"vehicle"],
 ["marshall","Наземная техника","AMV-7 Marshall","B_APC_Wheeled_01_cannon_F",850,"vehicle"],
 ["panther","Наземная техника","IFV-6c Panther","B_APC_Tracked_01_rcws_F",750,"vehicle"],
 ["cheetah","Наземная техника","IFV-6a Cheetah — ПВО","B_APC_Tracked_01_AA_F",1000,"vehicle"],
 ["slammer","Наземная техника","M2A1 Slammer","B_MBT_01_cannon_F",1500,"vehicle"],
 ["littlebird","Вертолёты","MH-9 Hummingbird","B_Heli_Light_01_F",450,"vehicle"],
 ["pawnee","Вертолёты","AH-9 Pawnee","B_Heli_Light_01_dynamicLoadout_F",800,"vehicle"],
 ["ghosthawk","Вертолёты","UH-80 Ghost Hawk","B_Heli_Transport_01_F",900,"vehicle"],
 ["mohawk","Вертолёты","CH-49 Mohawk — тяжёлый транспорт","I_Heli_Transport_02_F",1000,"vehicle"],
 ["orca","Вертолёты","PO-30 Orca — транспорт","O_Heli_Light_02_unarmed_F",700,"vehicle"],
 ["blackfoot","Вертолёты","AH-99 Blackfoot","B_Heli_Attack_01_dynamicLoadout_F",1600,"vehicle"],
 ["wipeout","Самолёты","A-164 Wipeout — штурмовик","B_Plane_CAS_01_dynamicLoadout_F",1800,"vehicle"],
 ["buzzard","Самолёты","A-143 Buzzard — штурмовик","I_Plane_Fighter_03_dynamicLoadout_F",1300,"vehicle"],
 ["neophron","Самолёты","To-199 Neophron — штурмовик","O_Plane_CAS_02_dynamicLoadout_F",1700,"vehicle"],
 ["rifleman","Бойцы","Стрелок в ваш отряд","B_Soldier_F",60,"unit"],
 ["medic","Бойцы","Медик в ваш отряд","B_medic_F",100,"unit"],
 ["ar","Бойцы","Пулемётчик в ваш отряд","B_Soldier_AR_F",100,"unit"],
 ["grenadier","Бойцы","Гранатомётчик в ваш отряд","B_Soldier_GL_F",85,"unit"],
 ["lat","Бойцы","Стрелок с ПТРК в ваш отряд","B_Soldier_LAT_F",100,"unit"],
 ["at","Бойцы","Специалист ПТ в ваш отряд","B_Soldier_AT_F",140,"unit"],
 ["aa","Бойцы","Специалист ПВО в ваш отряд","B_Soldier_AA_F",150,"unit"],
 ["marksman","Бойцы","Марксман в ваш отряд","B_soldier_M_F",120,"unit"],
 ["engineer","Бойцы","Инженер в ваш отряд","B_engineer_F",110,"unit"],
 ["pilot","Бойцы","Пилот в ваш отряд","B_Helipilot_F",100,"unit"],
 ["crew","Бойцы","Член экипажа в ваш отряд","B_crew_F",70,"unit"],
 ["team_rifle","Отряды","Стрелковое отделение — 6 бойцов","B_Soldier_TL_F",420,"group"],
 ["team_at","Отряды","Противотанковая группа — 4 бойца","B_Soldier_TL_F",380,"group"],
 ["team_recon","Отряды","Разведгруппа — 4 бойца","B_recon_TL_F",450,"group"],
 ["team_support","Отряды","Группа огневой поддержки — 6 бойцов","B_Soldier_TL_F",520,"group"],
 ["team_engineer","Отряды","Инженерная группа — 3 бойца","B_Soldier_TL_F",250,"group"]
];
// These appear only when the corresponding locally loaded RHS addon supplies them.
_rows append [
 ["rhs_hmmwv","Наземная техника","RHS HMMWV M2","rhsusf_m1025_w_m2",330,"vehicle"],
 ["rhs_bradley","Наземная техника","RHS M2A3 Bradley","RHS_M2A3_BUSKIII_wd",900,"vehicle"],
 ["rhs_abrams","Наземная техника","RHS M1A2 Abrams","rhsusf_m1a2sep1wd_usarmy",1650,"vehicle"],
 ["rhs_uh60","Вертолёты","RHS UH-60M","RHS_UH60M",900,"vehicle"],
 ["rhs_ah64","Вертолёты","RHS AH-64D","RHS_AH64D_wd",1750,"vehicle"],
 ["rhs_a10","Самолёты","RHS A-10A","RHS_A10",1850,"vehicle"]
];
// Every public, spawnable unit/vehicle from every currently loaded mod is discoverable.
// Keep tuned prices for the original rows; derive transparent defaults for additional classes.
// Group recipes do not replace the individual soldier class in the public catalog.
private _known=createHashMapFromArray((_rows select{(_x select 5)!="group"})apply{[toLower(_x select 3),true]});
{
 private _class=_x;
 if(isNil{_known get(toLower _class)})then{
 if(_class isKindOf "LandVehicle" || {_class isKindOf "Air"} || {_class isKindOf "Ship"} || {_class isKindOf "CAManBase"})then{
  private _cfg=configFile>>"CfgVehicles">>_class;
  private _label=getText(_cfg>>"displayName");
  if(_label!="")then{
   private _category="Наземная техника";private _cost=220;private _mode="vehicle";
   if(_class isKindOf "Truck_F")then{_cost=320;};
   if(_class isKindOf "Wheeled_APC_F")then{_cost=850;};
   if(_class isKindOf "Tank")then{_cost=if(getNumber(_cfg>>"armor")>=400)then{1500}else{900};};
   if(_class isKindOf "StaticWeapon")then{_category="Стационарное вооружение";_cost=300;};
   if(_class isKindOf "Helicopter")then{_category="Вертолёты";_cost=if(count("true"configClasses(_cfg>>"Turrets"))>0)then{1100}else{650};};
   if(_class isKindOf "Plane")then{_category="Самолёты";_cost=1600;};
   if(_class isKindOf "Ship")then{_category="Катера и корабли";_cost=400;};
   if(getNumber(_cfg>>"isUav")==1)then{_category="Беспилотники";_cost=600;};
   if(_class isKindOf "CAManBase")then{_category="Бойцы";_cost=80;_mode="unit";};
   _rows pushBack ["mod_"+_class,_category,_label,_class,_cost,_mode];
   _known set[toLower _class,true];
  };
 };
 };
 ACW_catalogProcessed=_forEachIndex+1;
 if(canSuspend && {_forEachIndex mod 200==0})then{uiSleep 0.001;};
}forEach ACW_publicVehicles;
// Generic bought squads follow the player's selected faction.
private _rifle=ACW_friendlyInfantry select 0;
private _leader=[FACTION_PLAYER,"officer",_rifle]call ACW_fnc_factionClass;
private _medic=[FACTION_PLAYER,"medic",_rifle]call ACW_fnc_factionClass;
private _engineer=[FACTION_PLAYER,"engineer",_rifle]call ACW_fnc_factionClass;
private _pick={params["_needles"];private _pool=ACW_friendlyInfantry select {private _name=toLower _x;(_needles findIf{_name find _x>=0})>=0};if(count _pool>0)then{selectRandom _pool}else{_rifle}};
private _ar=[["_ar_","_ar","_mg","machinegun"]]call _pick;
private _at=[["_at","_lat","antitank"]]call _pick;
private _mark=[["marksman","sniper","_m_f"]]call _pick;
ACW_groupRecipes=[
 ["team_rifle",[_leader,_ar,_rifle,_medic,_at,_rifle]],
 ["team_at",[_leader,_at,_at,_medic]],
 ["team_recon",[_leader,_mark,_at,_medic]],
 ["team_support",[_leader,_mark,_ar,_ar,_at,_medic]],
 ["team_engineer",[_leader,_engineer,_engineer]]
];
{if((_x select 5)=="group")then{_x set[3,_leader];};}forEach _rows;
private _catalog = _rows select {
 private _cfg = configFile >> "CfgVehicles" >> (_x select 3);
 isClass _cfg && {getNumber (_cfg >> "scope") == 2} && {!((_x select 3)isKindOf "CAManBase") || {[(_x select 3)]call ACW_fnc_unitClassAllowed}}
};
// Keep the same prices in every faction and make Patriot the most expensive AA.
private _aaMax=0;
{if(([(_x select 3)]call ACW_fnc_defenceProfile)select 0=="sam")then{_aaMax=_aaMax max(_x select 4);};}forEach _catalog;
{private _n=toLower((_x select 3)+" "+(_x select 2));if(_n find "patriot">=0 || {_n find "mim104">=0})then{_x set[4,(_aaMax+1500)max 6000];};}forEach _catalog;
private _categories=["Все типы"];
private _factions=[["","Все фракции"]];
private _factionNames=createHashMap;
{
 private _cfg=configFile>>"CfgVehicles">>(_x select 3);
 private _faction=getText(_cfg>>"faction");
 private _factionName=_factionNames get _faction;
 if(isNil "_factionName")then{_factionName=getText(configFile>>"CfgFactionClasses">>_faction>>"displayName");if(_factionName=="")then{_factionName=if(_faction=="")then{"Без фракции"}else{_faction};};_factionNames set[_faction,_factionName];if(_faction!="")then{_factions pushBack[_faction,_factionName];};};
 _x pushBack _faction;_x pushBack _factionName;_x pushBack(toLower((_x select 2)+" "+(_x select 3)+" "+_factionName));
 _categories pushBackUnique(_x select 1);
 if(canSuspend && {_forEachIndex mod 200==0})then{uiSleep 0.001;};
}forEach _catalog;
// Publish the completed data together. An open HQ never sees half-built row metadata.
ACW_catalog=_catalog;ACW_shopCategories=_categories;ACW_shopFactions=_factions;
ACW_shopCategory="Все типы";ACW_shopFaction="";ACW_shopSearch="";ACW_shopPage=0;
ACW_catalogVersion=(missionNamespace getVariable["ACW_catalogVersion",0])+1;
ACW_catalogLoading=false;ACW_catalogBuilding=false;
diag_log format["[ACW] Catalog: %1 entries from %2 factions in %3 seconds",count ACW_catalog,count ACW_shopFactions-1,diag_tickTime-_started];
ACW_groups = missionNamespace getVariable ["ACW_groups",[]];
ACW_assets = missionNamespace getVariable ["ACW_assets",[]];
ACW_catalog
