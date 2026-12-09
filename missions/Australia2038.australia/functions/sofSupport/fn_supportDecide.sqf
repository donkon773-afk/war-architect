/*
    A38_fnc_supportDecide — the duty officer's answer to one support request. Pure.

    The reasons are checked in a fixed order, so the player always hears the first thing that stands in
    the way: no point, no capability, neutrality, trust, range, route, friends too close, civilians,
    no free crew, empty stock, the last round kept for Perth.

    Params: 0 STRING key, 1 ARRAY row of A38_fnc_supportCaps, 2 NUMBER stock, 3 NUMBER nextAt, 4 NUMBER campaign time,
            5 ARRAY [hasPoint, inRange, reachable, friendlyDist, confirmed, populated, perthThreat, trust, neutral, airBusy]
              inRange    ARTY, MLRS: the point is within reach of a supplied NATO sector
              reachable  SQUAD, ARMOR: the point is in, linked to or near a NATO sector
              populated  the point is inside a sector whose people do not side with the enemy
              airBusy    no free aircraft, class, shell or ground slot for this key
    Returns: [granted, reason, etaSim]; etaSim is the simulated time until the next stock point for NO_STOCK, else 0
*/
params ["_key", "_cap", "_stock", "_nextAt", "_now", "_ctx"];
_ctx params ["_hasPoint", "_inRange", "_reachable", "_friendlyDist", "_confirmed", "_populated", "_perthThreat", "_trust", "_neutral", "_airBusy"];

private _code = _cap select 3;
private _shells = _key in ["ARTY", "MLRS"];
private _strike = _key in ["ARTY", "MLRS", "CAS"];
private _ground = _key in ["SQUAD", "ARMOR"];
// Too close whatever the target, and too close for a target nobody has confirmed
private _hardLimit = [120, 75] select (_key == "ARTY");
private _softLimit = [250, 150] select (_key == "ARTY");

private _reason = switch (true) do {
    case (!_hasPoint): { "NO_POINT" };
    case (_code != ""): { _code };
    case (_strike && {_neutral}): { "NEUTRAL" };
    case (_strike && {_trust < 20}): { "LOW_TRUST" };
    case (_shells && {!_inRange}): { "OUT_OF_RANGE" };
    case (_ground && {!_reachable}): { "NO_ROUTE" };
    case (_shells && {_friendlyDist < _hardLimit || {!_confirmed && {_friendlyDist < _softLimit}}}): { "DANGER_CLOSE" };
    case (_strike && {_populated} && {!_confirmed}): { "CIVILIANS" };
    case (_airBusy): { "BUSY" };
    case (_stock < 1): { "NO_STOCK" };
    case (_perthThreat >= 60 && {_stock <= 1}): { "PRIORITY" };
    default { "OK" };
};
[_reason == "OK", _reason, [0, (_nextAt - _now) max 0] select (_reason == "NO_STOCK")]
