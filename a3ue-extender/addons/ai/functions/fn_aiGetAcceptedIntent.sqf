/*
    Returns one fresh, validated dry-run intent and its original trusted server
    context to local mission code. This is a read-only lookup; it never dispatches.

    Params: [requestId]
    Returns: [BOOL, STRING, HASHMAP]
*/
params [["_requestId", "", [""]]];
private _deny = {params ["_reason"]; [false, _reason, createHashMap]};

if (!isServer) exitWith {["SERVER_ONLY"] call _deny};
if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_protocolEnabled", false]) exitWith {["PROTOCOL_DISABLED"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_dryRunOnly", true]) exitWith {["DRY_RUN_GUARD_MISSING"] call _deny};
if !(_requestId isEqualType "" && {count _requestId >= 1} && {count _requestId <= 96}) exitWith {["BAD_REQUEST_ID"] call _deny};

private _ledger = missionNamespace getVariable ["A3UE_AI_acceptedIntents", createHashMap];
if !(_ledger isEqualType createHashMap) exitWith {["ACCEPTED_INTENT_LEDGER_CORRUPT"] call _deny};
if !(_requestId in (keys _ledger)) exitWith {["ACCEPTED_INTENT_NOT_FOUND"] call _deny};
private _row = _ledger get _requestId;
if !(_row isEqualType createHashMap && {count _row > 0}) exitWith {
    _ledger deleteAt _requestId;
    missionNamespace setVariable ["A3UE_AI_acceptedIntents", _ledger];
    ["ACCEPTED_INTENT_EXPIRED_OR_CORRUPT"] call _deny
};

private _rowKeys = keys _row;
private _requiredRowFields = ["requestId", "intent", "trustedContext", "acceptedAtServerTime", "expiresAtServerTime"];
if ((_requiredRowFields findIf {!(_x in _rowKeys)}) >= 0) exitWith {
    _ledger deleteAt _requestId;
    missionNamespace setVariable ["A3UE_AI_acceptedIntents", _ledger];
    ["ACCEPTED_INTENT_EXPIRED_OR_CORRUPT"] call _deny
};
private _rowId = _row get "requestId";
private _intent = _row get "intent";
private _context = _row get "trustedContext";
private _acceptedAt = _row get "acceptedAtServerTime";
private _expiresAt = _row get "expiresAtServerTime";
private _now = serverTime;
private _valid = _rowId isEqualType "" && {_rowId == _requestId} &&
    {_intent isEqualType []} && {count _intent == 12} && {(_intent#2) == _requestId} &&
    {_context isEqualType createHashMap} && {count _context > 0} &&
    {_acceptedAt isEqualType 0} && {finite _acceptedAt} && {_acceptedAt <= _now} &&
    {_expiresAt isEqualType 0} && {finite _expiresAt} && {_expiresAt > _now};
if (!_valid) exitWith {
    _ledger deleteAt _requestId;
    missionNamespace setVariable ["A3UE_AI_acceptedIntents", _ledger];
    ["ACCEPTED_INTENT_EXPIRED_OR_CORRUPT"] call _deny
};

/* Return detached copies so consumers cannot mutate the trusted ledger by reference. */
private _cloneValue = {};
_cloneValue = {
    params ["_value", ["_depth", 0, [0]], ["_cloneFn", {}, [{}]]];
    if (_depth > 16) exitWith {[false, []]};
    if (_value isEqualType []) exitWith {
        private _copy = [];
        private _copyValid = true;
        {
            private _nested = [_x, _depth + 1, _cloneFn] call _cloneFn;
            if !(_nested#0) exitWith {_copyValid = false};
            _copy pushBack (_nested#1);
        } forEach _value;
        if (!_copyValid) exitWith {[false, []]};
        [true, _copy]
    };
    if (_value isEqualType createHashMap) exitWith {
        private _copy = createHashMap;
        private _copyValid = true;
        {
            private _nested = [_value get _x, _depth + 1, _cloneFn] call _cloneFn;
            if !(_nested#0) exitWith {_copyValid = false};
            _copy set [_x, _nested#1];
        } forEach (keys _value);
        if (!_copyValid) exitWith {[false, createHashMap]};
        [true, _copy]
    };
    if (_value isEqualType "" || {_value isEqualType 0} || {_value isEqualType false}) exitWith {[true, _value]};
    [false, []]
};

private _intentCopy = [_intent, 0, _cloneValue] call _cloneValue;
private _contextCopy = [_context, 0, _cloneValue] call _cloneValue;
if !(_intentCopy#0 && {_contextCopy#0}) exitWith {["ACCEPTED_INTENT_COPY_FAILED"] call _deny};
private _rowCopy = createHashMapFromArray [
    ["requestId", _rowId],
    ["intent", _intentCopy#1],
    ["trustedContext", _contextCopy#1],
    ["acceptedAtServerTime", _acceptedAt],
    ["expiresAtServerTime", _expiresAt]
];
[true, "ACCEPTED_INTENT_DRY_RUN", _rowCopy]
