/* [id, category, label, class, cost, mode]. Only installed public classes. */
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
ACW_catalog = _rows select {
 private _cfg = configFile >> "CfgVehicles" >> (_x select 3);
 isClass _cfg && {getNumber (_cfg >> "scope") == 2}
};
ACW_groups = missionNamespace getVariable ["ACW_groups",[]];
ACW_assets = missionNamespace getVariable ["ACW_assets",[]];
ACW_catalog
