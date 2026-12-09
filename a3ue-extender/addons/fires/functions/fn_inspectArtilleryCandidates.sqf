/* On-demand server-local observation of explicit A3U support candidates.
   Input [side, candidates]; does not discover or control artillery. A3U marks
   its support vehicles with shellType. Incomplete observations never authorize
   fire; caller must reacquire all evidence before any future dispatch. */
if (!isServer || {clientOwner != 2}) exitWith {[false, "SERVER_LOCAL_ONLY", []]};
if (isRemoteExecuted) exitWith {[false, "REMOTE_CALL_FORBIDDEN", []]};
if !(_this isEqualType [] && {count _this == 2}) exitWith {[false, "INPUT_INVALID", []]};
params ["_side", "_candidates"];
if !(_side isEqualType sideUnknown && {_side in [west, east, resistance]}) exitWith {[false, "SIDE_INVALID", []]};
if !(_candidates isEqualType [] && {count _candidates <= 32} && {(_candidates findIf {!(_x isEqualType objNull)}) < 0}) exitWith {[false, "CANDIDATES_INVALID", []]};
private _rows = [];
private _seen = [];
private _omitted = false;
{
    private _vehicle = _x;
    if (isNull _vehicle || {!alive _vehicle} || {!local _vehicle} || {owner _vehicle != 2}) then {_omitted = true; continue};
    private _ownerSide = _vehicle getVariable ["ownerSide", sideUnknown];
    if !(_ownerSide isEqualType sideUnknown && {_ownerSide isEqualTo _side}) then {_omitted = true; continue};
    private _id = netId _vehicle;
    private _shell = _vehicle getVariable ["shellType", ""];
    if !(_id isEqualType "" && {_id != ""} && {_id != "0:0"} && {count _id <= 128} && {!(_id in _seen)} && {_shell isEqualType ""} && {_shell != ""} && {count _shell <= 128}) then {_omitted = true; continue};
    _seen pushBack _id;
    private _ammo = [_shell, magazinesAllTurrets _vehicle] call WA_A3UE_Fires_fnc_summarizeArtilleryAmmo;
    if !(_ammo#0) then {_omitted = true; continue};
    private _types = getArtilleryAmmo [_vehicle];
    if !(_types isEqualType [] && {count _types <= 256} && {(_types findIf {!(_x isEqualType "") || {count _x > 128}}) < 0}) then {_omitted = true; continue};
    _rows pushBack createHashMapFromArray [
        ["netId", _id], ["class", typeOf _vehicle], ["shellType", _shell],
        ["ownerSide", _ownerSide], ["vehicleSideAtSample", side _vehicle],
        ["markedMagazineRounds", _ammo#2], ["shellListedForArtillery", _shell in _types],
        ["sampledAtServerTime", serverTime], ["dispatchAuthorized", false]
    ];
} forEach _candidates;
[true, if (_omitted) then {"PARTIAL_CANDIDATE_OBSERVATION"} else {"EXPLICIT_CANDIDATES_ONLY"}, _rows]
