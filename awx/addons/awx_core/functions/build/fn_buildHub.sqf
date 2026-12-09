/*
    AWX_fnc_buildHub  (client, scheduled; action "Штаб стороны…" at the base or a FOB)
    - transfer to the base or another FOB (no hostile units within 300 m of either end,
      like A3U fast travel);
    - set a temporary drop point on the map (AWX_fnc_dropRequest);
    - jump on an active drop point (AWX_fnc_dropUse);
    - respawn at the base again (FOBs set it with their own action).
*/
if (!hasInterface) exitWith {};
private _side = call AWX_fnc_playerSideValue;
private _hubs = ([_side] call AWX_fnc_buildAreas) select { (_x select 2) in ["base", "fob"] };
private _here = _hubs findIf { (player distance2D (_x select 0)) <= (_x select 1) };
if (_here < 0) exitWith { ["Штаб стороны", "Подойдите к базе или передовой базе."] call A3A_fnc_customHint };
private _hostile = {
    params ["_p"];
    ((_p nearEntities [["CAManBase", "LandVehicle"], 300]) findIf { alive _x && {private _s = side group _x; _s != civilian && {_s != sideUnknown} && {(_side getFriend _s) < 0.6}} }) >= 0
};
private _actions = [];
private _items = [];
{
    if (_forEachIndex != _here) then {
        _x params ["_pos", "", "_kind", "_ref"];
        _actions pushBack ["move", _pos];
        _items pushBack [format ["Переброска: %1 · квадрат %2", ["передовая база " + str _ref, "база стороны"] select (_kind == "base"), mapGridPosition _pos], true, ""];
    };
} forEach _hubs;
_actions pushBack ["drop", []];
_items pushBack [format ["Назначить точку сброса на карте (%1 ресурсов)", round ([["Build", "dropCost"], 60] call AWX_fnc_cfg)], ([["Build", "drops"], 1] call AWX_fnc_cfg) == 1, ""];
{
    _actions pushBack ["jump", _x select 0];
    _items pushBack [format ["Прыжок на точку сброса %1 · квадрат %2 · осталось %3", _x select 0, mapGridPosition (_x select 1), _x select 3], true, ""];
} forEach ((missionNamespace getVariable ["AWX_buildDrops", []]) select { (_x select 3) > 0 });
_actions pushBack ["respawn", []];
_items pushBack ["Возрождаться на базе стороны", true, ""];

private _pick = ["Штаб стороны", _items] call AWX_fnc_buildPick;
if (_pick < 0) exitWith {};
(_actions select _pick) params ["_what", "_arg"];
switch (_what) do {
    case "move": {
        if ([getPosATL player] call _hostile || {[_arg] call _hostile}) exitWith { ["Штаб стороны", "Переброска невозможна: рядом противник."] call A3A_fnc_customHint };
        private _dest = _arg findEmptyPosition [5, 60, typeOf player];
        if (_dest isEqualTo []) then { _dest = _arg };
        cutText ["Переброска…", "BLACK OUT", 1];
        sleep 2;
        player setPosATL [_dest select 0, _dest select 1, 0];
        cutText ["", "BLACK IN", 2];
    };
    case "drop": {
        AWX_dropPick = nil;
        openMap [true, false];
        ["Точка сброса", "Щёлкните точку сброса на карте. Закройте карту для отмены."] call A3A_fnc_customHint;
        private _h = addMissionEventHandler ["MapSingleClick", { params ["", "_pos"]; AWX_dropPick = _pos }];
        waitUntil { sleep 0.1; !isNil "AWX_dropPick" || {!visibleMap} };
        removeMissionEventHandler ["MapSingleClick", _h];
        openMap [false, false];
        if (isNil "AWX_dropPick") exitWith { ["Точка сброса", "Отменено."] call A3A_fnc_customHint };
        [AWX_dropPick, player] remoteExecCall ["AWX_fnc_dropRequest", 2];
        AWX_dropPick = nil;
    };
    case "jump": { [_arg, player] remoteExecCall ["AWX_fnc_dropUse", 2] };
    case "respawn": { AWX_respawnSite = nil; ["Штаб стороны", "Точка возрождения: база стороны."] call A3A_fnc_customHint };
};
