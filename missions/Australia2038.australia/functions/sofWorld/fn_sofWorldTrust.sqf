/* Modifies town trust and optionally personal reputation for a trusted server outcome. */
#include "..\..\a38_macros.hpp"
params [["_sid", "", [""]], ["_uid", "", [""]], ["_townChange", 0, [0]], ["_personalChange", 0, [0]]];
if (!isServer || {isRemoteExecuted} || {isNil "A38_WORLD_TOWNS"} || {!(_sid in A38_WORLD_TOWNS)}) exitWith {};
private _state = A38_EXT get "WORLD";
private _update = {
    params ["_rows", "_delta"];
    if (_delta == 0) exitWith {};
    private _i = _rows findIf { (_x select 0) == _sid };
    if (_i < 0) then { _i = _rows pushBack [_sid, 0]; };
    private _row = _rows select _i;
    _row set [1, ["TRUST", _row select 1, _delta max -35 min 35] call A38_fnc_sofWorldRules];
};
[_state select 0, _townChange] call _update;
if (_uid != "" && {_personalChange != 0}) then {
    private _rows = _state select 1;
    private _i = _rows findIf { (_x select 0) == _uid };
    if (_i < 0 && {count _rows < 128}) then { _i = _rows pushBack [_uid, []]; };
    if (_i >= 0) then { [(_rows select _i) select 1, _personalChange] call _update; };
};
