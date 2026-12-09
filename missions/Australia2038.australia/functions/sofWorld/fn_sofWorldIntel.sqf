/* Adds server-observed exposure; last position stays internal. Remote clients cannot create contacts. */
params [["_unit", objNull, [objNull]], ["_gain", 0, [0]], ["_reason", "", [""]]];
if (!isServer || {isRemoteExecuted} || {isNil "A38_WORLD_INTEL"} || {isNull _unit}
    || {!isPlayer _unit} || {!alive _unit} || {side group _unit != west} || {_gain <= 0}) exitWith { false };
private _uid = getPlayerUID _unit;
if (_uid == "" && {!isMultiplayer}) then { _uid = "_SP_PLAYER_"; };
if (_uid == "") exitWith { false };
private _now = diag_tickTime;
private _sample = A38_WORLD_INTEL getOrDefault [_uid, [0, [], -1000, "", -1000]];
if (_reason == (_sample select 3) && {_now - (_sample select 2) < 8}) exitWith { false };
private _pos = getPosATL _unit;
_pos set [2, 0];
A38_WORLD_INTEL set [_uid, [
    ["ALERT", _sample select 0, _gain min 35] call A38_fnc_sofWorldRules,
    _pos, _now, _reason select [0, 48], _sample select 4
]];
true
