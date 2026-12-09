/*
    A38_fnc_flagRaise — a player at a flag (server, from the client's action).

    "RAISE" puts the flag in the queue of A38_fnc_flagTick, "CHECK" tells him what still holds the district.

    Params: 0 OBJECT player, 1 STRING sector id, 2 STRING mode
*/
#include "..\..\a38_macros.hpp"
if (!isServer) exitWith {};
params [["_unit", objNull, [objNull]], ["_sid", "", [""]], ["_mode", "RAISE", [""]]];
if (isNull _unit || {!alive _unit}) exitWith {};
if (isMultiplayer && {isRemoteExecuted} && {remoteExecutedOwner != owner _unit}) exitWith {};
private _flag = A38_FLAGS getOrDefault [_sid, objNull];
private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
if (isNull _flag || {_j < 0} || {(_unit distance2D _flag) > 15}) exitWith {};
private _sector = A38_SECTORS select _j;
private _tell = { [_this, false] remoteExec ["A38_fnc_playerMessage", _unit]; };

if (_mode == "CHECK") exitWith {
    ([_sector, _flag] call A38_fnc_flagEnemies) params ["_left", "_waiting"];
    if (count _left == 0) exitWith {
        (["Рядом врага нет. Флаг откроется через несколько секунд.", "Разведка видит части противника в районе, они ещё не вышли на вас."] select (_waiting > 0)) call _tell;
    };
    private _names = ["севере", "северо-востоке", "востоке", "юго-востоке", "юге", "юго-западе", "западе", "северо-западе"];
    private _near = _left select 0;
    { if ((_x distance2D _flag) < (_near distance2D _flag)) then { _near = _x; }; } forEach _left;
    (format ["Район не зачищен: противника рядом %1. Ближайший в %2 м на %3.", count _left, round ((_near distance2D _flag) / 10) * 10, _names select ((round ((_flag getDir _near) / 45)) mod 8)]) call _tell;
};

(A38_EXT getOrDefault ["SOF_ACT", []]) params [["_stage", 5], "", "", "", "", "", "", ["_line", ""], "", "", ["_engaged", false]];
if ((_unit getVariable ["A38_sofOrigin", A38_ORIGIN]) == "UA" && {_line == "GUR"} && {_stage <= 2} && {!_engaged}) exitWith {
    "Группа ещё не сторона этой войны. Флаг поднимать рано." call _tell;
};
A38_FLAG_QUEUE pushBack [_unit, _sid];
