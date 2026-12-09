'use strict';
// Scenario-specific derived classes: never patch the mobile originals or Workshop files.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {decodeRap}=require('./read-world-config'),{readEntry}=require('./read-pbo-entry');
const root=path.resolve(__dirname,'..'),evidence=path.join(root,'docs/air-defense-audit-2026-10-13/config-evidence.json');
let data;const id=s=>{if(!/^[A-Za-z0-9_]+$/.test(s))throw Error('Unsafe installed config identifier: '+s);return s;},q=s=>JSON.stringify(s),arr=x=>'{'+x.map(q).join(',')+'}';
const configArray=a=>'{'+a.map(v=>Array.isArray(v)?configArray(v):typeof v==='string'?q(v):v).join(',')+'}';
function prepare(modPaths,{radarNetwork=false,patriotBMD=false,vehicleClasses}={}){
 radarNetwork=radarNetwork||patriotBMD;
 data??=JSON.parse(fs.readFileSync(evidence,'utf8'));const identity=require('../control-center/mod-paths').identity,enabled=new Set(modPaths.map(identity));
 const selectedClasses=Array.isArray(vehicleClasses)?new Set(vehicleClasses.map(id)):null;
 const assets=require('../control-center/campaign-equipment').assets(),catalog=require('../control-center/campaign-equipment').catalog(),byAsset=new Map(assets.map(a=>[a.class,a])),byCatalog=new Map(catalog.map(a=>[a.class,a]));
 const rows=data.rows.filter(r=>{const c=byCatalog.get(r.class);return (!selectedClasses||selectedClasses.has(r.class))&&c&&c.kind==='GROUND'&&['AAA','SAM','RADAR'].includes(c.category)&&(r.origin?.mod==='Arma 3'||r.origin?.pbo&&enabled.has(identity(path.dirname(path.dirname(r.origin.pbo)))));});
 const ammo=new Map(),magazines=new Map(),weapons=new Map(),vehicles=[],definitions=[],required=new Set(['A3_Weapons_F','A3_Static_F','A3_Data_F']);
 const selectedMods=require('../control-center/warlords-editor').inventory().mods.filter(m=>enabled.has(path.resolve(m.path).toLowerCase()));
 // Original classes may be patched by ACE; load the scenario addon after every selected addon.
 // Optional compatibility addons can be skipped by Arma; never require the whole inventory.
 for(const m of selectedMods.filter(m=>path.basename(m.path).toLowerCase()==='@ace'))for(const p of m.patches||[])if(['ace_missileguidance','ace_missile_sam'].includes(p))required.add(p);
 const patches=new Map();const originConfig=r=>{const key=r.origin.pbo+'|'+r.origin.entry;if(!patches.has(key))patches.set(key,decodeRap(readEntry(r.origin.pbo,r.origin.entry)));return patches.get(key);};
 const requireOwningPatch=(r,base)=>{
  if(!r.origin?.pbo)return;
  const declarations=Object.entries(originConfig(r).classes.CfgPatches?.classes||{});
  const owners=declarations.filter(([,patch])=>(patch.values?.units||[]).includes(base)).map(([name])=>name);
  if(owners.length===1){required.add(id(owners[0]));return;}
  // 02.11.2026: several patches of the same config (one PBO) list the class, e.g. CUP Terrains Core
  // CUP_CAMisc_E_WF + CAMisc_E_WF for US_WarfareBAntiAirRadar_EP1: they load together, so all are required.
  if(owners.length>1){for(const owner of owners)required.add(id(owner));return;}
  if(declarations.length===1){required.add(id(declarations[0][0]));return;}
  if(declarations.length>1)throw Error('Cannot determine owning CfgPatch for air-defense class '+base+' in '+r.origin.pbo+'::'+r.origin.entry);
  // Some legacy POOK vehicle PBOs declare CfgVehicles without a CfgPatches block.
  // Their selected mod path is loaded before this generated addon.
 };
 for(const r of rows){const c=byCatalog.get(r.class),base=id(r.class),stationary=byAsset.get(r.class)?.kind==='STATIC',radars=r.sensors.filter(s=>(s.values.componenttype||s.id)==='ActiveRadarSensorComponent');
  requireOwningPatch(r,base);
  const allMagazines=r.turrets.flatMap(t=>t.magazines),missiles=allMagazines.filter(m=>m.projectile.simulation==='shotMissile'),bulletMagazines=allMagazines.filter(m=>m.projectile.simulation==='shotBullet');
  const nativeMissileRange=Math.max(0,...missiles.map(m=>Number(m.projectile.missilelockmaxdistance)||0));
  const gunWeapons=r.weaponDetails.filter(w=>(w.values.magazines||[]).some(m=>bulletMagazines.some(x=>x.id===m)));
  const gunRange=Math.max(0,...gunWeapons.flatMap(w=>[w.values.maxrange,...w.modes.map(m=>m.values.maxrange)]).map(x=>Number(x)||0));
  const localMissile=missiles.length?(radarNetwork?Math.min(nativeMissileRange||4500,4500):stationary?Math.min(nativeMissileRange||5000,5000):nativeMissileRange):0;
  const localRange=radarNetwork?Math.min(4500,Math.max(gunRange,localMissile)):Math.max(gunRange,localMissile),radarRange=radarNetwork&&c.category==='RADAR'?16000:Math.max(0,...radars.map(s=>s.air?.maxrange||0));
  if(c.category==='RADAR'&&!radarRange)continue;
  const pairs=[],replacement=new Map(),weaponReplacement=new Map();
  if(stationary&&c.category!=='RADAR'){
   for(const m of missiles){if(replacement.has(m.id))continue;const nativeAmmo=id(m.ammo),nativeMagazine=id(m.id),basic='NeroAD_B_'+nativeMagazine,remote='NeroAD_R_'+nativeMagazine;
    for(const [name,range]of [['NeroAD_B_'+nativeAmmo,localMissile],['NeroAD_R_'+nativeAmmo,radarNetwork?16000:50000]])ammo.set(name,{parent:nativeAmmo,range,patriot:patriotBMD&&/patriot|mim.?104/i.test(r.label||base)});
    magazines.set(basic,{parent:nativeMagazine,ammo:'NeroAD_B_'+nativeAmmo});magazines.set(remote,{parent:nativeMagazine,ammo:'NeroAD_R_'+nativeAmmo});replacement.set(m.id,basic);pairs.push([basic,remote]);
   }
   for(const w of r.weaponDetails){if(!(w.values.magazines||[]).some(m=>replacement.has(m)))continue;const name='NeroAD_W_'+id(w.id),stock=new Set(w.values.magazines||[]);for(const [basic,remote]of pairs){stock.add(basic);stock.add(remote);}weapons.set(name,{parent:w.id,stock:[...stock],modes:w.modes.map(m=>({id:m.id,values:m.values}))});}
   // Preserve inherited turret layout; only override paths with modified missile weapons.
   function turretTree(parentPath=[]){const children=r.turrets.filter(t=>t.path.length===parentPath.length+1&&parentPath.every((p,i)=>t.path[i]===p));if(!children.length)return '';return 'class Turrets:Turrets {'+children.map(t=>{const name=id(t.path.at(-1));return 'class '+name+':'+name+' {'+(t.weapons.some(w=>weaponReplacement.has(w))?'weapons[]='+arr(t.weapons.map(w=>weaponReplacement.get(w)||w))+';magazines[]='+arr(t.magazines.map(m=>replacement.get(m.id)||m.id))+';':'')+turretTree(t.path)+'};';}).join('')+'};';}
   const sensorRange=radarNetwork?4500:localRange+500;const sensor=name=>'class '+name+' {'+(name==='DataLinkSensorComponent'?'componentType="DataLinkSensorComponent";class AirTarget {minRange=0;maxRange=0;objectDistanceLimitCoef=-1;viewDistanceLimitCoef=-1;};class GroundTarget {minRange=0;maxRange=0;objectDistanceLimitCoef=-1;viewDistanceLimitCoef=-1;};':'componentType='+q(name)+';angleRangeHorizontal=360;angleRangeVertical=120;maxTrackableSpeed=1500;class AirTarget {minRange='+sensorRange+';maxRange='+sensorRange+';objectDistanceLimitCoef=-1;viewDistanceLimitCoef=-1;};class GroundTarget {minRange=0;maxRange=0;};')+'};';
   function turretDeclarations(parentPath=[]){const children=r.turrets.filter(t=>t.path.length===parentPath.length+1&&parentPath.every((p,i)=>t.path[i]===p));if(!children.length)return '';return 'class Turrets {'+children.map(t=>'class '+id(t.path.at(-1))+(r.turrets.some(c=>c.path.length>t.path.length&&t.path.every((p,i)=>c.path[i]===p))?' {'+turretDeclarations(t.path)+'};':';')).join('')+'};';}
   vehicles.push('class '+base+';class NeroAD_V_'+base+':'+base+' {scope=2;scopeCurator=2;displayName='+q('[NeroAI AD] '+(r.label||base))+';NeroAD_original='+q(base)+';reportRemoteTargets=0;receiveRemoteTargets=0;class Components {class SensorsManagerComponent {class Components {'+['ActiveRadarSensorComponent','IRSensorComponent','VisualSensorComponent','DataLinkSensorComponent'].map(sensor).join('')+'};};};'+'};');
  }
  // Mobile AA variants were reported by Arma as "non-ai vehicle" when the
  // factory asked the inherited sensor-only class to spawn. Keep their native
  // CfgVehicles class so VCOM, crews and vehicle AI can use the actual platform.
  // Only stationary launchers and radar vehicles need derived sensor classes.
  if(radarNetwork&&c.category==='RADAR')vehicles.push('class '+base+';class NeroAD_V_'+base+':'+base+' {scope=2;scopeCurator=2;NeroAD_original='+q(base)+';reportRemoteTargets=1;receiveRemoteTargets=1;class Components {class SensorsManagerComponent {class Components {class ActiveRadarSensorComponent {componentType="ActiveRadarSensorComponent";angleRangeHorizontal=360;angleRangeVertical=180;maxTrackableSpeed='+(patriotBMD?4000:1800)+';class AirTarget {minRange=16000;maxRange=16000;objectDistanceLimitCoef=-1;viewDistanceLimitCoef=-1;};class GroundTarget {minRange=0;maxRange=0;};};};};};};');
  const spawn=(stationary&&c.category!=='RADAR'||radarNetwork&&c.category==='RADAR')?'NeroAD_V_'+base:base;
  definitions.push('class '+base+' {category='+q(c.category)+';stationary='+Number(stationary)+';localRange='+localRange+';missileRange='+localMissile+';gunRange='+gunRange+';radarRange='+radarRange+';ahead='+Number(/skynex/i.test(r.label||'')||/JCA.*AAA_System/i.test(base))+';spawnClass='+q(spawn)+';magazinePairs[]={'+pairs.map(p=>arr(p)).join(',')+'};originalMagazinePairs[]={'+[...replacement.entries()].map(([original,basic])=>arr([original,basic])).join(',')+'};weaponPairs[]={'+[...weaponReplacement.entries()].map(p=>arr(p)).join(',')+'};turretPaths[]={'+r.turrets.map(t=>configArray(t.path.map((_,i)=>{const siblings=r.turrets.filter(c=>c.path.length===i+1&&t.path.slice(0,i).every((p,j)=>c.path[j]===p));return siblings.findIndex(c=>c.path[i]===t.path[i]);}))).join(',')+'};};');
 }
 const externals=rows=>[...new Set(rows.map(r=>r.parent))].map(p=>'class '+p+';').join('');
 function ammoClass([name,a]){const track=a.patriot?4000:1500;return 'class '+name+':'+a.parent+' {manualControl=0;airLock=2;irLock=0;laserLock=0;cmImmunity=0.97;maneuvrability='+(a.patriot?40:24)+';simulationStep='+(a.patriot?0.0025:0.01)+';'+(a.patriot?'maxSpeed=1600;typicalSpeed=1400;thrust=500;missileLockMinDistance=500;NeroAD_bmd=1;':'')+'weaponLockSystem=24;class ace_missileguidance {enabled=0;};missileLockMaxDistance='+a.range+';maxControlRange='+a.range+';'+(a.patriot?'timeToLive=35;thrustTime=12;':a.range>5000?'timeToLive=180;thrustTime=180;':'')+'missileLockMaxSpeed='+track+';class Components {class SensorsManagerComponent {class Components {class ActiveRadarSensorComponent {componentType="ActiveRadarSensorComponent";angleRangeHorizontal=170;angleRangeVertical=170;maxTrackableSpeed='+track+';class AirTarget {minRange='+a.range+';maxRange='+a.range+';objectDistanceLimitCoef=-1;viewDistanceLimitCoef=-1;};class GroundTarget {minRange=0;maxRange=0;};};class DataLinkSensorComponent {componentType="DataLinkSensorComponent";class AirTarget {minRange=0;maxRange=0;objectDistanceLimitCoef=-1;viewDistanceLimitCoef=-1;};class GroundTarget {minRange=0;maxRange=0;objectDistanceLimitCoef=-1;viewDistanceLimitCoef=-1;};};};};};};';}
 const nativeParents=Object.fromEntries(Object.entries(require('./air-defense-weapon-parents.json').parents).map(([name,parent])=>[name.toLowerCase(),parent]));
 const patchedWeapons=[...weapons.values()].map(w=>{const parent=nativeParents[w.parent.toLowerCase()];if(!parent)throw Error('Missing native weapon parent: '+w.parent);return 'class '+w.parent+':'+id(parent)+' {magazines[]='+arr(w.stock)+';};';});
 const weaponClasses=new Set([...weapons.values()].map(w=>w.parent));
 const weaponBases=[...new Set([...weapons.values()].map(w=>nativeParents[w.parent.toLowerCase()]))].filter(n=>!weaponClasses.has(n)).map(n=>'class '+id(n)+';').join('');
 const weaponConfig=weaponBases+require('./build-missile-profiles-addon').orderOverrides(patchedWeapons).join('');
 const text='class CfgPatches {class NeroAirDefense {requiredVersion=2.18;requiredAddons[]='+arr([...required].sort())+';units[]='+arr(definitions.filter(d=>d.includes('spawnClass="NeroAD_V_')).map(d=>d.match(/spawnClass="([^"]+)/)[1]))+';weapons[]={};};};\nclass CfgNeroAirDefense {version=1;linkRadius=3000;patriotBMD='+Number(patriotBMD)+';'+definitions.join('\n')+'};\nclass CfgAmmo {'+externals([...ammo.values()])+[...ammo].map(ammoClass).join('\n')+'class B_35mm_AA;class NeroAD_AheadBurst:B_35mm_AA {hit=0;indirectHit=1;indirectHitRange=2;timeToLive=0.2;};class B_127x99_Ball;class NeroAD_AheadFragment:B_127x99_Ball {hit=8;indirectHit=0;indirectHitRange=0;timeToLive=0.6;airFriction=-0.001;};};\nclass CfgMagazines {'+externals([...magazines.values()])+[...magazines].map(([n,m])=>'class '+n+':'+m.parent+' {ammo='+q(m.ammo)+';};').join('\n')+'};\nclass CfgWeapons {'+weaponConfig+'};\nclass CfgVehicles {'+vehicles.join('\n')+'};\n';
 require('./validate-mission').parseConfig(text,{rejectDuplicateDeclarations:true});
 const hash=crypto.createHash('sha256').update(text).digest('hex').slice(0,12),mod=path.join(root,'dist/air-defense-candidates','@NeroAI_AirDefense_'+hash),source=path.join(mod,'source');fs.mkdirSync(source,{recursive:true});fs.mkdirSync(path.join(mod,'addons'),{recursive:true});fs.writeFileSync(path.join(source,'config.cpp'),text);
 return {mod,source,pbo:path.join(mod,'addons/NeroAirDefense.pbo'),prefix:'NeroAirDefense',hash,classes:definitions.length,stationaryVariants:vehicles.length,config:text};
}
module.exports={prepare};
