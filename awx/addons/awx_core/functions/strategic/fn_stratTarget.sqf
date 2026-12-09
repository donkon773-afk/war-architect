/*
    AWX_fnc_stratTarget  (client, scheduled; from the strike actions of AWX_fnc_stratPlayer)
    Targeting interface of the player-as-faction variant: opens the map, the player
    clicks the target point (Esc or closing the map cancels), a local marker shows it and
    a confirmation dialog (BIS_fnc_guiMessage) states the strike type, grid and cost.
    On confirmation the order goes to the server: AWX_fnc_stratRequest, which validates
    side, base distance, budget, cooldown and per-hour limits and answers with a hint.

    Arguments: 0 <STRING> "tu95" | "cruise" | "ballistic"
*/
params [["_kind", "", [""]]];
if (!hasInterface || {!isNil "AWX_stratPicking"}) exitWith {};
private _index = ["tu95", "cruise", "ballistic"] find _kind;
if (_index < 0) exitWith {};
AWX_stratPicking = true;
private _name = ["Ту-95 (Х-555)", "крылатая ракета", "баллистическая ракета"] select _index;
private _side = call AWX_fnc_playerSideValue;
private _cost = [_side, (["tu95", "missile", "ballistic"] select _index) + "Cost", [600, 300, 400] select _index] call AWX_fnc_stratCfg;
AWX_stratPick = nil;
openMap [true, false];
["Стратегический удар", format ["%1: щёлкните цель на карте. Закройте карту для отмены.", _name]] call A3A_fnc_customHint;
private _handler = addMissionEventHandler ["MapSingleClick", { params ["_units", "_pos"]; AWX_stratPick = _pos }];
waitUntil { sleep 0.1; !isNil "AWX_stratPick" || {!visibleMap} };
removeMissionEventHandler ["MapSingleClick", _handler];
if (isNil "AWX_stratPick") exitWith { AWX_stratPicking = nil; ["Стратегический удар", "Отменено."] call A3A_fnc_customHint };
private _pos = +AWX_stratPick;
AWX_stratPick = nil;
private _marker = createMarkerLocal ["AWX_strikeAim", _pos];
_marker setMarkerTypeLocal "mil_destroy";
_marker setMarkerColorLocal "ColorRed";
_marker setMarkerTextLocal format ["%1 — цель", _name];
private _grid = mapGridPosition _pos;
private _ok = [parseText format ["%1 по квадрату %2.<br/>Стоимость: %3 ресурсов атаки стороны.<br/>Подтвердить удар?", _name, _grid, round _cost], "Стратегический удар", "Подтвердить", "Отмена"] call BIS_fnc_guiMessage;
deleteMarkerLocal _marker;
openMap [false, false];
AWX_stratPicking = nil;
if !(_ok isEqualType true && {_ok}) exitWith { ["Стратегический удар", "Отменено."] call A3A_fnc_customHint };
[_side, _kind, _pos, player, _grid] remoteExecCall ["AWX_fnc_stratRequest", 2];
