/*
    AWX_fnc_buildPlace  (client, scheduled; from AWX_fnc_buildMenu)
    Placement of a structure with a local ghost of its key object in front of the player,
    as the A3U building placer does: the ghost follows the player's facing, the hint shows
    cost and whether the place is allowed (AWX_fnc_buildInfo without budget, every 0.5 s).
    Actions: place, rotate by 15 degrees either way, cancel. Leaving the vehicle state,
    dying or walking 60 m away cancels. Placing sends AWX_fnc_buildRequest to the server.

    Arguments: 0 <STRING> structure id
*/
params [["_type", "", [""]]];
if (!hasInterface || {!isNil "AWX_placing"}) exitWith {};
private _side = call AWX_fnc_playerSideValue;
private _class = [_type, _side] call AWX_fnc_buildKeyClass;
if (_class == "" || {!isClass (configFile >> "CfgVehicles" >> _class)}) exitWith {
    ["Строительство", format ["Класс постройки «%1» недоступен в загруженных модах.", _class]] call A3A_fnc_customHint;
};
AWX_placing = true;
AWX_placeState = "";
AWX_placeTurn = 0;
private _label = [_type] call AWX_fnc_buildLabel;
private _ghost = createSimpleObject [_class, getPosASL player, true];
private _radius = ((boundingBoxReal _ghost) select 2) max 3;
private _dist = (_radius + 3) min 45;
private _start = getPosATL player;

private _actions = [
    player addAction [format ["<t color='#9fd86b'>Поставить: %1</t>", _label], { AWX_placeState = "place" }, nil, 9, false, true],
    player addAction ["<t color='#d9d9d9'>Повернуть на 15° по часовой</t>", { AWX_placeTurn = AWX_placeTurn + 15 }, nil, 8.5, false, false],
    player addAction ["<t color='#d9d9d9'>Повернуть на 15° против часовой</t>", { AWX_placeTurn = AWX_placeTurn - 15 }, nil, 8.4, false, false],
    player addAction ["<t color='#ff9a3d'>Отменить установку</t>", { AWX_placeState = "cancel" }, nil, 8.3, false, true]
];

private _pos = [];
private _dir = 0;
private _checkAt = 0;
private _info = [false, "", 0, ""];
while { AWX_placeState == "" } do {
    if (!alive player || {vehicle player != player} || {(player distance2D _start) > 60}) exitWith { AWX_placeState = "cancel" };
    _dir = (getDir player + AWX_placeTurn) mod 360;
    private _p = player getPos [_dist, getDir player];
    _pos = [_p select 0, _p select 1, 0];
    _ghost setPosASL (AGLToASL _pos);
    _ghost setDir _dir;
    _ghost setVectorUp (surfaceNormal _pos);
    if (time >= _checkAt) then {
        _checkAt = time + 0.5;
        _info = [_type, _pos, _side, false] call AWX_fnc_buildInfo;
        hintSilent parseText format ["<t size='1.2'>%1</t><br/>Стоимость: %2 ресурсов<br/>Квадрат %3<br/><t color='%4'>%5</t>",
            _label, round (_info select 2), mapGridPosition _pos,
            ["#ff6b4a", "#9fd86b"] select (_info select 0),
            ["Нельзя: " + ([_info select 1] call AWX_fnc_buildReason), "Место подходит"] select (_info select 0)];
    };
    sleep 0.02;
};
{ player removeAction _x } forEach _actions;
deleteVehicle _ghost;
hintSilent "";
private _state = AWX_placeState;
AWX_placing = nil;
AWX_placeState = nil;
if (_state != "place") exitWith { ["Строительство", "Установка отменена."] call A3A_fnc_customHint };
_info = [_type, _pos, _side, false] call AWX_fnc_buildInfo;
if !(_info select 0) exitWith { ["Строительство", format ["%1 — нельзя: %2.", _label, [_info select 1] call AWX_fnc_buildReason]] call A3A_fnc_customHint };
[_type, _pos, _dir, player] remoteExecCall ["AWX_fnc_buildRequest", 2];
