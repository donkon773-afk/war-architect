'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {parseConfig}=require('../tools/validate-mission'),equipment=require('../control-center/campaign-equipment');
// Explicit fixture mods: the user's last launch may omit the audited class owner.
function fixtureMods(){const names=['@CUP Vehicles','@3CB Factions','@RE- RHS Escalation','@ace'];return names.map(name=>{const mod=require('../control-center/warlords-editor').inventory().mods.find(m=>m.name===name);assert(mod,'Fixture mod missing: '+name);return mod.path;});}
test('air-defense definitions exclude an audited override when its owning mod is disabled',()=>{
 const mods=fixtureMods().filter(p=>path.basename(p)!=='@RE- RHS Escalation');
 const result=require('../tools/build-air-defense-addon').prepare(mods,{vehicleClasses:['rhs_zsu234_aa']});
 const cfg=parseConfig(result.config,{rejectDuplicateDeclarations:true});
 assert.equal(cfg.classes.CfgNeroAirDefense.classes.rhs_zsu234_aa,undefined);
});
test('stationary config uses derived classes, limited local sensors, no mobile patches and preserves ammo stocks',()=>{
 const mods=fixtureMods();
 const result=require('../tools/build-air-defense-addon').prepare(mods),cfg=parseConfig(result.config,{rejectDuplicateDeclarations:true}),defs=cfg.classes.CfgNeroAirDefense.classes;
 assert.equal(cfg.classes.CfgNeroAirDefense.values.linkRadius,3000);assert.ok(result.stationaryVariants>10);
 for(const id of ['B_SAM_System_03_F','O_SAM_System_04_F']){const d=defs[id].values,v=cfg.classes.CfgVehicles.classes[d.spawnClass];assert.equal(d.missileRange,5000);assert.equal(v.parent,id);assert.equal(v.classes.Components.classes.SensorsManagerComponent.classes.Components.classes.ActiveRadarSensorComponent.classes.AirTarget.values.maxRange,5500);}
 for(const id of ['O_APC_Tracked_02_AA_F','CUP_O_2S6_RU','rhs_zsu234_aa']){assert.equal(defs[id].values.stationary,0);assert.equal(defs[id].values.spawnClass,id);assert.equal(cfg.classes.CfgVehicles.classes[id],undefined);}
 assert.equal(cfg.classes.CfgMagazines.classes.NeroAD_B_ace_missile_sam_patriot.values.count,undefined);assert.equal(cfg.classes.CfgMagazines.classes.NeroAD_R_ace_missile_sam_patriot.values.count,undefined);
 assert.equal(cfg.classes.CfgAmmo.classes.NeroAD_R_ace_missile_sam_patriot.values.missileLockMaxDistance,50000);
 for(const d of Object.values(defs).filter(d=>d.values.stationary===1 && d.values.category==='AAA' && d.values.gunRange>0 && d.values.magazinePairs.length===0)){assert.equal(d.values.localRange,d.values.gunRange);assert.equal(d.values.missileRange,0);}
 assert.equal(cfg.classes.CfgAmmo.classes.NeroAD_R_ace_missile_sam_patriot.values.timeToLive,180);assert.equal(cfg.classes.CfgAmmo.classes.NeroAD_R_ace_missile_sam_patriot.values.maneuvrability,24);assert.equal(cfg.classes.CfgAmmo.classes.NeroAD_R_ace_missile_sam_patriot.classes.ace_missileguidance.values.enabled,0);assert.equal(cfg.classes.CfgAmmo.classes.NeroAD_R_ace_missile_sam_patriot.values.manualControl,0);
 assert.equal(cfg.classes.CfgAmmo.classes.NeroAD_AheadFragment.values.indirectHit,0);assert.equal(cfg.classes.CfgAmmo.classes.NeroAD_AheadFragment.values.timeToLive,.6);
});
test('radar-network keeps mobile anti-air on native AI-creatable vehicle classes',()=>{
 const mods=fixtureMods();
 const result=require('../tools/build-air-defense-addon').prepare(mods,{radarNetwork:true}),cfg=parseConfig(result.config,{rejectDuplicateDeclarations:true}),defs=cfg.classes.CfgNeroAirDefense.classes;
 for(const id of ['O_APC_Tracked_02_AA_F','CUP_O_2S6_RU','rhs_zsu234_aa','CUP_O_UAZ_AA_RU','UK3CB_O_2S6M_Tunguska_VPV']){const d=defs[id].values;assert.equal(d.stationary,0,id);assert.equal(d.spawnClass,id,id);assert.equal(cfg.classes.CfgVehicles.classes['NeroAD_V_'+id],undefined,id);}
 const [radarId,radar]=Object.entries(defs).find(([,d])=>d.values.category==='RADAR');assert.ok(radar);assert.notEqual(radar.values.spawnClass,radarId);assert.ok(cfg.classes.CfgVehicles.classes[radar.values.spawnClass]);
});
test('operation air-defense addon requires only selected classes and their owning CfgPatches',()=>{
 const mods=JSON.parse(fs.readFileSync(path.join(__dirname,'../control-center/data/operations-launch.json'),'utf8')).mods,selected=['B_SAM_System_03_F','CUP_O_2S6_RU'];
 const result=require('../tools/build-air-defense-addon').prepare(mods,{radarNetwork:true,vehicleClasses:selected}),cfg=parseConfig(result.config,{rejectDuplicateDeclarations:true});
 const defs=cfg.classes.CfgNeroAirDefense.classes,required=cfg.classes.CfgPatches.classes.NeroAirDefense.values.requiredAddons;
 assert.deepEqual(Object.keys(defs).sort(),selected.slice().sort());
 assert.ok(required.includes('A3_Static_F_Sams_SAM_System_03'));
 assert.ok(required.includes('CUP_TrackedVehicles_2S6M'));
 assert.ok(!required.some(name=>/^UK3CB_Factions_AAF_/.test(name)));
});
test('defense catalog recognizes gun CIWS and excludes counter-mortar and airborne radar from ground radar role',()=>{
 const c=equipment.catalog();for(const id of ['B_AAA_System_01_F','E22_B_JC_W_AAA_System_01_F'])assert.equal(c.find(x=>x.class===id).category,'AAA');
 assert.equal(c.find(x=>x.class==='b_afougf_lcmr_radar').category,'STATIC');assert.equal(c.find(x=>x.class==='UK3CB_CSAT_F_O_Bell412_Radar').category,'HELICOPTER');
});

