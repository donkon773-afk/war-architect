/*
    Accepts a validated proposal into the server-owned intent ledger only.
    Action-specific execution belongs to a separately gated adapter.
*/
params [
    ["_intent", [], [[]]],
    ["_context", createHashMap, [createHashMap]]
];

if (!isServer) exitWith {[false, "SERVER_ONLY", []]};
if (isRemoteExecuted) exitWith {
    diag_log "[A3UE AI] remote accepted-intent call rejected";
    [false, "REMOTE_CALL_FORBIDDEN", []]
};
if !(missionNamespace getVariable ["A3UE_AI_protocolEnabled", false]) exitWith {[false, "RUNTIME_NOT_INITIALIZED", []]};
if !(missionNamespace getVariable ["A3UE_AI_dryRunOnly", true]) exitWith {[false, "DRY_RUN_GUARD_MISSING", []]};

private _checked = [_intent, _context] call A3UE_fnc_aiValidateIntent;
if !(_checked#0) exitWith {
    diag_log format ["[A3UE AI] proposal rejected reason=%1", _checked#1];
    _checked
};

private _proposal = _checked#2;
private _requestId = _proposal#2;
private _expiresAt = _proposal#9;
private _now = serverTime;
if !(_now isEqualType 0 && {finite _now} && {_expiresAt isEqualType 0} && {finite _expiresAt} && {_expiresAt > _now}) exitWith {
    [false, "ACCEPTED_INTENT_TIME_INVALID", []]
};

private _acceptedIntents = missionNamespace getVariable ["A3UE_AI_acceptedIntents", createHashMap];
if !(_acceptedIntents isEqualType createHashMap) exitWith {
    diag_log "[A3UE AI] accepted-intent ledger unavailable or corrupt";
    [false, "ACCEPTED_INTENT_LEDGER_CORRUPT", []]
};

/* Expired and malformed rows cannot consume the bounded ledger indefinitely. */
{
    private _row = _acceptedIntents get _x;
    private _validRow = _row isEqualType createHashMap;
    if (_validRow) then {
        private _rowKeys = keys _row;
        private _requiredRowFields = ["requestId", "intent", "trustedContext", "acceptedAtServerTime", "expiresAtServerTime"];
        _validRow = (_requiredRowFields findIf {!(_x in _rowKeys)}) < 0;
        if (_validRow) then {
            private _rowId = _row get "requestId";
            private _rowIntent = _row get "intent";
            private _rowContext = _row get "trustedContext";
            private _acceptedAt = _row get "acceptedAtServerTime";
            private _rowExpiry = _row get "expiresAtServerTime";
            _validRow = _rowId isEqualType "" && {_rowId == _x} &&
                {_rowIntent isEqualType []} && {count _rowIntent == 12} && {(_rowIntent#2) == _x} &&
                {_rowContext isEqualType createHashMap} && {count _rowContext > 0} &&
                {_acceptedAt isEqualType 0} && {finite _acceptedAt} &&
                {_rowExpiry isEqualType 0} && {finite _rowExpiry} && {_rowExpiry > _now} && {_acceptedAt <= _now};
        };
    };
    if (!_validRow) then {_acceptedIntents deleteAt _x};
} forEach (keys _acceptedIntents);

if (_requestId in (keys _acceptedIntents)) exitWith {
    diag_log format ["[A3UE AI] duplicate accepted intent rejected id=%1", _requestId];
    [false, "DUPLICATE_REQUEST", []]
};
if (count (keys _acceptedIntents) >= 128) exitWith {
    diag_log "[A3UE AI] accepted-intent ledger reached its 128-record limit";
    [false, "ACCEPTED_INTENT_LIMIT_REACHED", []]
};

private _seen = missionNamespace getVariable ["A3UE_AI_seenRequestIds", []];
if !(_seen isEqualType []) exitWith {[false, "REQUEST_LEDGER_CORRUPT", []]};
if (_requestId in _seen) exitWith {
    diag_log format ["[A3UE AI] duplicate request rejected id=%1", _requestId];
    [false, "DUPLICATE_REQUEST", []]
};

private _acceptedRow = createHashMapFromArray [
    ["requestId", _requestId],
    ["intent", _proposal],
    ["trustedContext", _context],
    ["acceptedAtServerTime", _now],
    ["expiresAtServerTime", _expiresAt]
];
_acceptedIntents set [_requestId, _acceptedRow];
missionNamespace setVariable ["A3UE_AI_acceptedIntents", _acceptedIntents];

_seen pushBack _requestId;
if (count _seen > 128) then {_seen deleteAt 0;};
missionNamespace setVariable ["A3UE_AI_seenRequestIds", _seen];

private _record = [serverTime, _proposal];
missionNamespace setVariable ["A3UE_AI_lastDryRun", _record];
diag_log format ["[A3UE AI] DRY_RUN_ACCEPTED id=%1 side=%2 tier=%3 revision=%4 proposals=%5", _requestId, _proposal#5, _proposal#6, _proposal#7, count (_proposal#10)];
diag_log format ["[A3UE AI] DRY_RUN_CONTEXT_RETAINED id=%1 expiresAt=%2", _requestId, _expiresAt];

/* No dispatcher call: Antistasi v12.0.3 has no verified order API contract here. */
[true, "DRY_RUN_ONLY_NOT_DISPATCHED", _proposal]
