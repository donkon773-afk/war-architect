'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path');
const order=fs.readFileSync('tools/becti-assets/shop-order.sqf','utf8');
const purchase=fs.readFileSync('tools/becti-assets/shop-purchase.sqf','utf8');
const request=fs.readFileSync('tools/becti-assets/ai-request.sqf','utf8');
const spawn=fs.readFileSync('tools/becti-assets/ai-spawn.sqf','utf8');

test('shop order recovers an aborted owner but preserves a live owner and protects a newer token',()=>{
 const transition=(state,workerDone,ownerToken=state.token)=>{
  if(state.busy&&workerDone&&ownerToken===state.token){state.busy=false;state.token=null;}
  return state;
 };
 assert.equal(transition({busy:true,token:'order-a'},false).busy,true,'live worker holds lock');
 assert.equal(transition({busy:true,token:'order-a'},true).busy,false,'crashed/done worker releases lock');
 const newer={busy:true,token:'order-b'};
 assert.equal(transition(newer,true,'order-a').busy,true,'stale watchdog cannot release a newer order');
 assert.match(order,/scriptDone _oldWorker/);
 assert.match(order,/WA_BECTI_orderToken/);
 assert.match(order,/\(_group getVariable \["WA_BECTI_orderToken",""\]\) isEqualTo _token/);
 assert.match(order,/WA_BECTI_orderResult",\[_id,_rowsDone,true\]/);
});

test('abandoned purchase ledger commits accrued native deltas and clears only its dead owner',()=>{
 const recover=(ledger,ownerDone)=>ownerDone?{balance:ledger[0]+ledger[1],ledger:null,owner:null}:{balance:null,ledger,owner:'running'};
 assert.deepEqual(recover([100,25],true),{balance:125,ledger:null,owner:null});
 assert.deepEqual(recover([100,25],false),{balance:null,ledger:[100,25],owner:'running'});
 assert.match(purchase,/scriptDone _waOwner/);
 assert.match(purchase,/\(_waExistingLedger#0\)\+\(_waExistingLedger#1\)/);
 assert.match(purchase,/WA_BECTI_purchaseWorker",_waPurchaseWorker/);
});

test('delayed HQ and worker refunds use the commander ledger so concurrent purchases preserve them',()=>{
 const run=refundViaApi=>{
  let raw=1000;const ledger=[1000,0];
  const getFunds=()=>ledger[0]+ledger[1];
  const changeFunds=delta=>{raw=getFunds()+delta;ledger[1]+=delta;};
  if(refundViaApi)changeFunds(100);else raw=raw+100; // HQ rollback occurs while purchase ledger is open.
  changeFunds(-100); // Shop commits its already reserved 100-unit order.
  raw=ledger[0]+ledger[1]; // Shop closes the ledger.
  return raw;
 };
 assert.equal(run(false),900,'direct raw refund is overwritten by the older shop ledger snapshot');
 assert.equal(run(true),1000,'API refund and shop debit both survive ledger close');

 const workerSchedule=directWrite=>{
  let raw=1000;const ledger=[1000,0],getFunds=()=>ledger[0]+ledger[1];
  const changeFunds=delta=>{raw=getFunds()+delta;ledger[1]+=delta;};
  if(directWrite)raw=raw+100;else changeFunds(100); // worker disband refund races the purchase
  changeFunds(-100);raw=ledger[0]+ledger[1];return raw;
 };
 assert.equal(workerSchedule(true),900,'client-side direct worker refund is overwritten by shop ledger close');
 assert.equal(workerSchedule(false),1000,'server-side worker refund stays in the transaction delta');

 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'wa-becti-hq-ledger-'));
 try{
  const design=require('../control-center/becti').defaults('Australia');
  const result=require('../tools/build-becti-operation').build(design,path.join(dir,'operation'));
  const repair=fs.readFileSync(path.join(result.output,'Server/Functions/Server_RepairHQ.sqf'),'utf8');
  assert.match(repair,/\[_side,_base_repair_HQ_cost\] call CTI_CO_FNC_ChangeFundsCommander;/);
  assert.doesNotMatch(repair,/_logic setvariable \["cti_commander_funds",_comMoney\+/);
  const workers=fs.readFileSync(path.join(result.output,'Client/Events/Events_UI_WorkersMenu.sqf'),'utf8');
  assert.match(workers,/\[_worker,player\] remoteExecCall \["NeroOP_fnc_bectiWorkerRefund",2\]/);
  assert.doesNotMatch(workers,/_logic setvariable \["cti_commander_funds",_comMoney\+/);
  const refund=fs.readFileSync(path.join(result.output,'neroOps/fn_bectiWorkerRefund.sqf'),'utf8');
  for(const gate of ['!isRemoteExecuted','owner _player!=remoteExecutedOwner','CTI_CO_FNC_GetSideCommander','cti_workers','WA_BECTI_workerRefundPaid','CTI_CO_FNC_ChangeFundsCommander'])assert(refund.includes(gate),gate);
  const description=fs.readFileSync(path.join(result.output,'description.ext'),'utf8');
  assert.match(description,/class NeroOP_fnc_bectiWorkerRefund \{allowedTargets=2;jip=0;\}/);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});

test('BECTI fund transfers validate against the visible team purchase ledger',()=>{
 const transferWouldPass=(raw,delta,requiredReserve)=>raw-requiredReserve>=delta;
 const visibleTransferWouldPass=(ledger,delta,requiredReserve)=>ledger[0]+ledger[1]-requiredReserve>=delta;
 const ledger=[100, -70];
 assert.equal(transferWouldPass(100,40,0),true,'raw account wrongly approves against stale pre-purchase funds');
 assert.equal(visibleTransferWouldPass(ledger,40,0),false,'ledger-aware balance rejects overspend');
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'wa-becti-transfer-ledger-'));
 try{
  const design=require('../control-center/becti').defaults('Australia');
  const result=require('../tools/build-becti-operation').build(design,path.join(dir,'operation'));
  const strat=fs.readFileSync(path.join(result.output,'Addons/Strat_mode/init.sqf'),'utf8');
  assert.match(strat,/\[\_group_from, side _group_from\] call CTI_CO_FNC_GetFunds/);
  assert.doesNotMatch(strat,/\(_group_from getvariable "cti_funds"\) - \(missionNamespace getVariable format \["CTI_ECONOMY_STARTUP_FUNDS_%1"/);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});

test('AI crew-cost retry resumes exactly at the recorded funds threshold',()=>{
 const eligible=(funds,required,className='Jet',role='AirCAS',block=['Jet','AirCAS',120])=>
  !(block.length>=3&&block[1]===role&&funds<block[2]&&className===block[0]);
 assert.equal(eligible(119,120),false,'one unit below required crew-inclusive total stays blocked');
 assert.equal(eligible(120,120),true,'exact threshold is affordable');
 assert.equal(eligible(121,120),true,'above threshold is affordable');
 assert.equal(eligible(119,120,'OtherJet'),true,'other candidates remain available');
 assert.equal(eligible(119,120,'Jet','Armored'),true,'different role does not inherit the block');
 assert.match(request,/WA_BECTI_crewCostBlock/);
 assert.match(request,/_funds<\(_crewBlock#2\)/);
 assert.match(spawn,/\[_waClass,_waQueuedRole,_waCost\]/);
});
