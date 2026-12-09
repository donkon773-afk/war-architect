/*
    A38_fnc_supportLook — remembers where a player is looking when he opens the tablet or the radio (server).

    Called on the client at the start of A38_fnc_terminal, A38_fnc_sofRadioOpen and the radio action; a
    client call goes on to the server. Everything is checked here, a bad value is simply not remembered.
    The record A38_supLook = [pos, azimuth, uav, stamp] stays on the server's copy of the unit: pos is [] and
    azimuth -1 when not valid.

    Params: 0 OBJECT player, 1 ARRAY position looked at, 2 NUMBER azimuth, 3 OBJECT connected UAV
*/
params [["_unit", objNull, [objNull]], ["_pos", [], [[]]], ["_azimuth", -1, [0]], ["_uav", objNull, [objNull]]];
if (isMultiplayer && {isRemoteExecuted} && {remoteExecutedOwner != owner _unit}) exitWith {};
if (!isServer) exitWith { _this remoteExecCall ["A38_fnc_supportLook", 2]; };
if (isNull _unit || {!alive _unit} || {!isPlayer _unit} || {side group _unit != west}) exitWith {};

private _point = [];
if (count _pos >= 2) then {
    _pos params ["_px", "_py"];
    if (_px isEqualType 0 && {_py isEqualType 0} && {finite _px} && {finite _py} && {_px >= 0} && {_py >= 0}
        && {_px <= worldSize} && {_py <= worldSize} && {!surfaceIsWater [_px, _py]}) then {
        _point = [_px, _py, 0];
    };
};
private _bearing = [-1, _azimuth] select (finite _azimuth && {_azimuth >= 0} && {_azimuth <= 360});
private _drone = [objNull, _uav] select (!isNull _uav && {alive _uav} && {side _uav == west} && {unitIsUAV _uav});
_unit setVariable ["A38_supLook", [_point, _bearing, _drone, diag_tickTime]];
