/*
    A38_fnc_flagTick — the flags on the war loop (server, every 5 s).

    Keeps every flag in the colours of its district, opens the flags near a player once the enemy is out and applies
    the flags raised since the last pass. A raised flag is the end of the fight for the district: NATO owns it at 100%,
    and A38_fnc_operationsUpdate closes what was waiting for it.
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
if (isNil "A38_FLAGS") exitWith {};
private _humans = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };
private _open = [];
{
    private _sector = _x;
    private _sid = _sector select S_ID;
    private _flag = A38_FLAGS getOrDefault [_sid, objNull];
    if (!isNull _flag) then {
        private _owner = _sector select S_OWNER;
        if ((A38_FLAG_SHOWN getOrDefault [_sid, -9]) != _owner) then {
            A38_FLAG_SHOWN set [_sid, _owner];
            _flag setVariable ["A38_flagOwner", _owner, true];
            _flag setFlagTexture (switch (_owner) do {
                case SIDE_W: { "\A3\Data_F\Flags\Flag_NATO_CO.paa" };
                case SIDE_E: { "\A3\Data_F\Flags\Flag_CSAT_CO.paa" };
                case SIDE_G: { "\A3\Data_F\Flags\Flag_AAF_CO.paa" };
                default { "\A3\Data_F\Flags\Flag_white_CO.paa" };
            });
        };
        if (_owner != SIDE_W && {(_humans findIf { _x distance2D _flag < 500 }) >= 0}) then {
            ([_sector, _flag] call A38_fnc_flagEnemies) params ["_left", "_waiting"];
            if (count _left == 0 && {_waiting == 0}) then { _open pushBack _sid; };
        };
    };
} forEach A38_SECTORS;

{
    _x params ["_unit", "_sid"];
    private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
    if (_j >= 0 && {_sid in _open}) then {
        private _sector = A38_SECTORS select _j;
        private _was = _sector select S_OWNER;
        _sector set [S_OWNER, SIDE_W];
        _sector set [S_CONTROL, 100];
        _sector set [S_STATE, "STABLE"];
        _open deleteAt (_open find _sid);
        A38_PENDING_EVENTS pushBack [A38_NOW, "CAPTURED", _sid, _was, SIDE_W];
        A38_SAVE_REQUEST = true;
        if (!isNull _unit) then {
            ["HQ", "Перт", format ["Вижу флаг над районом %1. Район наш, контроль сто процентов.", _sector select S_NAME], [_unit]] call A38_fnc_radioSay;
        };
        ["ACT", ["flag raised at %1 by %2, owner was %3", _sid, name _unit, _was]] call A38_fnc_log;
    };
} forEach A38_FLAG_QUEUE;
A38_FLAG_QUEUE = [];

if !(_open isEqualTo A38_FLAG_OPEN) then {
    A38_FLAG_OPEN = _open;
    publicVariable "A38_FLAG_OPEN";
};
