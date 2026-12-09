/*
    A38_fnc_sofFreePlan — the next main order of free play. Pure.

    Free play is what a group of NATO gets instead of the GUR story. Orders go in a fixed circle of fourteen, each
    takes a district from the war as it stands: HOT a threatened NATO district, OWN a NATO district outside Perth,
    FRONT an enemy district next to the NATO line. An order whose district does not exist gives way to the next.
    A brief holds %1, the name of the district, and never declines it.

    Params: 0 NUMBER number of the order, 1 ARRAY sectors
    Returns: [code, kind, sector id, title, brief, importance, difficulty, settings] or [] when nothing fits
*/
#include "..\..\a38_macros.hpp"
params ["_seq", "_sectors"];

private _own = _sectors select { (_x select S_OWNER) == SIDE_W };
private _ownIds = _own apply { _x select S_ID };
private _hot = _own select { (_x select S_THREAT) >= 30 };
if (count _hot == 0) then { _hot = _own; };
private _quiet = _own select { (_x select S_ID) != "W_PERTH" };
private _front = _sectors select {
    (_x select S_OWNER) in [SIDE_E, SIDE_G] && {((_x select S_LINKS) findIf { _x in _ownIds }) >= 0}
};

private _orders = [
    ["HOLD", "SOF_HOLD", "HOT", "Застава у дороги",
     "Район: %1. На дороге стоит застава, при ней шесть бойцов. Разведка ждёт три волны по четыре-шесть человек. Выйдите к отметке и держитесь не дальше 400 м от неё: через четыре минуты подойдёт смена. Застава должна устоять.",
     4, 3, ["seconds", 240, "waves", 3]],
    ["FUEL", "SOF_DEMOLISH", "FRONT", "Насосы на складе",
     "Район: %1. Колонны противника заправляются на складе, насосы питает один генератор. При нём шестеро охраны. Дойдите до отметки, снимите охрану и выведите генератор из строя.",
     4, 4, ["guards", 6]],
    ["TAKE_A", "COALITION_OBJECTIVE", "FRONT", "Взять район",
     "Район: %1. Выбейте противника и поднимите наш флаг в центре района, отметка на карте. Когда рядом не останется врагов, подойдите к флагу и держите действие до 100%. На этом задача закрыта.",
     5, 4, []],
    ["HUNT_E", "SOF_HUNT", "OWN", "Пятеро у узла связи",
     "Район: %1. Дозор видел пятерых из разведки ОСПД: сошли с дороги и идут к объекту на отметке. Времени около десяти минут. Остановите всех пятерых, можно взять в плен. Если они пробудут у объекта две минуты, район потеряет часть снабжения.",
     4, 3, ["team", 5, "seconds", 600, "side", "E"]],
    ["POST", "SOF_RECON", "FRONT", "Брошенный пост",
     "Район: %1. Пост бросили при отходе, но его терминал писал всё, что шло по дороге. Дойдите до отметки и снимите данные. Боя не ищите: посмотрели, скопировали, ушли.",
     3, 3, []],
    ["CORRIDOR_A", "SOF_CORRIDOR", "OWN", "Машины с ранеными",
     "Район: %1. Два грузовика с ранеными и семьями идут на базу. Машины ждут у отметки и тронутся, как только вы подойдёте. ОРА ставит засады на дороге: идите с машинами и снимайте засады раньше, чем подойдёт колонна. Хватит одной уцелевшей машины, но в каждой люди.",
     4, 3, ["trucks", 2, "seconds", 480]],
    ["PILOT", "SOF_EVAC", "FRONT", "Сбитый пилот",
     "Район: %1. Штурмовик НАТО упал за линией, пилот Джек Рейнольдс катапультировался и прячется у отметки. Заберите его и доведите до точки вывоза, 900 м в сторону базы. Его ищут и те, кто сбил.",
     5, 4, ["people", 1, "names", ["Джек Рейнольдс"], "dest", "NEAR", "hot", false]],
    ["SIGNAL", "SOF_DEMOLISH", "FRONT", "Узел связи",
     "Район: %1. Отсюда противник управляет соседними гарнизонами. Аппаратная питается от генератора у отметки, охраны пятеро. Выведите генератор из строя, и район на время ослепнет.",
     4, 4, ["guards", 5]],
    ["HUNT_G", "SOF_HUNT", "OWN", "Ящики у склада",
     "Район: %1. Местные видели пятерых из ОРА с ящиками: идут вдоль дороги к складу на отметке. Времени около десяти минут. Остановите всех пятерых, можно взять в плен. Если они пробудут у склада две минуты, район потеряет часть снабжения.",
     4, 3, ["team", 5, "seconds", 600, "side", "G"]],
    ["COVER", "SOF_HOLD", "HOT", "Прикрыть отход",
     "Район: %1. Гарнизон меняет позиции, на дороге осталась застава из шести бойцов. Им нужно три минуты. Держитесь у отметки, не дальше 400 м, и остановите две волны противника.",
     3, 3, ["seconds", 180, "waves", 2]],
    ["COUNT", "SOF_RECON", "FRONT", "Кто стоит в районе",
     "Район: %1. Штаб не знает, сколько там сил. У отметки остался терминал дорожной службы, снимите с него данные. Стрельба нам здесь ни к чему.",
     3, 3, []],
    ["TAKE_B", "COALITION_OBJECTIVE", "FRONT", "Флаг над районом",
     "Район: %1. Штабу нужен этот район. Зачистите его и поднимите наш флаг в центре, отметка на карте. Пока рядом есть противник, флаг не поднять. Действие у флага держите до 100%, после этого район наш.",
     5, 4, []],
    ["CORRIDOR_B", "SOF_CORRIDOR", "OWN", "Последние из посёлка",
     "Район: %1. Посёлок уходит на базу на двух гражданских грузовиках. Они ждут у отметки и тронутся, как только вы подойдёте. На дороге будут засады: идите с машинами и снимайте их первыми. Хватит одной уцелевшей машины.",
     4, 3, ["trucks", 2, "seconds", 480]],
    ["CREW", "SOF_EVAC", "FRONT", "Экипаж вертолёта",
     "Район: %1. Вертолёт сел на вынужденную, Шон Мёрфи и Дейв Кларк укрылись у отметки. Заберите обоих и доведите до точки вывоза, 900 м в сторону базы. Мёрфи ранен, идти быстро он не сможет.",
     4, 4, ["people", 2, "names", ["Шон Мёрфи", "Дейв Кларк"], "dest", "NEAR", "hot", false]]
];

private _result = [];
for "_step" from 0 to (count _orders - 1) do {
    (_orders select ((_seq + _step) mod count _orders)) params ["_code", "_kind", "_pool", "_title", "_brief", "_importance", "_difficulty", "_settings"];
    private _list = switch (_pool) do {
        case "HOT": { _hot };
        case "OWN": { _quiet };
        default { _front };
    };
    if (count _list > 0) exitWith {
        private _sec = _list select ((_seq + _step) mod count _list);
        _result = [_code, _kind, _sec select S_ID, _title, format [_brief, _sec select S_NAME], _importance, _difficulty, _settings];
    };
};
_result
