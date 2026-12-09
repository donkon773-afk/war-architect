/*
    Initializes the protocol runtime on the authoritative server.
    This does not subscribe to mission events or change Antistasi AI ownership.
    Model proposals are opt-in; native counterattack execution has a separate
    disabled-by-default CBA option.
*/
if (!isServer || {isRemoteExecuted}) exitWith {false};

// Expose the server-authoritative producer switch in CBA Addon Options.
// It defaults off; enabling proposals never enables command execution.
private _settingRegistered = false;
if (!isNil "CBA_fnc_addSetting") then {
    _settingRegistered = [
        "A3UE_AI_modelProposalsEnabled",
        "CHECKBOX",
        ["Enable advisory AI proposals", "Allow A3UE to collect bounded snapshots and write them to the separate WA_A3UE transport. This does not execute model actions."],
        ["War Architect", "Antistasi Ultimate"],
        false,
        1,
        {},
        false
    ] call CBA_fnc_addSetting;
};
if (!_settingRegistered) then {
    diag_log "[A3UE AI] CBA proposal setting unavailable; model transport remains off";
    missionNamespace setVariable ["A3UE_AI_modelProposalsEnabled", false];
} else {
    diag_log format ["[A3UE AI] CBA proposal setting registered; enabled=%1", missionNamespace getVariable ["A3UE_AI_modelProposalsEnabled", false]];
};

// Native counterattacks are a separate opt-in from advisory proposal collection.
private _counterAttackSettingRegistered = false;
if (!isNil "CBA_fnc_addSetting") then {
    _counterAttackSettingRegistered = [
        "A3UE_AI_counterAttackDispatchEnabled",
        "CHECKBOX",
        ["Enable native counterattacks", "Allow a validated, single strategic counterattack proposal to enter the A3U-native scheduler. Only this action is executable; default is off."],
        ["War Architect", "Antistasi Ultimate"],
        false,
        1,
        {},
        false
    ] call CBA_fnc_addSetting;
};
if (!_counterAttackSettingRegistered) then {
    diag_log "[A3UE AI] CBA counterattack setting unavailable; native dispatch remains off";
    missionNamespace setVariable ["A3UE_AI_counterAttackDispatchEnabled", false];
} else {
    private _counterAttackEnabled = missionNamespace getVariable ["A3UE_AI_counterAttackDispatchEnabled", false];
    if !(_counterAttackEnabled isEqualType true) then {_counterAttackEnabled = false};
    missionNamespace setVariable ["A3UE_AI_counterAttackDispatchEnabled", _counterAttackEnabled];
    diag_log format ["[A3UE AI] CBA native counterattack setting registered; enabled=%1", _counterAttackEnabled];
};

