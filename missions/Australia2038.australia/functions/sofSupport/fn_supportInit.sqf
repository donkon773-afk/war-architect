/*
    A38_fnc_supportInit — reports and support requests: saved ledger and trust, session state (server).

    A38_EXT["SUPPORT"] = [ledger, trust, seen, rate]: ledger [[key, stock, nextAt], ...], trust [[uid, value], ...],
    seen [[target key, until], ...], rate [[uid, [moment of a paid report, ...]], ...], both in A38_NOW.
    A bad row of an old or damaged save is dropped, a missing key is filled by the first A38_fnc_supportTick.
    A record that has run out stays behind. Only targets of a formation are kept: their key outlives the session.
    Everything else lives for the session: the queue, confirmed targets, live support.
*/
if (!isServer || {isRemoteExecuted}) exitWith {};

private _stored = A38_EXT getOrDefault ["SUPPORT", []];
if !(_stored isEqualType []) then { _stored = []; };
private _keys = ["SQUAD", "ARMOR", "ARTY", "MLRS", "CAS", "INTERCEPT"];
private _ledger = [];
{
    if (_x isEqualType [] && {count _x == 3}) then {
        _x params ["_key", "_stock", "_nextAt"];
        if (_key in _keys && {_stock isEqualType 0} && {_nextAt isEqualType 0} && {(_ledger findIf { (_x select 0) == _key }) < 0}) then {
            _ledger pushBack [_key, _stock max 0, _nextAt max 0];
        };
    };
} forEach (_stored param [0, [], [[]]]);
private _trust = [];
{
    if (_x isEqualType [] && {count _x == 2}) then {
        _x params ["_uid", "_value"];
        if (_uid isEqualType "" && {_uid != ""} && {count _uid <= 32} && {_value isEqualType 0} && {(_trust findIf { (_x select 0) == _uid }) < 0}) then {
            _trust pushBack [_uid, (_value max 0) min 100];
        };
    };
} forEach ((_stored param [1, [], [[]]]) select [0, 128]);
private _seen = [];
{
    if (_x isEqualType [] && {count _x == 2}) then {
        _x params ["_key", "_until"];
        if (_key isEqualType "" && {(_key find "F:") == 0} && {_until isEqualType 0} && {_until > A38_NOW}) then { _seen pushBack [_key, _until]; };
    };
} forEach ((_stored param [2, [], [[]]]) select [0, 256]);
private _rate = [];
{
    if (_x isEqualType [] && {count _x == 2}) then {
        _x params ["_uid", "_stamps"];
        if (_uid isEqualType "" && {_stamps isEqualType []}) then {
            private _recent = _stamps select { _x isEqualType 0 && {A38_NOW - _x < 600 * A38_TIMESCALE} };
            if (count _recent > 0) then { _rate pushBack [_uid, _recent]; };
        };
    };
} forEach ((_stored param [3, [], [[]]]) select [0, 128]);
A38_EXT set ["SUPPORT", [_ledger, _trust, _seen, _rate]];

A38_SUPPORT_QUEUE = [];
A38_SUPPORT_COOLDOWN = createHashMap;
// Reported targets by key -> campaign time the record lapses; confirmed reports per player
A38_SUPPORT_SEEN = createHashMap;
A38_SUPPORT_RATE = createHashMap;
{ A38_SUPPORT_SEEN set [_x select 0, _x select 1]; } forEach _seen;
{ A38_SUPPORT_RATE set [_x select 0, _x select 1]; } forEach _rate;
A38_SUPPORT_KINDS = createHashMap;
A38_SUPPORT_GROUND = [];
A38_SUPPORT_AIR = [];
A38_SUPPORT_CAP = [];
A38_SUPPORT_NEXT_PUBLISH = 0;
A38_SUPPORT_REACT_AT = 0;
A38_REP_SEQ = 0;
A38_SUPPORT_TARGET_SEQ = 0;
A38_SUPPORT_TARGETS = [];
A38_SUPPORT_PUBLIC = [];
publicVariable "A38_SUPPORT_TARGETS";
publicVariable "A38_SUPPORT_PUBLIC";

// A strike must not hang on a mod that was unloaded. R_230mm_fly, not R_230mm_HE: that one is a submunition.
A38_SUPPORT_AMMO = ["Sh_155mm_AMOS", "R_230mm_fly"] apply { isClass (configFile >> "CfgAmmo" >> _x) };
["SUPPORT", ["ledger=%1 trust=%2 shells=%3", count _ledger, count _trust, A38_SUPPORT_AMMO]] call A38_fnc_log;
