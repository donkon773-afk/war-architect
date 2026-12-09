/*
    AWX_fnc_buildRequest  (server; clients remoteExecCall it from AWX_fnc_buildPlace)
    A player of the scenario side places a structure. Like the A3U building placer
    (fn_placeBuilderObjects.sqf) the order first becomes a construction site (a stack of
    crates); players of the side finish it with a hold action (AWX_fnc_buildSiteActions)
    lasting the structure's build time. The cost is charged from the side's A3U pool
    (Build.pool, A3A_fnc_addEnemyResources) when the site is laid out.

    Arguments: 0 <STRING> structure id, 1 <ARRAY> position, 2 <NUMBER> direction, 3 <OBJECT> player
*/
params [["_type", "", [""]], ["_pos", [], [[]]], ["_dir", 0, [0]], ["_caller", objNull, [objNull]]];
if (!isServer) exitWith {};
if (isNil "AWX_buildInitDone") exitWith {};
private _reply = { params ["_text"]; if (!isNull _caller) then { ["Строительство", _text] remoteExecCall ["A3A_fnc_customHint", _caller] } };
if (isNull _caller || {!([_caller] call AWX_fnc_isPlayerFactionUnit)}) exitWith { [format ["Отказ: %1.", ["notFaction"] call AWX_fnc_buildReason]] call _reply };
if (count _pos < 2) exitWith {};
_pos = [_pos select 0, _pos select 1, 0];
if ((_caller distance2D _pos) > 80) exitWith { ["Отказ: место стройки слишком далеко от вас."] call _reply };

private _side = call AWX_fnc_playerSideValue;
private _info = [_type, _pos, _side, true] call AWX_fnc_buildInfo;
private _label = [_type] call AWX_fnc_buildLabel;
if !(_info select 0) exitWith { [format ["%1 — отказ: %2.", _label, [_info select 1] call AWX_fnc_buildReason]] call _reply };

private _cost = _info select 2;
private _pool = ([_side, "build"] call AWX_fnc_buildPool) select 0;
if (_cost > 0) then { [-_cost, _side, _pool] call A3A_fnc_addEnemyResources };

private _id = AWX_buildNextId;
AWX_buildNextId = AWX_buildNextId + 1;
private _crates = createVehicle ["Land_WoodenCrate_01_stack_x5_F", _pos, [], 0, "NONE"];
private _free = _pos findEmptyPosition [0, 30, "Land_WoodenCrate_01_stack_x5_F"];
if (_free isNotEqualTo []) then { _crates setPosATL _free };
_crates allowDamage false;
private _site = [_id, _type, _pos, _dir, "site", _crates, [], [], "", _cost, serverTime, -1e6];
AWX_buildSites pushBack _site;
[_site] call AWX_fnc_buildMarker;
call AWX_fnc_buildPublish;

private _time = [_type, "time"] call AWX_fnc_buildTypeCfg;
[_crates, _id, _label, _time] remoteExec ["AWX_fnc_buildSiteActions", 0, _crates];
["build: %1 site %2 at %3 by %4 (cost %5 %6)", _label, _id, mapGridPosition _pos, name _caller, _cost, _pool] call AWX_fnc_log;
[format ["%1: стройплощадка в квадрате %2. Списано %3 ресурсов (%4). Удерживайте действие «Строить» у ящиков (%5 с).",
    _label, mapGridPosition _pos, round _cost, ["оборона", "атака"] select (_pool == "attack"), round _time]] call _reply;
