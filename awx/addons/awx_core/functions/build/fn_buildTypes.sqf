/*
    AWX_fnc_buildTypes
    Structures of the player-as-faction base building (CfgWarArchitectAWX >> Build, doc section 5c).

    Placement rules:
    "area"    - inside a build area: the player base, a deployed forward base (FOB) or,
                with Build.zoneBuild = 1, an outpost / military base / airport of the side
    "airport" - inside an airport zone owned by the side (aviation only at airfields)
    "fob"     - anywhere at least Build.fobMinEnemyDistance from hostile military zones
    "field"   - anywhere at least Build.fieldMinEnemyDistance from hostile military zones
    "road"    - like "field" and within 25 m of a road (checkpoints)

    Return: <ARRAY> of [id, label, rule, default cost, default build time (s), default limit]
*/
[
    ["fob",         "Передовая база (ПБ)",  "fob",     400, 60, 3],
    ["barracks",    "Казармы",              "area",    150, 40, 3],
    ["lightDepot",  "Лёгкая техника",       "area",    200, 45, 2],
    ["heavyDepot",  "Тяжёлая техника",      "area",    400, 60, 2],
    ["hangar",      "Авиация (ангар)",      "airport", 500, 60, 2],
    ["helipad",     "Вертолётная площадка", "field",   200, 30, 4],
    ["radar",       "РЛС",                  "field",   300, 45, 3],
    ["airDefense",  "ПВО",                  "field",   350, 45, 6],
    ["observation", "Пункт наблюдения",     "field",    80, 20, 6],
    ["checkpoint",  "Блокпост",             "road",    150, 30, 6]
]
