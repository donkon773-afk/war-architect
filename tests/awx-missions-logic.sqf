// AWX officer missions and three-tier command: SQF-VM assertions for the pure functions (executed by tools/verify-awx-sqf.js).
private _checks = 0;
private _assert = { params ["_ok", "_name"]; _checks = _checks + 1; if !(_ok isEqualType true && {_ok}) then { throw ("AWX missions assertion failed: " + _name) }; };

// ---- AWX_fnc_missionTypes: [id, label, BIS task icon, reward]
private _types = call AWX_fnc_missionTypes;
[(_types apply { _x select 0 }) isEqualTo ["capture", "recon", "hunt", "delivery"], "four mission kinds"] call _assert;
{ [(count _x == 4) && {(_x select 3) > 0} && {(_x select 1) != ""} && {(_x select 2) in ["attack", "scout", "kill", "truck"]}, "kind row " + (_x select 0)] call _assert } forEach _types;

// ---- AWX_fnc_missionReward: base x mul x (1 + dist/8000, at most +150%) x (1 + 5% per tier)
[([400, 0, 1, 1] call AWX_fnc_missionReward) == 420, "reward at the base, tier 1"] call _assert;
[([400, 8000, 3, 1] call AWX_fnc_missionReward) == 920, "reward 8 km away, tier 3"] call _assert;
[([400, 100000, 1, 1] call AWX_fnc_missionReward) == round (400 * 2.5 * 1.05), "distance bonus is capped at +150 %"] call _assert;
[([400, 4000, 1, 0] call AWX_fnc_missionReward) == 0, "multiplier 0 pays nothing"] call _assert;
[([400, -500, 0, 2] call AWX_fnc_missionReward) == 840, "negative distance and tier 0 are clamped"] call _assert;
[([100, 8000, 1, 1] call AWX_fnc_missionReward) < ([100, 8000, 6, 1] call AWX_fnc_missionReward), "higher tier pays more"] call _assert;

// ---- AWX_fnc_missionGate: [known, enabled, typeEnabled, active, maxActive, taken]
[([true, true, true, 0, 3, false] call AWX_fnc_missionGate) isEqualTo [true, ""], "offer accepted"] call _assert;
{ _x params ["_args", "_code"]; [(_args call AWX_fnc_missionGate) isEqualTo [false, _code], "gate " + _code] call _assert } forEach [
    [[false, true, true, 0, 3, false], "expired"], [[true, false, true, 0, 3, false], "disabled"], [[true, true, false, 0, 3, false], "typeOff"],
    [[true, true, true, 3, 3, false], "maxActive"], [[true, true, true, 1, 3, true], "taken"]
];
[(([true, true, true, 2, 3, false] call AWX_fnc_missionGate) select 0), "one slot below the limit is accepted"] call _assert;
[(([false, false, false, 9, 3, true] call AWX_fnc_missionGate) select 1) == "expired", "a vanished offer is reported first"] call _assert;

// ---- AWX_fnc_missionCheck: [type, owned, present, needTime, kills, needKills, cargoAlive, cargoDist, cargoRadius, expired]
private _c = { ["capture", false, 0, 30, 0, 8, true, 1e9, 40, false] };
[(call _c) call AWX_fnc_missionCheck == "wait", "capture waits"] call _assert;
private _cap = call _c; _cap set [1, true];
[_cap call AWX_fnc_missionCheck == "success", "capture succeeds when the zone is ours"] call _assert;
_cap set [9, true];
[_cap call AWX_fnc_missionCheck == "success", "a capture on the last tick still counts"] call _assert;
private _lost = call _c; _lost set [9, true];
[_lost call AWX_fnc_missionCheck == "fail:expired", "capture expires"] call _assert;
private _recon = ["recon", false, 25, 30, 0, 8, true, 1e9, 40, false];
[_recon call AWX_fnc_missionCheck == "wait", "recon below the time"] call _assert;
_recon set [2, 30];
[_recon call AWX_fnc_missionCheck == "success", "recon at exactly the time"] call _assert;
private _hunt = ["hunt", false, 0, 30, 7, 8, true, 1e9, 40, false];
[_hunt call AWX_fnc_missionCheck == "wait", "hunt below the kills"] call _assert;
_hunt set [4, 8];
[_hunt call AWX_fnc_missionCheck == "success", "hunt at exactly the kills"] call _assert;
private _del = ["delivery", false, 0, 30, 0, 8, true, 41, 40, false];
[_del call AWX_fnc_missionCheck == "wait", "delivery just outside the radius"] call _assert;
_del set [7, 40];
[_del call AWX_fnc_missionCheck == "success", "delivery at the radius"] call _assert;
private _gone = ["delivery", false, 0, 30, 0, 8, false, 1e9, 40, false];
[_gone call AWX_fnc_missionCheck == "fail:cargo", "destroyed cargo fails the delivery"] call _assert;
_gone set [9, true];
[_gone call AWX_fnc_missionCheck == "fail:cargo", "the cargo failure wins over the time limit"] call _assert;
private _other = ["capture", false, 99, 30, 99, 8, false, 0, 40, false];
[_other call AWX_fnc_missionCheck == "wait", "other kinds ignore recon, hunt and cargo values"] call _assert;

// ---- AWX_fnc_missionKey
[(["capture", "airport_1", [1, 2, 0]] call AWX_fnc_missionKey) == "capture|airport_1", "zone key"] call _assert;
[(["recon", "airport_1", [1, 2, 0]] call AWX_fnc_missionKey) != (["capture", "airport_1", [1, 2, 0]] call AWX_fnc_missionKey), "same zone, other kind"] call _assert;
private _k1 = ["delivery", "", [100, 200, 0]] call AWX_fnc_missionKey;
private _k2 = ["delivery", "", [300, 200, 0]] call AWX_fnc_missionKey;
[_k1 != _k2 && {_k1 == (["delivery", "", [100, 200, 0]] call AWX_fnc_missionKey)}, "a forward base is identified by its position"] call _assert;

// ---- AWX_fnc_cmdScore: value x 1000 - distance / 10 + 800 if rebel-held
[([3, 0, false] call AWX_fnc_cmdScore) == 3000, "score of an airport next to the rebels"] call _assert;
[([2, 5000, false] call AWX_fnc_cmdScore) == 1500, "distance lowers the score"] call _assert;
[([2, 5000, true] call AWX_fnc_cmdScore) == 2300, "a held zone gets +800"] call _assert;
[([2, 0, true] call AWX_fnc_cmdScore) > ([2, 0, false] call AWX_fnc_cmdScore), "a held outpost beats a free one at the same spot"] call _assert;
[([2, 0, true] call AWX_fnc_cmdScore) < ([3, 0, false] call AWX_fnc_cmdScore), "an airport still outranks a held outpost at the same spot"] call _assert;
[([3, 30000, false] call AWX_fnc_cmdScore) < ([2, 1000, false] call AWX_fnc_cmdScore), "a far airport is behind a near outpost"] call _assert;
[([2, -100, false] call AWX_fnc_cmdScore) == 2000, "negative distance is clamped"] call _assert;

diag_log format ["AWX_MISSION_TESTS_OK %1", _checks];
