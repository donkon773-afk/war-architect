LF_points = createHashMapFromArray [
 ["START",[17570,33070,0]], ["CONVOY",[17360,33270,0]],
 ["PORT",[15677,33144,0]], ["ROAD",[16950,33470,0]],
 ["OBSERVER",[17400,34250,0]], ["MORTAR",[17730,34070,0]],
 ["BASE",[16950,33700,0]], ["AIRFIELD",[16428,34117,0]],
 ["AIRFIELD_WEST",[16260,33780,0]], ["AIRFIELD_EAST",[17170,34080,0]],
 ["RALLY",[18020,34570,0]], ["DETOUR",[17810,33680,0]]
];
LF_stageNames = ["Подготовка", "Разбитая колонна", "Бой в порту", "Вернуться за ранеными", "Открыть небо", "Последний вылет", "Операция завершена"];
LF_tasks = ["LF_convoy","LF_port","LF_escort","LF_fire","LF_depart"];
LF_enemyClasses = ["PLA_PLAN_spec_base","PLA_PLAN_spec_GL","PLA_PLAN_spec_MEDIC","PLA_PLAN_spec_ENG"];
LF_marineClasses = ["rhsusf_usmc_marpat_wd_rifleman","rhsusf_usmc_marpat_wd_autorifleman","rhsusf_usmc_marpat_wd_grenadier","rhsusf_usmc_marpat_wd_rifleman"];
LF_dialogues = call compile preprocessFileLineNumbers "lf\dialogues.sqf";
