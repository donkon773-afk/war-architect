'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const {list}=require('../control-center/scenario-library');
test('library joins separate stores without changing ids or leaking launch credentials',()=>{
  const input={templates:[],maps:[{id:'map-a',name:'Город',world:'altis',sectors:5,bases:2,mode:'native'}],operations:[{id:'air-a',title:'Воздух',world:'altis',type:'airBattle'},{id:'ground-a',title:'Штурм',world:'altis',type:'assaultDefense'},{id:'campaign-a',title:'Фронт',world:'altis',type:'frontlineCampaign'}],state:{nodes:[{apiKey:'SECRET'}],presets:{Test:{scenario:'antistasi',map:'altis',apiKey:'SECRET'}}},worlds:[{id:'altis',label:'Алтис'}]};
  const before=JSON.stringify(input),result=list(input);
  assert.equal(JSON.stringify(input),before);assert.deepEqual(result.counts,{maps:1,operations:3,profiles:1,templates:0});
  assert.equal(result.items.length,5);assert.equal(result.items[0].worldLabel,'Алтис');assert.equal(result.items[0].id,'map-a');
  assert.equal(new Set(result.items.map(r=>r.key)).size,5);assert(!JSON.stringify(result).includes('SECRET'));
  assert.deepEqual(result.items.filter(r=>r.kind==='operation').map(r=>r.mode),['airBattle','assaultDefense','frontlineCampaign']);
});
test('same titles remain independently addressable and unavailable map labels retain their ids',()=>{
  const r=list({templates:[],maps:[],operations:[{id:'a',title:'Операция',world:'old-map',type:'airBattle'},{id:'b',title:'Операция',world:'old-map',type:'airBattle'}],state:{presets:{}},worlds:[]});
  assert.deepEqual(r.items.map(p=>p.id),['a','b']);assert.equal(r.items[0].worldLabel,'old-map');
});
test('scenario templates appear as their own kind without hiding unavailable ones',()=>{
  const r=list({templates:[{id:'sc',title:'Южный крест',world:'australia',summary:'Фронт',available:true,builtIn:['view']},{id:'gone',title:'Нет папки',world:'x',available:false}],maps:[],operations:[],state:{presets:{}},worlds:[{id:'australia',label:'Австралия'}]});
  assert.deepEqual(r.items.map(i=>[i.key,i.kind,i.mode,i.available]),[['template:sc','template','template',true],['template:gone','template','template',false]]);
  assert.equal(r.items[0].worldLabel,'Австралия');assert.deepEqual(r.items[0].builtIn,['view']);assert.match(r.items[1].detail,/нет папки/);
});
