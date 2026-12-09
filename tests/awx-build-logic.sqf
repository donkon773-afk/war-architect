// AWX base building: SQF-VM assertions for the pure functions (executed by tools/verify-awx-sqf.js).
private _checks = 0;
private _assert = { params ["_ok", "_name"]; _checks = _checks + 1; if !(_ok isEqualType true && {_ok}) then { throw ("AWX build assertion failed: " + _name) }; };

// ---- AWX_fnc_buildTypes: every entry is [id, label, rule, cost, time, limit]
private _types = call AWX_fnc_buildTypes;
[count _types == 10, "ten structure types"] call _assert;
{ [(count _x == 6) && {(_x select 2) in ["area", "airport", "fob", "field", "road"]} && {(_x select 3) >= 0} && {(_x select 4) > 0} && {(_x select 5) > 0}, "type " + (_x select 0)] call _assert } forEach _types;
private _rule = { params ["_id"]; (_types select (_types findIf { (_x select 0) == _id })) select 2 };
[(["hangar"] call _rule) == "airport", "aviation only at airfields"] call _assert;
[(["helipad"] call _rule) == "field", "helipad anywhere"] call _assert;
[(["checkpoint"] call _rule) == "road", "checkpoint at a road"] call _assert;
{ [([_x] call _rule) == "area", _x + " inside a build area"] call _assert } forEach ["barracks", "lightDepot", "heavyDepot"];

// ---- AWX_fnc_buildGate: [known, enabled, rule, inArea, onAirport, nearRoad, enemyZoneDist, minDist, enemyNear, count, limit, pool, cost, tier, minTier, terrain]
private _ok = [true, true, "area", true, false, false, 2000, 0, false, 0, 3, 500, 150, 3, 1, true];
[(_ok call AWX_fnc_buildGate) select 0, "area structure inside the base"] call _assert;
private _code = { params ["_base", "_index", "_value"]; private _a = +_base; _a set [_index, _value]; (_a call AWX_fnc_buildGate) select 1 };
{ _x params ["_i", "_v", "_expect"]; [([_ok, _i, _v] call _code) == _expect, "build gate " + _expect] call _assert }
    forEach [[0, false, "unknown"], [1, false, "disabled"], [3, false, "area"], [8, true, "enemyNear"], [9, 3, "limit"], [11, 149, "budget"], [14, 4, "tier"], [15, false, "terrain"]];
private _a = +_ok; _a set [11, 150];
[(_a call AWX_fnc_buildGate) select 0, "budget boundary accepted"] call _assert;
_a = +_ok; _a set [9, 2];
[(_a call AWX_fnc_buildGate) select 0, "one below the limit accepted"] call _assert;
private _air = +_ok; _air set [2, "airport"]; _air set [3, false];
[((_air call AWX_fnc_buildGate) select 1) == "airport", "hangar off the airfield refused"] call _assert;
_air set [4, true];
[(_air call AWX_fnc_buildGate) select 0, "hangar on an own airfield accepted"] call _assert;
private _field = +_ok; _field set [2, "field"]; _field set [3, false]; _field set [6, 399]; _field set [7, 400];
[((_field call AWX_fnc_buildGate) select 1) == "enemyZone", "field structure too close to a hostile zone"] call _assert;
_field set [6, 400];
[(_field call AWX_fnc_buildGate) select 0, "field distance boundary accepted, no build area needed"] call _assert;
_field set [6, -1];
[(_field call AWX_fnc_buildGate) select 0, "no hostile zone at all"] call _assert;
private _road = +_field; _road set [2, "road"];
[((_road call AWX_fnc_buildGate) select 1) == "road", "checkpoint away from a road refused"] call _assert;
_road set [5, true];
[(_road call AWX_fnc_buildGate) select 0, "checkpoint at a road accepted"] call _assert;
private _area = +_ok; _area set [6, 10]; _area set [7, 800];
[(_area call AWX_fnc_buildGate) select 0, "area rule ignores the hostile-zone distance"] call _assert;

// ---- AWX_fnc_produceGate: [enabled, inRange, tier, minTier, cooldownLeft, alive, cap, adds, pool, cost]
private _p = [true, true, 4, 4, 0, 10, 24, 8, 100, 80];
[(_p call AWX_fnc_produceGate) select 0, "order accepted"] call _assert;
{ _x params ["_i", "_v", "_expect"]; private _b = +_p; _b set [_i, _v]; [((_b call AWX_fnc_produceGate) select 1) == _expect, "produce gate " + _expect] call _assert }
    forEach [[0, false, "disabled"], [1, false, "range"], [2, 3, "tier"], [4, 0.5, "cooldown"], [5, 17, "cap"], [8, 79, "budget"]];
private _b = +_p; _b set [5, 16];
[(_b call AWX_fnc_produceGate) select 0, "cap boundary accepted"] call _assert;

// ---- AWX_fnc_dropGate: [enabled, active, max, onLand, enemyZoneDist, minDist, pool, cost]
private _d = [true, 1, 2, true, 300, 300, 60, 60];
[(_d call AWX_fnc_dropGate) select 0, "drop point accepted"] call _assert;
{ _x params ["_i", "_v", "_expect"]; private _c = +_d; _c set [_i, _v]; [((_c call AWX_fnc_dropGate) select 1) == _expect, "drop gate " + _expect] call _assert }
    forEach [[0, false, "disabled"], [1, 2, "dropMax"], [3, false, "terrain"], [4, 299, "enemyZone"], [6, 59, "budget"]];

// ---- AWX_fnc_captureGate: [owned, locked, bigZone, tier, friendly, enemy]
private _c = [false, false, false, 1, 2, 4];
[(_c call AWX_fnc_captureGate) select 0, "capture with enemy exactly twice the friendly value"] call _assert;
{ _x params ["_i", "_v", "_expect"]; private _e = +_c; _e set [_i, _v]; [((_e call AWX_fnc_captureGate) select 1) == _expect, "capture gate " + _expect] call _assert }
    forEach [[0, true, "owned"], [1, true, "locked"], [2, true, "tier3"], [5, 4.01, "enemyCapture"]];
private _e = +_c; _e set [2, true]; _e set [3, 3];
[(_e call AWX_fnc_captureGate) select 0, "airport capture from tier 3"] call _assert;

diag_log format ["AWX_BUILD_TESTS_OK %1", _checks];
