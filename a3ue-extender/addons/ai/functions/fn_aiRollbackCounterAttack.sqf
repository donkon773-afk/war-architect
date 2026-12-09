/*
    Remove exactly one pre-spawn counterattack reservation by request ID.
    This is a local server helper; callers must already prove the failure.
    It never logs the bridge capability token.
*/
params [
    ["_requestId", "", [""]],
    ["_capabilityToken", "", [""]],
    ["_reason", "", [""]]
];

if (!isServer) exitWith {false};
private _authorization = missionNamespace getVariable ["A3UE_AI_counterAttackRollbackAuthorization", createHashMap];
missionNamespace setVariable ["A3UE_AI_counterAttackRollbackAuthorization", createHashMap];
if !(_requestId isEqualType "" && {_requestId isNotEqualTo ""} && {_capabilityToken isEqualType ""} && {count _capabilityToken == 64}) exitWith {false};

private _pending = missionNamespace getVariable ["A3UE_AI_counterAttackDispatchPending", createHashMap];
if !(_pending isEqualType createHashMap && {_requestId in (keys _pending)}) exitWith {false};
private _record = _pending get _requestId;
if !(_record isEqualType createHashMap && {(_record getOrDefault ["requestId", ""]) isEqualTo _requestId} && {(_record getOrDefault ["capabilityToken", ""]) isEqualTo _capabilityToken} && {(_record getOrDefault ["status", ""]) isEqualTo "PENDING"}) exitWith {false};
if !(_authorization isEqualType createHashMap && {(_authorization getOrDefault ["requestId", ""]) isEqualTo _requestId} && {(_authorization getOrDefault ["capabilityToken", ""]) isEqualTo _capabilityToken} && {(_authorization getOrDefault ["reason", ""]) isEqualTo _reason}) exitWith {false};

private _reservationId = _record getOrDefault ["reservationId", ""];
private _strikes = missionNamespace getVariable ["A3A_supportStrikes", []];
private _spends = missionNamespace getVariable ["A3A_supportSpends", []];
if !(_reservationId isEqualType "" && {_reservationId isNotEqualTo ""} && {_strikes isEqualType []} && {_spends isEqualType []}) exitWith {false};

private _strikeRows = _strikes select {
    _x isEqualType [] && {count _x > 6} && {(_x#6) isEqualType ""} && {(_x#6) isEqualTo _reservationId}
};
private _spendRows = _spends select {
    _x isEqualType [] && {count _x > 5} && {(_x#5) isEqualType ""} && {(_x#5) isEqualTo _reservationId}
};
if (count _strikeRows > 1 || {count _spendRows > 1}) exitWith {false};
if !(_strikeRows isEqualTo []) then {_strikes deleteAt (_strikes find (_strikeRows#0))};
if !(_spendRows isEqualTo []) then {_spends deleteAt (_spends find (_spendRows#0))};
missionNamespace setVariable ["A3A_supportStrikes", _strikes];
missionNamespace setVariable ["A3A_supportSpends", _spends];

private _ledger = missionNamespace getVariable ["A3UE_AI_counterAttackLedger", createHashMap];
private _ledgerKey = _record getOrDefault ["ledgerKey", ""];
private _reservedAt = _record getOrDefault ["reservedAtServerTime", -1];
private _previousTime = _record getOrDefault ["previousLedgerTime", -1];
if (_ledger isEqualType createHashMap && {_ledgerKey isEqualType ""} && {_ledgerKey in (keys _ledger)} && {(_ledger get _ledgerKey) isEqualTo _reservedAt}) then {
    if (_previousTime >= 0) then {_ledger set [_ledgerKey, _previousTime]} else {_ledger deleteAt _ledgerKey};
    missionNamespace setVariable ["A3UE_AI_counterAttackLedger", _ledger];
};

private _active = missionNamespace getVariable ["A3UE_AI_counterAttackInProgress", createHashMap];
if (_active isEqualType createHashMap) then {
    _active deleteAt _requestId;
    missionNamespace setVariable ["A3UE_AI_counterAttackInProgress", _active];
};
if (_record getOrDefault ["radioKeySpent", false]) then {
    switch (_record getOrDefault ["side", sideUnknown]) do {
        case Occupants: {occupantsRadioKeys = occupantsRadioKeys + 1};
        case Invaders: {invaderRadioKeys = invaderRadioKeys + 1};
    };
};

_record set ["status", "REFUSED_PRE_SPAWN"];
_record set ["capabilityToken", ""];
_record set ["refusalReason", _reason];
_pending deleteAt _requestId;
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchPending", _pending];
private _history = missionNamespace getVariable ["A3UE_AI_counterAttackDispatchHistory", createHashMap];
if (_history isEqualType createHashMap) then {
    _history set [_requestId, ["REFUSED_PRE_SPAWN", serverTime, _reason]];
    missionNamespace setVariable ["A3UE_AI_counterAttackDispatchHistory", _history];
};
diag_log format ["[A3UE AI] counterattack reservation rolled back id=%1 reason=%2", _requestId, _reason];
true
