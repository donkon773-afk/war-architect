/*
    AWX_fnc_dropRequest  (server; clients remoteExecCall it from AWX_fnc_buildHub)
    Sets a temporary drop point (paratrooper landing zone) of the player side at a map
    point: AWX_fnc_dropGate (Build.drops, Build.dropMax, land, Build.dropMinEnemyDistance
    from hostile zones, Build.dropCost from Build.pool). The point lives Build.dropLifetime
    seconds or Build.dropUses jumps (players and paradropped squads).

    Arguments: 0 <ARRAY> position, 1 <OBJECT> player
*/
params [["_pos", [], [[]]], ["_caller", objNull, [objNull]]];
if (!isServer || {isNil "AWX_buildDrops"}) exitWith {};
private _reply = { params ["_text"]; if (!isNull _caller) then { ["Точка сброса", _text] remoteExecCall ["A3A_fnc_customHint", _caller] } };
if (isNull _caller || {!([_caller] call AWX_fnc_isPlayerFactionUnit)} || {count _pos < 2}) exitWith {};
_pos = [_pos select 0, _pos select 1, 0];
private _side = call AWX_fnc_playerSideValue;
AWX_buildDrops = AWX_buildDrops select { (_x select 2) > serverTime && {(_x select 3) > 0} };
private _cost = [["Build", "dropCost"], 60] call AWX_fnc_cfg;
private _onMap = (_pos select 0) >= 0 && {(_pos select 1) >= 0} && {(_pos select 0) <= worldSize} && {(_pos select 1) <= worldSize};
private _gate = [
    ([["Build", "drops"], 1] call AWX_fnc_cfg) == 1,
    count AWX_buildDrops, [["Build", "dropMax"], 2] call AWX_fnc_cfg,
    _onMap && {!(surfaceIsWater _pos)},
    [_side, _pos] call AWX_fnc_buildHostileDist, [["Build", "dropMinEnemyDistance"], 300] call AWX_fnc_cfg,
    ([_side, "build"] call AWX_fnc_buildPool) select 1, _cost
] call AWX_fnc_dropGate;
if !(_gate select 0) exitWith { [format ["Отказ: %1.", [_gate select 1] call AWX_fnc_buildReason]] call _reply };
if (_cost > 0) then { [-_cost, _side, ([_side, "build"] call AWX_fnc_buildPool) select 0] call A3A_fnc_addEnemyResources };
if (isNil "AWX_dropNextId") then { AWX_dropNextId = 1 };
private _drop = [AWX_dropNextId, _pos, serverTime + ([["Build", "dropLifetime"], 1800] call AWX_fnc_cfg), [["Build", "dropUses"], 8] call AWX_fnc_cfg, ""];
AWX_dropNextId = AWX_dropNextId + 1;
[_drop] call AWX_fnc_dropMarker;
AWX_buildDrops pushBack _drop;
publicVariable "AWX_buildDrops";
["build: drop point %1 at %2 by %3", _drop select 0, mapGridPosition _pos, name _caller] call AWX_fnc_log;
["Точка сброса", format ["Точка сброса %1 назначена в квадрате %2: прыжков %3, действует %4 мин.", _drop select 0, mapGridPosition _pos, _drop select 3, round (([["Build", "dropLifetime"], 1800] call AWX_fnc_cfg) / 60)]] remoteExecCall ["A3A_fnc_customHint", _side];
