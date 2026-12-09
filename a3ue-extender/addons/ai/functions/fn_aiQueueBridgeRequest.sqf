/*
    Write one bounded, server-owned request to the dedicated A3UE outbox.
    This is a transport boundary only: a trusted source snapshot/context must
    be provided by mission-side code; this function does not discover targets.

    Params: [tierUppercase, sideName, commandEpoch, stateRevision,
             snapshotServerTime, expiresAtServerTime, snapshotPairs,
             targetIds, trustedContext]
*/
params [
    ["_tier", "", [""]],
    ["_side", "", [""]],
    ["_commandEpoch", -1, [0]],
    ["_stateRevision", -1, [0]],
    ["_snapshotAt", -1, [0]],
    ["_expiresAt", -1, [0]],
    ["_snapshot", [], [[]]],
    ["_targetIds", [], [[]]],
    ["_trustedContext", createHashMap, [createHashMap]]
];

private _deny = {params ["_code"]; diag_log format ["[A3UE AI] request refused reason=%1", _code]; [false, _code, ""]};
if (!isServer) exitWith {["SERVER_ONLY"] call _deny};
if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_protocolEnabled", false]) exitWith {["RUNTIME_NOT_INITIALIZED"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_dryRunOnly", true]) exitWith {["DRY_RUN_GUARD_MISSING"] call _deny};
if (isNil "OO_INIDBI") exitWith {["INIDBI2_UNAVAILABLE"] call _deny};

if !(_tier in ["STRATEGIC", "TACTICAL", "REACTIVE"]) exitWith {["BAD_TIER"] call _deny};
if !(_side in ["WEST", "EAST", "INDEPENDENT"]) exitWith {["BAD_SIDE"] call _deny};
if !(_commandEpoch >= 0 && {_commandEpoch == floor _commandEpoch} && {_stateRevision >= 0} && {_stateRevision == floor _stateRevision}) exitWith {["BAD_EPOCH_OR_REVISION"] call _deny};
private _queueNow = serverTime;
if !(_snapshotAt isEqualType 0 && {finite _snapshotAt} && {_expiresAt isEqualType 0} && {finite _expiresAt} && {_snapshotAt <= _queueNow} && {_queueNow - _snapshotAt <= 2}) exitWith {["BAD_REQUEST_TIME"] call _deny};
// The SQF -> INIDBI2 serializer uses float32-era decimal formatting. Whole
// mission seconds keep envelope metadata exactly comparable after str/parse.
_snapshotAt = floor _snapshotAt;
_expiresAt = floor _expiresAt;
if (_expiresAt <= _queueNow) exitWith {["BAD_REQUEST_TIME"] call _deny};
private _lifetime = _expiresAt - _snapshotAt;
private _maxLifetime = if (_tier in ["TACTICAL", "REACTIVE"]) then {60} else {300};
if (_lifetime > _maxLifetime) exitWith {["REQUEST_LIFETIME_TOO_LONG"] call _deny};

private _missionEpoch = missionNamespace getVariable ["A3UE_AI_missionEpoch", -1];
private _sessionId = missionNamespace getVariable ["A3UE_AI_sessionId", ""];
if !(_missionEpoch isEqualType 0 && {finite _missionEpoch} && {_missionEpoch >= 0} && {_missionEpoch == floor _missionEpoch}) exitWith {["MISSION_EPOCH_UNAVAILABLE"] call _deny};
private _safeIdentifier = {
    params ["_value"];
    if !(_value isEqualType "" && {count _value >= 1} && {count _value <= 96}) exitWith {false};
    (toArray _value) findIf {!((_x >= 48 && {_x <= 57}) || {_x >= 65 && {_x <= 90}} || {_x >= 97 && {_x <= 122}} || {_x in [45, 46, 58, 95]})} < 0
};
if !([_sessionId] call _safeIdentifier) exitWith {["SESSION_ID_INVALID"] call _deny};

if !(_snapshot isEqualType [] && {count _snapshot <= 2048} && {count _snapshot mod 2 == 0}) exitWith {["SNAPSHOT_SHAPE_INVALID"] call _deny};
private _snapshotKeys = [];
private _snapshotError = "";
private _validateValue = {};
_validateValue = {
    params ["_value", ["_depth", 0, [0]]];
    if (_depth > 10) exitWith {false};
    if (_value isEqualType "") exitWith {count _value <= 4096 && {_value find "|" < 0} && {(toArray _value) findIf {_x < 32 || {_x == 127}} < 0}};
    if (_value isEqualType 0) exitWith {finite _value};
    if (_value isEqualType false) exitWith {true};
    if (_value isEqualType []) exitWith {
        if (count _value > 1024) exitWith {false};
        (_value findIf {!([_x, _depth + 1] call _validateValue)}) < 0
    };
    false
};
for "_i" from 0 to ((count _snapshot) - 1) step 2 do {
    private _key = _snapshot#_i;
    private _value = _snapshot#(_i + 1);
    if !(_key isEqualType "" && {_key regexMatch "^[A-Za-z][A-Za-z0-9_]{0,47}$"}) exitWith {_snapshotError = "SNAPSHOT_KEY_INVALID"};
    if (_key in _snapshotKeys) exitWith {_snapshotError = "SNAPSHOT_KEY_DUPLICATE"};
    if !([_value, 0] call _validateValue) exitWith {_snapshotError = "SNAPSHOT_VALUE_INVALID"};
    _snapshotKeys pushBack _key;
};
if (_snapshotError != "") exitWith {[_snapshotError] call _deny};

