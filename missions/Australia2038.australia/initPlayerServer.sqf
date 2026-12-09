params ["_player", "_jip"];
if (_player isKindOf "HeadlessClient_F") exitWith {};
[_player] spawn A38_fnc_playerJoin;
[_player] spawn A38_fnc_zeusGrant;
