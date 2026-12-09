"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const cp = require("node:child_process");

const root = path.resolve(__dirname, "..");
const ai = path.join(root, "a3ue-extender", "addons", "ai");
const fn = name => fs.readFileSync(path.join(ai, "functions", name), "utf8");
const vm = path.join(root, "tools", "vendor", "sqfvm-2026.04.03", "runtime", "sqfvm_windows_x64", "sqfvm.exe");

test("counterattack runner and ACK are registered behind explicit server/token gates", () => {
  const config = fs.readFileSync(path.join(ai, "config.cpp"), "utf8");
  const manifest = JSON.parse(fs.readFileSync(path.join(root, "a3ue-extender", "integration-manifest.json"), "utf8"));
  const aiManifest = manifest.modules.find(module => module.id === "ai");
  for (const name of ["aiDispatchCounterAttack", "aiRunCounterAttack", "aiCounterAttackAck", "aiRollbackCounterAttack", "aiTrimCounterAttackHistory", "aiTrimCounterAttackRunnerLedger"]) {
    assert.match(config, new RegExp(`class ${name}\\s*\\{\\s*\\};`));
    assert.ok(aiManifest.cfgFunctions.classes.includes(name));
    assert.match(fs.readFileSync(path.join(ai, "functions", `fn_${name}.sqf`), "utf8"), /\b/);
  }
  assert.match(config, /class A3UE_fnc_aiRunCounterAttack\s*\{\s*allowedTargets\s*=\s*0;\s*jip\s*=\s*0;/);
  assert.match(config, /class A3UE_fnc_aiCounterAttackAck\s*\{\s*allowedTargets\s*=\s*2;\s*jip\s*=\s*0;/);
  assert.match(fn("fn_aiRuntimeInit.sqf"), /A3UE_AI_counterAttackDispatchEnabled", false/);
  assert.match(fn("fn_aiRuntimeInit.sqf"), /A3UE_AI_dryRunOnly", true/);
  const runner = fn("fn_aiRunCounterAttack.sqf");
  assert.ok(runner.indexOf("remoteExecutedOwner == 2") < runner.indexOf("A3A_fnc_singleAttack"));
  assert.match(runner, /serverTime >= _deadline/);
  assert.match(runner, /A3UE_fnc_aiTrimCounterAttackRunnerLedger/);
  assert.doesNotMatch(`${runner}\n${fn("fn_aiCounterAttackAck.sqf")}`, /diag_log[^;]*_capabilityToken/s);
  assert.match(fn("fn_aiCounterAttackAck.sqf"), /remoteExecutedOwner/);
  assert.match(fn("fn_aiCounterAttackAck.sqf"), /HANDLER_SPAWNED/);
  assert.match(fn("fn_aiCounterAttackAck.sqf"), /NATIVE_RETURNED/);
  assert.match(fn("fn_aiDispatchCounterAttack.sqf"), /HANDOFF_PENDING_ACK/);
  assert.match(fn("fn_aiDispatchCounterAttack.sqf"), /A3UE_fnc_aiRunCounterAttack/);
  assert.doesNotMatch(fn("fn_aiDispatchCounterAttack.sqf"), /A3UE_AI_seenRequestIds/);
  assert.match(fn("fn_aiDispatchCounterAttack.sqf"), /counterAttackDispatchClaimed/);
  assert.match(fn("fn_aiDispatchCounterAttack.sqf"), /ACCEPTED_DISPATCH_INTENT_REQUIRED/);
  const upstreamRemote = fs.readFileSync(path.join(process.env.LOCALAPPDATA, "Temp", "AW_A3AU_v12.0.3", "A3A", "addons", "maps", "MissionDescription", "CfgRemoteExec.hpp"), "utf8");
  assert.match(upstreamRemote, /class Functions\s*\{[\s\S]*?mode\s*=\s*2/);
});

test("SQF-VM startup diagnostic reports default OFF and does not hide an enabled counterattack setting", t => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const runtime = fn("fn_aiRuntimeInit.sqf");
  const spawnAt = runtime.indexOf("\n[] spawn {");
  assert.ok(spawnAt > 0, "runtime init must start the transport poller after the startup diagnostic");
  const init = runtime.slice(0, spawnAt)
    .replace(/\bisServer\b/g, "WA_TestIsServer")
    .replace(/\bisRemoteExecuted\b/g, "WA_TestRemote");
  const cases = [
    { label: "CBA default", cba: true, proposals: "false", dispatch: "false", expected: "modelProposals=OFF nativeCounterattackDispatch=OFF firePlannerMode=DRY_RUN_ONLY" },
    { label: "operator opt-in", cba: true, proposals: "true", dispatch: "true", expected: "modelProposals=ON nativeCounterattackDispatch=ON firePlannerMode=DRY_RUN_ONLY" },
    { label: "CBA unavailable", cba: false, proposals: "true", dispatch: "true", expected: "modelProposals=OFF nativeCounterattackDispatch=OFF firePlannerMode=DRY_RUN_ONLY" },
  ];
  for (const scenario of cases) {
    const script = `
WA_TestIsServer=true; WA_TestRemote=false;
${scenario.cba ? "CBA_fnc_addSetting={true};" : ""}
missionNamespace setVariable ["A3UE_AI_modelProposalsEnabled",${scenario.proposals}];
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchEnabled",${scenario.dispatch}];
A3UE_TestRuntimeInit={${init}};
call A3UE_TestRuntimeInit;
diag_log "RUNTIME_INIT_DIAGNOSTIC_TEST_DONE";
`;
    const testFile = path.join(os.tmpdir(), `a3ue-runtime-init-diagnostic-${process.pid}.sqf`);
    try {
      fs.writeFileSync(testFile, script, "utf8");
      const result = cp.spawnSync(vm, ["-a", "--suppress-welcome", "--input-sqf", testFile], {
        cwd: root, encoding: "utf8", windowsHide: true, timeout: 15000,
      });
      const output = result.stdout + result.stderr;
      assert.equal(result.status, 0, `${scenario.label}: ${output}`);
      assert.doesNotMatch(output, /\[(ERR|FAT)\]/, scenario.label);
      assert.match(output, /RUNTIME_INIT_DIAGNOSTIC_TEST_DONE/, scenario.label);
      assert.ok(output.includes(scenario.expected), `${scenario.label}: expected "${scenario.expected}" in ${output}`);
      assert.doesNotMatch(output, /counterAttackDispatch=OFF|\bmode=DRY_RUN_ONLY/, scenario.label);
    } finally {
      fs.rmSync(testFile, { force: true });
    }
  }
});

test("SQF-VM trims only oldest terminal history, keeps pending/active rows, and permits later slots", t => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const trim = fn("fn_aiTrimCounterAttackHistory.sqf")
    .replace(/\bfinite\s+\((_[A-Za-z]\w*)#1\)/g, "true");
  const script = `
A3UE_fnc_aiTrimCounterAttackHistory={${trim}};
private _assert={params ["_ok","_label"];if (!_ok) then {throw format ["assertion failed: %1",_label];};};
private _history=createHashMap; private _pending=createHashMap; private _active=createHashMap;
for "_i" from 0 to 599 do {
  private _trim=[_history,_pending,_active,256] call A3UE_fnc_aiTrimCounterAttackHistory;
  [_trim#0,"terminal history admits next dispatch slot"] call _assert;
  _history=_trim#1;
  private _id=format ["req_%1",_i];
  private _state=if (_i mod 2==0) then {"NATIVE_RETURNED"} else {"REFUSED_PRE_SPAWN"};
  _history set [_id,[_state,_i]];
};
[count (keys _history)==256,"history remains capped after 600 sequential completions/refusals"] call _assert;
[!("req_0" in (keys _history)) && {"req_599" in (keys _history)},"oldest terminal row evicted and newest retained"] call _assert;
_pending set ["pending_1",true]; _active set ["pending_1",100];
private _before=_history get "req_599";
private _trim2=[_history,_pending,_active,256] call A3UE_fnc_aiTrimCounterAttackHistory;
[_trim2#0,"terminal row can be evicted while pending work exists"] call _assert;
_history=_trim2#1;
["pending_1" in (keys _pending) && {"pending_1" in (keys _active)},"pending and active rows are untouched"] call _assert;
private _allPending=createHashMap; private _allActive=createHashMap; private _locked=createHashMap;
for "_i" from 0 to 255 do {private _id=format ["active_%1",_i];_locked set [_id,["PENDING",_i]];_allPending set [_id,true];_allActive set [_id,_i];};
private _blocked=[_locked,_allPending,_allActive,256] call A3UE_fnc_aiTrimCounterAttackHistory;
[!(_blocked#0) && {count (keys (_blocked#1))==256},"full pending/active history fails closed without eviction"] call _assert;
diag_log "COUNTERATTACK_HISTORY_TRIM_TEST_OK";
`;
  const testFile = path.join(os.tmpdir(), `a3ue-counterattack-history-${process.pid}.sqf`);
  try {
    fs.writeFileSync(testFile, script, "utf8");
    const result = cp.spawnSync(vm, ["-a", "--suppress-welcome", "--input-sqf", testFile], {
      cwd: root, encoding: "utf8", windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /COUNTERATTACK_HISTORY_TRIM_TEST_OK/);
  } finally {
    fs.rmSync(testFile, { force: true });
  }
});

test("SQF-VM bounds completed runner rows while preserving live routines", t => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const trim = fn("fn_aiTrimCounterAttackRunnerLedger.sqf").replace(/\bfinite\s+\(_row#2\)/g, "true");
  const script = `
A3UE_fnc_aiTrimCounterAttackRunnerLedger={${trim}};
private _assert={params ["_ok","_label"];if (!_ok) then {throw format ["assertion failed: %1",_label];};};
private _seen=createHashMap;
for "_i" from 0 to 599 do {
  private _trim=[_seen,256] call A3UE_fnc_aiTrimCounterAttackRunnerLedger;
  [_trim#0,"completed history admits a new slot"] call _assert;
  _seen=_trim#1;
  _seen set [format ["req_%1",_i],[[format ["token_%1",_i]],"NATIVE_RETURNED",_i]];
};
[count (keys _seen)==256,"completed runner rows remain bounded"] call _assert;
[!("req_0" in (keys _seen)) && {"req_599" in (keys _seen)},"oldest completed row evicted and newest retained"] call _assert;
private _live=createHashMap;
for "_i" from 0 to 255 do {_live set [format ["active_%1",_i],[["payload"],"HANDLER_SPAWNED",_i]];};
private _blocked=[_live,256] call A3UE_fnc_aiTrimCounterAttackRunnerLedger;
[!(_blocked#0) && {count (keys (_blocked#1))==256},"256 live handlers fail closed without eviction"] call _assert;
diag_log "COUNTERATTACK_RUNNER_LEDGER_TRIM_TEST_OK";
`;
  const testFile = path.join(os.tmpdir(), `a3ue-counterattack-runner-ledger-${process.pid}.sqf`);
  try {
    fs.writeFileSync(testFile, script, "utf8");
    const result = cp.spawnSync(vm, ["-a", "--suppress-welcome", "--input-sqf", testFile], {
      cwd: root, encoding: "utf8", windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /COUNTERATTACK_RUNNER_LEDGER_TRIM_TEST_OK/);
  } finally {
    fs.rmSync(testFile, { force: true });
  }
});

test("SQF-VM marks timed-out dispatches for recovery without refunding or releasing their reservation", t => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const reconcile = fn("fn_aiReconcileCounterAttackDispatch.sqf")
    .replace(/\bisServer\b/g, "WA_TestIsServer")
    .replace(/\bisRemoteExecuted\b/g, "WA_TestRemote")
    .replace(/\bserverTime\b/g, "WA_TestServerTime")
    .replace(/\bfinite\s+(_[A-Za-z]\w*)/g, "true")
    .replace(/(\b[A-Za-z_]\w*) getOrDefault \["([^"]+)", [^\]]+\]/g, '$1 get "$2"')
    .replace(/diag_log\s+format\s+\[[\s\S]*?\];/g, "true;");
  const script = `
WA_TestIsServer=true; WA_TestRemote=false; WA_TestServerTime=4000;
A3UE_fnc_aiReconcileCounterAttackDispatch={${reconcile}};
private _assert={params ["_ok","_label"];if (!_ok) then {throw format ["assertion failed: %1",_label];};};
private _expired=createHashMapFromArray [["status","PENDING"],["deadlineServerTime",100],["createdAtServerTime",50],["capabilityToken","secret"]];
private _running=createHashMapFromArray [["status","HANDLER_SPAWNED"],["deadlineServerTime",100],["createdAtServerTime",100],["capabilityToken","secret"]];
private _recent=createHashMapFromArray [["status","HANDLER_SPAWNED"],["deadlineServerTime",3990],["createdAtServerTime",3900],["capabilityToken","secret"]];
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchPending",createHashMapFromArray [["expired",_expired],["running",_running],["recent",_recent]]];
missionNamespace setVariable ["A3UE_AI_counterAttackInProgress",createHashMapFromArray [["expired",50],["running",100],["recent",3900]]];
private _result=[] call A3UE_fnc_aiReconcileCounterAttackDispatch;
[_result#0 && {_result#2==2},"independent reconciliation marks overdue requests"] call _assert;
private _pending=missionNamespace getVariable ["A3UE_AI_counterAttackDispatchPending",createHashMap];
[(_pending get "expired") get "status"=="UNCONFIRMED_EXPIRED","expired request is visible for recovery"] call _assert;
[(_pending get "running") get "status"=="UNCONFIRMED_NATIVE_RUNNING","long-running native routine is marked unconfirmed"] call _assert;
[((_pending get "expired") get "capabilityToken")=="secret" && {((_pending get "running") get "capabilityToken")=="secret"},"unresolved capabilities stay available for late authenticated ACKs"] call _assert;
["expired" in (keys (missionNamespace getVariable "A3UE_AI_counterAttackInProgress")) && {"running" in (keys (missionNamespace getVariable "A3UE_AI_counterAttackInProgress"))},"unknown outcomes retain resource/concurrency reservations"] call _assert;
diag_log "COUNTERATTACK_RECONCILE_TEST_OK";
`;
  const testFile = path.join(os.tmpdir(), `a3ue-counterattack-reconcile-${process.pid}.sqf`);
  try {
    fs.writeFileSync(testFile, script, "utf8");
    const result = cp.spawnSync(vm, ["-a", "--suppress-welcome", "--input-sqf", testFile], {
      cwd: root, encoding: "utf8", windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /COUNTERATTACK_RECONCILE_TEST_OK/);
  } finally {
    fs.rmSync(testFile, { force: true });
  }
});

test("SQF-VM rejects forged, mismatched and duplicate ACKs, and rolls back only tagged pre-spawn reservations", t => {
  assert.ok(fs.existsSync(vm), `SQF-VM missing: ${vm}`);
  const rollback = fn("fn_aiRollbackCounterAttack.sqf")
    .replace(/\bisServer\b/g, "WA_TestIsServer")
    .replace(/\bserverTime\b/g, "WA_TestServerTime")
    .replace(/\bfinite\s+(_[A-Za-z]\w*)/g, "true")
    .replace(/(\b[A-Za-z_]\w*) getOrDefault \["([^"]+)", [^\]]+\]/g, '$1 get "$2"');
  const ack = fn("fn_aiCounterAttackAck.sqf")
    .replace(/\bisServer\b/g, "WA_TestIsServer")
    .replace(/\bisRemoteExecutedJIP\b/g, "WA_TestRemoteJip")
    .replace(/\bisRemoteExecuted\b/g, "WA_TestRemote")
    .replace(/\bremoteExecutedOwner\b/g, "WA_TestRemoteOwner")
    .replace(/\bserverTime\b/g, "WA_TestServerTime")
    .replace(/\bfinite\s+(_[A-Za-z]\w*)/g, "true")
    .replace(/(\b[A-Za-z_]\w*) getOrDefault \["([^"]+)", [^\]]+\]/g, '$1 get "$2"')
    .replace(/diag_log\s+format\s+\[[\s\S]*?\];/g, "true;");
  const tokenA = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
  const tokenB = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";
  const script = `
WA_TestIsServer=true; WA_TestRemote=true; WA_TestRemoteJip=false; WA_TestRemoteOwner=0; WA_TestServerTime=150;
Occupants=west; Invaders=east; occupantsRadioKeys=1; invaderRadioKeys=0;
A3UE_fnc_aiRollbackCounterAttack={${rollback}};
A3UE_fnc_aiCounterAttackAck={${ack}};
private _assert={params ["_ok","_label"];if (!_ok) then {throw format ["assertion failed: %1",_label];};};
private _expectFalse={params ["_value","_label"];if (_value) then {throw format ["expected refusal: %1",_label];};};
private _pending=createHashMapFromArray [["requestId","req_spawn"],["missionEpoch",7],["targetId","OBJ_1"],["side",west],["vehicleCount",3],["reveal",0.4],["capabilityToken","${tokenA}"],["deadlineServerTime",120],["createdAtServerTime",100],["status","PENDING"]];
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchPending",createHashMapFromArray [["req_spawn",_pending]]];
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchHistory",createHashMap];
missionNamespace setVariable ["A3UE_AI_counterAttackInProgress",createHashMapFromArray [["req_spawn",100]]];
private _badToken=["A3UE_COUNTERATTACK_ACK",1,7,"req_spawn","${tokenB}","OBJ_1",west,3,0.4,120,101,"HANDLER_SPAWNED",""] call A3UE_fnc_aiCounterAttackAck;
[_badToken,"bad token rejected"] call _expectFalse;
WA_TestRemoteOwner=3;
private _spoof=["A3UE_COUNTERATTACK_ACK",1,7,"req_spawn","${tokenA}","OBJ_1",west,3,0.4,120,101,"HANDLER_SPAWNED",""] call A3UE_fnc_aiCounterAttackAck;
[_spoof,"player owner rejected"] call _expectFalse;
WA_TestRemoteOwner=0;
private _badTarget=["A3UE_COUNTERATTACK_ACK",1,7,"req_spawn","${tokenA}","OBJ_2",west,3,0.4,120,101,"HANDLER_SPAWNED",""] call A3UE_fnc_aiCounterAttackAck;
[_badTarget,"payload mismatch rejected"] call _expectFalse;
private _spawned=["A3UE_COUNTERATTACK_ACK",1,7,"req_spawn","${tokenA}","OBJ_1",west,3,0.4,120,101,"HANDLER_SPAWNED",""] call A3UE_fnc_aiCounterAttackAck;
[_spawned,"valid unattributable-owner bearer ACK accepted"] call _assert;
private _spawnDuplicate=["A3UE_COUNTERATTACK_ACK",1,7,"req_spawn","${tokenA}","OBJ_1",west,3,0.4,120,101,"HANDLER_SPAWNED",""] call A3UE_fnc_aiCounterAttackAck;
[_spawnDuplicate,"duplicate spawn ACK rejected"] call _expectFalse;
private _returned=["A3UE_COUNTERATTACK_ACK",1,7,"req_spawn","${tokenA}","OBJ_1",west,3,0.4,120,150,"NATIVE_RETURNED",""] call A3UE_fnc_aiCounterAttackAck;
[_returned,"native routine return ACK accepted separately"] call _assert;
[!("req_spawn" in (keys (missionNamespace getVariable "A3UE_AI_counterAttackInProgress"))),"return clears only active slot"] call _assert;

private _late=createHashMapFromArray [["requestId","req_late"],["missionEpoch",7],["targetId","OBJ_3"],["side",west],["vehicleCount",1],["reveal",0.2],["capabilityToken","${tokenA}"],["deadlineServerTime",120],["createdAtServerTime",100],["status","UNCONFIRMED_EXPIRED"]];
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchPending",createHashMapFromArray [["req_late",_late]]];
missionNamespace setVariable ["A3UE_AI_counterAttackInProgress",createHashMapFromArray [["req_late",100]]];
private _lateReturn=["A3UE_COUNTERATTACK_ACK",1,7,"req_late","${tokenA}","OBJ_3",west,1,0.2,120,150,"NATIVE_RETURNED",""] call A3UE_fnc_aiCounterAttackAck;
[_lateReturn,"valid late native-return ACK reconciles a timed-out request even if spawn ACK was lost"] call _assert;
[("req_late" in (keys (missionNamespace getVariable "A3UE_AI_counterAttackDispatchHistory"))) && {!("req_late" in (keys (missionNamespace getVariable "A3UE_AI_counterAttackInProgress")))},"late return retains terminal history and releases only its own slot"] call _assert;

private _reservation="A3UE_CA|7|req_refuse";
private _refusal=createHashMapFromArray [["requestId","req_refuse"],["missionEpoch",7],["targetId","OBJ_2"],["side",west],["vehicleCount",2],["reveal",1],["capabilityToken","${tokenB}"],["deadlineServerTime",120],["createdAtServerTime",100],["status","PENDING"],["reservationId",_reservation],["ledgerKey","TARGET|WEST|OBJ_2"],["reservedAtServerTime",100],["previousLedgerTime",25],["radioKeySpent",true]];
missionNamespace setVariable ["A3UE_AI_counterAttackDispatchPending",createHashMapFromArray [["req_refuse",_refusal]]];
missionNamespace setVariable ["A3UE_AI_counterAttackLedger",createHashMapFromArray [["TARGET|WEST|OBJ_2",100]]];
missionNamespace setVariable ["A3UE_AI_counterAttackInProgress",createHashMapFromArray [["req_refuse",100]]];
A3A_supportStrikes=[[west,"TROOPS",[100,200,0],500,2700,400,"OTHER_ID"],[west,"TROOPS",[100,200,0],500,2700,400,_reservation]];
A3A_supportSpends=[[west,[100,200,0],[100,200,0],400,100,"OTHER_ID"],[west,[100,200,0],[100,200,0],400,100,_reservation]];
missionNamespace setVariable ["A3A_supportStrikes",A3A_supportStrikes];
missionNamespace setVariable ["A3A_supportSpends",A3A_supportSpends];
missionNamespace setVariable ["A3UE_AI_counterAttackRollbackAuthorization",createHashMap];
private _refused=["A3UE_COUNTERATTACK_ACK",1,7,"req_refuse","${tokenB}","OBJ_2",west,2,1,120,101,"REFUSED_PRE_SPAWN","NATIVE_HANDLER_MISSING"] call A3UE_fnc_aiCounterAttackAck;
[_refused,"authenticated pre-spawn refusal accepted"] call _assert;
[count A3A_supportStrikes==1 && {(A3A_supportStrikes#0)#6 isEqualTo "OTHER_ID"},"rollback removes strike by request reservation id"] call _assert;
[count A3A_supportSpends==1 && {(A3A_supportSpends#0)#5 isEqualTo "OTHER_ID"},"rollback removes spend by request reservation id"] call _assert;
[occupantsRadioKeys==2,"rollback refunds exactly the one spent radio key"] call _assert;
[((missionNamespace getVariable "A3UE_AI_counterAttackLedger") get "TARGET|WEST|OBJ_2")==25,"rollback restores prior target cooldown row"] call _assert;
[!("req_refuse" in (keys (missionNamespace getVariable "A3UE_AI_counterAttackInProgress"))),"rollback releases active request"] call _assert;
diag_log "COUNTERATTACK_ACK_ROLLBACK_TEST_OK";
`;
  const testFile = path.join(os.tmpdir(), `a3ue-counterattack-${process.pid}.sqf`);
  try {
    fs.writeFileSync(testFile, script, "utf8");
    const result = cp.spawnSync(vm, ["-a", "--suppress-welcome", "--input-sqf", testFile], {
      cwd: root, encoding: "utf8", windowsHide: true, timeout: 15000,
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /\[(ERR|FAT)\]/);
    assert.match(result.stdout + result.stderr, /COUNTERATTACK_ACK_ROLLBACK_TEST_OK/);
  } finally {
    fs.rmSync(testFile, { force: true });
  }
});