test("config parser retains numeric class names and scientific numeric values",()=>{const c=parseConfig("class 1Rnd_Test {a=1e-10;b=1e10;};");assert.equal(c.classes["1Rnd_Test"].values.a,1e-10);assert.equal(c.classes["1Rnd_Test"].values.b,1e10);});

test("generated addon validator rejects the engine-fatal repeated forward class declaration",()=>{assert.throws(()=>parseConfig("class CfgAmmo {class M_Titan_AA_static;class M_Titan_AA_static;};",{rejectDuplicateDeclarations:true}),/Duplicate class declaration/);assert.doesNotThrow(()=>parseConfig("class CfgAmmo {class Parent;class Child:Parent {};};",{rejectDuplicateDeclarations:true}));});

test("air-defense compatibility extends native launchers without replacing turrets or fire modes",()=>{
 const mods=JSON.parse(fs.readFileSync(path.join(__dirname,"../control-center/data/operations-launch.json"))).mods;
 const a=require("../tools/build-air-defense-addon").prepare(mods),cfg=parseConfig(a.config,{rejectDuplicateDeclarations:true});
 const patriot=cfg.classes.CfgWeapons.classes.ace_missile_sam_patriot;
 assert(patriot.values.magazines.includes('ace_missile_sam_patriot'));
 assert(patriot.values.magazines.includes('NeroAD_B_ace_missile_sam_patriot'));
 assert(patriot.values.magazines.includes('NeroAD_R_ace_missile_sam_patriot'));
 assert.equal(patriot.classes.LoalDistance,undefined);
 assert(!Object.keys(cfg.classes.CfgWeapons.classes).some(n=>n.startsWith('NeroAD_W_')));
 for(const d of Object.values(cfg.classes.CfgNeroAirDefense.classes))assert.deepEqual(d.values.weaponPairs,[]);
 for(const v of Object.values(cfg.classes.CfgVehicles.classes).filter(v=>v.values.NeroAD_original)){assert.equal(v.classes.Turrets,undefined);assert.equal(cfg.classes.CfgVehicles.classes[v.parent]._forward,true);}
});

test('campaign mobility follows physical launcher stationarity and redeploys mobile support vehicles',()=>{
 const buy=fs.readFileSync('tools/campaign-assets/fn_campaignBuy.sqf','utf8'),crew=fs.readFileSync('tools/campaign-assets/fn_campaignBuyCrew.sqf','utf8'),loop=fs.readFileSync('tools/campaign-assets/fn_campaignEquipmentLoop.sqf','utf8');
 for(const source of [buy,crew]){assert.match(source,/CfgNeroAirDefense[\s\S]{0,100}stationary/);assert.match(source,/isKindOf "StaticWeapon"/);assert.doesNotMatch(source,/\["SAM","RADAR"\][^;]{0,80}stationary/);}
 assert.match(loop,/!\(_vehicle getVariable \["NeroOP_stationary",false\]\)/);
 assert.match(loop,/if \(_vehicle getVariable \["NeroOP_support",false\] \|\| \{_drone\}\) then \{_target=\[_side,getPosATL _vehicle\] call NeroOP_fnc_campaignDefense/);
});
