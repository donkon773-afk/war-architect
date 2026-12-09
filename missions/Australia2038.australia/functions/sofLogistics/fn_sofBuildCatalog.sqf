/* [kind, label, price, classname, description, markerType, per-player limit] */
private _mod = { params ["_class", "_vanilla"]; [_vanilla, _class] select (isClass (configFile >> "CfgVehicles" >> _class)) };
[
    ["BASE", "Полевой штаб", 460, "Land_Cargo_HQ_V1_F", "Опорная база с арсеналом, пунктом переброски и зоной строительства обороны.", "b_hq", 2],
    ["CAMP", "Перевалочный лагерь", 120, "Land_TentA_F", "Точка переброски для вашего пешего отряда. Нужны два безопасных пункта.", "b_inf", 4],
    ["MG", "Станковый пулемёт", 130, ["RHS_M2StaticMG_D", "B_HMG_01_high_F"] call _mod, "Пулемёт на высокой установке. Без стрелка.", "b_inf", 4],
    ["AT", "Пусковая установка ПТУР", 350, ["RHS_TOW_TriPod_D", "B_static_AT_F"] call _mod, "Стационарный ПТУР. Без расчёта.", "b_antitank", 3],
    ["MORTAR", "82-мм миномёт", 310, ["RHS_M252_D", "B_Mortar_01_F"] call _mod, "Огневая поддержка базы. Без расчёта.", "b_mortar", 2],
    ["AA", "Пусковая установка ПВО", 950, "B_SAM_System_03_F", "Зенитные ракеты с автономным расчётом и приёмом целей от РЛС НАТО.", "b_antiair", 2],
    ["RADAR", "РЛС ПВО", 680, "B_Radar_System_01_F", "Дежурная РЛС передаёт воздушные отметки по линии обмена данными.", "b_antiair", 2],
    ["COMMS", "Центр связи", 260, "Land_TTowerSmall_1_F", "Радиорелейная вышка расширяет покрытие сети НАТО.", "b_signal", 3]
]
