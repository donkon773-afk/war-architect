/*
    Server-issued, one-shot request for one enemy group's local AI contacts.
    Contacts are accepted into a bounded server-side cache only; this function
    does not queue a model request or issue commands.

    Params: [GROUP]
    Returns: [BOOL, STRING, STRING nonce]
*/
params [["_group", grpNull, [grpNull]]];
private _deny = { params ["_reason"]; [false, _reason, ""] };

if (!isServer) exitWith {["SERVER_ONLY"] call _deny};
if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};
if !(canSuspend) exitWith {["SCHEDULED_CONTEXT_REQUIRED"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_protocolEnabled", false]) exitWith {["PROTOCOL_DISABLED"] call _deny};
if !(missionNamespace getVariable ["A3UE_AI_dryRunOnly", true]) exitWith {["DRY_RUN_GUARD_MISSING"] call _deny};
if (isNull _group) exitWith {["GROUP_NULL"] call _deny};
if (isNil "Occupants" || {isNil "Invaders"} || {isNil "hcArray"}) exitWith {["A3U_OWNER_STATE_UNAVAILABLE"] call _deny};
if !(hcArray isEqualType [] && {count hcArray <= 64}) exitWith {["A3U_HC_REGISTRY_INVALID"] call _deny};

private _side = side _group;
if !(_side in [Occupants, Invaders]) exitWith {["UNSUPPORTED_GROUP_SIDE"] call _deny};
if ({isPlayer _x} count units _group > 0) exitWith {["HUMAN_CONTROLLED_GROUP"] call _deny};
private _leader = leader _group;
if (isNull _leader || {!alive _leader}) exitWith {["GROUP_LEADER_UNAVAILABLE"] call _deny};

private _ownerId = groupOwner _group;
if !(_ownerId isEqualType 0 && {_ownerId > 0}) exitWith {["GROUP_OWNER_INVALID"] call _deny};
if (_ownerId != 2 && {!(_ownerId in hcArray)}) exitWith {["GROUP_OWNER_NOT_REGISTERED_HC"] call _deny};
if (_ownerId == 2 && {!local _leader}) exitWith {["SERVER_GROUP_NOT_LOCAL"] call _deny};

private _leaderId = netId _leader;
if !(_leaderId isEqualType "" && {_leaderId != ""} && {_leaderId != "0:0"}) exitWith {["GROUP_LEADER_ID_UNAVAILABLE"] call _deny};
private _epoch = missionNamespace getVariable ["A3UE_AI_missionEpoch", -1];
if !(_epoch isEqualType 0 && {finite _epoch} && {_epoch >= 0}) exitWith {["MISSION_EPOCH_INVALID"] call _deny};

private _pending = missionNamespace getVariable ["A3UE_AI_tacticalPending", createHashMap];
if !(_pending isEqualType createHashMap) exitWith {["PENDING_LEDGER_CORRUPT"] call _deny};
{
    private _entry = _pending get _x;
    if !(_entry isEqualType createHashMap) then {
        _pending deleteAt _x;
    } else {
        private _expiry = _entry getOrDefault ["expiresAtServerTime", -1];
        if !(_expiry isEqualType 0 && {finite _expiry} && {_expiry > serverTime}) then {
            _pending deleteAt _x;
        };
    };
} forEach (keys _pending);
if (count (keys _pending) >= 24) exitWith {
    missionNamespace setVariable ["A3UE_AI_tacticalPending", _pending];
    ["PENDING_REQUEST_LIMIT"] call _deny
};

private _cooldowns = missionNamespace getVariable ["A3UE_AI_tacticalRequestCooldowns", createHashMap];
if !(_cooldowns isEqualType createHashMap) exitWith {["COOLDOWN_LEDGER_CORRUPT"] call _deny};
{
    private _until = _cooldowns get _x;
    if !(_until isEqualType 0 && {finite _until} && {_until > serverTime}) then {
        _cooldowns deleteAt _x;
    };
} forEach (keys _cooldowns);
if (count (keys _cooldowns) >= 256) exitWith {
    missionNamespace setVariable ["A3UE_AI_tacticalRequestCooldowns", _cooldowns];
    ["COOLDOWN_LEDGER_LIMIT"] call _deny
};
private _cooldownKey = format ["%1:%2", _ownerId, _leaderId];
private _nextAllowed = _cooldowns getOrDefault [_cooldownKey, 0];
if !(_nextAllowed isEqualType 0 && {finite _nextAllowed}) exitWith {["COOLDOWN_VALUE_INVALID"] call _deny};
if (serverTime < _nextAllowed) exitWith {["GROUP_REQUEST_COOLDOWN"] call _deny};

private _nonce = "";
while {_nonce == "" || {_nonce in (keys _pending)}} do {
    _nonce = format ["TC_%1_%2_%3", floor _epoch, _ownerId, floor (random 999999)];
};
private _issuedAt = serverTime;
private _expiresAt = _issuedAt + 3;
private _context = createHashMapFromArray [
    ["group", _group],
    ["ownerId", _ownerId],
    ["side", _side],
    ["leaderNetId", _leaderId],
    ["missionEpoch", _epoch],
    ["issuedAtServerTime", _issuedAt],
    ["expiresAtServerTime", _expiresAt]
];
_pending set [_nonce, _context];
missionNamespace setVariable ["A3UE_AI_tacticalPending", _pending];
_cooldowns set [_cooldownKey, _issuedAt + 5];
missionNamespace setVariable ["A3UE_AI_tacticalRequestCooldowns", _cooldowns];

if (_ownerId == 2) then {
    [_nonce, _group, _epoch] call A3UE_fnc_aiCollectTacticalContacts;
} else {
    [_nonce, _group, _epoch] remoteExecCall ["A3UE_fnc_aiCollectTacticalContacts", _ownerId];
};

[true, "REQUEST_SENT", _nonce]
