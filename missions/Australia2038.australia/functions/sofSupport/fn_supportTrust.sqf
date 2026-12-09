/*
    A38_fnc_supportTrust — headquarters' trust in a player, 0..100, a new player starts at 50 (server).
    The only writer of the trust rows. A zero delta only reads and creates no row.

    Params: 0 STRING uid, 1 NUMBER delta (default 0)
    Returns: NUMBER trust
*/
if (!isServer || {isRemoteExecuted}) exitWith {};
params [["_uid", "", [""]], ["_delta", 0, [0]]];
private _state = A38_EXT getOrDefault ["SUPPORT", []];
if (_uid == "" || {count _state < 2}) exitWith { 50 };
private _rows = _state select 1;
private _i = _rows findIf { (_x select 0) == _uid };
private _value = if (_i < 0) then { 50 } else { (_rows select _i) select 1 };
if (_delta == 0) exitWith { _value };
_value = ((_value + _delta) max 0) min 100;
if (_i >= 0) then {
    (_rows select _i) set [1, _value];
} else {
    if (count _rows < 128) then { _rows pushBack [_uid, _value]; };
};
_value
