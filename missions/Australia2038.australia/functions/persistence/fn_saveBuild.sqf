/*
    A38_fnc_saveBuild — versioned, checksummed save record.

    Physical flags are cleared in the stored copy: after a load every formation
    starts virtual, so nothing can exist twice.

    Params: 0..7 meta, sectors, formations, commands, politics, players, operations, story
    Returns: [version, checksum, payload]
*/
#include "..\..\a38_macros.hpp"
params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];

private _storedForms = +_forms;
{ _x set [F_PHYS, false]; } forEach _storedForms;
private _payload = [+_meta, +_sectors, _storedForms, +_commands, +_politics, +_players, +_ops, +_story];

[A38_SAVE_VERSION, [_payload] call A38_fnc_checksum, _payload]
