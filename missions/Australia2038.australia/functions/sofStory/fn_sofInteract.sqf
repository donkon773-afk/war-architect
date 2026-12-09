/* Server-validated interaction with the exact active operation object and an assigned human. */
#include "..\..\a38_macros.hpp"
params [["_unit", objNull, [objNull]], ["_obj", objNull, [objNull]]];
if (!isServer || {isNull _unit} || {isNull _obj} || {!alive _unit} || {!alive _obj} || {!isPlayer _unit} || {side group _unit != west} || {_unit distance _obj > 8}) exitWith {};
if (isMultiplayer && {isRemoteExecuted} && {remoteExecutedOwner != owner _unit}) exitWith {};
private _uid = getPlayerUID _unit;
if (_uid == "" && {!isMultiplayer}) then { _uid = "_SP_PLAYER_"; };
if (_uid == "") exitWith {};
private _id = _obj getVariable ["A38_sofOp", ""];
private _scene = A38_SOF_OBJECTS getOrDefault [_id, []];
private _i = A38_OPS findIf { (_x select OP_ID) == _id && {(_x select OP_STATE) == "ACTIVE"} && {(_x select OP_CAT) in ["MAIN", "SOF"]} };
if (_i < 0) exitWith {};
private _op = A38_OPS select _i;
private _kind = _op select OP_KIND;
// The people of an evacuation and the saboteurs of a hunt all carry the operation id: any of them will do.
private _byId = _kind in ["SOF_EVAC", "SOF_HUNT"];
if (count _scene == 0 || {!_byId && {(_scene select 0) != _obj}}) exitWith {};
if !([_uid, "ACCEPTED"] in (_op select OP_PLAYERS)) exitWith {
    ["Сначала примите задачу через терминал или рацию."] remoteExecCall ["A38_fnc_playerMessage", _unit];
};
private _data = _op select OP_DATA;
if ((_data select 0) || {_data select 4}) exitWith {};
private _phase = _data select 1;
if (_phase == 1 && {!_byId} && {(_data select 3) != _uid}) exitWith {};

private _advance = {
    private _p = getPosATL _obj;
    private _base = getMarkerPos "A38_base";
    private _center = _p getPos [360, _p getDir _base];
    private _safe = [_center, 0, 85, 1.5, 0, 0.4, 0, [], [_center, _center]] call BIS_fnc_findSafePos;
    private _dest = [_safe select 0, _safe select 1, 0];
    _data set [1, 1];
    _data set [2, _dest];
    _data set [3, _uid];
    [_id, _op select OP_TITLE, _op select OP_DESC, _dest, "ASSIGNED"] remoteExec ["A38_fnc_opTask", _unit];
};
private _complete = {
    _data set [0, true];
    _data set [3, _uid];
    _data set [6, diag_tickTime];
    ["Действие подтверждено. Штаб проверяет результат операции."] remoteExecCall ["A38_fnc_playerMessage", _unit];
};
switch (_kind) do {
    case "SOF_ESCORT": {
        if (_phase == 0) then {
            call _advance;
            ["Проводник идёт за вами. Держитесь рядом и доведите его до новой отметки."] remoteExecCall ["A38_fnc_playerMessage", _unit];
        };
    };
    case "SOF_AID": {
        if (_phase == 0) then {
            call _advance;
            deleteVehicle _obj;
            A38_SOF_OBJECTS deleteAt _id;
            ["Медицинский груз принят. Передайте его у новой отметки."] remoteExecCall ["A38_fnc_playerMessage", _unit];
        } else {
            call _complete;
        };
    };
    case "SOF_DEMOLISH": {
        _obj allowDamage true;
        _obj setDamage 1;
        call _complete;
    };
    case "SOF_INTEL": { call _complete; };
    case "SOF_RECON": { call _complete; };
    // A38_fnc_sofOpsEvac reads the phase on its next pass and brings the people to this player's group.
    case "SOF_EVAC": {
        if (_phase == 0) then {
            private _settings = _data param [7, []];
            private _key = _settings find "dest";
            private _near = _key >= 0 && {(_settings select (_key + 1)) == "NEAR"};
            private _p = _op select OP_POS;
            private _base = getMarkerPos "A38_base";
            private _center = if (_near) then { _p getPos [900, _p getDir _base] } else { _base };
            private _safe = [_center, 0, 85, 1.5, 0, 0.4, 0, [], [_center, _center]] call BIS_fnc_findSafePos;
            private _dest = [_safe select 0, _safe select 1, 0];
            _data set [1, 1];
            _data set [2, _dest];
            _data set [3, _uid];
            private _accepted = (_op select OP_PLAYERS) select { (_x select 1) == "ACCEPTED" } apply { _x select 0 };
            {
                private _who = getPlayerUID _x;
                if (_who == "" && {!isMultiplayer}) then { _who = "_SP_PLAYER_"; };
                if (_who in _accepted) then { [_id, _op select OP_TITLE, _op select OP_DESC, _dest, "ASSIGNED"] remoteExec ["A38_fnc_opTask", _x]; };
            } forEach allPlayers;
            ["Люди идут с вами. Сядете в машину, сядут и они. Ведите к новой отметке."] remoteExecCall ["A38_fnc_playerMessage", _unit];
        } else {
            if ((_data select 3) != _uid) then {
                _data set [3, _uid];
                ["Люди теперь идут за вами."] remoteExecCall ["A38_fnc_playerMessage", _unit];
            };
        };
    };
    case "SOF_HUNT": {
        if ((_obj isKindOf "CAManBase") && {!captive _obj}) then {
            _obj setCaptive true;
            removeAllWeapons _obj;
            _obj action ["Surrender", _obj];
            ["Задержан. Один из группы больше не опасен."] remoteExecCall ["A38_fnc_playerMessage", _unit];
        };
    };
};
