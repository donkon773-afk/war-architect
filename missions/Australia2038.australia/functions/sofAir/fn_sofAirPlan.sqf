/*
    A38_fnc_sofAirPlan — the next task of a player in an aircraft. Pure.

    A circle of three: a radar, a pair of strike aircraft, and the special task, a Tu-95 on its way to the launch
    line. Without the bomber in the mods the special task gives way to the strike aircraft.

    Params: 0 NUMBER number of the task, 1 BOOL a Tu-95 class is loaded
    Returns: [code, kind, title, brief with %1 the district, importance, difficulty, minutes]
*/
params ["_n", "_bomber"];
private _rows = [
    ["RADAR", "AIR_RADAR", "Уничтожить РЛС",
     "Район: %1. Противник развернул РЛС, она видит всё, что взлетает с Перта. Точка на карте. Рядом стоит ПВО, может подняться дежурный истребитель. Заходите низко и уничтожьте станцию.",
     4, 3, 25],
    ["STRIKERS", "AIR_INTERCEPT", "Перехват штурмовиков",
     "Район: %1. Пара штурмовиков ОСПД идёт на наши позиции, отметка на карте идёт за ними. Собейте обоих раньше, чем выйдут на цель. Их могут прикрывать истребители, под маршрутом возможна ПВО.",
     4, 4, 15],
    ["BOMBER", "AIR_BOMBER", "Особая задача: Ту‑95",
     "Район: %1. Ту‑95 идёт к рубежу пуска, отметка на карте идёт за ним. С вами пара наших истребителей, бомбардировщика прикрывают истребители ОСПД. Собейте его раньше, чем он выйдет на рубеж. Под маршрутом возможна ПВО.",
     5, 5, 15]
];
private _i = _n mod 3;
if (_i == 2 && {!_bomber}) then { _i = 1; };
_rows select _i
