/*
    A38_fnc_saveValidate — integrity check of a save record before it is used.

    Params: 0: ANY save record (current version; older ones go through A38_fnc_saveMigrate first)
    Returns: [ok (BOOL), reason (STRING)]
*/
#include "..\..\a38_macros.hpp"
params [["_save", []]];

if !(_save isEqualType []) exitWith { [false, "not an array"] };
if (count _save != 3) exitWith { [false, "wrong record size"] };
_save params ["_version", "_sum", "_payload"];
if !(_version isEqualTo A38_SAVE_VERSION) exitWith { [false, format ["version %1, expected %2", _version, A38_SAVE_VERSION]] };
if !(_payload isEqualType [] && {count _payload == A38_PAYLOAD_SIZE}) exitWith { [false, "wrong payload size"] };
if !(([_payload] call A38_fnc_checksum) isEqualTo _sum) exitWith { [false, "checksum mismatch"] };
if ((_payload findIf { !(_x isEqualType []) }) >= 0) exitWith { [false, "wrong payload section type"] };

_payload params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
if (count _meta != M_COUNT) exitWith { [false, "meta size"] };
if (count _sectors == 0 || {(_sectors findIf { !(_x isEqualType []) || {count _x != S_COUNT} }) >= 0}) exitWith { [false, "sector record shape"] };
if ((_forms findIf { !(_x isEqualType []) || {count _x != F_COUNT} }) >= 0) exitWith { [false, "formation record shape"] };
if ((_commands findIf { !(_x isEqualType []) || {count _x != C_COUNT} }) >= 0) exitWith { [false, "command record shape"] };
if (count _politics != P_COUNT) exitWith { [false, "politics size"] };
if ((_players findIf { !(_x isEqualType []) || {count _x != 4} }) >= 0) exitWith { [false, "player record shape"] };
if ((_ops findIf { !(_x isEqualType []) || {count _x != OP_COUNT} }) >= 0) exitWith { [false, "operation record shape"] };
if (count _story != ST_COUNT) exitWith { [false, "story size"] };

private _ids = [];
private _duplicate = "";
{
    if ((_x select F_ID) in _ids) then { _duplicate = _x select F_ID; };
    _ids pushBack (_x select F_ID);
} forEach _forms;
if (_duplicate != "") exitWith { [false, format ["duplicate formation %1", _duplicate]] };

[true, "ok"]
