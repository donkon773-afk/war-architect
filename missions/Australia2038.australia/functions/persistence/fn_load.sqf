/*
    A38_fnc_load — returns the saved payload, or [] when there is no usable save.
    Tries the current save, then the backup. Older versions are migrated first;
    every rejection is written to the RPT.
*/
#include "..\..\a38_macros.hpp"

private _result = [];
A38_LOADED_KEY = "";
{
    if (count _result == 0) then {
        private _save = profileNamespace getVariable [_x, []];
        if !(_save isEqualTo []) then {
            private _version = if (_save isEqualType []) then { _save param [0, -1] } else { -1 };
            _save = [_save] call A38_fnc_saveMigrate;
            private _check = [_save] call A38_fnc_saveValidate;
            if (_check select 0) then {
                if (_version != A38_SAVE_VERSION) then { ["LOAD", ["%1 version %2 migrated to %3", _x, _version, A38_SAVE_VERSION]] call A38_fnc_log; };
                _result = _save select 2;
                A38_LOADED_KEY = _x;
                ["LOAD", ["using %1", _x]] call A38_fnc_log;
            } else {
                ["LOAD", ["%1 rejected: %2", _x, _check select 1]] call A38_fnc_log;
            };
        };
    };
} forEach [A38_KEY, A38_KEY_PREV];

if (count _result == 0) then { ["LOAD", "no usable save, a new campaign starts"] call A38_fnc_log; };
_result
