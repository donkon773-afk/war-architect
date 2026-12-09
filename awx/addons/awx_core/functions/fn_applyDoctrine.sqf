/*
    AWX_fnc_applyDoctrine  (server, after A3U server init)
    Rewrites A3U globals that the doctrine profile (doc section 6) controls and that
    are read at run time rather than inside an overridden function.

    - distanceForAirAttack / distanceForLandAttack (fn_initVarServer.sqf:46,48; shared by
      both enemy sides in A3U): set to the largest airRange / landRange defined in
      Doctrine.Occupants / Doctrine.Invaders; untouched when neither defines it. publicVariable.
    - support weights: A3A_supportTypesOcc / A3A_supportTypesInv (fn_initSupports.sqf:80-81)
      map support type -> [baseClass, weight, effectRadius]; weight is multiplied by
      Doctrine.<Side>.supportWeights_<type> when given (e.g. supportWeights_AIRSTRIKE = 0).
    Doctrine fields used by the chooseAttack / zoneCheck overrides are read when they run.
*/
if (!isServer) exitWith {};

private _ranges = [["airRange", "distanceForAirAttack"], ["landRange", "distanceForLandAttack"]];
{
    _x params ["_field", "_var"];
    private _values = [Occupants, Invaders] apply { [_x, _field, -1] call AWX_fnc_doctrine } select { _x > 0 };
    if (_values isNotEqualTo []) then {
        missionNamespace setVariable [_var, selectMax _values, true];
        ["doctrine: %1 = %2", _var, selectMax _values] call AWX_fnc_log;
    };
} forEach _ranges;

{
    _x params ["_side", "_var"];
    private _hm = missionNamespace getVariable [_var, createHashMap];
    if !(_hm isEqualType createHashMap) then { continue };
    {
        private _mul = [_side, "supportWeights_" + _x, -1] call AWX_fnc_doctrine;
        if (_mul >= 0 && {_y isEqualType []} && {count _y > 1}) then {
            _y set [1, (_y select 1) * _mul];
            ["doctrine: %1 support %2 weight x%3 -> %4", _side, _x, _mul, _y select 1] call AWX_fnc_log;
        };
    } forEach _hm;
} forEach [[Occupants, "A3A_supportTypesOcc"], [Invaders, "A3A_supportTypesInv"]];

AWX_doctrineApplied = true;
