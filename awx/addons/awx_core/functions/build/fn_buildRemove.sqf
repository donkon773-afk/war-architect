/*
    AWX_fnc_buildRemove  (server; remoteExecCall for "dismantle")
    Removes a structure.
    "destroyed": the key object was destroyed (MPKilled or AWX_fnc_buildLoop); wrecks and
                 surviving defenders stay, the side is told.
    "dismantle": a player of the side at the structure takes it down; objects, crews and
                 garrison are deleted and half of the cost is returned to the pool.
    "expired":   a construction site was not finished in Build.siteTimeout; full refund.
    "failed":    the composition could not be spawned; full refund.

    Arguments: 0 <NUMBER> site id, 1 <STRING> reason, 2 <OBJECT> player (dismantle only)
*/
params [["_id", -1, [0]], ["_reason", "destroyed", [""]], ["_caller", objNull, [objNull]]];
if (!isServer || {isNil "AWX_buildSites"}) exitWith {};
private _i = AWX_buildSites findIf { (_x select 0) == _id };
if (_i < 0) exitWith {};
private _site = AWX_buildSites select _i;
_site params ["", "_type", "_pos", "", "_state", "_key", "_objects", "_groups", "_marker", "_cost"];
if (_reason == "dismantle" && {isNull _caller || {!([_caller] call AWX_fnc_isPlayerFactionUnit)} || {(_caller distance _key) > 30} || {_state != "done"}}) exitWith {};

private _side = call AWX_fnc_playerSideValue;
private _refund = call {
    if (_reason == "dismantle") exitWith { _cost * 0.5 };
    if (_reason in ["expired", "failed"]) exitWith { _cost };
    0
};
if (_reason != "destroyed") then {
    { if (!isNull _x) then { deleteVehicle _x } } forEach (_objects + [_key]);
    if (_reason == "dismantle") then { { private _g = _x; { if (!isPlayer _x) then { deleteVehicle _x } } forEach units _g; deleteGroup _g } forEach _groups };
};
if (_refund > 0) then { [_refund, _side, ([_side, "build"] call AWX_fnc_buildPool) select 0] call A3A_fnc_addEnemyResources };
if (_marker != "") then { deleteMarker _marker };
AWX_buildSites deleteAt _i;
call AWX_fnc_buildPublish;
["save"] call AWX_fnc_buildSave;

private _label = [_type] call AWX_fnc_buildLabel;
private _text = createHashMapFromArray [
    ["destroyed", format ["%1 в квадрате %2 уничтожен(а).", _label, mapGridPosition _pos]],
    ["dismantle", format ["%1 демонтирован(а), возвращено %2 ресурсов.", _label, round _refund]],
    ["expired", format ["Стройка «%1» не завершена вовремя и снята, ресурсы возвращены.", _label]],
    ["failed", format ["%1: не удалось создать постройку, ресурсы возвращены.", _label]]
];
["Строительство", _text getOrDefault [_reason, _label]] remoteExecCall ["A3A_fnc_customHint", _side];
["build: %1 %2 removed (%3, refund %4)", _label, _id, _reason, _refund] call AWX_fnc_log;
