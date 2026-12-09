'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cp = require('node:child_process');

const root = path.resolve('a3ue-extender');
const source = name => fs.readFileSync(path.join(root, 'addons/ai/functions', name), 'utf8');
const accept = source('fn_aiAcceptIntent.sqf');
const get = source('fn_aiGetAcceptedIntent.sqf');
const validate = source('fn_aiValidateIntent.sqf');
const runtime = source('fn_aiRuntimeInit.sqf');
const config = fs.readFileSync(path.join(root, 'addons/ai/config.cpp'), 'utf8');
const manifest = JSON.parse(fs.readFileSync(path.join(root, 'integration-manifest.json'), 'utf8'));
const candidateVerifier = fs.readFileSync(path.resolve('tools/verify-a3ue-candidate.js'), 'utf8');

test('accepted-intent ledger is initialized, registered, bounded and read-only', () => {
    assert.match(runtime, /A3UE_AI_acceptedIntents",\s*createHashMap/);
    assert.match(config, /class\s+aiGetAcceptedIntent\s*\{\s*\};/);
    assert.ok(manifest.modules.find(module => module.id === 'ai').cfgFunctions.classes.includes('aiGetAcceptedIntent'));
    assert.match(candidateVerifier, /functions\/fn_aiGetAcceptedIntent\.sqf'.*functions\/fn_aiGetAcceptedIntent\.sqfc/);
    assert.match(accept, /count\s*\(keys\s*_acceptedIntents\)\s*>=\s*128/);
    assert.match(accept, /ACCEPTED_INTENT_LIMIT_REACHED/);
    assert.match(accept, /DUPLICATE_REQUEST/);
    assert.match(accept, /if\s*\(isRemoteExecuted\)\s*exitWith/);
    assert.match(accept, /trustedContext/);
    assert.match(accept, /expiresAtServerTime/);
    assert.match(get, /if\s*\(!isServer\)/);
    assert.match(get, /if\s*\(isRemoteExecuted\)/);
    assert.match(get, /A3UE_AI_dryRunOnly/);
    assert.match(get, /ACCEPTED_INTENT_EXPIRED_OR_CORRUPT/);
    assert.doesNotMatch(accept, /A3UE_fnc_aiDispatchCounterAttack|A3A_fnc_scheduler|fireAtTarget|doArtilleryFire/i);
    assert.doesNotMatch(get, /A3UE_fnc_aiDispatchCounterAttack|A3A_fnc_scheduler|fireAtTarget|doArtilleryFire/i);
});

test('validated intent and trusted context survive pending-response cleanup in SQF-VM', () => {
    const vm = path.resolve('tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
    assert.ok(fs.existsSync(vm), `SQF-VM not found: ${vm}`);
    const silenceLogs = source => source
        .replace(/diag_log\s+format\s+\[[\s\S]*?\];/g, 'true;')
        .replace(/diag_log\s+"[^"]*"\s*;/g, 'true;');
    const vmValidate = silenceLogs(validate)
        .replace('if (!isServer) exitWith {["SERVER_ONLY"] call _reject};', 'if (false) exitWith {["SERVER_ONLY"] call _reject};')
        .replace('if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _reject};', 'if (false) exitWith {["REMOTE_CALL_FORBIDDEN"] call _reject};')
        .replace(/\bfinite\s+(\([^)]*\)|[A-Za-z_]\w*)/g, 'true');
    const vmAccept = silenceLogs(accept)
        .replace('if (!isServer) exitWith {[false, "SERVER_ONLY", []]};', 'if (false) exitWith {[false, "SERVER_ONLY", []]};')
        .replace('if (isRemoteExecuted) exitWith {\n    true;\n    [false, "REMOTE_CALL_FORBIDDEN", []]\n};', 'if (WA_TestRemoteExecution) exitWith {[false, "REMOTE_CALL_FORBIDDEN", []]};')
        .replace(/\bfinite\s+(\([^)]*\)|[A-Za-z_]\w*)/g, 'true')
        .replace(/\bserverTime\b/g, 'WA_TestLedgerTime');
    const vmGet = silenceLogs(get)
        .replace('if (!isServer) exitWith {["SERVER_ONLY"] call _deny};', 'if (false) exitWith {["SERVER_ONLY"] call _deny};')
        .replace('if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};', 'if (false) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};')
        .replace(/\bfinite\s+(\([^)]*\)|[A-Za-z_]\w*)/g, 'true')
        .replace(/\bserverTime\b/g, 'WA_TestLedgerTime');

    const script = `
WA_TestLedgerTime = 100;
WA_TestRemoteExecution = false;
A3UE_fnc_aiValidateIntent = { ${vmValidate} };
A3UE_fnc_aiAcceptIntent = { ${vmAccept} };
A3UE_fnc_aiGetAcceptedIntent = { ${vmGet} };
private _assertEqual = { params ["_actual", "_expected", "_label"]; if !(_actual isEqualTo _expected) then {throw format ["%1 expected %2 got %3", _label, _expected, _actual];}; };
private _make = {
    params ["_id", ["_revision", 4]];
    private _context = createHashMapFromArray [
        ["missionEpoch", 1], ["commandEpoch", 0], ["side", "WEST"], ["stateRevision", _revision],
        ["snapshotServerTime", WA_TestLedgerTime], ["nowServerTime", WA_TestLedgerTime], ["humanOverride", false],
        ["commandOwner", "NATIVE_AI"], ["knownMarkers", ["OBJ_1"]], ["knownTargets", []],
        ["fireAvailability", [["ARTILLERY", false, false, false], ["CRUISE_MISSILE", false, false, false], ["BALLISTIC_MISSILE", false, false, false], ["SAM_INTERCEPT", false, false, false]]]
    ];
    private _intent = ["A3UE_AI_INTENT", 1, _id, 1, 0, "WEST", "strategic", 4, WA_TestLedgerTime, WA_TestLedgerTime + 60,
        [["PRIORITIZE_MARKER", "OBJ_1", 1, 30]], "bounded-ledger-test"];
    [_intent, _context]
};
missionNamespace setVariable ["A3UE_AI_protocolEnabled", true];
missionNamespace setVariable ["A3UE_AI_dryRunOnly", true];
missionNamespace setVariable ["A3UE_AI_seenRequestIds", []];
missionNamespace setVariable ["A3UE_AI_acceptedIntents", createHashMap];
private _pair = ["req_1"] call _make;
WA_TestRemoteExecution = true;
private _remoteAttempt = _pair call A3UE_fnc_aiAcceptIntent;
[_remoteAttempt#1, "REMOTE_CALL_FORBIDDEN", "remote client cannot inject an accepted intent"] call _assertEqual;
[count (keys (missionNamespace getVariable "A3UE_AI_acceptedIntents")), 0, "remote rejection cannot fill accepted-intent ledger"] call _assertEqual;
WA_TestRemoteExecution = false;
private _accepted = _pair call A3UE_fnc_aiAcceptIntent;
[_accepted#1, "DRY_RUN_ONLY_NOT_DISPATCHED", "validated result remains dry-run"] call _assertEqual;
private _found = ["req_1"] call A3UE_fnc_aiGetAcceptedIntent;
[_found#1, "ACCEPTED_INTENT_DRY_RUN", "accepted row retrievable"] call _assertEqual;
private _row = _found#2;
[_row get "requestId", "req_1", "exact request id"] call _assertEqual;
[((_row get "intent")#2), "req_1", "validated intent retained"] call _assertEqual;
[((_row get "trustedContext") get "commandOwner"), "NATIVE_AI", "trusted context retained"] call _assertEqual;
(_row get "trustedContext") set ["commandOwner", "MODEL"];
(_row get "intent") set [5, "EAST"];
private _foundAgain = ["req_1"] call A3UE_fnc_aiGetAcceptedIntent;
[(((_foundAgain#2) get "trustedContext") get "commandOwner"), "NATIVE_AI", "returned context detached from trusted ledger"] call _assertEqual;
[(((_foundAgain#2) get "intent")#5), "WEST", "returned intent detached from trusted ledger"] call _assertEqual;
[count (keys (missionNamespace getVariable "A3UE_AI_acceptedIntents")), 1, "one ledger row"] call _assertEqual;
private _duplicate = _pair call A3UE_fnc_aiAcceptIntent;
[_duplicate#1, "DUPLICATE_REQUEST", "duplicate refused"] call _assertEqual;
private _invalid = ["req_bad", 3] call _make;
private _invalidResult = _invalid call A3UE_fnc_aiAcceptIntent;
[_invalidResult#1, "STALE_SNAPSHOT_REVISION", "invalid input refused"] call _assertEqual;
[count (keys (missionNamespace getVariable "A3UE_AI_acceptedIntents")), 1, "invalid input not stored"] call _assertEqual;
WA_TestLedgerTime = 161;
private _expired = ["req_1"] call A3UE_fnc_aiGetAcceptedIntent;
[_expired#1, "ACCEPTED_INTENT_EXPIRED_OR_CORRUPT", "expired row refused"] call _assertEqual;
[count (keys (missionNamespace getVariable "A3UE_AI_acceptedIntents")), 0, "expired row removed"] call _assertEqual;

WA_TestLedgerTime = 100;
private _samTarget = ["WA_A3UE_CONTACT_V3", "AIR_1", "EAST", "Plane", [100,200,300], 5, "UNKNOWN", 1, false, false, false];
private _samContext = createHashMapFromArray [
    ["missionEpoch", 1], ["commandEpoch", 0], ["side", "WEST"], ["stateRevision", 4],
    ["snapshotServerTime", WA_TestLedgerTime], ["nowServerTime", WA_TestLedgerTime], ["humanOverride", false],
    ["commandOwner", "NATIVE_AI"], ["knownMarkers", []], ["knownTargets", [_samTarget]],
    ["fireAvailability", [["ARTILLERY", false, false, false], ["CRUISE_MISSILE", false, false, false], ["BALLISTIC_MISSILE", false, false, false], ["SAM_INTERCEPT", false, false, false]]]
];
private _samIntent = ["A3UE_AI_INTENT", 1, "sam_req", 1, 0, "WEST", "tactical", 4, WA_TestLedgerTime, WA_TestLedgerTime + 60,
    [["SAM_INTERCEPT_REQUEST", "AIR_1", 2, 30]], "sam-validator-test"];
private _samUnavailable = [_samIntent, _samContext] call A3UE_fnc_aiValidateIntent;
[_samUnavailable#1, "FIRE_RESOURCE_OR_AMMO_UNAVAILABLE", "real validator checks server-owned SAM availability"] call _assertEqual;
(_samContext get "fireAvailability") set [3, ["SAM_INTERCEPT", true, true, true]];
private _samReady = [_samIntent, _samContext] call A3UE_fnc_aiValidateIntent;
[_samReady#1, "VALID_DRY_RUN_PROPOSAL", "real validator permits bounded tactical SAM proposal when capability is reported ready"] call _assertEqual;
private _samStrategic = +_samIntent;
_samStrategic set [6, "strategic"];
private _samWrongTier = [_samStrategic, _samContext] call A3UE_fnc_aiValidateIntent;
[_samWrongTier#1, "ACTION_NOT_ALLOWED_FOR_TIER", "real validator rejects SAM proposal from strategic tier"] call _assertEqual;
missionNamespace setVariable ["A3UE_AI_seenRequestIds", []];
missionNamespace setVariable ["A3UE_AI_acceptedIntents", createHashMapFromArray [["corrupt", createHashMapFromArray [["requestId", "wrong-id"]]]]];
private _afterCorrupt = ["req_after_corrupt"] call _make;
private _afterCorruptResult = _afterCorrupt call A3UE_fnc_aiAcceptIntent;
[_afterCorruptResult#1, "DRY_RUN_ONLY_NOT_DISPATCHED", "corrupt row cleaned before insertion"] call _assertEqual;
private _corruptLookup = ["corrupt"] call A3UE_fnc_aiGetAcceptedIntent;
[_corruptLookup#1, "ACCEPTED_INTENT_NOT_FOUND", "corrupt row removed"] call _assertEqual;
missionNamespace setVariable ["A3UE_AI_seenRequestIds", []];
missionNamespace setVariable ["A3UE_AI_acceptedIntents", createHashMap];
for "_i" from 1 to 128 do {
    private _pairN = [format ["req_%1", _i]] call _make;
    private _resultN = _pairN call A3UE_fnc_aiAcceptIntent;
    if !(_resultN#0) then {throw format ["ledger entry %1 rejected: %2", _i, _resultN#1];};
};
private _pair129 = ["req_129"] call _make;
private _full = _pair129 call A3UE_fnc_aiAcceptIntent;
[_full#1, "ACCEPTED_INTENT_LIMIT_REACHED", "129th row refused"] call _assertEqual;
[count (keys (missionNamespace getVariable "A3UE_AI_acceptedIntents")), 128, "hard row limit"] call _assertEqual;
diag_log "A3UE_ACCEPTED_INTENT_LEDGER_VM_OK";
`;
    const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'a3ue-intent-ledger-'));
    try {
        const input = path.join(temp, 'intent-ledger.sqf');
        fs.writeFileSync(input, script, 'utf8');
        const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', input], {
            cwd: temp, encoding: 'utf8', windowsHide: true, timeout: 30000, maxBuffer: 1024 * 1024,
        });
        const output = (result.stdout || '') + (result.stderr || '');
        assert.equal(result.status, 0, (output.slice(-5000)) || result.error?.message);
        assert.doesNotMatch(output, /\[(ERR|FAT)\]/);
        assert.match(output, /A3UE_ACCEPTED_INTENT_LEDGER_VM_OK/);
    } finally {
        fs.rmSync(temp, { recursive: true, force: true });
    }
});
