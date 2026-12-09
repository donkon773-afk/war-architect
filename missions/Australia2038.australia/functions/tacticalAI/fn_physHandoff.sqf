/*
    Hand one server-local AI group to the headless client per activation tick.
    Multiple transfers in one frame can leave groups on the server.
*/
params ["_groups"];
if (!isServer || {!isMultiplayer}) exitWith {};

private _groupIndex = _groups findIf {
    !isNull _x && {local _x} && {count units _x > 0} && {(units _x findIf { isPlayer _x }) < 0}
};
if (_groupIndex < 0) exitWith {};
private _hc = missionNamespace getVariable ["A38_headless", objNull];
if (isNull _hc || {!isPlayer _hc} || {owner _hc <= 2}) exitWith {};

private _group = _groups select _groupIndex;
private _owner = owner _hc;
if ((_group setGroupOwner _owner) && {A38_DEBUG}) then {
    ["PHYS", ["HC owner %1: requested transfer of %2", _owner, groupId _group]] call A38_fnc_log;
};
