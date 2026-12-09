'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');

test('BECTI shop releases a newly claimed unique aircraft when its account ledger is busy',()=>{
 const source=fs.readFileSync(path.join(__dirname,'../tools/becti-assets/shop-purchase.sqf'),'utf8');
 const claim=source.indexOf('if (_waTu95) then {');
 const ledger=source.indexOf('private _waExistingLedger=_waAccount getVariable ["WA_BECTI_purchaseLedger",[]];');
 const rollback=source.indexOf('missionNamespace setVariable ["WA_BECTI_tu95Pending",[]];',ledger);
 const rollbackGuard=source.indexOf('(_waPending#0)==_waTu95Uid',ledger);
 const reserve=source.indexOf('_waAccount setVariable ["WA_BECTI_purchaseLedger",[call _waBalance,0]]',ledger);
 assert(claim>=0&&ledger>claim,'the regression requires claim-before-ledger ordering');
 assert(rollbackGuard>ledger&&rollback>rollbackGuard&&reserve>rollback,'the busy-account rejection releases only its own claim before returning');
 assert.match(source.slice(ledger,reserve),/\[false,"Счёт обрабатывает предыдущий заказ"\]/);
 assert.match(source,/scriptDone _waOwner/);
 assert.match(source,/\(_waExistingLedger#0\)\+\(_waExistingLedger#1\)/);
 assert.match(source,/private _waPurchaseWorker=_thisScript/);
 assert.doesNotMatch(source,/private _waPurchaseWorker=(?:currentScript|c_thisScript)/,'the current script handle is `_thisScript`');
});

test('a closed commander election stays closed until eligible players change',()=>{
 const root=path.resolve(__dirname,'..'),policy=fs.readFileSync(path.join(root,'tools/becti-assets/election-state.sqf'),'utf8');
 const builder=fs.readFileSync(path.join(root,'tools/build-becti-operation.js'),'utf8'),source=fs.readFileSync(path.join(root,'tools/becti-assets/commander-election.sqf'),'utf8');
 assert.ok(builder.includes("bectiElectionState:'election-state'"));
 assert.match(source,/\[\s*_state,\[_teams,_status\] call _eligibilityKey,!_humanActive && {!_aiActive}\s*\] call NeroOP_fnc_bectiElectionState/);
 const dir=fs.mkdtempSync(path.join(require('node:os').tmpdir(),'wa-election-policy-'));
 try{
  fs.writeFileSync(path.join(dir,'policy.sqf'),policy);
  fs.writeFileSync(path.join(dir,'test.sqf'),`private _policy=compile preprocessFileLineNumbers "policy.sqf";
private _closed=["e1",10,["A"],[],"CLOSED","AI_PENDING",["NO_COMMANDER",["uid-a"]]];
private _same=[_closed,["NO_COMMANDER",["uid-a"]]] call _policy;
if ((_same#0) || {!((_same#1)#4 isEqualTo "CLOSED")}) then {throw format ["same eligible voter must not reopen: %1",_same];};
private _changed=[_same#1,["NO_COMMANDER",["uid-a","uid-b"]]] call _policy;
if !(_changed#0) then {throw "a newly eligible player must open a fresh election";};
private _active=[_same#1,["PLAYER:uid-a",["uid-a"]],false] call _policy;
if ((_active#0) || {!(((_active#1)#6) isEqualTo ["PLAYER:uid-a",["uid-a"]])}) then {throw format ["an active human commander updates the baseline without opening: %1",_active];};
private _lost=[_active#1,["NO_COMMANDER",["uid-a"]],true] call _policy;
if !(_lost#0) then {throw "loss of the active commander must allow a new election";};
private _open=["e2",30,["A"],[],"OPEN","PENDING",["uid-a"]];
if (([_open,["uid-a"]] call _policy)#0) then {throw "an active election must not be restarted";};
private _legacy=["e0",10,["A"],[],"CLOSED","AI_PENDING"];
private _migrated=[_legacy,["NO_COMMANDER",["uid-a"]]] call _policy;
if ((_migrated#0) || {!(((_migrated#1)#6) isEqualTo ["NO_COMMANDER",["uid-a"]])}) then {throw format ["legacy closed state must be baselined without reopening: %1",_migrated];};
diag_log "ELECTION_POLICY_PASS";`);
  const exe=path.join(root,'tools/vendor/sqfvm-2026.04.03/runtime/sqfvm_windows_x64/sqfvm.exe');
  const r=require('node:child_process').spawnSync(exe,['-a','--suppress-welcome','--input-sqf','test.sqf'],{cwd:dir,windowsHide:true,encoding:'utf8',timeout:15000});
  assert.equal(r.status,0,r.stdout+r.stderr);assert.match(r.stdout,/ELECTION_POLICY_PASS/);assert.doesNotMatch(r.stdout+r.stderr,/\[(ERR|FAT)\]/);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});
