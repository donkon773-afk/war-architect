'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cp = require('node:child_process');

const source = fs.readFileSync(path.resolve('a3ue-extender/addons/integration/functions/fn_planAcceptedIntentFireDryRun.sqf'), 'utf8');
const directSource = fs.readFileSync(path.resolve('a3ue-extender/addons/integration/functions/fn_planIntentFireDryRun.sqf'), 'utf8');
const validatorSource = fs.readFileSync(path.resolve('a3ue-extender/addons/ai/functions/fn_aiValidateIntent.sqf'), 'utf8');
const config = fs.readFileSync(path.resolve('a3ue-extender/addons/integration/config.cpp'), 'utf8');
const manifest = JSON.parse(fs.readFileSync(path.resolve('a3ue-extender/integration-manifest.json'), 'utf8'));
const verifier = fs.readFileSync(path.resolve('tools/verify-a3ue-candidate.js'), 'utf8');

test('accepted-intent fires adapter is registered, ledger-backed and has no dispatch path', () => {
    assert.match(config, /class\s+planAcceptedIntentFireDryRun\s*\{\s*\};/);
    assert.ok(manifest.modules.find(module => module.id === 'integration').cfgFunctions.classes.includes('planAcceptedIntentFireDryRun'));
    assert.match(verifier, /functions\/fn_planAcceptedIntentFireDryRun\.sqf'.*functions\/fn_planAcceptedIntentFireDryRun\.sqfc/);
    assert.match(source, /A3UE_fnc_aiGetAcceptedIntent/);
    assert.match(source, /ACCEPTED_INTENT_DRY_RUN/);
    assert.match(source, /WA_A3UE_Integration_fnc_planIntentFireDryRun/);
    assert.match(directSource, /requestBoundContactEvidenceRequestId/);
    assert.match(directSource, /TARGET_POSITION_FRAME_UNVERIFIED/);
    assert.doesNotMatch(directSource, /_fireSnapshot\s+getOrDefault\s+\["targetRecords"/);
    assert.doesNotMatch(directSource, /_fireSnapshot\s+getOrDefault\s+\["noFireZonesComplete"/);
    assert.doesNotMatch(directSource, /WA_A3UE_Fires_fnc_planFireTask/);
    assert.doesNotMatch(source + directSource, /\bremoteExec\b|A3A_fnc_scheduler|fireAtTarget|doArtilleryFire|createVehicle/i);
});

test('accepted-intent fire classification stays aligned with the AI validator', () => {
    const validatorMatch = validatorSource.match(/private\s+_fireActions\s*=\s*\[([^\]]*)\]/);
    const adapterMatch = directSource.match(/private\s+_fireActions\s*=\s*_actions\s+select\s*\{\(_x\s*#\s*0\)\s+in\s+\[([^\]]*)\]/);
    assert.ok(validatorMatch, 'AI validator fire action list missing');
    assert.ok(adapterMatch, 'accepted-intent fire adapter action filter missing');
    const actions = value => [...value.matchAll(/"([A-Z_]+)"/g)].map(match => match[1]);
    assert.deepEqual(actions(adapterMatch[1]).sort(), actions(validatorMatch[1]).sort(), 'AI and fire adapter action sets must match');
});

test('V3 request-bound evidence must match the ledger target; UNKNOWN frame fails closed without ASL/safety', () => {
    const vm = path.resolve('tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
    assert.ok(fs.existsSync(vm), `SQF-VM not found: ${vm}`);
    const vmAccepted = source
        .replace('if (!isServer) exitWith {["SERVER_ONLY"] call _deny};', 'if (false) exitWith {["SERVER_ONLY"] call _deny};')
        .replace('if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};', 'if (false) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};');
    const vmDirect = directSource
        .replace(/\bfinite\s+(\([^)]*\)|[A-Za-z_]\w*)/g, 'true')
        .replace(/\bworldSize\b/g, 'WA_TestWorldSize')
        .replace(/_className\s+regexMatch\s+"\^\[A-Za-z0-9_\]\{1,64\}\$"/g, '_className isEqualType ""');

    const script = `
WA_TestPlanCalls = 0;
WA_TestWorldSize = 1000;
A3UE_fnc_aiValidateIntent = {
    params ["_intent", "_context"];
    [true, "VALID", _intent]
};
private _makeAccepted = {
    params ["_id", ["_evidenceMode", "valid"]];
    private _isSam = (_id select [0, 4]) == "sam_";
    private _fireAction = if (_isSam) then {"SAM_INTERCEPT_REQUEST"} else {"ARTILLERY_REQUEST"};
    private _intent = ["A3UE_AI_INTENT", 1, _id, 1, 0, "WEST", "tactical", 4, 100, 160,
        [[_fireAction, "TC_1", 1, 59]], "request-bound contact test"];
    private _evidence = [["TC_1", "Tank", "EAST", [10,20,30], 4, "UNKNOWN", 4, 99, "group_a"]];
    if (_evidenceMode == "tamperedPosition") then {_evidence set [0, ["TC_1", "Tank", "EAST", [11,20,30], 4, "UNKNOWN", 4, 99, "group_a"]];};
    if (_evidenceMode == "tamperedError") then {_evidence set [0, ["TC_1", "Tank", "EAST", [10,20,30], 5, "UNKNOWN", 4, 99, "group_a"]];};
    if (_evidenceMode == "tamperedFrame") then {_evidence set [0, ["TC_1", "Tank", "EAST", [10,20,30], 4, "ASL", 4, 99, "group_a"]];};
    if (_evidenceMode == "tamperedClass") then {_evidence set [0, ["TC_1", "Truck", "EAST", [10,20,30], 4, "UNKNOWN", 4, 99, "group_a"]];};
    private _context = createHashMapFromArray [
        ["knownTargets", [["WA_A3UE_CONTACT_V3", "TC_1", "EAST", "Tank", [10,20,30], 4, "UNKNOWN", 4, false, false, false]]],
        ["nowServerTime", 101],
        ["requestBoundContactEvidenceRequestId", if (_evidenceMode == "wrongRequest") then {"other_req"} else {_id}],
        ["requestBoundContactEvidence", if (_evidenceMode == "missing") then {[]} else {
            if (_evidenceMode == "tampered") then {[["TC_OTHER", "Tank", "EAST", [10,20,30], 4, "UNKNOWN", 4, 99, "group_a"]]} else {_evidence}
        }]
    ];
    createHashMapFromArray [["requestId", _id], ["intent", _intent], ["trustedContext", _context]]
};
A3UE_fnc_aiGetAcceptedIntent = {
    params ["_id"];
    if (_id == "missing") exitWith {[false, "ACCEPTED_INTENT_NOT_FOUND", createHashMap]};
    private _mode = switch (_id) do {case "tampered": {"tampered"}; case "tamperedPosition": {"tamperedPosition"}; case "tamperedError": {"tamperedError"}; case "tamperedFrame": {"tamperedFrame"}; case "tamperedClass": {"tamperedClass"}; case "missingEvidence": {"missing"}; case "wrongRequest": {"wrongRequest"}; case "sam_tamperedPosition": {"tamperedPosition"}; case "sam_missingEvidence": {"missing"}; case "sam_wrongRequest": {"wrongRequest"}; default {"valid"};};
    [true, "ACCEPTED_INTENT_DRY_RUN", call {[_id, _mode] call _makeAccepted}]
};
WA_A3UE_Integration_fnc_planIntentFireDryRun = { ${vmDirect} };
WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun = { ${vmAccepted} };
private _assertEqual = {params ["_actual", "_expected", "_label"]; if !(_actual isEqualTo _expected) then {throw format ["%1 expected %2 got %3", _label, _expected, _actual];};};
private _snapshot = createHashMapFromArray [
    ["authoritativeServer", true], ["missionEpoch", "1"], ["now", 101], ["aiSnapshotMaxAgeSeconds", 10],
    ["targetRecords", [createHashMapFromArray [["recordId", "TC_1"], ["positionASL", [700,800,0]], ["confidence", 1]]]],
    ["noFireZones", []], ["noFireZonesComplete", true], ["noFireZonesMeasuredAt", 101]
];
private _policy = createHashMapFromArray [["ARTILLERY", createHashMap]];
private _result = ["req_42", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_result#0, false, "UNKNOWN-frame evidence is not fire-plannable"] call _assertEqual;
[_result#1, "TARGET_POSITION_FRAME_UNVERIFIED", "caller-supplied ASL and complete-zone claims ignored"] call _assertEqual;
[(_result#2#0#3), "TARGET_POSITION_FRAME_UNVERIFIED", "target rejection recorded"] call _assertEqual;
[((_result#2#0#4) get "positionFrame"), "UNKNOWN", "unknown position frame remains explicit"] call _assertEqual;
[((_result#2#0#4) get "positionErrorMeters"), "PRESERVED_NOT_PROBABILITY", "error radius is not converted to confidence"] call _assertEqual;
[((_result#2#0#4) get "fireSafetyData"), "UNAVAILABLE", "missing trusted no-fire data is reported"] call _assertEqual;
[WA_TestPlanCalls, 0, "fires planner never receives caller coordinates"] call _assertEqual;

private _samResult = ["sam_req", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_samResult#0, false, "SAM proposal enters fire safety validation"] call _assertEqual;
[_samResult#1, "TARGET_POSITION_FRAME_UNVERIFIED", "SAM proposal fails closed on unknown target frame"] call _assertEqual;
[_samResult#2#0#0, "SAM_INTERCEPT_REQUEST", "SAM rejection is recorded against its accepted action"] call _assertEqual;
[_samResult#2#0#1, "TC_1", "SAM rejection remains bound to the accepted target"] call _assertEqual;
[((_samResult#2#0#4) get "requestId"), "sam_req", "SAM evidence records the exact accepted request ID"] call _assertEqual;
[((_samResult#2#0#4) get "targetId"), "TC_1", "SAM evidence records the exact accepted target ID"] call _assertEqual;
[((_samResult#2#0#4) get "positionFrame"), "UNKNOWN", "SAM target frame remains unverified"] call _assertEqual;
[((_samResult#2#0#5) get "wouldFire"), false, "SAM dry-run cannot dispatch fire"] call _assertEqual;

private _samTampered = ["sam_tamperedPosition", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_samTampered#1, "REQUEST_BOUND_CONTACT_TARGET_MISMATCH", "SAM contact substitution is rejected"] call _assertEqual;
private _samMissingEvidence = ["sam_missingEvidence", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_samMissingEvidence#1, "REQUEST_BOUND_CONTACT_EVIDENCE_MISSING", "SAM without source evidence is rejected"] call _assertEqual;
private _samWrongRequest = ["sam_wrongRequest", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_samWrongRequest#1, "REQUEST_BOUND_CONTACT_EVIDENCE_REQUEST_MISMATCH", "SAM evidence from another request is rejected"] call _assertEqual;

private _tampered = ["tampered", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_tampered#1, "REQUEST_BOUND_CONTACT_TARGET_MISMATCH", "tampered source target ID refused"] call _assertEqual;
private _tamperedPosition = ["tamperedPosition", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_tamperedPosition#1, "REQUEST_BOUND_CONTACT_TARGET_MISMATCH", "position substitution refused"] call _assertEqual;
private _tamperedError = ["tamperedError", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_tamperedError#1, "REQUEST_BOUND_CONTACT_TARGET_MISMATCH", "error-radius substitution refused"] call _assertEqual;
private _tamperedFrame = ["tamperedFrame", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_tamperedFrame#1, "REQUEST_BOUND_CONTACT_TARGET_MISMATCH", "frame substitution refused"] call _assertEqual;
private _tamperedClass = ["tamperedClass", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_tamperedClass#1, "REQUEST_BOUND_CONTACT_TARGET_MISMATCH", "class substitution refused"] call _assertEqual;
private _missingEvidence = ["missingEvidence", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_missingEvidence#1, "REQUEST_BOUND_CONTACT_EVIDENCE_MISSING", "missing source evidence refused"] call _assertEqual;
private _wrongRequest = ["wrongRequest", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_wrongRequest#1, "REQUEST_BOUND_CONTACT_EVIDENCE_REQUEST_MISMATCH", "evidence from another request refused"] call _assertEqual;
private _missing = ["missing", _snapshot, _policy] call WA_A3UE_Integration_fnc_planAcceptedIntentFireDryRun;
[_missing#1, "ACCEPTED_INTENT_NOT_FOUND", "unknown ledger request refused"] call _assertEqual;
[WA_TestPlanCalls, 0, "no invalid or unsupported evidence reached planner"] call _assertEqual;
diag_log "A3UE_INTENT_FIRE_LEDGER_VM_OK";
`;
    const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'a3ue-intent-fire-ledger-'));
    try {
        const input = path.join(temp, 'intent-fire-ledger.sqf');
        fs.writeFileSync(input, script, 'utf8');
        const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', input], {
            cwd: temp, encoding: 'utf8', windowsHide: true, timeout: 30000, maxBuffer: 1024 * 1024,
        });
        const output = (result.stdout || '') + (result.stderr || '');
        assert.equal(result.status, 0, output.slice(-5000) || result.error?.message);
        assert.doesNotMatch(output, /\[(ERR|FAT)\]/);
        assert.match(output, /A3UE_INTENT_FIRE_LEDGER_VM_OK/);
    } finally {
        fs.rmSync(temp, { recursive: true, force: true });
    }
});
