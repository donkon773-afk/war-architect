/*
    Plan fire proposals only from an intent retained in the server's accepted
    intent ledger. The caller supplies the trusted fires snapshot and fixed
    weapon policy; it cannot replace the validated intent or AI context.

    Params: [requestId, trustedFireSnapshot, trustedWeaponPolicy]
    Returns: [allAccepted, reasonCode, rows]
*/
params [
    ["_requestId", "", [""]],
    ["_fireSnapshot", createHashMap, [createHashMap]],
    ["_weaponPolicy", createHashMap, [createHashMap]]
];

private _deny = {params ["_reason"]; [false, _reason, []]};

if (!isServer) exitWith {["SERVER_ONLY"] call _deny};
if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};
if !(_requestId isEqualType "" && {count _requestId >= 1} && {count _requestId <= 96}) exitWith {["BAD_REQUEST_ID"] call _deny};
if !(_fireSnapshot isEqualType createHashMap && {_weaponPolicy isEqualType createHashMap}) exitWith {["TRUSTED_INPUT_TYPE"] call _deny};
if (isNil "A3UE_fnc_aiGetAcceptedIntent" || {isNil "WA_A3UE_Integration_fnc_planIntentFireDryRun"}) exitWith {["DEPENDENCY_FUNCTION_UNAVAILABLE"] call _deny};

private _lookup = [_requestId] call A3UE_fnc_aiGetAcceptedIntent;
if !(_lookup isEqualType [] && {count _lookup == 3} && {_lookup # 0} && {(_lookup # 1) isEqualTo "ACCEPTED_INTENT_DRY_RUN"}) exitWith {
    private _reason = if (_lookup isEqualType [] && {count _lookup > 1} && {(_lookup # 1) isEqualType ""}) then {_lookup # 1} else {"ACCEPTED_INTENT_LOOKUP_FAILED"};
    [_reason] call _deny
};

private _row = _lookup # 2;
if !(_row isEqualType createHashMap && {(_row get "requestId") isEqualTo _requestId}) exitWith {["ACCEPTED_INTENT_ROW_INVALID"] call _deny};
private _intent = _row get "intent";
private _trustedContext = _row get "trustedContext";
if !(_intent isEqualType [] && {count _intent == 12} && {(_intent # 2) isEqualTo _requestId} && {_trustedContext isEqualType createHashMap}) exitWith {["ACCEPTED_INTENT_ROW_INVALID"] call _deny};

[_intent, _trustedContext, _fireSnapshot, _weaponPolicy] call WA_A3UE_Integration_fnc_planIntentFireDryRun
