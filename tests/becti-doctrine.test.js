'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const {roles}=require('../tools/becti-doctrine-config');
test('combat doctrine separates fighters, bombers and air defense and excludes radar/UAV from crewed AA',()=>{
 const rows=[{class:'F16_B52_BLU',category:'PLANE',cargo:0},{class:'RHS_TU95MS_vvs_tambov',category:'PLANE',cargo:0},{class:'testSam',category:'SAM'},{class:'testRadar',category:'RADAR'},{class:'testDrone',category:'SAM',isUav:true},{class:'testTank',category:'TANK'}];
 const result=roles({classes:['B_Soldier_F','B_Soldier_LAT_F'],shop:rows.map(r=>({class:r.class}))},new Map(rows.map(r=>[r.class,r])));
 const pool=name=>result.find(r=>r[0]===name)?.[1].map(r=>r[0]);
 assert.deepEqual(pool('AirIntercept'),['F16_B52_BLU']);assert.deepEqual(pool('AirBomber'),['RHS_TU95MS_vvs_tambov']);assert.deepEqual(pool('AntiAir'),['testSam']);assert.deepEqual(pool('Armored'),['testTank']);assert.deepEqual(pool('InfantryAT'),['B_Soldier_LAT_F']);assert.equal(pool('Mechanized'),undefined);
});
test('an infantry-only edited preset cannot make the AI order an unselected vehicle',()=>{
 const result=roles({classes:['custom_rifleman'],shop:[]},new Map([['testTank',{class:'testTank',category:'TANK'}]]));
 assert.deepEqual(result,[['Infantry',[['custom_rifleman',1]],'Barracks','INFANTRY']]);
});
test('native persistence keeps a renamed scenario but isolates changed base layouts',()=>{
 const fs=require('fs'),os=require('os'),path=require('path'),b=require('../control-center/becti'),builder=require('../tools/build-becti-operation');
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'wa-becti-save-'));
 try{
  const d=b.defaults('Australia');
  const build=(value,name)=>{const result=builder.build(value,path.join(dir,name));return JSON.parse(fs.readFileSync(path.join(result.output,'war-architect-becti.json'),'utf8'));};
  const first=build(d,'first'),renamed=build({...d,title:d.title+' renamed'},'renamed');
  assert.equal(first.persistenceId,renamed.persistenceId);
  const moved=structuredClone(d);moved.sectors.find(s=>s.id===moved.sides[0].base).position[0]+=200;
  assert.notEqual(first.persistenceId,build(moved,'moved').persistenceId);
  for(const f of ['init.sqf','Server/Init/Init_Server.sqf','Addons/Strat_mode/Functions/PERS_Load.sqf','Addons/Strat_mode/Functions/PERS_save.sqf']){
   const text=fs.readFileSync(path.join(dir,'first',f),'utf8');assert(text.includes('WA_BECTI_'+first.persistenceId+'_CTI_SAVE_'));assert(!text.includes('"CTI_SAVE_'));
  }
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});


test('tracked troop carriers remain mechanized assets while Challenger stays armored',()=>{
 const catalog=require('../control-center/campaign-equipment').catalog();
 for(const id of ['CUP_B_FV432_Bulldog_GB_D','CUP_B_FV432_Bulldog_GB_D_RWS'])assert.equal(catalog.find(r=>r.class===id).category,'APC');
 assert.equal(catalog.find(r=>r.class==='CUP_B_Challenger2_Woodland_BAF').category,'TANK');
});
