// Порядок ролей одинаков в каталогах отделений и в патрулях карты.
NF_nationRoles = ["sl","rifle","mg","at","medic","marksman","gl"];
NF_nations = [
    ["AU","Австралия",["ADFRC_MD_AMCU_Soldier_SectionComm","ADFRC_MD_AMCU_Soldier_F","ADFRC_MD_AMCU_Soldier_LMG","ADFRC_MD_AMCU_Soldier_LATGunner","ADFRC_MD_AMCU_Soldier_CFA","ADFRC_MD_AMCU_Soldier_Marksman","ADFRC_MD_AMCU_Soldier_Grenadier"]],
    ["DE","Германия",["CUP_B_GER_Soldier_TL","CUP_B_GER_Soldier","CUP_B_GER_Soldier_MG","CUP_B_GER_Soldier_AT","CUP_B_GER_Medic","CUP_B_GER_Soldier_Sniper","CUP_B_GER_Soldier_GL"]],
    ["CZ","Чехия",["CUP_B_CZ_Soldier_SL_WDL","CUP_B_CZ_Soldier_WDL","CUP_B_CZ_Soldier_MG_WDL","CUP_B_CZ_Soldier_AT_WDL","CUP_B_CZ_Medic_WDL","CUP_B_CZ_Soldier_Marksman_WDL","CUP_B_CZ_Soldier_805_GL_WDL"]],
    ["HR","Хорватия",["CRO_Army_Soldier_SL","CRO_Army_Soldier_VHSD2","CRO_Army_soldier_AR_Minimi","CRO_Army_soldier_M136","CRO_Army_Medic","CRO_Army_sniper","CRO_Army_Soldier_VHSD2_BG"]],
    ["UA","Украина",["CUP_B_AFU_Soldier_SquadLeader","CUP_B_AFU_Soldier_Rifleman","CUP_B_AFU_Soldier_Machinegunner","CUP_B_AFU_Soldier_Rifleman_AT","CUP_B_AFU_Soldier_Medic","CUP_B_AFU_Soldier_Marksman","CUP_B_AFU_Soldier_Grenadier"]]
] select {isClass (configFile >> "CfgVehicles" >> ((_x select 2) select 1))};