if !(_targetIds isEqualType [] && {count _targetIds <= 1024}) exitWith {["TARGET_ID_LIST_INVALID"] call _deny};
private _targetError = "";
private _seenTargetIds = [];
{
    if !([_x] call _safeIdentifier) exitWith {_targetError = "TARGET_ID_INVALID"};
    if (_x in _seenTargetIds) exitWith {_targetError = "TARGET_ID_DUPLICATE"};
    _seenTargetIds pushBack _x;
} forEach _targetIds;
if (_targetError != "") exitWith {[_targetError] call _deny};
private _targetKeyIndex = _snapshot find "targets";
if (_targetKeyIndex < 0) exitWith {["SNAPSHOT_TARGETS_MISSING"] call _deny};
private _targetRows = _snapshot#(_targetKeyIndex + 1);
if !(_targetRows isEqualType [] && {count _targetRows == count _targetIds}) exitWith {["SNAPSHOT_TARGETS_MISMATCH"] call _deny};
private _rowIds = [];
private _rowError = "";
{
    if !(_x isEqualType [] && {count _x >= 1} && {[_x#0] call _safeIdentifier}) exitWith {_rowError = "SNAPSHOT_TARGET_ROW_INVALID"};
    if ((_x#0) in _rowIds) exitWith {_rowError = "SNAPSHOT_TARGET_ROW_DUPLICATE"};
    _rowIds pushBack (_x#0);
} forEach _targetRows;
if (_rowError != "" || {_rowIds isNotEqualTo _targetIds}) exitWith {
    [if (_rowError == "") then {"SNAPSHOT_TARGETS_MISMATCH"} else {_rowError}] call _deny
};

if !(_trustedContext isEqualType createHashMap && {count _trustedContext > 0}) exitWith {["TRUSTED_CONTEXT_INVALID"] call _deny};
private _contextExpected = [
    ["missionEpoch", _missionEpoch], ["commandEpoch", _commandEpoch], ["side", _side],
    ["stateRevision", _stateRevision], ["snapshotServerTime", _snapshotAt]
];
if (_contextExpected findIf {isNil {_trustedContext get (_x#0)} || {(_trustedContext get (_x#0)) isNotEqualTo (_x#1)}} >= 0) exitWith {
    ["TRUSTED_CONTEXT_ENVELOPE_MISMATCH"] call _deny
};
private _contextRequired = ["nowServerTime", "humanOverride", "commandOwner", "knownMarkers", "knownTargets", "fireAvailability"];
if (_contextRequired findIf {isNil {_trustedContext get _x}} >= 0) exitWith {["TRUSTED_CONTEXT_INCOMPLETE"] call _deny};
/*
    Keep the exact bounded contact rows for this request in the server-held
    context. The bridge already receives these rows, but the pending/accepted
    ledgers must retain their own detached copy so a later fire adapter cannot
    resolve a target from a different or newer cache entry.
*/
private _knownTargets = _trustedContext get "knownTargets";
if !(_knownTargets isEqualType [] && {count _knownTargets <= 32}) exitWith {["TRUSTED_TARGET_LIST_INVALID"] call _deny};
private _knownTargetIds = [];
private _knownTargetError = "";
{
    if !(_x isEqualType [] && {count _x == 11}) exitWith {_knownTargetError = "TRUSTED_TARGET_ROW_INVALID"};
    _x params ["_schema", "_id", "_targetSide", "_className", "_position3D", "_positionErrorMeters", "_positionFrame", "_age", "_friendlyRisk", "_civilianRisk", "_protectedArea"];
    if !(
        _schema isEqualTo "WA_A3UE_CONTACT_V3" && {[_id] call _safeIdentifier} && {_id in _targetIds} && {!(_id in _knownTargetIds)} &&
        {_targetSide isEqualType ""} && {_targetSide in ["WEST", "EAST", "INDEPENDENT", "CIVILIAN"]} &&
        {_className isEqualType ""} && {_className regexMatch "^[A-Za-z0-9_]{1,64}$"} &&
        {_position3D isEqualType []} && {count _position3D == 3} &&
        {(_position3D#0) isEqualType 0} && {finite (_position3D#0)} && {(_position3D#0) >= 0} && {(_position3D#0) <= worldSize} &&
        {(_position3D#1) isEqualType 0} && {finite (_position3D#1)} && {(_position3D#1) >= 0} && {(_position3D#1) <= worldSize} &&
        {(_position3D#2) isEqualType 0} && {finite (_position3D#2)} && {abs (_position3D#2) <= 100000} &&
        {_positionErrorMeters isEqualType 0} && {finite _positionErrorMeters} && {_positionErrorMeters >= 0} && {_positionErrorMeters <= 100000} &&
        {_positionFrame isEqualType ""} && {_positionFrame isEqualTo "UNKNOWN"} &&
        {_age isEqualType 0} && {finite _age} && {_age >= 0} && {_age <= 15} &&
        {_friendlyRisk isEqualType false} && {_civilianRisk isEqualType false} && {_protectedArea isEqualType false}
    ) exitWith {_knownTargetError = "TRUSTED_TARGET_ROW_INVALID"};
    _knownTargetIds pushBack _id;
} forEach _knownTargets;
if (_knownTargetError != "") exitWith {[_knownTargetError] call _deny};
private _contactsKeyIndex = _snapshot find "contacts";
private _requestContactEvidence = [];
private _contactError = "";
if (_contactsKeyIndex >= 0) then {
    if (_knownTargetIds isNotEqualTo _targetIds) then {_contactError = "TRUSTED_TARGET_CONTACTS_MISMATCH"};
    private _contacts = _snapshot#(_contactsKeyIndex + 1);
    if (_contactError == "" && {!(_contacts isEqualType [] && {count _contacts <= 32} && {count _contacts == count _targetIds})}) then {_contactError = "SNAPSHOT_CONTACT_ROWS_MISMATCH"};
    private _contactIds = [];
    private _worldSize = worldSize;
    if !(_worldSize isEqualType 0 && {finite _worldSize} && {_worldSize > 0}) then {_contactError = "CONTACT_WORLD_BOUNDS_UNAVAILABLE"};
    if (_contactError == "") then {
        {
            if !(_x isEqualType [] && {count _x == 9}) exitWith {_contactError = "SNAPSHOT_CONTACT_ROW_INVALID"};
            _x params ["_contactId", "_className", "_contactSide", "_position3D", "_positionErrorMeters", "_positionFrame", "_ageAtSnapshot", "_receivedAt", "_sourceGroup"];
            if !(
                [_contactId] call _safeIdentifier && {_contactId in _targetIds} && {!(_contactId in _contactIds)} &&
                {_className isEqualType ""} && {_className regexMatch "^[A-Za-z0-9_]{1,64}$"} &&
                {_contactSide isEqualType ""} && {_contactSide in ["WEST", "EAST", "INDEPENDENT", "CIVILIAN"]} &&
                {_position3D isEqualType []} && {count _position3D == 3} &&
                {(_position3D#0) isEqualType 0} && {finite (_position3D#0)} && {(_position3D#0) >= 0} && {(_position3D#0) <= _worldSize} &&
                {(_position3D#1) isEqualType 0} && {finite (_position3D#1)} && {(_position3D#1) >= 0} && {(_position3D#1) <= _worldSize} &&
                {(_position3D#2) isEqualType 0} && {finite (_position3D#2)} && {abs (_position3D#2) <= 100000} &&
                {_positionErrorMeters isEqualType 0} && {finite _positionErrorMeters} && {_positionErrorMeters >= 0} && {_positionErrorMeters <= 100000} &&
                {_positionFrame isEqualType ""} && {_positionFrame isEqualTo "UNKNOWN"} &&
                {_ageAtSnapshot isEqualType 0} && {finite _ageAtSnapshot} && {_ageAtSnapshot >= 0} && {_ageAtSnapshot <= 15} &&
                {_receivedAt isEqualType 0} && {finite _receivedAt} && {_receivedAt >= 0} && {_receivedAt <= _queueNow} &&
                {_sourceGroup isEqualType ""} && {count _sourceGroup <= 48} && {_sourceGroup find "|" < 0} && {(toArray _sourceGroup) findIf {_x < 32 || {_x == 127}} < 0}
            ) exitWith {_contactError = "SNAPSHOT_CONTACT_ROW_INVALID"};
            private _knownIndex = _knownTargets findIf {(_x isEqualType []) && {count _x == 11} && {(_x#1) isEqualTo _contactId}};
            if (_knownIndex < 0) exitWith {_contactError = "SNAPSHOT_CONTACT_NOT_IN_TRUSTED_TARGETS"};
            private _known = _knownTargets#_knownIndex;
            if !(
                (_known#0) isEqualTo "WA_A3UE_CONTACT_V3" && {(_known#2) isEqualTo _contactSide} &&
                {(_known#3) isEqualTo _className} && {(_known#4) isEqualTo _position3D} &&
                {(_known#5) isEqualTo _positionErrorMeters} && {(_known#6) isEqualTo _positionFrame} &&
                {(_known#7) isEqualType 0} && {finite (_known#7)} && {abs ((_known#7) - _ageAtSnapshot) <= 0.001}
            ) exitWith {
                _contactError = "SNAPSHOT_CONTACT_TRUST_MISMATCH"
            };
            _contactIds pushBack _contactId;
            // Copy the nested 3D array too; later mutation of transport input
            // must not rewrite the accepted request's source evidence.
            _requestContactEvidence pushBack [_contactId, _className, _contactSide, +_position3D, _positionErrorMeters, _positionFrame, _ageAtSnapshot, _receivedAt, _sourceGroup];
        } forEach _contacts;
    };
    if (_contactError != "") exitWith {[_contactError] call _deny};
    if (_contactIds isNotEqualTo _targetIds) exitWith {["SNAPSHOT_CONTACT_TARGETS_MISMATCH"] call _deny};
} else {
    if (_tier == "TACTICAL" || {_knownTargets isNotEqualTo []}) then {_contactError = "SNAPSHOT_CONTACT_ROWS_MISSING"};
};
if (_contactError != "") exitWith {[_contactError] call _deny};
private _sampleIndex = _snapshot find "sampleTime";
if (_sampleIndex >= 0) then {_snapshot set [_sampleIndex + 1, _snapshotAt]};
_trustedContext set ["snapshotServerTime", _snapshotAt];
_trustedContext set ["nowServerTime", _queueNow];

private _pending = missionNamespace getVariable ["A3UE_AI_pendingRequests", createHashMap];
if !(_pending isEqualType createHashMap) exitWith {["PENDING_LEDGER_CORRUPT"] call _deny};
if (count _pending >= 8) exitWith {["PENDING_LIMIT_REACHED"] call _deny};
if ((keys _pending) findIf {
    private _row = _pending get _x;
    _row isEqualType createHashMap && {(_row getOrDefault ["side", ""]) isEqualTo _side} && {(_row getOrDefault ["tier", ""]) isEqualTo _tier}
} >= 0) exitWith {["SCOPE_REQUEST_ALREADY_PENDING"] call _deny};

private _counter = (missionNamespace getVariable ["A3UE_AI_requestCounter", 0]) + 1;
if (_counter > 999999) then {_counter = 1};
missionNamespace setVariable ["A3UE_AI_requestCounter", _counter];
private _requestId = format ["WA%1_%2_%3", _missionEpoch, _counter, floor (random 1000000)];
_trustedContext set ["requestBoundContactEvidenceRequestId", _requestId];
_trustedContext set ["requestBoundContactEvidence", _requestContactEvidence];
private _wire = ["request", [1, _sessionId, _requestId, _missionEpoch, _commandEpoch, _side, _tier, _stateRevision, _snapshotAt, _expiresAt, _snapshot]];
private _encoded = str _wire;
private _utf8Bytes = 0;
{
    _utf8Bytes = _utf8Bytes + (if (_x <= 127) then {1} else {if (_x <= 2047) then {2} else {if (_x <= 65535) then {3} else {4}}});
} forEach (toArray _encoded);
if (_utf8Bytes > 7900) exitWith {["WIRE_PAYLOAD_TOO_LARGE"] call _deny};

private _outbox = ["new", "WA_A3UE_out"] call OO_INIDBI;
private _writeResult = ["write", ["WA_A3UE_out", _requestId, _wire]] call _outbox;
if (_writeResult isEqualType false && {!_writeResult}) exitWith {["INIDBI2_WRITE_FAILED"] call _deny};

private _pendingRow = createHashMapFromArray [
    ["sessionId", _sessionId], ["missionEpoch", _missionEpoch], ["commandEpoch", _commandEpoch],
    ["side", _side], ["tier", _tier], ["stateRevision", _stateRevision],
    ["snapshotServerTime", _snapshotAt], ["expiresAtServerTime", _expiresAt],
    ["targetIds", _targetIds], ["trustedContext", _trustedContext]
];
_pending set [_requestId, _pendingRow];
missionNamespace setVariable ["A3UE_AI_pendingRequests", _pending];
diag_log format ["[A3UE AI] bridge request queued tier=%1 side=%2 payloadBytes=%3", _tier, _side, _utf8Bytes];
[true, "REQUEST_QUEUED_DRY_RUN", _requestId]
