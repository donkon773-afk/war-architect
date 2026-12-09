/*
    AWX_fnc_stratApply  (server, after AWX_fnc_applyDoctrine)
    A3U support table changes required by the strategic section:
    - artillery = 1 and artilleryReplaceSupport = 1: the side's ARTILLERY, MORTAR and
      HOWITZER weights in A3A_supportTypesOcc / A3A_supportTypesInv
      (fn_initSupports.sqf:80-81, [baseType, weight, effRadius, strikepower]) become 0,
      so A3U no longer spawns abstract support batteries and the zone pieces of
      AWX_fnc_artyLoop do the fire missions instead.
    - missiles = 1 and replaceCruiseSupport = 1: the native CRUISEMISSILE weight becomes 0.
*/
if (!isServer) exitWith {};
{
    _x params ["_side", "_var"];
    private _hm = missionNamespace getVariable [_var, createHashMap];
    if !(_hm isEqualType createHashMap) then { continue };
    private _zero = [];
    if ([_side, "artillery"] call AWX_fnc_stratEnabled && {([_side, "artilleryReplaceSupport", 1] call AWX_fnc_stratCfg) == 1}) then { _zero append ["ARTILLERY", "MORTAR", "HOWITZER"] };
    if ([_side, "missiles"] call AWX_fnc_stratEnabled && {([_side, "replaceCruiseSupport", 0] call AWX_fnc_stratCfg) == 1}) then { _zero pushBack "CRUISEMISSILE" };
    {
        private _entry = _hm getOrDefault [_x, []];
        if (_entry isEqualType [] && {count _entry > 1}) then {
            _entry set [1, 0];
            ["strategic: %1 support %2 weight -> 0 (replaced by AWX)", _side, _x] call AWX_fnc_log;
        };
    } forEach _zero;
} forEach [[Occupants, "A3A_supportTypesOcc"], [Invaders, "A3A_supportTypesInv"]];
