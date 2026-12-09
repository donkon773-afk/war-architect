// War Architect · модули сценария (templates\modules). Подключение в init.sqf миссии:
//     [] execVM "aw\aw_init.sqf";
// Выполняется на каждой машине. Настройки — AW_cfg (HashMap); миссия может задать её раньше, иначе берутся значения ниже.
// Каждый модуль грузится отдельно: сбой одного не роняет остальные (строка "AW|LOAD|..." в RPT).
//
//   view   — дальность прорисовки: пешком / авиация (и камера дрона) / Зевс, с удержанием после посадки
//   hcfix  — отряды High Command слушаются приказов, даже если кто-то остановил командира doStop
//   hold   — стартовая пауза, пока ведущий подбирает снаряжение в Арсенале
//   ew     — РЭБ: чужие дроны в зоне глушилки падают, запуск FPV в зону РЭБ запрещён (AW_fnc_ewCanLaunch)
//   naval  — классы кораблей: сначала проверенный список, потом найденные в конфиге загруженных модов

if (isNil "AW_cfg") then { AW_cfg = createHashMap };
{
    _x params ["_k", "_v"];
    if !(_k in AW_cfg) then { AW_cfg set [_k, _v] };
} forEach [
    ["modules",     ["view", "hcfix", "hold", "ew", "naval"]],
    // view
    ["viewGround",  7000], ["objGround", 2400],
    ["viewAir",     12000], ["objAir", 10000],
    ["viewZeus",    12000], ["objZeus", 6000],
    ["airHold",     25],
    // hold
    ["holdRadius",  5000], ["holdClock", 0.1], ["holdMax", 1800],
    // ew
    ["ewRadius",    800],
    ["ewClasses",   ["Sania_with_tripod", "Volnorez_1", "B_Radar_System_01_F", "O_Radar_System_02_F"]],
    ["ewStep",      2],
    // naval
    ["shipClasses", createHashMap], ["boatClasses", createHashMap]
];

AW_fnc_log = { params ["_tag", "_text"]; diag_log text format ["AW|%1|%2", _tag, _text] };

private _dir = "aw\";
{
    private _file = _dir + "aw_" + _x + ".sqf";
    if (fileExists _file) then {
        private _t = diag_tickTime;
        call compile preprocessFileLineNumbers _file;
        ["LOAD", format ["%1 за %2 мс", _file, round ((diag_tickTime - _t) * 1000)]] call AW_fnc_log;
    } else {
        ["LOAD", format ["нет файла %1", _file]] call AW_fnc_log;
    };
} forEach (AW_cfg get "modules");
