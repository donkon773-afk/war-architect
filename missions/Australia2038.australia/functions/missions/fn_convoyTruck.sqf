/*
    A38_fnc_convoyTruck — a supply truck at the Perth base for a player who accepted a convoy (server).
    Driving it into the target sector applies the selected cargo and route effects (A38_fnc_operationsTick).
    Params: 0 OBJECT player, 1 ARRAY operation, 2 STRING cargo, 3 STRING route
*/
#include "..\..\a38_macros.hpp"
params ["_unit", "_op", ["_cargo", "FOOD"], ["_route", "FAST"]];
private _existing = (missionNamespace getVariable ["A38_TRUCKS", []]) findIf {
    alive _x && {(_x getVariable ["A38_convoyOp", ""]) == (_op select OP_ID)}
};
if (_existing >= 0) exitWith {
    private _truck = (A38_TRUCKS select _existing);
    _truck setVariable ["A38_convoyCargo", _cargo, true];
    _truck setVariable ["A38_convoyRoute", _route, true];
    ["Выбор конвоя обновлён: действующий грузовик уже в пути. Доставьте его в целевой район."] remoteExec ["A38_fnc_playerMessage", _unit];
};

private _classes = [];
{ if ((_x select 1) == SIDE_W) then { _classes append (_x select 9); }; } forEach A38_POOLS;
if (count _classes == 0) then { { if ((_x select 1) == SIDE_W) then { _classes append (_x select 4); }; } forEach A38_POOLS; };
if (count _classes == 0) exitWith { ["На базе нет грузовиков: доставка невозможна."] remoteExec ["A38_fnc_playerMessage", _unit]; };

private _cls = selectRandom _classes;
private _pos = (getMarkerPos "A38_base") findEmptyPosition [15, 200, _cls];
if (count _pos == 0) exitWith { ["Нет места для грузовика на базе."] remoteExec ["A38_fnc_playerMessage", _unit]; };
private _truck = createVehicle [_cls, _pos, [], 0, "NONE"];
if (isNull _truck) exitWith { ["Не удалось создать грузовик конвоя."] remoteExec ["A38_fnc_playerMessage", _unit]; };
_truck setVariable ["A38_supplyFor", _op select OP_SECTOR, true];
_truck setVariable ["A38_convoyOp", _op select OP_ID, true];
_truck setVariable ["A38_convoyCargo", _cargo, true];
_truck setVariable ["A38_convoyRoute", _route, true];
if (isNil "A38_TRUCKS") then { A38_TRUCKS = []; };
A38_TRUCKS pushBack _truck;
private _cargoName = switch (_cargo) do { case "MEDICAL": {"медицинские наборы"}; case "AMMO": {"боеприпасы"}; default {"продовольствие"}; };
private _routeName = ["прямой", "защищённый"] select (_route == "SAFE");
[format ["Конвой (%1, маршрут: %2) ждёт на базе в Перте. Цель: %3. Выберите дорогу на карте и сопроводите машину.", _cargoName, _routeName, _op select OP_TITLE]] remoteExec ["A38_fnc_playerMessage", _unit];
