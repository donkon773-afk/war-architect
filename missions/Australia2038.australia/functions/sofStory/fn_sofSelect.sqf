/* Server entry point. A human UID may select its origin once per campaign. */
params [["_unit", objNull, [objNull]], ["_origin", "", [""]]];
if (!isServer || {isNil "A38_EXT"} || {isNull _unit} || {!isPlayer _unit} || {!alive _unit} || {_unit isKindOf "HeadlessClient_F"} || {side group _unit != west}) exitWith {};
if (isMultiplayer && {isRemoteExecuted} && {remoteExecutedOwner != owner _unit}) exitWith {};
if !(_origin in ["AUS", "US", "UK", "USMC", "CA", "FR", "DE", "UA"]) exitWith {};
private _uid = getPlayerUID _unit;
if (isMultiplayer && {_uid == ""}) exitWith {};
if (_uid == "") then { _uid = "_SP_PLAYER_"; };

private _profiles = A38_EXT getOrDefault ["SOF", []];
private _i = _profiles findIf { (_x select 0) == _uid };
if (_i >= 0) exitWith {};
private _loadout = [_origin] call A38_fnc_sofRoster;
_loadout params ["_class", "_roster"];
_profiles pushBack [_uid, _origin, _class, _roster];
A38_EXT set ["SOF", _profiles];
_unit setVariable ["A38_sofOrigin", _origin, true];
[_unit, _origin, _class, true] remoteExec ["A38_fnc_sofApply", _unit];
A38_SAVE_REQUEST = true;
[_unit, _uid] spawn A38_fnc_sofTeam;
