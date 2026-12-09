/*
    A38_fnc_supportValue — what a confirmed report is worth. Pure.

    The pay rests on what was found, not on what was claimed: calling infantry "air defence" earns the
    infantry rate with the mismatch cut. A report without a stated kind means infantry, and that is enough
    for anything but armour, air defence and guns: those have to be named.
    A duplicate or an empty report is worth nothing.

    Params: 0 STRING kind stated by the player, 1 STRING kind found, 2 NUMBER men or vehicles found,
            3 NUMBER closeness 0..1, 4 NUMBER trust 0..100, 5 BOOL duplicate
    Returns: [credits 10..70 or 0, reliability 0..1]
*/
params ["_kind", "_matched", "_count", "_closeness", "_trust", "_duplicate"];
if (_duplicate || {_matched == ""}) exitWith { [0, 0] };

private _base = switch (_matched) do {
    case "LOG": { 22 };
    case "ARM": { 32 };
    case "AIR": { 30 };
    case "ARTY": { 38 };
    case "AD": { 42 };
    default { 18 };
};
private _bonus = if (_matched == "INF") then { 3 * floor (_count / 4) } else { 5 * _count };
private _fits = _kind == _matched || {_kind == "" && {!(_matched in ["ARM", "AD", "ARTY"])}};
private _reliability = (0.6 + 0.4 * ((_closeness max 0) min 1)) * ([0.6, 1] select _fits);
private _belief = 0.8 + ((_trust max 0) min 100) / 250;
[((round ((_base + (_bonus min 18)) * _reliability * _belief)) max 10) min 70, _reliability]
