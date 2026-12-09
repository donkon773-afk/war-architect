// AWX strategic weapons: SQF-VM assertions for the pure functions (executed by tools/verify-awx-sqf.js).
private _checks = 0;
private _assert = { params ["_ok", "_name"]; _checks = _checks + 1; if !(_ok isEqualType true && {_ok}) then { throw ("AWX assertion failed: " + _name) }; };

// ---- AWX_fnc_adGate: [visual, weapon, targetRange, visible, radarOn, friendly, age, radarDist, link, radarRange, targetRadarRange, tracked]
private _ad = [4000, 16000, 12000, false, true, true, 1, 1500, 3000, 16000, 11000, true];
private _g = _ad call AWX_fnc_adGate;
[(_g select 0) && {_g select 1} && {(_g select 2) == 16000}, "radar link extends the launcher to the real missile range"] call _assert;
private _bad = +_ad; _bad set [7, 3000.01];
[!((_bad call AWX_fnc_adGate) select 1), "radar outside the link range cannot authorize"] call _assert;
_bad = +_ad; _bad set [6, 4.01];
[!((_bad call AWX_fnc_adGate) select 1), "stale radar frame cannot authorize"] call _assert;
_bad = +_ad; _bad set [6, 4];
[(_bad call AWX_fnc_adGate) select 1, "freshness boundary accepted"] call _assert;
{ _bad = +_ad; _bad set [_x, false]; [!((_bad call AWX_fnc_adGate) select 1), "radar off, enemy radar or untracked target cannot authorize"] call _assert } forEach [4, 5, 11];
_bad = +_ad; _bad set [10, 16000.01];
[!((_bad call AWX_fnc_adGate) select 1), "target outside the radar circle"] call _assert;
_bad = +_ad; _bad set [2, 16000.01];
[!((_bad call AWX_fnc_adGate) select 1), "never beyond the real missile range"] call _assert;
// without a radar: only what the launcher sees, at most visualRange
private _own = [4000, 16000, 3900, true, false, false, -1, -1, 3000, 0, -1, false];
[(_own call AWX_fnc_adGate) select 1, "own sight inside 4 km fires"] call _assert;
_bad = +_own; _bad set [2, 4000.01];
[!((_bad call AWX_fnc_adGate) select 1), "own sight beyond 4 km does not fire"] call _assert;
_bad = +_own; _bad set [3, false];
[!((_bad call AWX_fnc_adGate) select 1), "unseen target without radar does not fire"] call _assert;
[((_own call AWX_fnc_adGate) select 2) == 4000, "own limit is min(visual, weapon)"] call _assert;
_bad = +_own; _bad set [1, 2500]; _bad set [2, 3000];
[!((_bad call AWX_fnc_adGate) select 1) && {((_bad call AWX_fnc_adGate) select 2) == 2500}, "short-range weapon keeps its own range"] call _assert;

// ---- AWX_fnc_missileRange: [lock, control, speed, ttl]
[([16000, 0, 0, 0] call AWX_fnc_missileRange) == 16000, "lock distance without kinematics"] call _assert;
[([16000, 0, 1000, 10] call AWX_fnc_missileRange) == 8000, "kinematic limit caps the lock distance"] call _assert;
[([5000, 30000, 1200, 60] call AWX_fnc_missileRange) == 30000, "control range counts"] call _assert;
[([0, 0, 0, 0] call AWX_fnc_missileRange) == 5000, "unknown missile defaults to 5 km"] call _assert;
[([500000, 0, 0, 0] call AWX_fnc_missileRange) == 200000, "capped at 200 km"] call _assert;

// ---- AWX_fnc_adFuse
private _fuse = [[0, 0, 0], [1000, 0, 0], [1000, 5, 0], [0, 0, 0]] call AWX_fnc_adFuse;
[_fuse > 0.9 && {_fuse < 1}, "fuse time for a head-on crossing"] call _assert;
[([[0, 0, 0], [50, 0, 0], [1000, 0, 0], [0, 0, 0]] call AWX_fnc_adFuse) == -1, "slow shell has no fuse"] call _assert;
[([[0, 0, 0], [1000, 0, 0], [1000, 100, 0], [0, 0, 0]] call AWX_fnc_adFuse) == -1, "large miss distance has no fuse"] call _assert;