private _epoch = floor (random 1000000);
private _sessionId = format ["WA%1_%2_%3", _epoch, floor (random 1000000), floor (random 1000000)];
missionNamespace setVariable ["A3UE_AI_protocolEnabled", true];
missionNamespace setVariable ["A3UE_AI_dryRunOnly", true];
if (!_counterAttackSettingRegistered) then {missionNamespace setVariable ["A3UE_AI_counterAttackDispatchEnabled", false]};
private _proposalSetting = missionNamespace getVariable ["A3UE_AI_modelProposalsEnabled", false];
if !(_proposalSetting isEqualType true) then {_proposalSetting = false};
missionNamespace setVariable ["A3UE_AI_missionEpoch", _epoch];
missionNamespace setVariable ["A3UE_AI_sessionId", _sessionId];
missionNamespace setVariable ["A3UE_AI_seenRequestIds", []];
missionNamespace setVariable ["A3UE_AI_acceptedIntents", createHashMap];
missionNamespace setVariable ["A3UE_AI_pendingRequests", createHashMap];
missionNamespace setVariable ["A3UE_AI_lastDryRun", []];
missionNamespace setVariable ["A3UE_AI_stateRevisionByFaction", createHashMap];
missionNamespace setVariable ["A3UE_AI_modelProposalsEnabled", _proposalSetting];
missionNamespace setVariable ["A3UE_AI_counterAttackLedger", createHashMap];
missionNamespace setVariable ["A3UE_AI_counterAttackInProgress", createHashMap];
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchPending", createHashMap];
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchHistory", createHashMap];
missionNamespace setVariable ["A3UE_AI_counterAttackRollbackAuthorization", createHashMap];
missionNamespace setVariable ["A3UE_AI_tacticalPending", createHashMap];
missionNamespace setVariable ["A3UE_AI_tacticalRequestCooldowns", createHashMap];
missionNamespace setVariable ["A3UE_AI_tacticalContactSnapshots", createHashMap];
missionNamespace setVariable ["A3UE_AI_tacticalContactCounter", 0];
missionNamespace setVariable ["A3UE_AI_tacticalGroupCursor", 0];
missionNamespace setVariable ["A3UE_AI_nextTacticalFaction", "OCCUPANTS"];
missionNamespace setVariable ["A3UE_AI_nextTacticalSnapshotAt", 0];
// Report the registered settings, not assumed defaults. The fire planner is
// always dry-run; native counterattack dispatch is a separate opt-in.
private _counterAttackDispatchSetting = missionNamespace getVariable ["A3UE_AI_counterAttackDispatchEnabled", false];
if !(_counterAttackDispatchSetting isEqualType true) then {_counterAttackDispatchSetting = false};
diag_log format [
    "[A3UE AI] runtime initialized epoch=%1 session=%2 modelProposals=%3 nativeCounterattackDispatch=%4 firePlannerMode=DRY_RUN_ONLY",
    _epoch,
    _sessionId,
    if (_proposalSetting) then {"ON"} else {"OFF"},
    if (_counterAttackDispatchSetting) then {"ON"} else {"OFF"}
];

[] spawn {
    private _deadline = diag_tickTime + 30;
    waitUntil {
        uiSleep 0.25;
        !isNil "OO_INIDBI" || {diag_tickTime >= _deadline}
    };
    if (isNil "OO_INIDBI") exitWith {
        diag_log "[A3UE AI] dedicated INIDBI2 transport unavailable; model transport remains off";
    };
    diag_log format [
        "[A3UE AI] dedicated WA_A3UE_in/WA_A3UE_out transport poller started; strategic model proposals=%1; fire planner=DRY_RUN_ONLY; native counterattack dispatch=%2 (separate opt-in)",
        missionNamespace getVariable ["A3UE_AI_modelProposalsEnabled", false],
        if ((missionNamespace getVariable ["A3UE_AI_counterAttackDispatchEnabled", false]) isEqualTo true) then {"ON"} else {"OFF"}
    ];
    private _nextStrategicSnapshot = diag_tickTime + 5;
    private _nextTacticalContactPoll = diag_tickTime + 5;
    while {isServer && {missionNamespace getVariable ["A3UE_AI_protocolEnabled", false]}} do {
        [] call A3UE_fnc_aiReconcileCounterAttackDispatch;
        [] call A3UE_fnc_aiPollBridgeResponses;
        if (
            missionNamespace getVariable ["A3UE_AI_modelProposalsEnabled", false] &&
            {diag_tickTime >= _nextStrategicSnapshot} &&
            {!isNil "A3A_supportMarkerTypes"} && {!isNil "sidesX"}
        ) then {
            {[_x] call A3UE_fnc_aiBuildStrategicSnapshot} forEach ["OCCUPANTS", "INVADERS"];
            _nextStrategicSnapshot = diag_tickTime + 120;
        };
        if (
            missionNamespace getVariable ["A3UE_AI_modelProposalsEnabled", false] &&
            {diag_tickTime >= _nextTacticalContactPoll}
        ) then {
            [] call A3UE_fnc_aiScheduleTacticalContacts;
            _nextTacticalContactPoll = diag_tickTime + 5;
        };
        uiSleep 0.5;
    };
};
true
