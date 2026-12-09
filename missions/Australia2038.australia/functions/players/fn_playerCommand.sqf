/*
    A38_fnc_playerCommand — a tactical group commander (rank 6) orders a West formation (server).

    The formation must be within 3 km of the player and the target must be linked to
    the sector it stands in. While under player command (60 simulated minutes or until
    the order is fulfilled) the strategic AI leaves it alone.

    Params: 0 OBJECT player, 1 STRING formation id, 2 STRING target sector id
*/
#include "..\..\a38_macros.hpp"
params [["_unit", objNull, [objNull]], ["_fid", "", [""]], ["_target", "", [""]]];
if (!isServer || {isNull _unit} || {!alive _unit} || {!isPlayer _unit}) exitWith {};
if (isMultiplayer && {remoteExecutedOwner != owner _unit}) exitWith {};

private _reply = { params ["_text"]; [_text] remoteExec ["A38_fnc_playerMessage", _unit]; };
private _rec = [_unit] call A38_fnc_playerRecord;
if ((_rec select PL_RANK) < 6) exitWith { ["Нужно назначение «командир тактической группы»."] call _reply; };
private _i = A38_FORMATIONS findIf { (_x select F_ID) == _fid };
if (_i < 0) exitWith {};
private _f = A38_FORMATIONS select _i;
if !((_f select F_ALIVE) && {(_f select F_SIDE) == SIDE_W} && {!((_f select F_CMD) in ["LEAVING", "UA_HOLD"])}) exitWith { ["Подразделение недоступно."] call _reply; };
if ((_unit distance2D (_f select F_POS)) > 3000) exitWith { ["Подразделение дальше 3 км."] call _reply; };
private _here = A38_SECTORS select (A38_SECTORS findIf { (_x select S_ID) == (_f select F_SECTOR) });
if (_target != (_f select F_SECTOR) && {!(_target in (_here select S_LINKS))}) exitWith { ["Цель не граничит с районом подразделения."] call _reply; };

private _j = A38_SECTORS findIf { (_x select S_ID) == _target };
private _owner = (A38_SECTORS select _j) select S_OWNER;
private _order = switch (true) do {
    case (_target == (_f select F_SECTOR)): { "HOLD" };
    case (_owner == SIDE_W): { "REINFORCE" };
    default { "ATTACK" };
};
_f set [F_CMD, "PLAYER"];
_f set [F_ORDER, _order];
_f set [F_DEST, ["", _target] select (_order != "HOLD")];
if (isNil "A38_PLAYER_CMD") then { A38_PLAYER_CMD = []; };
A38_PLAYER_CMD = A38_PLAYER_CMD select { (_x select 0) != _fid };
A38_PLAYER_CMD pushBack [_fid, A38_NOW + 3600, getPlayerUID _unit, _target];
if (_f select F_PHYS) then { [_i] call A38_fnc_physOrders; };
[format ["%1 %2: приказ %3 — %4.", _f select F_FACTION, _f select F_ID, _order, (A38_SECTORS select _j) select S_NAME]] call _reply;
["PLAYER", ["command %1 -> %2 %3", _fid, _order, _target]] call A38_fnc_log;
