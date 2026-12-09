'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {validateRequest,validatePlan,createDirector}=require('../bridge/last-flight-director');
const {appendEntry}=require('../bridge/server');
const {parseIniEntries}=require('../bridge/protocol');
const wire=(id='LF_1_2_1')=>[1,'LF_1_2',id,2,90,[['port1',8,[15677,33144,0],true],['reserve1',6,[18020,34570,0],false],['mortar',4,[17730,34070,0],true]],[],[['PORT',[15677,33144,0]],['RALLY',[18020,34570,0]]]];
const raw=orders=>JSON.stringify({orders,radio_ru:'Первой группе удерживать порт. Противник пока не обнаружен.'});
test('valid model response preserves correlated identity and permitted orders',()=>{
 const request=validateRequest('LF_1_2_1',wire());
 const reply=validatePlan(raw([{group:'port1',type:'DEFEND',target:'PORT'}]),request);
 assert.deepEqual(reply.slice(0,5),[1,'LF_1_2','LF_1_2_1',2,[['port1','DEFEND','PORT']]]);
 assert.equal(reply[6],'LLM');
});
test('locked reserves, arbitrary coordinates/code, duplicate groups and mortar movement are rejected',()=>{
 const request=validateRequest('LF_1_2_1',wire());
 for(const orders of [
  [{group:'reserve1',type:'ASSAULT',target:'PORT'}],
  [{group:'port1',type:'COMPILE',target:'PORT'}],
  [{group:'port1',type:'MOVE',target:'[1,2,3]'}],
  [{group:'port1',type:'MOVE',target:'PORT',code:'endMission "END1"'}],
  [{group:'port1',type:'MOVE',target:'PORT'},{group:'port1',type:'RETREAT',target:'RALLY'}],
  [{group:'mortar',type:'MOVE',target:'PORT'}]
 ])assert.throws(()=>validatePlan(raw(orders),request));
});
test('oversized and malformed snapshots and incomplete JSON are rejected',()=>{
 const request=validateRequest('LF_1_2_1',wire());
 assert.throws(()=>validatePlan('{"orders":[',request));
 assert.throws(()=>validatePlan('x'.repeat(6001),request));
 for(const changed of [(()=>{const w=wire();w[1]='other-session';return w;})(),(()=>{const w=wire();w[6]=[['B_Soldier_F',[100,100],90]];return w;})(),(()=>{const w=wire();w[5][0][2][0]=NaN;return w;})()])assert.throws(()=>validateRequest('LF_1_2_1',changed));
});
test('radio output removes UI markup and control characters and is bounded',()=>{
 const request=validateRequest('LF_1_2_1',wire());
 const reply=validatePlan(JSON.stringify({orders:[],radio_ru:'<t>\n'+('Разведка. '.repeat(50))}),request);
 assert.ok(reply[5].length<=220);assert.doesNotMatch(reply[5],/[<>\r\n]/);
});
async function fixture(run){
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'last-flight-test-'));
 try{await run(dir);}finally{fs.rmSync(dir,{recursive:true,force:true});}
}
test('transport skips prior-session outbox entries, consumes a new request once and writes valid INIDBI response',()=>fixture(async dir=>{
 const out=path.join(dir,'WA_Darwin_out.ini'),inside=path.join(dir,'WA_Darwin_in.ini');
 await appendEntry(out,'Requests','LF_1_2_1',wire());
 let calls=0;
 const director=createDirector({iniFolder:dir,profile:{},completion:async(_,r)=>{calls++;return validatePlan(raw([]),r);}});
 await director.skipStale();await director.tick();assert.equal(calls,0);
 await appendEntry(out,'Requests','LF_1_2_2',wire('LF_1_2_2'));
 await director.tick();await director.tick();assert.equal(calls,1);
 const responses=parseIniEntries(fs.readFileSync(inside,'utf8'),'Replies');
 assert.equal(responses.size,1);assert.equal(responses.get('LF_1_2_2')[2],'LF_1_2_2');
}));
test('cancelled pending request receives no late reply even if model finishes',()=>fixture(async dir=>{
 const out=path.join(dir,'WA_Darwin_out.ini');
 await appendEntry(out,'Requests','LF_1_2_1',wire());
 const director=createDirector({iniFolder:dir,profile:{},completion:async(_,r)=>{fs.writeFileSync(out,'[Requests]\r\n');return validatePlan(raw([]),r);}});
 await director.tick();assert.equal(fs.existsSync(path.join(dir,'WA_Darwin_in.ini')),false);
}));
test('model timeout yields OFFLINE with no orders, preserving the engine fallback',()=>fixture(async dir=>{
 await appendEntry(path.join(dir,'WA_Darwin_out.ini'),'Requests','LF_1_2_1',wire());
 const director=createDirector({iniFolder:dir,profile:{},completion:async()=>{throw Error('timeout');}});
 await director.tick();
 const reply=parseIniEntries(fs.readFileSync(path.join(dir,'WA_Darwin_in.ini'),'utf8'),'Replies').get('LF_1_2_1');
 assert.deepEqual(reply.slice(4),[[],'','OFFLINE']);
}));
