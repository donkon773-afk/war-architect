/* Pure validation and count of the marked magazine across turret rows.
   This describes supplied observations only, never fire authorization. */
params ["_shellType", "_rows"];
if !(_shellType isEqualType "" && {_shellType != ""} && {count _shellType <= 128}) exitWith {[false, "SHELL_TYPE_INVALID", 0]};
if !(_rows isEqualType [] && {count _rows <= 256}) exitWith {[false, "MAGAZINE_ROWS_INVALID", 0]};
private _sum = 0;
private _invalid = false;
{
    if !(_x isEqualType [] && {count _x >= 3} && {(_x#0) isEqualType ""} && {count (_x#0) <= 128} && {(_x#1) isEqualType []} && {count (_x#1) <= 16} && {((_x#1) findIf {!(_x isEqualType 0) || {!finite _x} || {_x != floor _x}}) < 0} && {(_x#2) isEqualType 0} && {finite (_x#2)} && {(_x#2) >= 0} && {(_x#2) == floor (_x#2)} && {(_x#2) <= 100000}) exitWith {_invalid = true};
    if ((_x#0) isEqualTo _shellType) then {_sum = _sum + (_x#2)};
} forEach _rows;
if (_invalid) exitWith {[false, "MAGAZINE_ROW_INVALID", 0]};
[true, "TURRET_AMMO_OBSERVED", _sum]
