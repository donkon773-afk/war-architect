// Contact receiver and mission frequencies, reached from the single radio window.
if (!hasInterface) exitWith {};
private _look = uiNamespace getVariable ["JLC_radioLook", [screenToWorld [0.5, 0.5], cursorObject]];
uiNamespace setVariable ["A38_RADIO_AIM", _look select 0];
uiNamespace setVariable ["A38_RADIO_FOCUS", _look select 1];
// Reports and support by radio take the point from here, unless the words name one.
private _view = getCameraViewDirection player;
private _azimuth = (((_view select 0) atan2 (_view select 1)) + 360) mod 360;
private _aim = _look select 0;
[player, [_aim select 0, _aim select 1, 0], _azimuth, getConnectedUAV player] remoteExecCall ["A38_fnc_supportLook", 2];
createDialog "A38_FieldRadio";
