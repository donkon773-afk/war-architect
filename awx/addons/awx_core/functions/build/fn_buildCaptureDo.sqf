/*
    AWX_fnc_buildCaptureDo  (client, scheduled; flag action of AWX_fnc_buildCapture)
    The capture sequence of A3U fn_mrkWIN.sqf for the player side: the flag lock shared with
    A3U (A3A_flagCaptureETA, 10 s), the flag animation for Build.captureTime seconds
    (A3U: 8) with an abort action, then the server decides (AWX_fnc_captureRequest).

    Arguments: addAction parameters (0 <OBJECT> flag, 1 <OBJECT> caller)
*/
params ["_flag", "_caller"];
if (_caller != player || {!isNil "AWX_capturing"}) exitWith {};
private _marker = _flag getVariable ["AWX_capMarker", ""];
if (_marker == "") exitWith {};
if (vehicle player != player || {!alive player}) exitWith {};
private _eta = _flag getVariable ["A3A_flagCaptureETA", -1];
if (_eta > serverTime) exitWith { ["Захват флага", format ["Отказ: %1.", ["locked"] call AWX_fnc_buildReason]] call A3A_fnc_customHint };
_flag setVariable ["A3A_flagCaptureETA", serverTime + 10, true];

AWX_capturing = true;
player playMove "MountSide";
private _token = [false];
private _abort = player addAction ["<t color='#ff9a3d'>Прервать захват</t>", {
    params ["", "", "_actionId", "_token"];
    _token set [0, true];
    player removeAction _actionId;
}, _token];
private _until = time + ([["Build", "captureTime"], 8] call AWX_fnc_cfg);
waitUntil { sleep 0.2; (_token select 0) || {time >= _until} || {!alive player} || {(player distance _flag) > 10} };
player removeAction _abort;
player switchMove "";
AWX_capturing = nil;
if ((_token select 0) || {!alive player} || {(player distance _flag) > 10}) exitWith { ["Захват флага", "Захват прерван."] call A3A_fnc_customHint };
[_marker, player] remoteExecCall ["AWX_fnc_captureRequest", 2];
