#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};

A38_RADIO_LLM = (["A38_RadioLLM", 1] call BIS_fnc_getParamValue) == 1 && {!isNil "OO_INIDBI"} && {!A38_QA};
A38_RADIO_PENDING = createHashMap;
A38_RADIO_COOLDOWN = createHashMap;
A38_RADIO_CAPTURES = [];
A38_RADIO_SEQ = 0;
A38_RADIO_SESSION = (systemTimeUTC apply {str _x}) joinString "_";
if (A38_RADIO_LLM) then {
    A38_RADIO_DB = [["new", "A38_radio_out"] call OO_INIDBI, ["new", "A38_radio_in"] call OO_INIDBI];
};
publicVariable "A38_RADIO_LLM";

// A relay can fall silent when its physical mast is destroyed.
A38_RADIO_RELAYS = [];
private _class = "Land_TTowerBig_2_F";
{
    _x params ["_id", "_frequency", "_range"];
    private _index = A38_SECTORS findIf { (_x select S_ID) == _id };
    if (_index >= 0 && {isClass (configFile >> "CfgVehicles" >> _class)}) then {
        private _sector = A38_SECTORS select _index;
        private _centre = _sector select S_POS;
        private _mast = (nearestObjects [_centre, ["Land_TTowerBig_1_F", _class], 550]) param [0, objNull];
        if (isNull _mast) then {
            private _site = _centre findEmptyPosition [60, 320, _class];
            if (count _site == 3 && {!surfaceIsWater _site}) then {
                _mast = createVehicle [_class, _site, [], 0, "CAN_COLLIDE"];
            };
        };
        if (!isNull _mast) then {
            A38_RADIO_RELAYS pushBack [_id, _frequency, _range, _mast, _index];
        };
    };
} forEach [
    ["W_PERTH", 79.4, 6200], ["W_LEONORA", 85.3, 4200], ["W_NULLARBOR", 86.7, 4000],
    ["C_COOBER", 83.5, 4700], ["S_ADELAIDE", 87.8, 5500], ["E_SYDNEY", 88.4, 5600]
];
A38_RADIO_PUBLIC = [];
[] call A38_fnc_sofRadioTick;
