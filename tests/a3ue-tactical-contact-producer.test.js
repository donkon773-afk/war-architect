'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cp = require('node:child_process');

const root = path.resolve('a3ue-extender');
const source = name => fs.readFileSync(path.join(root, 'addons/ai/functions', name), 'utf8');
const request = source('fn_aiRequestTacticalContacts.sqf');
const collect = source('fn_aiCollectTacticalContacts.sqf');
const accept = source('fn_aiAcceptTacticalContacts.sqf');
const scheduler = source('fn_aiScheduleTacticalContacts.sqf');
const snapshot = source('fn_aiBuildTacticalSnapshot.sqf');
const validateIntent = source('fn_aiValidateIntent.sqf');
const config = fs.readFileSync(path.join(root, 'addons/ai/config.cpp'), 'utf8');
const contract = fs.readFileSync(path.join(root, 'docs/TACTICAL-CONTACT-PRODUCER-CONTRACT.md'), 'utf8');

test('tactical contact producer is registered, fail-closed, and bounded', () => {
    assert.match(request, /if\s*\(!isServer\)/);
    assert.match(request, /REMOTE_CALL_FORBIDDEN/);
    assert.match(request, /A3UE_AI_protocolEnabled/);
    assert.match(request, /A3UE_AI_dryRunOnly/);
    assert.match(request, /HUMAN_CONTROLLED_GROUP/);
    assert.match(request, /GROUP_OWNER_NOT_REGISTERED_HC/);
    assert.match(request, /hcArray isEqualType \[\] && \{count hcArray <= 64\}/);
    assert.match(request, /if \(_ownerId == 2\) then \{\s*\[_nonce, _group, _epoch\] call A3UE_fnc_aiCollectTacticalContacts;\s*\} else \{\s*\[_nonce, _group, _epoch\] remoteExecCall \["A3UE_fnc_aiCollectTacticalContacts", _ownerId\];\s*\};/s);
    assert.doesNotMatch(request, /HC_CONTACT_AUTH_UNAVAILABLE/);
    assert.match(request, /count\s*\(keys\s*_pending\)\s*>=\s*24/);
    assert.match(request, /expiresAtServerTime/);
    assert.match(request, /_issuedAt\s*\+\s*5/);
    assert.match(request, /random\s+999999/);
    assert.match(request, /count\s*\(keys\s*_cooldowns\)\s*>=\s*256/);
    assert.match(request, /REMOTE_CALL_FORBIDDEN/);

    assert.match(collect, /remoteExecutedOwner\s*!=\s*2/);
    assert.match(collect, /if\s*!\(local\s+_group\)\s+exitWith\s*\{\["GROUP_NOT_OWNED_HERE"\]/);
    assert.doesNotMatch(collect, /groupOwner\s+_group/);
    assert.match(collect, /HUMAN_CONTROLLED_GROUP/);
    assert.match(collect, /private\s*_enemyRecords\s*=\s*_records\s+select/);
    assert.match(collect, /count\s*_enemyRecords\s*>\s*128/);
    assert.match(collect, /_enemyRecords\s+resize\s+128/);
    assert.match(collect, /_x#2\)\s+in\s+_enemySides/);
    assert.match(collect, /forEach\s+_enemyRecords/);
    assert.ok(collect.indexOf("private _enemyRecords") < collect.indexOf("if (count _enemyRecords > 128)"));
    assert.match(collect, /count\s*_contacts\s*>=\s*16/);
    assert.match(collect, /_perceivedPosition\s*=\s*_x#0/);
    assert.match(collect, /_positionErrorMeters\s*=\s*_x#5/);
    assert.match(collect, /count _perceivedPosition == 3/);
    assert.match(collect, /\+_perceivedPosition,\s*_positionErrorMeters,\s*"UNKNOWN"/);
    assert.match(collect, /_knownByGroup\s*=\s*_knowledge#0/);
    assert.match(collect, /_lastSeen\s*=\s*_knowledge#2/);
    assert.match(collect, /private\s*_rawAge\s*=\s*time\s*-\s*_lastSeen/);
    assert.match(collect, /_rawAge\s*>=\s*-_futureClockTolerance/);
    assert.match(collect, /_rawAge\s*<=\s*15/);
    assert.match(collect, /private\s*_age\s*=\s*_rawAge\s+max\s+0/);
    assert.doesNotMatch(collect, /isNil\s*"hcArray"/);
    assert.match(collect, /\[_payload\]\s+remoteExecCall\s+\["A3UE_fnc_aiAcceptTacticalContacts",\s*2\]/);
    assert.match(collect, /tactical contact collector refused reason=%1 owner=%2/);
    assert.match(collect, /diag_tickTime - _lastLoggedAt >= 10/);
    assert.doesNotMatch(collect, /diag_log format .*nonce=%1.*contact/i);
    assert.doesNotMatch(collect, /\bgetPos(?:ATL|ASL)?\s+_target\b/i);
    assert.doesNotMatch(collect, /netId\s+_target\b/i);
    assert.doesNotMatch(collect, /_payload\s*=\s*\[[^\]]*_target\b/i);
    assert.match(collect, /\[_nonce,\s*_epoch,\s*_ownerId,\s*_contacts\]/);

    assert.match(accept, /remoteExecutedOwner/);
    assert.match(accept, /_sender\s*==\s*_expectedOwner/);
    assert.match(accept, /_reportedOwner\s*==\s*_expectedOwner/);
    assert.doesNotMatch(accept, /if\s*\(isRemoteExecuted\)\s*exitWith\s*\{\["REMOTE_CALL_FORBIDDEN"\]/);
    assert.match(accept, /if\s*\(isRemoteExecuted\s*&&\s*\{_sender\s*==\s*2\}\)\s*exitWith\s*\{\["UNEXPECTED_REMOTE_SERVER_RESPONSE"\]/);
    assert.match(accept, /_expectedOwner\s+isEqualType\s+0\s+&&\s*\{_sender\s*==\s*_expectedOwner\}/);
    assert.match(accept, /_pending\s+deleteAt\s+_nonce/);
    assert.match(accept, /GROUP_OWNER_CHANGED/);
    assert.match(accept, /GROUP_LEADER_CHANGED/);
    assert.match(accept, /GROUP_FACTION_CHANGED/);
    assert.match(accept, /HUMAN_OVERRIDE_DETECTED/);
    assert.match(accept, /HC_NO_LONGER_REGISTERED/);
    assert.match(accept, /count\s*_rows\s*<=\s*16/);
    assert.match(accept, /count\s*\(keys\s*_snapshots\)\s*>=\s*32/);
    assert.match(accept, /receivedAtServerTime/);
    assert.match(accept, /_age\s*\+\s*\(serverTime\s*-\s*_issuedAt\)/);
    assert.match(accept, /_positionErrorMeters\s+isEqualType\s+0/);
    assert.match(accept, /count _position3D == 3/);
    assert.match(accept, /_positionFrame\s+isEqualTo\s+"UNKNOWN"/);
    assert.match(accept, /_safeContacts\s+pushBack\s+\[_contactId,\s*_type,\s*_sideLabel,\s*\+_position3D,\s*_positionErrorMeters,\s*_positionFrame,\s*_ageAtReceipt\]/);
    assert.doesNotMatch(accept, /observedAt/);
    assert.match(accept, /_contactCounter\s*>\s*999999/);
    assert.doesNotMatch(accept, /tactical contact response refused/);
    // Redacted, throttled, bounded, server-only refusal diagnostics.
    const refusalLogs = accept.match(/diag_log format \["\[A3UE AI\] tactical contact receiver refused[^\n]*\n/g) || [];
    assert.equal(refusalLogs.length, 1);
    assert.equal(refusalLogs[0].trim(), 'diag_log format ["[A3UE AI] tactical contact receiver refused reason=%1 owner=%2", _reason, _owner];');
    assert.match(accept, /if \(isServer && \{_reason isEqualType ""\}\) then \{/);
    assert.match(accept, /private _owner = if \(isRemoteExecuted\) then \{remoteExecutedOwner\} else \{2\};/);
    assert.match(accept, /_now - _lastLoggedAt >= 10/);
    assert.match(accept, /count \(keys _ledger\) >= 64/);
    assert.match(accept, /count \(keys _ledger\) < 64/);
    assert.ok(accept.indexOf('A3UE_AI_tacticalRefusalLog') < accept.indexOf('if (!isServer) exitWith'));
    assert.ok(accept.indexOf('tactical contact receiver refused') < accept.indexOf('if (!isServer) exitWith'));
    // The nonce is consumed exactly once, after sender authorization, as before.
    assert.equal((accept.match(/_pending deleteAt _nonce/g) || []).length, 2);
    assert.ok(accept.indexOf('// Consume the matching nonce') > accept.indexOf('UNEXPECTED_REMOTE_SERVER_RESPONSE'));
    // No sensitive value may reach any refusal-log format line.
    const denyBlock = accept.slice(accept.indexOf('private _deny = {'), accept.indexOf('if (!isServer) exitWith'));
    assert.doesNotMatch(denyBlock, /_nonce|_payload|_rows|_group|_target|_position|getPlayerUID|\bname\b|_reportedOwner/);
    assert.doesNotMatch(accept, /\bgetPos\w*\s+_target\b|netId\s+_target\b/i);
    assert.doesNotMatch(snapshot, /\bgetPos\w*\s+_target\b|netId\s+_target\b/i);

    assert.match(scheduler, /REMOTE_CALL_FORBIDDEN/);
    assert.match(scheduler, /A3UE_fnc_aiRequestTacticalContacts/);
    assert.match(scheduler, /A3UE_fnc_aiBuildTacticalSnapshot/);
    assert.match(scheduler, /_groups\s+resize\s+4096/);
    assert.match(scheduler, /_sentRequests\s*>=\s*3/);
    assert.match(scheduler, /if\s*\(_side\s*!=\s*_requestedSide\)/);
    assert.match(scheduler, /if\s*\(_snapshotResult#0\)\s*then/);
    assert.match(scheduler, /private _otherFaction = if \(_nextFaction == "OCCUPANTS"\)/);
    const snapshotBranches = scheduler.match(/if \(_snapshotResult#0\) then \{([\s\S]*?)\} else \{([\s\S]*?)\};/);
    assert.ok(snapshotBranches);
    assert.match(scheduler.slice(0, snapshotBranches.index), /missionNamespace setVariable \["A3UE_AI_nextTacticalFaction", _otherFaction\];/);
    assert.match(snapshot, /receivedAtServerTime/);
    assert.match(snapshot, /_ageAtReceipt\s*\+\s*_elapsedToSnapshot/);
    assert.match(snapshot, /private\s*_snapshotAt\s*=\s*floor\s+serverTime;/);
    assert.match(snapshot, /transport normalizes envelope times to integer mission seconds/i);
    assert.match(snapshot, /_elapsedToSnapshot\s*=\s*\(_snapshotAt\s*-\s*_receivedAt\)\s+max\s+0/);
    assert.match(snapshot, /count\s+_targets\s*>=\s*32/);
    assert.match(snapshot, /private\s*_duplicateIndex\s*=\s*_rows\s+findIf/);
    assert.match(snapshot, /distance2D _position3D\)\s*<=\s*30/);
    assert.match(snapshot, /_existingRow\s+set\s+\[4,\s*_positionErrorMeters\]/);
    assert.match(snapshot, /\["WA_A3UE_CONTACT_V3",\s*_contactId,\s*_contactSide,\s*_className,\s*\+_position3D,\s*_positionErrorMeters,\s*_positionFrame,\s*_ageAtSnapshot/);
    assert.match(snapshot, /_existingTarget\s+set\s+\[7,\s*_ageAtSnapshot\]/);
    assert.match(snapshot, /"contacts",\s*_rows/);
    assert.match(snapshot, /"schema",\s*"WA_A3UE_TACTICAL_V2"/);
    assert.doesNotMatch(snapshot, /private\s+_targetRow\s*=\s*\[[^\]]*_snapshotAt/);
    assert.match(snapshot, /"targets",\s*_targets\s+apply\s*\{\[_x\]\}/);
    assert.match(snapshot, /_rows\s+pushBack/);
    assert.match(validateIntent, /"WA_A3UE_CONTACT_V3"/);
    assert.match(validateIntent, /\(_x#7\)\s*<=\s*15/);
    assert.match(validateIntent, /_targetAgeAtNow\s*=\s*_ageAtSnapshot\s*\+\s*\(_now\s*-\s*_snapshotAt\)/);
    assert.match(validateIntent, /_knownTargets\s+findIf\s*\{\(_x#1\)\s*==\s*_targetId\}/);
    assert.match(validateIntent, /private\s+_targetId\s*=\s*_x#1;/);
    assert.doesNotMatch(validateIntent, /_snapshotAt\s*-\s*_observedAt/);
    assert.match(validateIntent, /_knownAsContact/);
    assert.match(config, /class\s+A3UE_fnc_aiCollectTacticalContacts\s*\{\s*allowedTargets\s*=\s*1;\s*jip\s*=\s*0;/);
    assert.match(config, /class\s+A3UE_fnc_aiAcceptTacticalContacts\s*\{\s*allowedTargets\s*=\s*2;\s*jip\s*=\s*0;/);
    assert.match(contract, /does not query the target's true position/i);
    assert.match(contract, /positionFrame.*UNKNOWN/i);
    assert.match(contract, /not a probability/i);
    assert.match(contract, /must never be represented as observation time/i);
    assert.match(contract, /bounded server scheduler/i);
    assert.match(contract, /mode=2/i);
});

test('HC contact receiver authorizes only the nonce-bound remote owner in SQF-VM', () => {
    const vm = path.resolve('tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
    assert.ok(fs.existsSync(vm), `SQF-VM not found: ${vm}`);

    // Execute the production sender authorization block with only Arma's
    // remote-execution globals supplied by the harness. This covers the HC
    // response path that the old blanket remote-call guard rejected.
    const gateStart = accept.indexOf('private _expectedOwner = _context getOrDefault');
    const gateEnd = accept.indexOf('// Consume the matching nonce', gateStart);
    assert.ok(gateStart >= 0 && gateEnd > gateStart, 'sender authorization block not found');
    const senderGate = accept.slice(gateStart, gateEnd)
        // SQF-VM has no getOrDefault yet; HashMap `get` is equivalent here
        // because the harness always supplies the owner key.
        .replace('_context getOrDefault ["ownerId", -1]', '_context get "ownerId"')
        // Network execution context is supplied by the test harness.
        .replace(/\bisRemoteExecuted\b/g, '_isRemoteExecuted')
        .replace(/\bremoteExecutedOwner\b/g, '_remoteExecutedOwner');
    const script = `
private _assertEqual = {
    params ["_actual", "_expected", "_label"];
    if !(_actual isEqualTo _expected) then {throw format ["%1 expected %2 got %3", _label, _expected, _actual];};
};
private _deny = {params ["_reason"]; [false, _reason]};
private _senderCheck = {
${senderGate}
    [true, "SENDER_AUTHORIZED"]
};

private _isRemoteExecuted = true;
private _remoteExecutedOwner = 4;
private _context = createHashMapFromArray [["ownerId", 4]];
private _reportedOwner = 4;
private _hc = call _senderCheck;
[_hc, [true, "SENDER_AUTHORIZED"], "registered HC response accepted"] call _assertEqual;

_remoteExecutedOwner = 5;
private _spoof = call _senderCheck;
[_spoof, [false, "SENDER_OWNER_MISMATCH"], "other owner refused"] call _assertEqual;

_remoteExecutedOwner = 2;
_reportedOwner = 2;
_context set ["ownerId", 2];
private _serverRemote = call _senderCheck;
[_serverRemote, [false, "UNEXPECTED_REMOTE_SERVER_RESPONSE"], "remote server owner refused"] call _assertEqual;

_isRemoteExecuted = false;
_remoteExecutedOwner = 2;
private _localServer = call _senderCheck;
[_localServer, [true, "SENDER_AUTHORIZED"], "local server response accepted"] call _assertEqual;
diag_log "A3UE_HC_CONTACT_SENDER_GATE_VM_OK";
`;
    const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'a3ue-contact-sender-'));
    try {
        const input = path.join(temp, 'contact-sender.sqf');
        fs.writeFileSync(input, script, 'utf8');
        const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', input], {
            cwd: temp, encoding: 'utf8', windowsHide: true, timeout: 20000, maxBuffer: 1024 * 1024,
        });
        const output = (result.stdout || '') + (result.stderr || '');
        assert.equal(result.status, 0, output || result.error?.message);
        assert.doesNotMatch(output, /\[(ERR|FAT)\]/);
        assert.match(output, /A3UE_HC_CONTACT_SENDER_GATE_VM_OK/);
    } finally {
        fs.rmSync(temp, { recursive: true, force: true });
    }
});

test('V3 trusted contact age, geometry shape and non-fire behavior run in SQF-VM', () => {
    const vm = path.resolve('tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
    assert.ok(fs.existsSync(vm), `SQF-VM not found: ${vm}`);

    // SQF-VM does not model Arma server/network state or finite. Keep the
    // validator body unchanged apart from those environment-only predicates.
    const vmValidator = validateIntent
        .replace('if (!isServer) exitWith {["SERVER_ONLY"] call _reject};', 'if (false) exitWith {["SERVER_ONLY"] call _reject};')
        .replace('if (isRemoteExecuted) exitWith {["REMOTE_CALL_FORBIDDEN"] call _reject};', 'if (false) exitWith {["REMOTE_CALL_FORBIDDEN"] call _reject};')
        .replace(/\bfinite\s+(\([^)]*\)|[A-Za-z_]\w*)/g, '([$1] call WA_TestFinite)');

    const script = `
WA_A3UE_fnc_aiValidateIntent = {
${vmValidator}
};
WA_TestFinite = {params ["_value"]; _value isEqualType 0 && {abs _value < 1e99}};
private _assertEqual = {
    params ["_actual", "_expected", "_label"];
    if !(_actual isEqualTo _expected) then {throw format ["%1 expected %2 got %3", _label, _expected, _actual];};
};
private _makeContext = {
    params [["_age", 0], ["_now", 100], ["_targets", []]];
    private _known = if (_targets isEqualTo []) then {
        [["WA_A3UE_CONTACT_V3", "TC_1", "EAST", "Tank", [100,200,30], 12, "UNKNOWN", _age, false, false, false]]
    } else {_targets};
    createHashMapFromArray [
        ["missionEpoch", 1], ["commandEpoch", 0], ["side", "WEST"], ["stateRevision", 4],
        ["snapshotServerTime", 100], ["nowServerTime", _now], ["humanOverride", false],
        ["commandOwner", "NATIVE_AI"], ["knownMarkers", []], ["knownTargets", _known],
        ["fireAvailability", [["ARTILLERY", true, true, true], ["CRUISE_MISSILE", false, false, false], ["BALLISTIC_MISSILE", false, false, false], ["SAM_INTERCEPT", false, false, false]]]
    ]
};
private _intent = ["A3UE_AI_INTENT", 1, "request-1", 1, 0, "WEST", "tactical", 4, 100, 160,
    [["ARTILLERY_REQUEST", "TC_1", 1, 59]], "bounded contact test"];
private _valid = [_intent, [0,100] call _makeContext] call WA_A3UE_fnc_aiValidateIntent;
[_valid#1, "VALID_DRY_RUN_PROPOSAL", "zero-age contact"] call _assertEqual;
private _validAtLimit = [_intent, [15,100] call _makeContext] call WA_A3UE_fnc_aiValidateIntent;
[_validAtLimit#1, "VALID_DRY_RUN_PROPOSAL", "15-second contact at snapshot"] call _assertEqual;
private _staleAfterDelay = [_intent, [15,101] call _makeContext] call WA_A3UE_fnc_aiValidateIntent;
[_staleAfterDelay#1, "FIRE_TARGET_STALE", "15-second contact after snapshot delay"] call _assertEqual;
private _freshAfterDelay = [_intent, [14,101] call _makeContext] call WA_A3UE_fnc_aiValidateIntent;
[_freshAfterDelay#1, "VALID_DRY_RUN_PROPOSAL", "14-second contact after one second"] call _assertEqual;
private _malformed = [_intent, [-0.1,100] call _makeContext] call WA_A3UE_fnc_aiValidateIntent;
[_malformed#1, "BAD_TRUSTED_TARGET_LIST", "negative age rejected"] call _assertEqual;
private _tooOld = [_intent, [16,100] call _makeContext] call WA_A3UE_fnc_aiValidateIntent;
[_tooOld#1, "BAD_TRUSTED_TARGET_LIST", "age above 15 rejected"] call _assertEqual;
private _badSchemaContext = [0,100,[["WA_A3UE_CONTACT_V2","TC_1","EAST","Tank",[100,200,30],12,"UNKNOWN",0,false,false,false]]] call _makeContext;
private _badSchema = [_intent, _badSchemaContext] call WA_A3UE_fnc_aiValidateIntent;
[_badSchema#1, "BAD_TRUSTED_TARGET_LIST", "unknown schema rejected"] call _assertEqual;
private _badFrameContext = [0,100,[["WA_A3UE_CONTACT_V3","TC_1","EAST","Tank",[100,200,30],12,"ASL",0,false,false,false]]] call _makeContext;
private _badFrame = [_intent, _badFrameContext] call WA_A3UE_fnc_aiValidateIntent;
[_badFrame#1, "BAD_TRUSTED_TARGET_LIST", "unverified frame is not promoted"] call _assertEqual;
private _badErrorContext = [0,100,[["WA_A3UE_CONTACT_V3","TC_1","EAST","Tank",[100,200,30],100001,"UNKNOWN",0,false,false,false]]] call _makeContext;
private _badError = [_intent, _badErrorContext] call WA_A3UE_fnc_aiValidateIntent;
[_badError#1, "BAD_TRUSTED_TARGET_LIST", "error radius above bounded range rejected"] call _assertEqual;
private _nonFiniteContext = [0,100,[["WA_A3UE_CONTACT_V3","TC_1","EAST","Tank",[100,200,30],1e99,"UNKNOWN",0,false,false,false]]] call _makeContext;
private _nonFinite = [_intent, _nonFiniteContext] call WA_A3UE_fnc_aiValidateIntent;
[_nonFinite#1, "BAD_TRUSTED_TARGET_LIST", "non-finite test sentinel refused"] call _assertEqual;
private _badGeometryContext = [0,100,[["WA_A3UE_CONTACT_V3","TC_1","EAST","Tank",[100,200],12,"UNKNOWN",0,false,false,false]]] call _makeContext;
private _badGeometry = [_intent, _badGeometryContext] call WA_A3UE_fnc_aiValidateIntent;
[_badGeometry#1, "BAD_TRUSTED_TARGET_LIST", "incomplete Position3D rejected"] call _assertEqual;
private _twoContacts = [0,100,[
    ["WA_A3UE_CONTACT_V3","TC_1","EAST","Tank",[100,200,30],12,"UNKNOWN",0,false,false,false],
    ["WA_A3UE_CONTACT_V3","TC_2","EAST","Tank",[110,220,35],8,"UNKNOWN",1,false,false,false]
]] call _makeContext;
private _noFalseDuplicate = [_intent, _twoContacts] call WA_A3UE_fnc_aiValidateIntent;
[_noFalseDuplicate#1, "VALID_DRY_RUN_PROPOSAL", "different contact ids remain distinct"] call _assertEqual;
private _nonFireIntent = ["A3UE_AI_INTENT", 1, "request-1", 1, 0, "WEST", "tactical", 4, 100, 160,
    [["PRIORITIZE_MARKER", "TC_1", 1, 59]], "non-fire action remains valid"];
private _nonFire = [_nonFireIntent, [0,100] call _makeContext] call WA_A3UE_fnc_aiValidateIntent;
[_nonFire#1, "VALID_DRY_RUN_PROPOSAL", "non-fire proposal remains accepted with UNKNOWN frame"] call _assertEqual;
diag_log "A3UE_TACTICAL_CONTACT_AGE_VM_OK";
`;
    const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'a3ue-contact-age-'));
    try {
        const input = path.join(temp, 'contact-age.sqf');
        fs.writeFileSync(input, script, 'utf8');
        const result = cp.spawnSync(vm, ['-a', '--suppress-welcome', '--input-sqf', input], {
            cwd: temp, encoding: 'utf8', windowsHide: true, timeout: 20000, maxBuffer: 1024 * 1024,
        });
        const output = (result.stdout || '') + (result.stderr || '');
        assert.equal(result.status, 0, output || result.error?.message);
        assert.doesNotMatch(output, /\[(ERR|FAT)\]/);
        assert.match(output, /A3UE_TACTICAL_CONTACT_AGE_VM_OK/);
    } finally {
        fs.rmSync(temp, { recursive: true, force: true });
    }
});
