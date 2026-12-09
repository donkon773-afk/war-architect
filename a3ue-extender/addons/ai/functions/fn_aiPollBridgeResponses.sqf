/*
    Consume only the dedicated A3UE inbox and expire matching server-side
    pending requests. No NeroBECTI_* or NeroWL_* database is accessed.
*/
if (!isServer || {isRemoteExecuted}) exitWith {false};
if (isNil "OO_INIDBI") exitWith {false};

private _inbox = ["new", "WA_A3UE_in"] call OO_INIDBI;
private _keys = ["getKeys", "WA_A3UE_in"] call _inbox;
if (isNil "_keys" || {!(_keys isEqualType [])}) exitWith {
    diag_log "[A3UE AI] inbox poll failed: INIDBI2 returned no key list";
    false
};

private _consumed = 0;
{
    if (_consumed < 32) then {
        private _key = _x;
        private _entry = ["read", ["WA_A3UE_in", _key]] call _inbox;
        ["deleteKey", ["WA_A3UE_in", _key]] call _inbox;
        _consumed = _consumed + 1;
        if (_entry isEqualType [] && {count _entry == 2} && {(_entry#0) isEqualTo "response"} && {(_entry#1) isEqualType []}) then {
            private _fields = _entry#1;
            private _responseKeyMatches = count _fields == 13 && {(_fields#2) isEqualType ""} && {(_fields#2) isEqualTo _key};
            if (_responseKeyMatches) then {
                private _pendingBefore = missionNamespace getVariable ["A3UE_AI_pendingRequests", createHashMap];
                private _wasPending = _pendingBefore isEqualType createHashMap && {_key in (keys _pendingBefore)};
                private _result = [_fields] call A3UE_fnc_aiAcceptBridgeResponse;
                if (_result isEqualType [] && {count _result > 1}) then {
                    diag_log format ["[A3UE AI] bridge response consumed result=%1", _result#1];
                };
                if (_wasPending) then {
                    private _pending = missionNamespace getVariable ["A3UE_AI_pendingRequests", createHashMap];
                    private _outbox = ["new", "WA_A3UE_out"] call OO_INIDBI;
                    ["deleteKey", ["WA_A3UE_out", _key]] call _outbox;
                    if (_pending isEqualType createHashMap) then {
                        _pending deleteAt _key;
                        missionNamespace setVariable ["A3UE_AI_pendingRequests", _pending];
                    };
                };
            } else {
                diag_log "[A3UE AI] malformed or mismatched response removed from dedicated inbox";
            };
        } else {
            diag_log "[A3UE AI] malformed response removed from dedicated inbox";
        };
    };
} forEach _keys;

private _pending = missionNamespace getVariable ["A3UE_AI_pendingRequests", createHashMap];
if !(_pending isEqualType createHashMap) exitWith {
    diag_log "[A3UE AI] pending request ledger is corrupt";
    false
};
private _expired = (keys _pending) select {
    private _request = _pending get _x;
    if !(_request isEqualType createHashMap) exitWith {true};
    private _expiry = _request getOrDefault ["expiresAtServerTime", -1];
    !(_expiry isEqualType 0 && {finite _expiry}) || {serverTime >= _expiry}
};
if !(_expired isEqualTo []) then {
    private _outbox = ["new", "WA_A3UE_out"] call OO_INIDBI;
    {
        ["deleteKey", ["WA_A3UE_out", _x]] call _outbox;
        _pending deleteAt _x;
        diag_log format ["[A3UE AI] bridge request expired request=%1", _x];
    } forEach _expired;
    missionNamespace setVariable ["A3UE_AI_pendingRequests", _pending];
};
true
