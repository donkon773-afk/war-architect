'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {missionAddons,missionAddonConfig}=require('../tools/build-becti-operation');
const {parseConfig}=require('../tools/validate-mission');
const {validateMissionAddons}=require('../tools/validate-becti-operation');

test('BECTI mission declares the actual Pook CUP CfgPatches for scripted roster aircraft',()=>{
 const design={extraMods:['H:\\SteamLibrary\\steamapps\\workshop\\content\\107410\\1596166970'],sides:[{shop:[{class:'pook_tu22_INS'}]}]};
 const addons=missionAddons(design,'australia');
 assert.deepEqual(addons,['A3_Characters_F','A3_Modules_F','NeroAirDefense','australia','pook_SovAF','pook_Bomber','pook_Bomber_CUP','pook_SovAFCUP']);
 const builder=fs.readFileSync('tools/build-becti-operation.js','utf8');
 assert.match(builder,/addons\[\]=\$\{missionAddonConfig\(d,w\.world\)\}/);
 assert.equal(missionAddonConfig(design,'australia'),'{"A3_Characters_F","A3_Modules_F","NeroAirDefense","australia","pook_SovAF","pook_Bomber","pook_Bomber_CUP","pook_SovAFCUP"}');
 const parsed=parseConfig(`version=54;addons[]=${missionAddonConfig(design,'australia')};`);
 assert.deepEqual(parsed.values.addons,addons);
 assert.equal(validateMissionAddons(parsed.values.addons,design,'australia'),true,'BECTI preflight accepts matching Pook CfgPatches');
 assert.throws(()=>validateMissionAddons(['A3_Characters_F'],design,'australia'),/mission\.sqm addons\[\] differs/);
});

test('selected BECTI dependency names match installed CfgPatches and their transitive parents',()=>{
 const readEntry=require('../tools/read-pbo-entry').readEntry,decodeRap=require('../tools/read-world-config').decodeRap;
 const patch=(file,name)=>decodeRap(readEntry(file,'config.bin')).classes.CfgPatches.classes[name];
 const mods='H:/SteamLibrary/steamapps/workshop/content/107410';
 const core=patch('H:/SteamLibrary/steamapps/common/Arma 3/Addons/characters_f.pbo','A3_Characters_F');
 const sov=patch(`${mods}/1595678775/addons/pook_SovAF.pbo`,'pook_SovAF');
 const bomber=patch(`${mods}/1595678775/addons/pook_Bomber.pbo`,'pook_Bomber');
 const cupBomber=patch(`${mods}/1596166970/addons/pook_bomber_cup.pbo`,'pook_Bomber_CUP');
 const cupSov=patch(`${mods}/1596166970/addons/pook_SovAF_CUP.pbo`,'pook_SovAFCUP');
 for(const p of [core,sov,bomber,cupBomber,cupSov])assert.ok(p,'expected CfgPatches class must exist in its selected installed PBO');
 assert.deepEqual(cupBomber.values.requiredAddons,['pook_Bomber']);
 assert.deepEqual(bomber.values.requiredAddons,['pook_SovAF']);
 assert.deepEqual(cupSov.values.requiredAddons,['pook_SovAF']);
 const design={extraMods:[`${mods}/1596166970`,`${mods}/1595678775`],sides:[{shop:[{class:'pook_tu22_INS'}]}]};
 const addons=missionAddons(design,'australia');
 for(const name of [core?'A3_Characters_F':'',sov?'pook_SovAF':'',bomber?'pook_Bomber':'',cupBomber?'pook_Bomber_CUP':'',cupSov?'pook_SovAFCUP':''])assert.ok(addons.includes(name),`mission.sqm must declare CfgPatches ${name}`);
});

test('BECTI mission does not add Pook dependencies when no Pook unit is selected',()=>{
 const design={extraMods:['H:\\mods\\1596166970'],sides:[{shop:[{class:'B_Plane_CAS_01_dynamicLoadout_F'}]}]},expected=['A3_Characters_F','A3_Modules_F','NeroAirDefense','australia'];
 assert.deepEqual(missionAddons(design,'australia'),expected);
 const parsed=parseConfig(`version=54;addons[]=${missionAddonConfig(design,'australia')};`);
 assert.deepEqual(parsed.values.addons,expected);
 assert.equal(validateMissionAddons(parsed.values.addons,design,'australia'),true,'BECTI preflight accepts the base addon list');
});

test('BECTI mission declares base Pook dependencies when only the base Pook pack is selected',()=>{
 const base='H:\\SteamLibrary\\steamapps\\workshop\\content\\107410\\1595678775';
 const design={extraMods:[base],sides:[{shop:[{class:'pook_Tu22'}]}]};
 assert.deepEqual(missionAddons(design,'australia'),['A3_Characters_F','A3_Modules_F','NeroAirDefense','australia','pook_SovAF','pook_Bomber']);
});

test('Tu-22 service fixture pins only its test object and states that physical landing is unverified',()=>{
 const fixture=fs.readFileSync('tools/becti-assets/audit-aw1.sqf','utf8');
 assert.match(fixture,/private _pookPatches=\["pook_SovAF","pook_Bomber","pook_Bomber_CUP","pook_SovAFCUP"\] apply \{isClass\(configFile >> "CfgPatches" >> _x\)\}/,'the engine audit proves each selected Pook dependency actually loaded');
 assert.match(fixture,/if \(_class=="pook_tu22_INS"\) then \{_v enableSimulation false;_v setPosATL \[_p#0,_p#1,0\];diag_log "\[WA AW1 SERVICE\] fixture=pook_tu22_INS physicsPinned=true";\};/);
 assert.match(fixture,/This does not certify physical landing or movement behaviour/);
 assert.match(fixture,/private _truckPos=if \(_class=="pook_tu22_INS"\) then \{getPosATL _v\}/);
 assert.match(fixture,/"AW1 Tu-22 fixture truck is in native range"/);
 assert.match(fixture,/_truck in _ammoCandidates && \{_truck in _fuelCandidates\}/);
 assert.match(fixture,/AW1 enemy service source rejected[\s\S]*?setVariable \["WA_BECTI_serviceUnrecoverable",false\];_g setVariable \["WA_BECTI_serviceRequisitionAt",0\]/,'the intentional enemy-source rejection is isolated from the following valid-source service case');
 const production=fs.readFileSync('tools/becti-assets/ai-service.sqf','utf8');
 assert.doesNotMatch(production,/enableSimulation|setPosATL/,'physics pinning must stay inside the audit fixture');
});
