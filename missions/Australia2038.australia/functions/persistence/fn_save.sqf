/*
    A38_fnc_save — saves the campaign into profileNamespace.

    Physical formations are synced and every connected player's state is recorded
    under his UID first. The previous save is kept as a backup key and is used by
    A38_fnc_load if the current one fails validation.
*/
#include "..\..\a38_macros.hpp"
if (!isServer) exitWith {};
if (isNil "A38_META") exitWith {};
if (missionNamespace getVariable ["A38_RESET", false]) exitWith {};

{ if (_x select F_PHYS) then { [_forEachIndex] call A38_fnc_physSync; }; } forEach A38_FORMATIONS;
{ if (alive _x) then { [_x] call A38_fnc_playerRecord; }; } forEach (allPlayers select { !(_x isKindOf "HeadlessClient_F") });

A38_META set [M_NOW, A38_NOW];
A38_META set [M_DATE, date];
A38_META set [M_SAVES, (A38_META select M_SAVES) + 1];
A38_META set [M_OPNEXT, A38_OPNEXT];

private _save = [A38_META, A38_SECTORS, A38_FORMATIONS, A38_COMMANDS, A38_POLITICS, A38_PLAYERS, A38_OPS, A38_STORY] call A38_fnc_saveBuild;
private _check = [_save] call A38_fnc_saveValidate;
if !(_check select 0) exitWith { ["SAVE", ["refused, record invalid: %1", _check select 1]] call A38_fnc_log; };

[] call A38_fnc_sofLogisticsSnapshot;
private _extensions = missionNamespace getVariable ["A38_EXT", createHashMap];
// A copy, as the main record: SUPPORT, SOF and WORLD change in place and the checksum is taken now.
private _extensionRows = (keys _extensions) apply {
    private _value = _extensions get _x;
    [_x, if (_value isEqualType []) then { +_value } else { _value }]
};
private _extensionBody = [A38_META select M_ID, A38_META select M_SAVES, _extensionRows];
private _previous = profileNamespace getVariable [A38_KEY, []];
if (([[_previous] call A38_fnc_saveMigrate] call A38_fnc_saveValidate) select 0) then {
    profileNamespace setVariable [A38_KEY_PREV, _previous];
    profileNamespace setVariable [A38_KEY_PREV + "_WALLET", profileNamespace getVariable [A38_KEY + "_WALLET", []]];
    profileNamespace setVariable [A38_KEY_PREV + "_SOF", profileNamespace getVariable [A38_KEY + "_SOF", []]];
};
profileNamespace setVariable [A38_KEY, _save];
profileNamespace setVariable [A38_KEY + "_WALLET", +A38_WALLETS];
profileNamespace setVariable [A38_KEY + "_SOF", [_extensionBody, [_extensionBody] call A38_fnc_checksum]];
saveProfileNamespace;

["SAVE", ["#%1 campaign %2, time %3 s, formations %4, operations %5, players %6, checksum %7", A38_META select M_SAVES, A38_META select M_ID, round A38_NOW, count A38_FORMATIONS, count A38_OPS, count A38_PLAYERS, _save select 1]] call A38_fnc_log;
[[[A38_NOW, "SYSTEM", "", "Кампания сохранена.", 0]]] call A38_fnc_handleEvents;
