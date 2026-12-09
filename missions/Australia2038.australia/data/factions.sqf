/*
    Faction templates: [id, Russian name, side index, preferred CfgFactionClasses, fallback CfgFactionClasses,
    optional factions that add their vehicles, optional word an infantry class must hold]

    07.11.2026: Australia is ADF Re-Cut, Canada is Task Force Canada: its men and its vehicles are factions of their
    own, and only the arid dress of its infantry fits the map.

    02.11.2026: Western coalition = Australia (local forces) + USA (Army and Marines), UK, Canada, France,
    Bundeswehr, Ukraine; Eastern coalition = Russia, Iran, China, Takistan, Ardistan; separatists unchanged.
    Preferred classes come from the War Architect catalog scan of 02.11.2026 (dist/mod-assets.json); mods whose
    requiredAddons are not installed were avoided (SASR needs NIArms, UFP needs FA_UAF_Core, CUP Iranian needs
    CDF_Ext), so Ukraine uses CUP and Iran uses CFP. A38_fnc_factionsResolve checks every class again at mission
    start and falls back, with an RPT warning, when a mod is not loaded.
    VME PLA factions are INDEPENDENT in their own config; units are always created in a group of the template
    side, which makes them EAST.
*/
[
    ["AUS",    "Силы обороны Австралии",           0, ["ADFRC_F_MD", "ADFRC_F_GWOT"],                                    ["BLU_T_F", "BLU_F"]],
    ["US",     "Армия США",                        0, ["rhs_faction_usarmy_d", "rhs_faction_usarmy_wd"],                ["BLU_F"]],
    ["USMC",   "Морская пехота США",               0, ["rhs_faction_usmc_d", "rhs_faction_usmc_wd", "CUP_B_USMC"],      ["BLU_F"]],
    ["UK",     "Британская армия",                 0, ["B_UKMBAdesert", "UK3CB_BAF_Faction_Army_Desert", "UK3CB_BAF_Faction_Army_MTP"], ["BLU_F"]],
    ["CA",     "Вооружённые силы Канады",          0, ["TFC_DRESS_1997_2019_A3", "TFC_DRESS_2002_2019_A3"],             ["BLU_F"], ["TFC_CAF_A3_ARMY", "TFC_CONCEPT_A3"], "_ar_f"],
    ["FR",     "Армия Франции",                    0, ["France"],                                                        ["BLU_F"]],
    ["DE",     "Бундесвер",                        0, ["CUP_B_GER", "CFP_B_DEARMY_WDL"],                                ["BLU_F"]],
    ["UA",     "Вооружённые силы Украины",         0, ["CUP_B_AFU", "b_afougf"],                                         ["BLU_F"]],
    ["PLA",    "НОАК (Китай)",                     1, ["O_ChinaD", "PLA_Faction", "PLADES_Faction"],                     ["OPF_T_F", "OPF_F"]],
    ["RU",     "Вооружённые силы РФ",              1, ["rhs_faction_msv", "rhs_faction_vdv"],                            ["OPF_F"]],
    ["IR",     "Вооружённые силы Ирана",           1, ["CFP_O_IRARMY"],                                                  ["OPF_F"]],
    ["TK",     "Армия Такистана",                  1, ["UK3CB_TKA_O", "CUP_O_TK"],                                       ["OPF_F"]],
    ["ARD",    "Армия Ардистана",                  1, ["UK3CB_ARD_O"],                                                   ["OPF_F"]],
    ["SEP",    "Вооружённые силы ОРА",             2, ["UK3CB_LDF_I"],                                                   ["IND_F"]],
    ["SEPMIL", "Ополченцы ОРА",                    2, ["UK3CB_LNM_I"],                                                   ["IND_G_F"]]
]
