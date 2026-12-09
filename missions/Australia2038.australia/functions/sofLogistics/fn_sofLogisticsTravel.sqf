/* Only the group's leader and nearby foot squad can use friendly transit sites. */
#include "..\..\a38_macros.hpp"
params [["_unit", objNull, [objNull]], ["_destination", "", [""]]];
if (!isServer || {!alive _unit} || {!isPlayer _unit} || {side group _unit != west} || {isNil "A38_BUILDINGS"}
    || {isMultiplayer && {remoteExecutedOwner != owner _unit}}) exitWith {};
private _reply = {
    params ["_text"];
    if (missionNamespace getVariable ["A38_DEBUG", false]) then {
        ["LOGISTICS", ["travel to %1: %2", _destination, _text]] call A38_fnc_log;
    };
    [_text] remoteExecCall ["A38_fnc_playerMessage", _unit];
};
private _uid = getPlayerUID _unit;
if (isMultiplayer && {_uid == ""}) exitWith {};
if (_uid == "") then { _uid = "_SP_PLAYER_"; };

isNil {
    if (diag_tickTime < (A38_TRAVEL_READY getOrDefault [_uid, 0])) exitWith { ["Следующая переброска доступна через минуту после предыдущей."] call _reply; };
    private _squad = (units group _unit) select { alive _x };
    if (leader group _unit != _unit || {(_squad findIf { _x != _unit && {isPlayer _x} }) >= 0}) exitWith {
        ["Переброску подтверждает командир. В группе может быть один игрок."] call _reply;
    };
    if ((_squad findIf { _x getVariable ["A38_sofEvac", false] }) >= 0) exitWith {
        ["С гражданскими переброска закрыта. Людей довезите сами."] call _reply;
    };
    if ((_squad findIf { vehicle _x != _x || {lifeState _x == "INCAPACITATED"} || {_x distance2D _unit > 60} }) >= 0) exitWith {
        ["Соберите пеший отряд в радиусе 60 м. Переброска с раненым без сознания недоступна."] call _reply;
    };
    private _nodes = [["HQ", getMarkerPos "A38_base"]];
    {
        if ((_x select 1) in ["BASE", "CAMP"] && {alive (_x select 2)} && {damage (_x select 2) < 1}) then {
            _nodes pushBack [_x select 0, getPosATL (_x select 2)];
        };
    } forEach A38_BUILDINGS;
    private _from = _nodes findIf { _unit distance2D (_x select 1) <= 40 };
    private _to = _nodes findIf { (_x select 0) == _destination };
    if (_from < 0 || {_to < 0} || {_from == _to}) exitWith {
        ["Встаньте у действующего штаба или лагеря и выберите другой пункт."] call _reply;
    };
    private _touchesHQ = ((_nodes select _from) select 0) == "HQ" || {_destination == "HQ"};
    if (_touchesHQ && {A38_SECTORS findIf { (_x select S_ID) == "W_PERTH" && {(_x select S_OWNER) == SIDE_W} } < 0}) exitWith {
        ["НАТО потеряло Перт. Переброска через штаб заблокирована."] call _reply;
    };
    private _origin = (_nodes select _from) select 1;
    private _target = (_nodes select _to) select 1;
    private _threatened = allUnits findIf {
        alive _x && {west getFriend (side group _x) < 0.6} && {(_x distance2D _origin < 300) || {_x distance2D _target < 300}}
    };
    private _occupied = A38_SECTORS findIf {
        (_x select S_OWNER) != SIDE_W && {(_x select S_OWNER) >= 0} &&
        {(_origin distance2D (_x select S_POS) < (_x select S_RADIUS)) ||
            {_target distance2D (_x select S_POS) < (_x select S_RADIUS)}}
    };
    if (_threatened >= 0 || {_occupied >= 0}) exitWith { ["Один из пунктов находится в опасной зоне."] call _reply; };
    private _landings = [];
    {
        private _heading = 360 * _forEachIndex / (count _squad max 1);
        private _class = typeOf _x;
        private _landing = [];
        // If structures block a spoke, try a wider ring and alternate angles before rejecting the whole move.
        for "_attempt" from 0 to 7 do {
            private _center = _target getPos [10 + 5 * (_attempt mod 4), _heading + 37 * _attempt];
            private _pos = _center findEmptyPosition [0, 12, _class];
            if (count _pos >= 2 && {!surfaceIsWater _pos} && {_pos distance2D _target < 39}
                && {(_landings findIf { _x distance2D _pos < 2 }) < 0}) exitWith {
                _landing = [_pos select 0, _pos select 1, _pos param [2, 0]];
            };
        };
        if !(_landing isEqualTo []) then { _landings pushBack _landing; };
    } forEach _squad;
    if (count _landings != count _squad) exitWith {
        ["LOGISTICS", ["travel blocked: %1/%2 clear positions at %3", count _landings, count _squad, _destination]] call A38_fnc_log;
        ["У пункта прибытия нет безопасного места для всего отряда."] call _reply;
    };
    { _x setPosATL (_landings select _forEachIndex); } forEach _squad;
    // Cancel the old march after arrival so the AI rallies at the new position.
    [_unit, "FOLLOW", [], objNull, _squad - [_unit]] remoteExecCall ["A38_fnc_sofRadioExecute", _unit];
    A38_TRAVEL_READY set [_uid, diag_tickTime + 60];
    if (missionNamespace getVariable ["A38_DEBUG", false]) then {
        ["LOGISTICS", ["travel %1 squad=%2 distances=%3", _destination, count _squad, _squad apply {round (_x distance2D _target)}]] call A38_fnc_log;
    };
    [format ["Отряд прибыл в пункт %1.", _destination]] call _reply;
};