// ---- AWX_fnc_cmChance
[([0, false] call AWX_fnc_cmChance) < ([15000, false] call AWX_fnc_cmChance), "distant launch is easier to decoy"] call _assert;
[([15000, true] call AWX_fnc_cmChance) < ([15000, false] call AWX_fnc_cmChance), "radar support halves the decoy chance"] call _assert;
[([100000, false] call AWX_fnc_cmChance) <= 0.25, "never above 0.25"] call _assert;
[(["far", false] call AWX_fnc_cmChance) == 0, "bad input gives 0"] call _assert;

// ---- AWX_fnc_missileCompatible / AWX_fnc_missileGate
[[true, 2, false, false, 8, false, false] call AWX_fnc_missileCompatible, "radar SAM against air"] call _assert;
[!([true, 1, false, false, 8, false, false] call AWX_fnc_missileCompatible), "air target needs airLock 2"] call _assert;
[!([true, 2, true, false, 8, false, false] call AWX_fnc_missileCompatible), "manual-control missile is not auto-fired"] call _assert;
private _mg = [9000, 500, 16000, 10, 120, 300, 1500, 2, 4, 1, 0, true];
[_mg call AWX_fnc_missileGate, "launch envelope accepted"] call _assert;
{ private _m = +_mg; _m set [_x select 0, _x select 1]; [!(_m call AWX_fnc_missileGate), "launch envelope rejects " + (_x select 2)] call _assert }
    forEach [[0, 16001, "too far"], [0, 400, "too close"], [3, 121, "outside the cone"], [5, 1600, "too fast"], [7, 1.9, "unstable aim"], [8, 3.9, "cooldown"], [9, 0, "no ammo"], [10, 0.5, "reloading"], [11, false, "no line of sight"]];

// ---- AWX_fnc_stratGate: [now, last, cooldown, recent, perHour, pool, cost, tier, minTier, enabled]
private _sg = [5000, -1, 1200, 0, 2, 700, 600, 5, 3, true];
[(_sg call AWX_fnc_stratGate) isEqualTo [true, ""], "strike accepted"] call _assert;
{ private _s = +_sg; _s set [_x select 0, _x select 1]; [((_s call AWX_fnc_stratGate) select 1) == (_x select 2), "strike gate " + (_x select 2)] call _assert }
    forEach [[9, false, "disabled"], [7, 2, "tier"], [1, 4000, "cooldown"], [3, 2, "hourly"], [5, 599, "budget"]];
_bad = +_sg; _bad set [1, 3800];
[(_bad call AWX_fnc_stratGate) select 0, "cooldown boundary accepted"] call _assert;
_bad = +_sg; _bad set [9, 1];
[!((_bad call AWX_fnc_stratGate) select 0), "enabled flag must be a boolean"] call _assert;

// ---- AWX_fnc_artyGate: [now, last, cooldown, firedHour, perHour, rounds, ammo, friendlyNear, inRange, age, maxAge]
private _ag = [1000, -1, 120, 0, 60, 3, 10, false, true, 10, 45];
[(_ag call AWX_fnc_artyGate) isEqualTo [true, ""], "fire mission accepted"] call _assert;
{ private _a = +_ag; _a set [_x select 0, _x select 1]; [((_a call AWX_fnc_artyGate) select 1) == (_x select 2), "artillery gate " + (_x select 2)] call _assert }
    forEach [[1, 900, "cooldown"], [6, 0, "ammo"], [3, 58, "hourly"], [9, 46, "stale"], [8, false, "range"], [7, true, "friendly"]];
_bad = +_ag; _bad set [3, 57];
[(_bad call AWX_fnc_artyGate) select 0, "hourly boundary accepted"] call _assert;

diag_log format ["AWX_TESTS_OK %1", _checks];
