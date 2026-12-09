'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cp = require('node:child_process');

const root = path.resolve('a3ue-extender');
const source = fs.readFileSync(path.join(root, 'addons/ai/functions/fn_aiQueueBridgeRequest.sqf'), 'utf8');

test('queued contact evidence is exact, bounded, detached and rejects missing or mismatched rows in SQF-VM', () => {
    const vm = path.resolve('tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
    assert.ok(fs.existsSync(vm), `SQF-VM not found: ${vm}`);
    assert.match(source, /requestBoundContactEvidenceRequestId/);
    assert.match(source, /requestBoundContactEvidence/);
    assert.match(source, /SNAPSHOT_CONTACT_ROWS_MISSING/);
    assert.match(source, /SNAPSHOT_CONTACT_TARGETS_MISMATCH/);

    const vmSource = source
        .replace('if (!isServer) exitWith {["SERVER_ONLY"] call _deny};', 'if (false) exitWith {["SERVER_ONLY"] call _deny};')
        .replace('if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};', 'if (false) exitWith {["REMOTE_CALL_FORBIDDEN"] call _deny};')
        .replace(/\bserverTime\b/g, 'WA_TestNow')
        .replace(/\bworldSize\b/g, 'WA_TestWorldSize')
        .replace(/\bfinite\s+(\([^)]*\)|[A-Za-z_]\w*)/g, '([$1] call WA_TestFinite)')
        .replace(/([A-Za-z_]\w*)\s+regexMatch\s+"[^"]*"/g, '$1 isEqualType ""')
        .replace(/diag_log\s+format\s+\[[\s\S]*?\];/g, 'true;');

    const script = `
WA_TestNow = 100;
WA_TestWorldSize = 1000;
WA_TestFinite = {params ["_value"]; _value isEqualType 0 && {abs _value < 1e99}};
OO_INIDBI = {
    params ["_mode", "_table"];
    {
        params ["_operation", "_args"];
        if (_operation == "write") then { WA_TestWrites = WA_TestWrites + 1; true } else { true }
    }
};
WA_A3UE_fnc_aiQueueBridgeRequest = { ${vmSource} };
private _assertEqual = {params ["_actual", "_expected", "_label"]; if !(_actual isEqualTo _expected) then {throw format ["%1 expected %2 got %3", _label, _expected, _actual];};};
private _make = {
    params [["_mode", "valid"]];
    private _ids = if (_mode == "duplicate") then {["TC_1", "TC_2"]} else {["TC_1"]};
    private _known = if (_mode == "duplicate") then {
        [["WA_A3UE_CONTACT_V3", "TC_1", "EAST", "Tank", [10,20,30], 4, "UNKNOWN", 4, false, false, false], ["WA_A3UE_CONTACT_V3", "TC_2", "EAST", "Tank", [11,21,31], 5, "UNKNOWN", 5, false, false, false]]
    } else {
        [["WA_A3UE_CONTACT_V3", "TC_1", "EAST", "Tank", [10,20,30], 4, "UNKNOWN", 4, false, false, false]]
    };
    private _contacts = if (_mode == "missing") then {[]} else {
        if (_mode == "duplicate") then {
            [["TC_1", "Tank", "EAST", [10,20,30], 4, "UNKNOWN", 4, 99, "group_a"], ["TC_1", "Tank", "EAST", [11,21,31], 5, "UNKNOWN", 5, 99, "group_b"]]
        } else {
            private _position = if (_mode == "mismatchPosition") then {[10,20,31]} else {if (_mode == "badGeometry") then {[10,20]} else {[10,20,30]}};
            private _error = if (_mode == "badError") then {100001} else {if (_mode == "nanError") then {1e99} else {4}};
            private _frame = if (_mode == "badFrame") then {"ASL"} else {"UNKNOWN"};
            private _age = if (_mode == "stale") then {16} else {4};
            [[if (_mode == "mismatch") then {"TC_OTHER"} else {"TC_1"}, "Tank", "EAST", _position, _error, _frame, _age, 99, "group_a"]]
        }
    };
    private _snapshot = ["sampleTime", 100, "targets", _ids apply {[_x]}, "contacts", _contacts];
    private _context = createHashMapFromArray [
        ["missionEpoch", 1], ["commandEpoch", 0], ["side", "WEST"], ["stateRevision", 4],
        ["snapshotServerTime", 100], ["nowServerTime", 100], ["humanOverride", false],
        ["commandOwner", "NATIVE_AI"], ["knownMarkers", []], ["knownTargets", _known],
        ["fireAvailability", [["ARTILLERY", false, false, false], ["CRUISE_MISSILE", false, false, false], ["BALLISTIC_MISSILE", false, false, false], ["SAM_INTERCEPT", false, false, false]]]
    ];
    [_ids, _snapshot, _context]
};
missionNamespace setVariable ["A3UE_AI_protocolEnabled", true];
missionNamespace setVariable ["A3UE_AI_dryRunOnly", true];
missionNamespace setVariable ["A3UE_AI_missionEpoch", 1];
missionNamespace setVariable ["A3UE_AI_sessionId", "session_1"];
missionNamespace setVariable ["A3UE_AI_requestCounter", 0];
missionNamespace setVariable ["A3UE_AI_pendingRequests", createHashMap];
WA_TestWrites = 0;
private _valid = [] call _make;
_valid params ["_validIds", "_validSnapshot", "_validContext"];
private _queued = ["TACTICAL", "WEST", 0, 4, 100, 160, _validSnapshot, _validIds, _validContext] call WA_A3UE_fnc_aiQueueBridgeRequest;
[_queued#0, true, "matching contact evidence queues"] call _assertEqual;
private _requestId = _queued#2;
private _pending = missionNamespace getVariable "A3UE_AI_pendingRequests";
private _storedContext = (_pending get _requestId) get "trustedContext";
[(_storedContext get "requestBoundContactEvidenceRequestId"), _requestId, "evidence bound to generated request ID"] call _assertEqual;
private _storedEvidence = _storedContext get "requestBoundContactEvidence";
[((_storedEvidence#0)#0), "TC_1", "exact target ID stored"] call _assertEqual;
[((_storedEvidence#0)#3), [10,20,30], "full Position3D copied at queue time"] call _assertEqual;
[((_storedEvidence#0)#4), 4, "position error radius copied at queue time"] call _assertEqual;
[((_storedEvidence#0)#5), "UNKNOWN", "position frame copied without conversion"] call _assertEqual;
((_validSnapshot#5)#0) set [3, [900, 900, 900]];
[((_storedContext get "requestBoundContactEvidence")#0#3), [10,20,30], "nested 3D coordinate detached from transport snapshot"] call _assertEqual;
[WA_TestWrites, 1, "valid snapshot written once"] call _assertEqual;

private _missing = call {_valid = ["missing"] call _make; _valid params ["_ids", "_snapshot", "_context"]; ["TACTICAL", "WEST", 0, 4, 100, 160, _snapshot, _ids, _context] call WA_A3UE_fnc_aiQueueBridgeRequest};
[_missing#1, "SNAPSHOT_CONTACT_ROWS_MISMATCH", "missing row refused"] call _assertEqual;
private _mismatch = call {_valid = ["mismatch"] call _make; _valid params ["_ids", "_snapshot", "_context"]; ["TACTICAL", "WEST", 0, 4, 100, 160, _snapshot, _ids, _context] call WA_A3UE_fnc_aiQueueBridgeRequest};
[_mismatch#1, "SNAPSHOT_CONTACT_ROW_INVALID", "nonmatching row ID refused"] call _assertEqual;
private _duplicate = call {_valid = ["duplicate"] call _make; _valid params ["_ids", "_snapshot", "_context"]; ["TACTICAL", "WEST", 0, 4, 100, 160, _snapshot, _ids, _context] call WA_A3UE_fnc_aiQueueBridgeRequest};
[_duplicate#1, "SNAPSHOT_CONTACT_ROW_INVALID", "duplicate contact ID refused"] call _assertEqual;
private _badCases = [
    ["badGeometry", "SNAPSHOT_CONTACT_ROW_INVALID"],
    ["badError", "SNAPSHOT_CONTACT_ROW_INVALID"],
    ["nanError", "SNAPSHOT_VALUE_INVALID"],
    ["badFrame", "SNAPSHOT_CONTACT_ROW_INVALID"],
    ["stale", "SNAPSHOT_CONTACT_ROW_INVALID"],
    ["mismatchPosition", "SNAPSHOT_CONTACT_TRUST_MISMATCH"]
];
{
    _x params ["_mode", "_expectedReason"];
    _valid = [_mode] call _make;
    _valid params ["_ids", "_snapshot", "_context"];
    private _result = ["TACTICAL", "WEST", 0, 4, 100, 160, _snapshot, _ids, _context] call WA_A3UE_fnc_aiQueueBridgeRequest;
    [_result#1, _expectedReason, format ["%1 evidence refused", _mode]] call _assertEqual;
} forEach _badCases;
[WA_TestWrites, 1, "invalid evidence never reaches INIDBI write"] call _assertEqual;
diag_log "A3UE_AI_REQUEST_CONTACT_EVIDENCE_VM_OK";
`;
    const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'a3ue-request-contact-evidence-'));
    try {
        const input = path.join(temp, 'request-contact-evidence.sqf');
        fs.writeFileSync(input, script, 'utf8');
        const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', input], {
            cwd: temp, encoding: 'utf8', windowsHide: true, timeout: 30000, maxBuffer: 1024 * 1024,
        });
        const output = (result.stdout || '') + (result.stderr || '');
        assert.equal(result.status, 0, output.slice(-5000) || result.error?.message);
        assert.doesNotMatch(output, /\[(ERR|FAT)\]/);
        assert.match(output, /A3UE_AI_REQUEST_CONTACT_EVIDENCE_VM_OK/);
    } finally {
        fs.rmSync(temp, { recursive: true, force: true });
    }
});
