/*
    A38_fnc_supportTick — the one place where reports and support requests are settled (server, every loop pass).

    The entry points only queue a row, so every decision, spawn, wallet and trust change happens in the
    war thread. Nothing here sleeps: an answer is a queue row with a due time, shells go through a
    spawned A38_fnc_supportFire, and their effect on formations comes back as a queue row.

    Queue rows (A38_SUPPORT_QUEUE):
      ["REPORT", unit, uid, kind, point, text, via]                                   snapshot of the point
      ["REQUEST", unit, uid, key, point, text, via]                                   decision of headquarters
      ["DUE", dueAt, unit, uid, kind, matched, count, closeness, duplicate, mark, source]  the answer to a report
      ["EFFECT", dueAt, key, pos, confirmed, sectorId]                                virtual effect of a strike

    Stock points come back every regenSec * A38_TIMESCALE of campaign time, one at a time, up to max.
    Public rows go out every 15 s; players see the wait divided by A38_TIMESCALE, in real seconds.
    The report registry (A38_SUPPORT_SEEN, A38_SUPPORT_RATE) counts campaign time and goes into A38_EXT["SUPPORT"]
    with every paid report: a load must not make a known target new or empty the limit of a player.

    What a report needs: up to 1 km a side of the world from the player (A38_fnc_supportBearing). Further on the
    six figures of the map, up to 5 figures wrong on each axis. An aircraft needs the player's own GPS or nothing,
    headquarters looks all around him. The kind of enemy is optional: unnamed means infantry, and armour, air defence
    or guns left unnamed pay less. Confirmed coordinates may also bring help nobody asked for (A38_fnc_supportReact).
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
if (isNil "A38_SUPPORT_QUEUE") exitWith {};

private _real = diag_tickTime;
private _act = A38_EXT getOrDefault ["SOF_ACT", []];
private _stage = _act param [0, 1];
private _line = _act param [7, ""];
private _engaged = _act param [10, false];
private _chain = (A38_STORY select ST_CHAINS) select { (_x select 0) == "COALITION" };
private _phase = if (count _chain == 0) then { 0 } else { (_chain select 0) select 1 };

private _caps = [A38_SECTORS, A38_FORMATIONS, A38_COMMANDS, A38_POLITICS, _phase, _stage] call A38_fnc_supportCaps;
private _ledger = (A38_EXT get "SUPPORT") select 0;
{
    _x params ["_key", "_max", "_regen"];
    private _i = _ledger findIf { (_x select 0) == _key };
    if (_i < 0) then { _i = _ledger pushBack [_key, _max, 0]; };
    private _row = _ledger select _i;
    private _stock = (_row select 1) min _max;
    private _next = _row select 2;
    if (_stock >= _max) then { _next = 0; } else {
        if (_next <= 0) then { _next = A38_NOW + _regen * A38_TIMESCALE; };
        if (A38_NOW >= _next) then {
            _stock = _stock + 1;
            _next = if (_stock < _max) then { A38_NOW + _regen * A38_TIMESCALE } else { 0 };
        };
    };
    _row set [1, _stock];
    _row set [2, _next];
} forEach _caps;

private _say = {
    params ["_who", "_event", "_key"];
    if (isNull _who) exitWith {};
    ["HQ", "Перт", [_event, _key, floor random 6] call A38_fnc_supportLine, [_who]] call A38_fnc_radioSay;
};
private _plain = {
    params ["_who", "_text"];
    if (isNull _who) exitWith {};
    ["HQ", "Перт", _text, [_who]] call A38_fnc_radioSay;
};

// Report kind of an object by the order of the contract, cached by class
private _classify = {
    params ["_object"];
    private _class = typeOf _object;
    private _kind = A38_SUPPORT_KINDS getOrDefault [_class, ""];
    if (_kind != "") exitWith { _kind };
    private _cfg = configFile >> "CfgVehicles" >> _class;
    private _scanner = getNumber (_cfg >> "artilleryScanner");
    private _base = switch (true) do {
        case (_object isKindOf "CAManBase"): { "INF" };
        case (_object isKindOf "Air"): { "PLANE" };
        default { "LIGHT" };
    };
    private _shop = [_base, _class, getText (_cfg >> "displayName"), _scanner] call A38_fnc_shopCategory;
    _kind = switch (true) do {
        case (_scanner > 0): { "ARTY" };
        case (_shop == "AA"): { "AD" };
        case (_shop in ["ARTILLERY", "MLRS"]): { "ARTY" };
        case (_object isKindOf "CAManBase"): { "INF" };
        case (_object isKindOf "Tank"): { "ARM" };
        case (_object isKindOf "Car"): { ["LOG", "ARM"] select (count ([_class, false] call BIS_fnc_allTurrets) > 0) };
        case (_object isKindOf "Ship"): { "LOG" };
        case (_object isKindOf "Air"): { "AIR" };
        default { "ARTY" };
    };
    A38_SUPPORT_KINDS set [_class, _kind];
    _kind
};

// "F:<formation>", or "R:<n>" with a private server number on the group of men or on the vehicle
private _targetKey = {
    params ["_target"];
    private _fid = _target getVariable ["A38_fid", ""];
    if (_fid != "") exitWith { "F:" + _fid };
    private _holder = if (_target isKindOf "CAManBase") then { group _target } else { _target };
    private _id = _holder getVariable ["A38_repId", 0];
    if (_id == 0) then {
        A38_REP_SEQ = A38_REP_SEQ + 1;
        _id = A38_REP_SEQ;
        _holder setVariable ["A38_repId", _id];
    };
    format ["R:%1", _id]
};

// What is really at the point at this moment. The answer comes later, the facts do not change.
private _snapshot = {
    params ["", "_unit", "_uid", "_kind", "_point", "_text", "_via"];
    if (isNull _unit || {!alive _unit}) exitWith {};
    ([_unit] call A38_fnc_supportLink) params ["_linked", "_factor"];
    if (!_linked) exitWith {
        A38_SUPPORT_COOLDOWN deleteAt ("R:" + _uid);
        [_unit, "LINK", ""] call _say;
    };
    private _stamps = (A38_SUPPORT_RATE getOrDefault [_uid, []]) select { A38_NOW - _x < 600 * A38_TIMESCALE };
    if (count _stamps >= 4) exitWith { [_unit, "От вас уже достаточно целей, сначала отработаем эти."] call _plain; };
    if (_kind == "") then { _kind = ([_text] call A38_fnc_supportParse) select 1; };
    private _air = _kind == "AIR";
    private _bearing = [_text] call A38_fnc_supportBearing;
    private _direct = _bearing >= 0 && {!_air} && {count (_text regexFind ["[0-9]{3}[ ,:;/-]*[0-9]{3}/g"]) == 0};
    private _spot = if (_direct) then { [getPosATL _unit, "DIRECT"] } else { [_unit, _text, _point, _via] call A38_fnc_supportPoint };
    _spot params ["_pos", "_source"];
    if (_source == "BAD_GRID") exitWith {
        A38_SUPPORT_COOLDOWN deleteAt ("R:" + _uid);
        [_unit, "BAD_GRID", ""] call _say;
    };
    if (_source == "NONE" && {!_air}) exitWith { [_unit, "NO_POINT", ""] call _say; };

    private _pointed = _source in ["GRID", "SECTOR", "MAP"];
    private _look = _unit getVariable ["A38_supLook", []];
    private _fresh = count _look == 4 && {_real - (_look select 3) <= ([30, 180] select (_via == "RADIO"))};
    private _uav = if (_fresh) then { _look select 2 } else { objNull };
    private _observers = [_unit];
    if (!isNull _uav && {alive _uav}) then { _observers pushBack _uav; };
    _observers append ((units group _unit) select { _x != _unit && {alive _x} && {!(_x getVariable ["A38_sofEvac", false])} });

    // A player who gives his own place for an aircraft is asking headquarters to look around him.
    private _around = _air && {!_pointed || {_source == "GRID" && {(_pos distance2D _unit) <= 1000}}};
    private _grid = !_air && {_source == "GRID"};
    private _centre = if (_around) then { getPosATL _unit } else { _pos };
    private _reach = switch (true) do {
        case (_air): { [2000, 6000] select _around };
        case (_direct): { 1000 };
        case (_grid): { 720 };
        default { 450 };
    };
    private _types = [["CAManBase", "LandVehicle", "Ship"], ["Air"]] select _air;
    private _hostile = { alive _x && {(side group effectiveCommander _x) in [east, independent]} };
    private _toward = {
        private _off = abs ((_unit getDir _x) - _bearing);
        (_off min (360 - _off)) <= 50
    };
    private _found = (_centre nearEntities [_types, _reach]) select _hostile;
    if (_direct) then { _found = _found select _toward; };
    // Five figures of the map on each axis, half a cell of the figure itself on top.
    if (_grid) then {
        _found = _found select {
            abs (((getPosATL _x) select 0) - (_pos select 0)) <= 550 && {abs (((getPosATL _x) select 1) - (_pos select 1)) <= 550}
        };
    };
    private _order = [];
    { _order pushBack [_x distance2D _centre, _forEachIndex]; } forEach _found;
    _order sort true;

    private _budget = 24;
    private _sight = if (_air) then { 6000 } else { [3000, 1000] select _direct };
    private _matches = [];
    {
        if (_budget <= 0) exitWith {};
        _x params ["_distance", "_index"];
        private _target = _found select _index;
        private _b = if (_air) then { getPosASL _target } else { aimPos _target };
        // Close by, what the player knows of counts: behind a wall he still heard them.
        private _known = _direct && {(_unit knowsAbout _target) >= 1};
        private _seenBy = if (_known) then { 0 } else { _observers findIf {
            private _watcher = _x;
            if (_budget <= 0 || {_watcher distance2D _target > _sight}) then { false } else {
                _budget = _budget - 1;
                private _a = if (_watcher isKindOf "CAManBase") then { eyePos _watcher } else { getPosASL _watcher };
                private _clear = !terrainIntersectASL [_a, _b];
                if (_clear && {!_air}) then {
                    _clear = (lineIntersectsSurfaces [_a, _b, vehicle _watcher, _target, true, 1, "VIEW", "GEOM"]) isEqualTo [];
                };
                _clear
            }
        } };
        if (_seenBy >= 0) then {
            private _miss = if (_direct || {_grid} || {_around}) then { 0 } else { _distance / _reach };
            _matches pushBack [[_target] call _targetKey, [_target] call _classify, getPosATL _target, _miss];
        };
    } forEach _order;

    // A side of the world is for what is close. Someone further off is a mistake of range, not a false report.
    if (_direct && {count _matches == 0} && {count (((_unit nearEntities [_types, 3000]) select _hostile) select _toward) > 0}) exitWith {
        A38_SUPPORT_COOLDOWN deleteAt ("R:" + _uid);
        [_unit, "REPORT_FAR", ""] call _say;
    };

    private _new = _matches select { (A38_SUPPORT_SEEN getOrDefault [_x select 0, 0]) <= A38_NOW };
    private _duplicate = count _matches > 0 && {count _new == 0};
    private _names = ["INF", "ARM", "AIR", "AD", "ARTY", "LOG"];
    private _tally = _names apply { private _name = _x; { (_x select 1) == _name } count _new };
    private _matched = "";
    if (_kind != "" && {({ (_x select 1) == _kind } count _new) > 0}) then {
        _matched = _kind;
    } else {
        private _most = selectMax _tally;
        if (_most > 0) then { _matched = _names select (_tally find _most); };
    };
    private _hits = _new select { (_x select 1) == _matched };
    private _closeness = 0;
    private _mark = [];
    if (count _hits > 0) then {
        private _sumX = 0;
        private _sumY = 0;
        private _nearest = 1;
        {
            _sumX = _sumX + ((_x select 2) select 0);
            _sumY = _sumY + ((_x select 2) select 1);
            _nearest = _nearest min (_x select 3);
            A38_SUPPORT_SEEN set [_x select 0, A38_NOW + 900 * A38_TIMESCALE];
        } forEach _hits;
        _closeness = 1 - _nearest;
        _mark = [_sumX / count _hits, _sumY / count _hits, 0];
        _stamps pushBack A38_NOW;
        A38_SUPPORT_RATE set [_uid, _stamps];
        // "R:" numbers are of this session: after a load no group has one.
        private _store = A38_EXT get "SUPPORT";
        _store set [2, ((keys A38_SUPPORT_SEEN) select { (_x find "F:") == 0 }) apply { [_x, A38_SUPPORT_SEEN get _x] }];
        _store set [3, (keys A38_SUPPORT_RATE) apply { [_x, A38_SUPPORT_RATE get _x] }];
    };
    [_unit, "REPORT_SENT", _kind] call _say;
    _later pushBack ["DUE", _real + (45 + random 60) * _factor, _unit, _uid, _kind, _matched, count _hits, _closeness, _duplicate, _mark, _source];
};

// Help nobody asked for: free of the stock of the player, at most one every four minutes.
private _react = {
    params ["_unit", "_mark", "_sid"];
    if (_real < A38_SUPPORT_REACT_AT) exitWith {};
    if ((_unit getVariable ["A38_sofOrigin", A38_ORIGIN]) == "UA" && {_line == "GUR"} && {_stage <= 2} && {!_engaged}) exitWith {};
    A38_SUPPORT_REACT_AT = _real + 240;
    private _west = A38_SECTORS select { (_x select S_OWNER) == SIDE_W };
    private _pressed = { (_x select S_THREAT) >= 50 || {(_x select S_STATE) in ["FIGHTING", "SKIRMISH", "CONTESTED"]} } count _west;
    private _p = A38_SECTORS findIf { (_x select S_ID) == "W_PERTH" };
    private _perth = if (_p >= 0) then { (A38_SECTORS select _p) select S_THREAT } else { 100 };
    private _front = [_phase, _stage, A38_POLITICS select P_WUNITY, _perth, count _west, _pressed] call A38_fnc_supportFront;
    private _open = {
        params ["_key"];
        private _i = _caps findIf { (_x select 0) == _key };
        _i >= 0 && {((_caps select _i) select 1) > 0} && {((_caps select _i) select 3) == ""}
    };
    private _close = (_west findIf { ((_x select S_POS) distance2D _mark) <= 15000 }) >= 0;
    private _pick = [random 1, _front, ["CAS"] call _open, _close && {["SQUAD"] call _open}, ["ARMOR"] call _open] call A38_fnc_supportReact;
    private _sent = switch (_pick) do {
        case "CAS";
        case "HELI": { ["SPAWN", _pick, _mark, _unit, [true, _sid]] call A38_fnc_supportAir };
        case "LIGHT": { ["SPAWN", "SQUAD", _mark, objNull, "HQ", true] call A38_fnc_supportGround };
        case "HEAVY": {
            private _armour = ["SPAWN", "ARMOR", _mark, objNull, "HQ", true] call A38_fnc_supportGround;
            (["SPAWN", "SQUAD", _mark, objNull, "HQ", true] call A38_fnc_supportGround) || {_armour}
        };
        default { false };
    };
    if (_sent) then { [_unit, "REACT_" + _pick, ""] call _say; };
    ["SUPPORT", ["reaction at %1: front %2, pick %3, sent %4", _mark, _front, _pick, _sent]] call A38_fnc_log;
};

// Headquarters has checked the report
private _answer = {
    params ["", "", "_unit", "_uid", "_kind", "_matched", "_count", "_closeness", "_duplicate", "_mark", ["_source", ""]];
    if (_duplicate) exitWith { [_unit, "REPORT_DUP", _kind] call _say; };
    if (_matched == "") exitWith {
        [_uid, -6] call A38_fnc_supportTrust;
        [_unit, "REPORT_NO", _kind] call _say;
    };
    ([_kind, _matched, _count, _closeness, [_uid] call A38_fnc_supportTrust, false] call A38_fnc_supportValue) params ["_credits"];
    [_uid, _credits] call A38_fnc_walletAdd;
    [_uid, 4] call A38_fnc_supportTrust;

    private _sector = [];
    private _best = 1e9;
    {
        private _d = _mark distance2D (_x select S_POS);
        if (_d < _best) then { _best = _d; _sector = _x; };
    } forEach A38_SECTORS;
    private _intel = _sector select S_INTEL;
    _intel set [SIDE_W, (_intel select SIDE_W) max 70];

    A38_SUPPORT_TARGET_SEQ = A38_SUPPORT_TARGET_SEQ + 1;
    private _id = A38_SUPPORT_TARGET_SEQ;
    A38_SUPPORT_TARGETS pushBack [_id, _matched, _mark, A38_NOW + 600 * A38_TIMESCALE];
    private _m = createMarker [format ["A38_supTarget_%1", _id], _mark];
    _m setMarkerType "hd_warning";
    _m setMarkerColor "ColorOPFOR";
    _m setMarkerText (["пехота", "бронетехника", "авиация", "ПВО", "артиллерия", "снабжение"] select (["INF", "ARM", "AIR", "AD", "ARTY", "LOG"] find _matched));

    [_unit, "REPORT_OK", _matched] call _say;
    if (_kind == "" && {_matched in ["ARM", "AD", "ARTY"]}) then { [_unit, "REPORT_NAME", _matched] call _say; };
    if (!isNull _unit) then { [format ["Донесение подтверждено: +%1 ОС.", _credits], false] remoteExec ["A38_fnc_playerMessage", _unit]; };
    ["SUPPORT", ["report by %1: %2 as %3, count %4, credits %5", _uid, _kind, _matched, _count, _credits]] call A38_fnc_log;
    if (_source == "GRID" && {!isNull _unit}) then { [_unit, _mark, _sector select S_ID] call _react; };
};

// One request against the state of the war. Stock goes only when the execution has really begun.
private _decide = {
    params ["", "_unit", "_uid", "_key", "_point", "_text", "_via"];
    if (isNull _unit || {!alive _unit}) exitWith {};
    if !(([_unit] call A38_fnc_supportLink) select 0) exitWith {
        A38_SUPPORT_COOLDOWN deleteAt ("Q:" + _uid);
        [_unit, "LINK", ""] call _say;
    };
    if (_key == "") then { _key = ([_text] call A38_fnc_supportParse) select 0; };
    private _c = _caps findIf { (_x select 0) == _key };
    if (_c < 0) exitWith { [_unit, "Не понял запрос. Нужно отделение, бронетехника, артиллерия, РСЗО, штурмовик или перехватчик?"] call _plain; };
    private _cap = _caps select _c;
    private _row = _ledger select (_ledger findIf { (_x select 0) == _key });

    ([_unit, _text, _point, _via] call A38_fnc_supportPoint) params ["_pos", "_source"];
    if (_source == "BAD_GRID") exitWith {
        A38_SUPPORT_COOLDOWN deleteAt ("Q:" + _uid);
        [_unit, "BAD_GRID", _key] call _say;
    };
    private _hasPoint = _source != "NONE";
    private _inRange = false;
    private _reachable = false;
    private _friendly = 1e6;
    private _confirmed = false;
    private _sid = "";
    private _populated = false;
    if (_hasPoint) then {
        private _west = A38_SECTORS select { (_x select S_OWNER) == SIDE_W };
        private _westIds = _west apply { _x select S_ID };
        private _range = [12000, 15000] select (_key == "MLRS");
        _inRange = (_west findIf { (_x select S_SUPPLY) >= 25 && {((_x select S_POS) distance2D _pos) <= _range} }) >= 0;
        _reachable = (_west findIf { ((_x select S_POS) distance2D _pos) <= 3500 }) >= 0 || {
            (A38_SECTORS findIf {
                ((_x select S_POS) distance2D _pos) <= (_x select S_RADIUS) && {((_x select S_LINKS) findIf { _x in _westIds }) >= 0}
            }) >= 0
        };
        {
            if ((side group effectiveCommander _x) == west) then { _friendly = _friendly min (_x distance2D _pos); };
        } forEach (_pos nearEntities [["CAManBase", "LandVehicle"], 300]);
        _confirmed = (A38_SUPPORT_TARGETS findIf { (_pos distance2D (_x select 2)) <= 300 }) >= 0;
        private _t = A38_SECTORS findIf { ((_x select S_POS) distance2D _pos) <= (_x select S_RADIUS) };
        if (_t >= 0) then {
            _sid = (A38_SECTORS select _t) select S_ID;
            _populated = (([_unit, _sid] call A38_fnc_sofWorldDisposition) select 2) >= -30;
        };
    };
    private _perthThreat = 0;
    if !("W_PERTH" in (missionNamespace getVariable ["A38_ACT_FORBIDDEN", []])) then {
        private _p = A38_SECTORS findIf { (_x select S_ID) == "W_PERTH" };
        if (_p >= 0) then { _perthThreat = (A38_SECTORS select _p) select S_THREAT; };
    };
    private _neutral = (_unit getVariable ["A38_sofOrigin", A38_ORIGIN]) == "UA" && {_line == "GUR"} && {_stage <= 2} && {!_engaged};
    private _busy = switch (_key) do {
        case "ARTY": { !(A38_SUPPORT_AMMO select 0) };
        case "MLRS": { !(A38_SUPPORT_AMMO select 1) };
        case "CAS";
        case "INTERCEPT": {
            private _word = ["cas", "fighter"] select (_key == "INTERCEPT");
            private _cap2 = [2, 3, 4] select ((["A38_Profile", 1] call BIS_fnc_getParamValue) min 2);
            ({ (_x select 0) in ["FLIGHT", "DOGFIGHT", "CAS", "CRUISE"] } count A38_WORLD_ASSETS) >= _cap2
                || {((A38_WORLD_AIR select SIDE_W) findIf { (toLower _x find _word) >= 0 }) < 0}
        };
        default {
            private _working = A38_SUPPORT_GROUND select { !(_x select 8) && {(_x select 0) != "HQ"} };
            count _working >= 2 || {(_working findIf { (_x select 0) == _uid }) >= 0}
        };
    };
    private _trust = [_uid] call A38_fnc_supportTrust;
    private _ctx = [_hasPoint, _inRange, _reachable, _friendly, _confirmed, _populated, _perthThreat, _trust, _neutral, _busy];
    ([_key, _cap, _row select 1, _row select 2, A38_NOW, _ctx] call A38_fnc_supportDecide) params ["_granted", "_reason"];
    if (!_granted) exitWith {
        [_unit, _reason, _key] call _say;
        ["SUPPORT", ["%1 for %2 refused: %3", _key, _uid, _reason]] call A38_fnc_log;
    };

    private _started = switch (_key) do {
        case "ARTY";
        case "MLRS": {
            private _arty = _key == "ARTY";
            private _flight = if (_arty) then { 40 + random 20 } else { 55 + random 20 };
            [_key, _pos, _flight, [_unit]] spawn A38_fnc_supportFire;
            _later pushBack ["EFFECT", _real + _flight + ([15, 24] select _arty), _key, _pos, _confirmed, _sid];
            true
        };
        case "CAS";
        case "INTERCEPT": { ["SPAWN", _key, _pos, _unit, [_confirmed, _sid]] call A38_fnc_supportAir };
        default { ["SPAWN", _key, _pos, _unit, _uid] call A38_fnc_supportGround };
    };
    if (!_started) exitWith { [_unit, "BUSY", _key] call _say; };
    _row set [1, (_row select 1) - 1];
    if ((_row select 2) <= 0) then { _row set [2, A38_NOW + (_cap select 2) * A38_TIMESCALE]; };
    [_unit, "ACCEPT", _key] call _say;
    ["SUPPORT", ["%1 for %2 granted at %3 (%4)", _key, _uid, _pos, _source]] call A38_fnc_log;
};

// ARTY 4%, MLRS 6%, CAS 5% of the strength of up to two nearby virtual formations. Physical units take real shells.
private _effect = {
    params ["", "", "_key", "_pos", "_confirmed", "_sid"];
    private _share = [0.04, 0.06, 0.05] select (["ARTY", "MLRS", "CAS"] find _key);
    private _hits = [];
    {
        if ((_x select F_ALIVE) && {(_x select F_SIDE) != SIDE_W} && {!(_x select F_PHYS)} && {(_x select F_STR) > 1}) then {
            private _d = (_x select F_POS) distance2D _pos;
            if (_d <= 600) then { _hits pushBack [_d, _forEachIndex]; };
        };
    } forEach A38_FORMATIONS;
    _hits sort true;
    {
        private _f = A38_FORMATIONS select (_x select 1);
        _f set [F_STR, ((_f select F_STR) * (1 - _share)) max 1];
    } forEach (_hits select [0, 2]);
    if (_sid != "" && {!_confirmed}) then {
        [_sid, "", -6, 0] call A38_fnc_sofWorldTrust;
        A38_POLITICS set [P_CIVIL, ((A38_POLITICS select P_CIVIL) - 1) max 0];
    };
};

// Rows queued from now on land in a fresh array, so an entry point never loses one to this pass.
private _rows = A38_SUPPORT_QUEUE;
A38_SUPPORT_QUEUE = [];
private _later = [];
{
    switch (_x select 0) do {
        case "REPORT": { _x call _snapshot; };
        case "REQUEST": { _x call _decide; };
        case "DUE": { if (_real >= (_x select 1)) then { _x call _answer; } else { _later pushBack _x; }; };
        case "EFFECT": { if (_real >= (_x select 1)) then { _x call _effect; } else { _later pushBack _x; }; };
    };
} forEach _rows;
A38_SUPPORT_QUEUE append _later;

["TICK"] call A38_fnc_supportGround;
["TICK"] call A38_fnc_supportAir;

A38_SUPPORT_TARGETS = A38_SUPPORT_TARGETS select {
    private _live = A38_NOW < (_x select 3);
    if (!_live) then { deleteMarker format ["A38_supTarget_%1", _x select 0]; };
    _live
};

if (_real >= A38_SUPPORT_NEXT_PUBLISH) then {
    A38_SUPPORT_NEXT_PUBLISH = _real + 15;
    A38_SUPPORT_PUBLIC = _caps apply {
        _x params ["_key", "_max", "", "_code"];
        private _row = _ledger select (_ledger findIf { (_x select 0) == _key });
        [_key, _row select 1, _max, ceil ((((_row select 2) - A38_NOW) / A38_TIMESCALE) max 0), _code]
    };
    publicVariable "A38_SUPPORT_PUBLIC";
    publicVariable "A38_SUPPORT_TARGETS";
    { if ((A38_SUPPORT_SEEN get _x) <= A38_NOW) then { A38_SUPPORT_SEEN deleteAt _x; }; } forEach (keys A38_SUPPORT_SEEN);
};
