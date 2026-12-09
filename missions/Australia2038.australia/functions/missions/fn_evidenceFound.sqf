/*
    A38_fnc_evidenceFound — a player studied an evidence document (server).
    A forged document misleads: the government loses a little legitimacy when it is exposed.
    Params: 0 NUMBER evidence index, 1 OBJECT player
*/
#include "..\..\a38_macros.hpp"
params [["_index", -1, [0]], ["_unit", objNull, [objNull]]];
if (!isServer || {isNull _unit} || {!alive _unit} || {!isPlayer _unit}) exitWith {};
if (isMultiplayer && {remoteExecutedOwner != owner _unit}) exitWith {};

private _items = A38_STORY select ST_EVIDENCE;
if (_index < 0 || {_index != floor _index} || {_index >= count _items}) exitWith {};
private _item = _items select _index;
private _objects = missionNamespace getVariable ["A38_EVIDENCE_OBJS", []];
private _k = _objects findIf { (_x select 0) == _index && {!isNull (_x select 1)} && {_unit distance (_x select 1) <= 5} };
if (_item select 2 || {_k < 0}) exitWith {};
_item set [2, true];
deleteVehicle ((_objects select _k) select 1);
deleteMarker format ["A38_evidence_%1", _index];

private _genuine = _item select 1;
if (!_genuine) then { [[["POLITICS", P_LEGGOV, -3]], A38_SECTORS, A38_FORMATIONS, A38_COMMANDS, A38_POLITICS, A38_STORY, A38_NOW] call A38_fnc_effectsApply; };
private _found = { (_x select 1) && {_x select 2} } count (A38_STORY select ST_EVIDENCE);
private _text = if (_genuine) then {
    format ["Экспертиза подтвердила подлинность документов (подлинных свидетельств: %1).", _found]
} else {
    "Экспертиза установила, что документы подделаны."
};
[_text] remoteExec ["A38_fnc_playerMessage", _unit];
[[[A38_NOW, "SYSTEM", _item select 0, _text, [2, 0] select _genuine]]] call A38_fnc_handleEvents;
