/*
    Build a deliberately conservative strategic snapshot for an A3U opponent.
    It exposes only locations currently held by teamPlayer. It does not read
    hidden garrisons, enemy unit positions, global radar tracks or future state.

    Params: ["OCCUPANTS"|"INVADERS"]
    Returns: [sent, reason, requestId]
*/
params [["_factionRole", "", [""]]];
private _deny = {params ["_code"]; diag_log format ["[A3UE AI] strategic snapshot refused reason=%1", _code]; [false, _code, ""]};

if (!isServer) exitWith {["SERVER_ONLY"] call _deny};
if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_protocolEnabled", false]) exitWith {["RUNTIME_NOT_INITIALIZED"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_dryRunOnly", true]) exitWith {["DRY_RUN_GUARD_MISSING"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_modelProposalsEnabled", false]) exitWith {["MODEL_PROPOSALS_DISABLED"] call _deny};
if !(_factionRole in ["OCCUPANTS", "INVADERS"]) exitWith {["BAD_A3U_FACTION_ROLE"] call _deny};
if (
    isNil "Occupants" || {isNil "Invaders"} || {isNil "teamPlayer"} || {isNil "sidesX"} ||
    {isNil "A3A_supportMarkerTypes"} || {isNil "areOccupantsDefeated"} || {isNil "areInvadersDefeated"}
) exitWith {["A3U_STATE_NOT_READY"] call _deny};

private _issuer = if (_factionRole == "OCCUPANTS") then {Occupants} else {Invaders};
if ((_factionRole == "OCCUPANTS" && {areOccupantsDefeated}) || {_factionRole == "INVADERS" && {areInvadersDefeated}}) exitWith {
    ["FACTION_DEFEATED"] call _deny
};
private _sideName = switch (_issuer) do {
    case west: {"WEST"};
    case east: {"EAST"};
    case resistance: {"INDEPENDENT"};
    default {""};
};
if (_sideName == "") exitWith {["UNSUPPORTED_A3U_SIDE"] call _deny};

private _rows = [];
private _knownMarkers = [];
private _targets = [];
private _size = worldSize;
if !(_size isEqualType 0 && {finite _size} && {_size > 0}) exitWith {["WORLD_SIZE_UNAVAILABLE"] call _deny};
private _invalidLocation = false;
{
    if (_x isEqualType [] && {count _x >= 2} && {(_x#0) isEqualType ""} && {(_x#1) isEqualType ""}) then {
        private _marker = _x#0;
        private _kind = _x#1;
        if ((sidesX getVariable [_marker, sideUnknown]) isEqualTo teamPlayer && {!(_marker in _knownMarkers)}) then {
            private _markerIdSafe = _marker regexMatch "^[A-Za-z0-9_.:-]{1,96}$";
            private _position = markerPos _marker;
            if (_markerIdSafe && {count _position == 3} && {_position findIf {!(_x isEqualType 0) || {!finite _x} || {_x < 0} || {_x > _size}} < 0}) then {
                private _position2D = [_position#0, _position#1];
                private _row = [_marker, _kind, _position2D];
                _rows pushBack _row;
                _knownMarkers pushBack _marker;
                _targets pushBack _row;
            } else {
                _invalidLocation = true;
            };
        };
    } else {
        _invalidLocation = true;
    };
} forEach A3A_supportMarkerTypes;
if (_invalidLocation) then {
    diag_log "[A3UE AI] one or more A3U location records were excluded from the strategic snapshot";
};
if (count _rows > 512) exitWith {["STRATEGIC_SNAPSHOT_LOCATION_LIMIT"] call _deny};

private _sampleAt = floor serverTime;
private _epoch = missionNamespace getVariable ["A3UE_AI_missionEpoch", -1];
private _revisionMap = missionNamespace getVariable ["A3UE_AI_stateRevisionByFaction", createHashMap];
if !(_revisionMap isEqualType createHashMap) exitWith {["STATE_REVISION_LEDGER_CORRUPT"] call _deny};
private _revisionKey = format ["STRATEGIC_%1", _factionRole];
private _revision = (_revisionMap getOrDefault [_revisionKey, 0]) + 1;
if (_revision > 2000000000) then {_revision = 1};
_revisionMap set [_revisionKey, _revision];
missionNamespace setVariable ["A3UE_AI_stateRevisionByFaction", _revisionMap];

private _snapshot = [
    "schema", "WA_A3UE_STRATEGIC_V1",
    "world", worldName,
    "faction", _factionRole,
    "sampleTime", _sampleAt,
    "playerControlledLocations", _rows,
    "targets", _targets
];
private _fireAvailability = [
    ["ARTILLERY", false, false, false],
    ["CRUISE_MISSILE", false, false, false],
    ["BALLISTIC_MISSILE", false, false, false],
    ["SAM_INTERCEPT", false, false, false]
];
private _context = createHashMapFromArray [
    ["missionEpoch", _epoch],
    ["commandEpoch", 0],
    ["side", _sideName],
    ["stateRevision", _revision],
    ["snapshotServerTime", _sampleAt],
    ["nowServerTime", _sampleAt],
    ["humanOverride", false],
    ["commandOwner", "NATIVE_AI"],
    ["knownMarkers", _knownMarkers],
    ["knownTargets", []],
    ["fireAvailability", _fireAvailability],
    ["controlledFaction", _factionRole]
];
[
    "STRATEGIC", _sideName, 0, _revision, _sampleAt, _sampleAt + 120,
    _snapshot, _knownMarkers, _context
] call A3UE_fnc_aiQueueBridgeRequest
