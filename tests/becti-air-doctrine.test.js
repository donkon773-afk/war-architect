'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs');
const root=require('node:path').resolve(__dirname,'..');

test('saved Australia operation exposes selected combat aircraft to BECTI doctrine',()=>{
 const design=JSON.parse(fs.readFileSync(`${root}/control-center/data/operations/6515b203-6239-4353-a127-e5b24c48f8af.json`,'utf8')).design;
 const equipment=require(`${root}/control-center/campaign-equipment`),{roles}=require(`${root}/tools/becti-doctrine-config`);
 const catalog=new Map(equipment.catalog().map(row=>[row.class,row]));
 for(const side of design.sides){
  const doctrine=roles(side,catalog),available=new Set(doctrine.map(row=>row[0]));
  const roleNames={FIGHTER:'AirIntercept',CAS:'AirCAS',BOMBER:'AirBomber',ATTACK_HELI:'AirHeli'};
  for(const item of side.shop.map(row=>catalog.get(row.class)).filter(row=>row&&row.kind==='AIR')){
   const role=roleNames[equipment.aiRole(item)];
   if(role)assert(available.has(role),`${side.side} ${item.class} is selected but missing doctrine role ${role}`);
  }
 }
 const east=design.sides.find(side=>side.side==='EAST');
 assert(east.shop.some(row=>row.class==='pook_tu22_INS'),'Red roster no longer contains the selected Tu-22');
 assert.equal(equipment.aiRole(catalog.get('pook_tu22_INS')),'BOMBER');
});

test('automatic BECTI squads can requisition without the stale native independence flag',()=>{
 const attack=fs.readFileSync(`${root}/tools/becti-assets/ai-attack.sqf`,'utf8');
 assert.doesNotMatch(attack,/\{\s*_group getVariable \["cti_independent"/);
 assert.match(attack,/WA_BECTI_requestAt[\s\S]{0,180}NeroOP_fnc_bectiAIRequest/);
 assert.match(attack,/campaignPlayerControl/);
});

test('air doctrine attacks reported AA and supports ground contacts without a ground-ready gate',()=>{
 const air=fs.readFileSync(`${root}/tools/becti-assets/ai-air.sqf`,'utf8'),attack=fs.readFileSync(`${root}/tools/becti-assets/ai-attack.sqf`,'utf8'),contacts=fs.readFileSync(`${root}/tools/becti-assets/ai-contacts.sqf`,'utf8'),request=fs.readFileSync(`${root}/tools/becti-assets/ai-request.sqf`,'utf8');
 assert.match(air,/case "AirBomber": \{40000\}/);
 assert.match(air,/NO_REPORTED_TARGET/);
 assert.match(contacts,/cti_role[\s\S]{0,100}AirBomber[\s\S]{0,100}40000/);
 assert.match(contacts,/nearTargets _range/);
 assert.match(request,/getNumber\(_c >> "hasDriver"\)==1 \|\| \{_air\}/);
 assert.match(request,/REQUISITION_BLOCKED/);
 assert.match(request,/INSUFFICIENT_GROUP_FUNDS/);
 assert.match(air,/\(_x#2\) in _aa/);
 assert.doesNotMatch(air,/if \(_danger\) exitWith/);
 assert.doesNotMatch(air,/groundReady==0/);
 assert.match(attack,/setCombatMode "RED"[\s\S]{0,160}doTarget _target/);
 assert.match(attack,/\[WA BECTI AIR\] TASK/);
});

test('AI role eligibility accepts mod aircraft with pilot seats but no hasDriver config flag',()=>{
 const role=fs.readFileSync(`${root}/tools/becti-assets/ai-set-role.sqf`,'utf8');
 const request=fs.readFileSync(`${root}/tools/becti-assets/ai-request.sqf`,'utf8');
 assert.match(role,/getNumber\(_c >> "hasDriver"\)==1 \|\| \{_class isKindOf "Air"\}/);
 assert.match(request,/getNumber\(_c >> "hasDriver"\)==1 \|\| \{_air\}/);
});
