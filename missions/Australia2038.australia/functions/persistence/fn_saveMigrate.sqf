/*
    A38_fnc_saveMigrate — upgrades an older save record to the current version.

    v1 -> v2: adds the operation counter to meta, converts the single player state
    into a per-UID player list, adds empty operations and story.
    The v1 checksum is verified before anything is converted.

    Params: 0: ANY save record
    Returns: save record of the current version, or the input unchanged when it is not migratable
*/
#include "..\..\a38_macros.hpp"
params [["_save", []]];

if !(_save isEqualType [] && {count _save == 3}) exitWith { _save };
_save params ["_version", "_sum", "_payload"];
if !(_version isEqualTo 1 && {_payload isEqualType []} && {count _payload == 6}) exitWith { _save };
if !(([_payload] call A38_fnc_checksum) isEqualTo _sum) exitWith { _save };
if ((_payload findIf { !(_x isEqualType []) }) >= 0) exitWith { _save };

_payload params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_player"];
private _newMeta = +_meta;
_newMeta set [M_VERSION, A38_SAVE_VERSION];
_newMeta set [M_OPNEXT, 1];
private _players = [];
if (count _player == 4) then { _players pushBack ["_SP_PLAYER_", +_player, 0, 0]; };
private _story = [[], [], [], ["", 0], [], -1];
private _new = [_newMeta, +_sectors, +_forms, +_commands, +_politics, _players, [], _story];

[A38_SAVE_VERSION, [_new] call A38_fnc_checksum, _new]
