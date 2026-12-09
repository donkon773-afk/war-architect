/*
    A38_fnc_moveStep — strategic movement of virtual formations toward their destination sector.

    Params:
        0: ARRAY  sectors
        1: ARRAY  formations (modified in place)
        2: NUMBER simulated seconds
    Returns: [formations, events]
*/
#include "..\..\a38_macros.hpp"
params ["_sectors", "_forms", "_dt"];

private _events = [];
private _ids = _sectors apply { _x select S_ID };
{
    private _f = _x;
    if ((_f select F_ALIVE) && {!(_f select F_PHYS)} && {(_f select F_DEST) != ""}) then {
        private _i = _ids find (_f select F_DEST);
        if (_i < 0) then {
            _f set [F_DEST, ""];
        } else {
            private _type = _f select F_TYPE;
            private _isVehicle = _type in VEHICLE_TYPES;
            private _target = (_sectors select _i) select S_POS;
            private _pos = _f select F_POS;
            private _speed = TYPE_SPEED(_type);
            if (_isVehicle && {(_f select F_FUEL) <= 0}) then { _speed = _speed * 0.25; };
            private _dx = (_target select 0) - (_pos select 0);
            private _dy = (_target select 1) - (_pos select 1);
            private _dist = sqrt (_dx * _dx + _dy * _dy);
            private _step = _speed * _dt;
            if (_dist <= _step) then {
                _f set [F_POS, [_target select 0, _target select 1, 0]];
                _f set [F_SECTOR, _f select F_DEST];
                _f set [F_DEST, ""];
                _events pushBack ["ARRIVED", _f select F_SECTOR, _f select F_ID, _f select F_SIDE];
            } else {
                _f set [F_POS, [(_pos select 0) + _dx / _dist * _step, (_pos select 1) + _dy / _dist * _step, 0]];
            };
            if (_isVehicle) then { _f set [F_FUEL, ((_f select F_FUEL) - 2 * _dt / 600) max 0]; };
        };
    };
} forEach _forms;

[_forms, _events]
