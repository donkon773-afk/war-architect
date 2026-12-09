// Runs on every peer before addon postInit; harmless when War Kit is absent.
BFW_missionCfg = createHashMapFromArray [
    ["sides",[SX_sideW,SX_sideE]],
    ["nations",["CAN","GBR","USA","FRA","UKR","RUS","CHN","IRN","SRB"]],
    ["drive",true], ["driveRoute",true], ["driveBridge",true],
    ["driveConvoy",true], ["driveGuardian",true],
    // РЭБ и дроны (War Kit, этап 3); базы — те же, что в nf\config.sqf: [запад, восток]
    ["ew",true], ["uas",true], ["bases",[[6896,18165],[24714,13780]]],
    // Старт РЭБ и дронов назначает sx\hold.sqf после стартовой паузы (выбор сторон и снаряжения) вместе с настоящими базами.
    // Раньше дроны War Kit взлетали через 150 с от начала миссии — ещё на экране выбора сторон и в арсенале.
    ["ewStart",1e7], ["uasStart",1e7]
];
// Страховка: если sx\hold.sqf не назначил старт (модуль не загрузился), War Kit стартует через 40 минут от начала миссии.
if (isServer) then {
    [] spawn {
        waitUntil { sleep 10; time > 2400 };
        if (!isNil "BFW_cfg" && {(BFW_cfg getOrDefault ["uasStart", 0]) > 1e6} && {!isNil "BFW_fnc_configure"}) then {
            [createHashMapFromArray [["ewStart", time], ["uasStart", time + 60]]] call BFW_fnc_configure;
            diag_log text "SX|HOLD|War Kit запущен страховкой bfw_config.sqf";
        };
    };
};
