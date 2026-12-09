/*
    Mark unresolved counterattack reservations for recovery without waiting for
    another model response. This never refunds resources or frees an attack
    slot: only a token-authenticated runner ACK can establish a terminal state.
*/
if (!isServer || {isRemoteExecuted}) exitWith {[false, "SERVER_LOCAL_ONLY", 0]};

private _pending = missionNamespace getVariable ["A3UE_AI_counterAttackDispatchPending", createHashMap];
if !(_pending isEqualType createHashMap) exitWith {[false, "DISPATCH_LEDGER_CORRUPT", 0]};
private _now = serverTime;
if !(_now isEqualType 0 && {finite _now}) exitWith {[false, "SERVER_TIME_INVALID", 0]};
private _changed = 0;
{
    private _record = _pending get _x;
    if (_record isEqualType createHashMap) then {
        private _status = _record getOrDefault ["status", ""];
        private _deadline = _record getOrDefault ["deadlineServerTime", -1];
        private _created = _record getOrDefault ["createdAtServerTime", -1];
        if (
            _status isEqualTo "PENDING" &&
            {_deadline isEqualType 0 && {finite _deadline} && {_now > _deadline + 15}}
        ) then {
            _record set ["status", "UNCONFIRMED_EXPIRED"];
            _record set ["recoveryRequiredAtServerTime", _now];
            _pending set [_x, _record];
            _changed = _changed + 1;
        } else {
            if (
                _status isEqualTo "HANDLER_SPAWNED" &&
                {_created isEqualType 0 && {finite _created} && {_now > _created + 3600}}
            ) then {
                _record set ["status", "UNCONFIRMED_NATIVE_RUNNING"];
                _record set ["recoveryRequiredAtServerTime", _now];
                _pending set [_x, _record];
                _changed = _changed + 1;
            };
        };
    };
} forEach (keys _pending);
if (_changed > 0) then {
    missionNamespace setVariable ["A3UE_AI_counterAttackDispatchPending", _pending];
    diag_log format ["[A3UE AI] counterattack recovery state updated rows=%1; reservations remain held", _changed];
};
[true, "OK", _changed]
