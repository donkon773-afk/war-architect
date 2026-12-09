/* Returns [town name, attitude, trust]. Server can query another sector by ID. */
#include "..\..\a38_macros.hpp"
params [["_unit", objNull, [objNull]], ["_sectorId", "", [""]]];
if (!isServer) exitWith {
    private _status = _unit getVariable ["A38_worldStatus", [0, "", "Вне населённых районов", "Сохраняют нейтралитет", 0]];
    [_status select 2, _status select 3, _status select 4]
};
if (isNil "A38_WORLD_TOWNS") exitWith { ["Вне населённых районов", "Сохраняют нейтралитет", 0] };
if (_sectorId == "" && {!isNull _unit}) then {
    private _i = A38_SECTORS findIf { (_unit distance2D (_x select S_POS)) <= ((_x select S_RADIUS) + 250) };
    if (_i >= 0) then { _sectorId = (A38_SECTORS select _i) select S_ID; };
};
private _i = A38_SECTORS findIf { (_x select S_ID) == _sectorId };
if (_i < 0) exitWith { ["Вне населённых районов", "Сохраняют нейтралитет", 0] };
private _town = A38_SECTORS select _i;
private _trust = A38_WORLD_TOWNS getOrDefault [_sectorId, 0];
private _uid = getPlayerUID _unit;
if (_uid == "" && {!isMultiplayer}) then { _uid = "_SP_PLAYER_"; };
private _world = A38_EXT get "WORLD";
private _deltas = _world select 0;
private _personal = _world select 1;
private _t = _deltas findIf { (_x select 0) == _sectorId };
if (_t >= 0) then { _trust = _trust + ((_deltas select _t) select 1); };
private _p = _personal findIf { (_x select 0) == _uid };
if (_p >= 0) then {
    private _changes = (_personal select _p) select 1;
    private _c = _changes findIf { (_x select 0) == _sectorId };
    if (_c >= 0) then { _trust = _trust + ((_changes select _c) select 1); };
};
_trust = ["TRUST", _trust] call A38_fnc_sofWorldRules;
[_town select S_NAME, ["STANCE", _trust] call A38_fnc_sofWorldRules, _trust]
