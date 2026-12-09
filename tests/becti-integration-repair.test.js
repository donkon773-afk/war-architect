'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const taxonomy=require('../control-center/equipment-taxonomy'),e=require('../control-center/campaign-equipment');
test('actual variants keep roles separate from Arma Tank inheritance',()=>{
 for(const id of ['RHS_M2A2','rhs_bmp3mera_msv','rhs_bmd2k','TMT_ACV300_E_M242']){const c=e.catalog().find(r=>r.class===id);assert.equal(c.uiCategory,'IFV',id);assert.equal(c.category,'APC',id);}
 for(const id of ['rhsusf_m113d_usarmy','CUP_B_M113A3_Med_desert_USA'])assert.equal(e.catalog().find(r=>r.class===id).uiCategory,'APC',id);
 assert.equal(e.catalog().find(r=>r.class==='F16_B52_BLU').uiCategory,'FIGHTER');
 assert.equal(e.catalog().find(r=>r.class==='tbd_mtlb_shturm_sm').uiCategory,'ATGM');
 assert.equal(e.catalog().find(r=>r.class==='rhsusf_M142_usmc_WD').uiCategory,'MLRS');
});
test('unarmed UAV is classified from projectile damage and simulation',()=>{
 assert.equal(e.catalog().find(r=>r.class==='CUP_O_Pchela1T_RU').uiCategory,'UAV_RECON');
 assert.equal(taxonomy.vehicle({class:'UnknownUav',kind:'PLANE',isUav:true}).uiCategory,'UAV_UNKNOWN');
});
test('BECTI authors one selected catalog with separate native defense and purchase destinations',()=>{
 const d=require('../control-center/becti').defaults(),cat=new Map(e.catalog().map(r=>[r.class,r]));
 const config=require('../tools/validate-mission').parseConfig(require('../tools/becti-shop-config').config(d)).classes.CfgWarArchitectShop;
 for(const a of d.sides){const rows=Object.values(config.classes[a.side].classes.Rows.classes).map(r=>r.values),defense=require('../tools/becti-defense-config').source(a,cat);
  for(const r of a.shop){if(cat.get(r.class).buildMenu==='DEFENSE'){assert(!rows.some(v=>v.className===r.class));assert(defense.includes('_classes pushBack "'+r.class+'"'));}else assert(rows.some(v=>v.className===r.class&&v.price===r.price&&v.department==='FORCES'));}
  for(const g of a.gear)assert(rows.some(r=>r.className===g.class&&r.department==='GEAR'&&r.price===g.price));
 }
});
test('BECTI leaves explicitly selected VCOM conflicts out of the build and explains the excluded mod',async()=>{
 const modOps=require('../control-center/operation-mods'),mods=modOps.catalog(),ids=['3583496722','3014489307','1858075458','3315301903','721359761'];
 const selected=ids.map(id=>{const mod=mods.find(m=>String(m.workshopId)===id);assert(mod,'installed Workshop mod '+id);return mod;});
 const d=require('../control-center/becti').defaults(),battleAi=selected.find(m=>String(m.workshopId)==='3315301903');d.extraMods=[...new Set([...(d.extraMods||[]),battleAi.id])];const savedSelection=[...d.extraMods];
 // 02.11.2026: the excluded AI mod leaves the BECTI build with a warning instead of failing it
 const validated=modOps.validate(d.extraMods,{operationType:'becti'});assert.equal(validated.some(p=>/3315301903|Battle AI/i.test(p)),false);assert.match(validated.warnings.join(' '),/Мод «.*Battle AI.*» не подключён к BECTI: .*VCOM остаётся единственным контроллером ИИ/);
 assert.equal(require('../control-center/operations').modPaths(d).some(p=>/3315301903|Battle AI/i.test(p)),false);
 const inventory=require('../control-center/warlords-editor').inventory().mods,idOf=p=>inventory.find(m=>require('../control-center/mod-paths').identity(m.path)===require('../control-center/mod-paths').identity(p))?.workshopId;
 const policy=require('../control-center/operation-mod-conflicts').applyAiPolicy(selected.map(m=>inventory.find(row=>String(row.workshopId)===String(m.workshopId)).path),inventory,'becti');
 assert(policy.paths.some(p=>idOf(p)==='3583496722'),'VCOM b0s remains the primary controller');
 for(const id of ['3014489307','1858075458','3315301903','721359761'])assert(!policy.paths.some(p=>idOf(p)===id),'conflicting controller '+id+' is suppressed defensively');
 assert.deepEqual(d.extraMods,savedSelection,'the saved selection remains intact when preflight rejects the combination');
});
test('BECTI uses its scenario mod selection instead of restoring the shared Operations list',()=>{
 const workspace=require('../control-center/operations-workspace'),shared=['H:\\SteamLibrary\\steamapps\\common\\Arma 3\\!Workshop\\@Battle AI A3 v0.92','H:\\SteamLibrary\\steamapps\\common\\Arma 3\\!Workshop\\@Bastek'];
 const scenario=['H:\\SteamLibrary\\steamapps\\common\\Arma 3\\!Workshop\\@Australia FIXED'];
 assert.deepEqual(workspace.apply({type:'becti',extraMods:scenario},{values:{},extraMods:shared}).extraMods,scenario,'unchecked mods stay excluded from BECTI');
 assert.deepEqual(workspace.apply({type:'frontlineCampaign',extraMods:scenario},{values:{},extraMods:shared}).extraMods,shared,'other operation modes keep the shared profile');
});
test('BECTI registers enabled radar PVFs before initial vehicles are created',()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'wa-becti-radar-'));
 try{
  const built=require('../tools/build-becti-operation').build(require('../control-center/becti').defaults(),path.join(root,'operation'));
  const init=fs.readFileSync(path.join(built.output,'init.sqf'),'utf8'),radar=fs.readFileSync(path.join(built.output,'warArchitect/bectiRadarServerInit.sqf'),'utf8');
  const mission=fs.readFileSync(path.join(built.output,'mission.sqm'),'utf8'),airDefense=built.addonArtifacts.find(a=>a.prefix==='NeroAirDefense');
  assert(airDefense&&built.extraMods.includes(airDefense.mod),'the generated air-defense PBO is part of the BECTI launch');
  assert.match(mission,/addons\[\]=\{[^}]*"NeroAirDefense"/,'mission dependencies declare script-spawned NeroAirDefense classes');
  const early=init.indexOf('bectiRadarServerInit.sqf'),server=init.indexOf('Server\\Init\\Init_Server.sqf');
  assert(early>=0&&server>early,'server PVFs are ready before CTI startup');
  assert.match(init,/CTI_SM_RADAR[\s\S]{0,90}bectiRadarServerInit\.sqf/);
  assert.match(radar,/CTI_PVF_Server_ARTR_handle/);assert.match(radar,/CTI_PVF_Server_AIRR_handle/);
  const rhs=built.addonArtifacts.find(a=>a.provides==='A3_Data_F_Oldman_Loadorder');
  const loadorder=require('../tools/build-rhs-loadorder-addon');
  const nativeProvider=loadorder.pboProvides('H:/SteamLibrary/steamapps/common/Arma 3/Expansion/Addons',loadorder.patchName);
  assert.equal(Boolean(rhs),!nativeProvider,'generate the compatibility marker only when no native or selected PBO supplies it');
  if(rhs)assert.match(fs.readFileSync(path.join(rhs.source,'config.cpp'),'utf8'),/requiredAddons\[\]=\{"A3_Data_F_Oldman"\}/);
 }finally{
  if(path.dirname(root)!==path.resolve(os.tmpdir())||!path.basename(root).startsWith('wa-becti-radar-'))throw Error('Unsafe temporary BECTI fixture cleanup');
  fs.rmSync(root,{recursive:true,force:true});
 }
});
test('AI ATACMS carrier exposes a crewed firing turret to BECTI',()=>{
 const build=require('../tools/build-missile-profiles-addon').prepare(['H:/SteamLibrary/steamapps/common/Arma 3/!Workshop/@RHSUSAF']);
 const parsed=require('../tools/validate-mission').parseConfig(build.config),config=parsed.classes.CfgVehicles;
 assert.equal(config.classes.WA_M142_ATACMS_M39.parent,'rhsusf_himars_atacms_base','M39 inherits the native RHS launcher turret and weapon');
 assert.equal(config.classes.WA_M142_ATACMS_M39.values.scope,2,'M39 is a public vehicle class');
 assert.equal(config.classes.WA_M142_ATACMS_M39A1.parent,'rhsusf_himars_atacms_base','M39A1 retains the native crewed RHS launcher');
 const guided=parsed.classes.CfgWeapons.classes.WA_rhs_weap_atacms_guided;
 assert.equal(guided.parent,'rhs_weap_atacms_guided','the custom weapon inherits the installed guided ATACMS weapon');
 assert(!guided.values.magazines.includes('rhs_mag_mgm164_block2_1'),'the custom guided weapon omits the Block II magazine with missing ammo');
 assert(guided.values.magazines.includes('rhs_mag_mgm140b_1')&&guided.values.magazines.includes('rhs_mag_mgm164_block4_1'),'valid M39A1 and Block IV magazines remain available');
 assert.match(build.config,/class rhs_weap_atacms_guided;class WA_rhs_weap_atacms_guided:rhs_weap_atacms_guided/,'declare a custom child instead of reopening the RHS guided weapon');
 assert.match(build.config,/class rhsusf_himars_atacms_base;class WA_M142_ATACMS_M39:rhsusf_himars_atacms_base/,'derive launchers from the already loaded native HIMARS variant');
 assert.doesNotMatch(build.config,/class WA_M142_ATACMS_M39A1:[^{]+\{[^}]*class Turrets:/,'inherit the native HIMARS turret and swap only its loadout after spawn');
 assert.doesNotMatch(build.config,/class rhsusf_himars_atacms_base:rhsusf_himars_base|class rhs_weap_atacms_guided:/,'leave upstream RHS parent classes untouched');
 assert.match(build.config,/class Extended_InitPost_EventHandlers[\s\S]*class WA_M142_ATACMS_M39A1[\s\S]*NeroMS_atacms/,'M39A1 retains a guarded initialization fallback for inherited RHS variants');
 const loadout=fs.readFileSync(path.join(__dirname,'../addons/NeroMissileProfiles/functions/fn_atacmsLoadout.sqf'),'utf8');
 assert.match(loadout,/removeWeaponTurret \[_x,\[0\]\]/);assert.match(loadout,/addWeaponTurret \[_weapon,\[0\]\]/);assert.match(loadout,/magazinesTurret \[0\]/);assert.match(loadout,/rhs_mag_mgm140b_1/);
 assert.doesNotMatch(build.config,/class rhs_weap_atacms:rhs_weap_mlrs/,'do not attach the guided M39A1 magazine to the unguided launcher');
 for(const patch of ['A3_Data_F_Oldman_Loadorder','rhsusf_main','rhsusf_c_weapons','rhsusf_c_troops','rhsusf_c_heavyweapons','rhsusf_c_himars'])assert(build.config.includes('"'+patch+'"'),'load order declares direct dependency '+patch);
});
test('missile engine audit selects a range-valid fire mode and confirms physical launch events',()=>{
 const source=fs.readFileSync(path.join(__dirname,'../tools/becti-assets/audit-missiles.sqf'),'utf8');
 assert.match(source,/inRangeOfArtillery/);assert.match(source,/selectWeapon \[_state#0,_state#1,_fireMode\]/);assert.match(source,/magazinePhase/);assert.match(source,/magazinesTurret _path/);assert.match(source,/ammoAfter<_ammoBefore/);assert.match(source,/setMissileTarget \[_target,true\]/);assert.match(source,/physical flight reaches target/);assert.match(source,/aimedAtTarget/);assert.match(source,/WA_QA_fired/);assert.doesNotMatch(source,/WA_QA_missileThreads/);
 const helper=source.indexOf('private _readAmmo='),vehicleBranch=source.indexOf('if (_v isKindOf "OTR21_Base")',helper);assert(helper>=0&&vehicleBranch>helper,'the ammunition counter must stay in scope for both ordinary and SS-21 launch paths');
 const integration=fs.readFileSync(path.join(__dirname,'../tools/becti-assets/audit-integration.sqf'),'utf8');assert(integration.includes('configSourceAddonList _himars'));assert(integration.includes('RHS HIMARS parent and turret retained'));assert(integration.includes('M39 and M39A1 inherit public native HIMARS vehicles'));assert(integration.includes('M39A1 custom guided weapon retains RHS launch system'));assert(source.includes('ATACMS variant loadout applied'));
});
test('curator watcher includes manually added curators, modules and native attribute windows',()=>{
 const init=fs.readFileSync(path.join(__dirname,'../addons/NeroCurator/functions/fn_init.sqf'),'utf8'),attributes=fs.readFileSync(path.join(__dirname,'../addons/NeroCurator/functions/fn_attributes.sqf'),'utf8');
 assert(init.includes('forEach allCurators'));assert(init.includes('allMissionObjects "Logic"'));assert(init.includes('CuratorObjectDoubleClicked'));assert(attributes.includes('_entity call BIS_fnc_showCuratorAttributes'));assert(!/if\s*\([^\n]*!dialog/.test(attributes));assert(!/assignCurator\s/.test(init));
});
