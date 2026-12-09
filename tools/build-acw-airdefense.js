'use strict';
// Local compatibility addon; Workshop PBOs are read-only. Optional POOK dependency.
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const {decodeRap}=require('./read-world-config'),{readEntry}=require('./read-pbo-entry');
const root=path.resolve(__dirname,'..');
const pbo='H:/SteamLibrary/steamapps/common/Arma 3/!Workshop/@POOK SAM PACK/addons/pook_SAM_Base.pbo';
const cfg=decodeRap(readEntry(pbo,'config.bin'));
const table=n=>Object.entries(cfg.classes).find(([k])=>k.toLowerCase()===n.toLowerCase())[1].classes;
const vehicles=table('CfgVehicles'),ammo=table('CfgAmmo');
const val=v=>Array.isArray(v)?'{'+v.map(val).join(',')+'}':typeof v==='string'?JSON.stringify(v):String(v);
function emit(name,n){return 'class '+name+(n.parent?':'+n.parent:'')+' {'+(n.deletes||[]).map(x=>'delete '+x+';').join('')+Object.entries(n.values||{}).map(([k,v])=>k+(Array.isArray(v)?'[]':'')+'='+val(v)+';').join('')+Object.entries(n.classes||{}).map(([k,v])=>emit(k,v)).join('')+'};';}
function activeNode(n,range){
 for(const [key,c]of Object.entries(n.classes||{})){
  if(c.values?.componentType==='ActiveRadarSensorComponent'){
   c.values={...c.values,minTrackableATL:5,maxTrackableSpeed:3000,allowsMarking:1,typeRecognitionDistance:range*0.8};
   c.classes.AirTarget.values={...c.classes.AirTarget.values,minRange:range*0.5,maxRange:range,objectDistanceLimitCoef:-1,viewDistanceLimitCoef:-1};
  }else activeNode(c,range);
 }
}
const outs=[],parents=new Set(),changes=[];
for(const [name,raw]of Object.entries(vehicles)){
 const components=raw.classes?.Components;if(!components||!JSON.stringify(components).includes('ActiveRadarSensorComponent'))continue;
 const n={parent:raw.parent,values:{reportRemoteTargets:1,receiveRemoteTargets:1},classes:{Components:{values:{},classes:{SensorsManagerComponent:structuredClone(components.classes.SensorsManagerComponent)}}}};
 const range=/ANMPQ53|ANTPY2|ANTPS59|64N6|91N6|96L6|92N6/.test(name)?40000:/9K37|9K317|NASAMS/.test(name)?24000:/SA8|9K33|96K6|SA19/.test(name)?16000:32000;
 n.values.ACW_detectionRange=range;n.values.ACW_patriot=0;
 const sensorRows=Object.values(n.classes.Components.classes.SensorsManagerComponent.classes.Components.classes);
 n.values.ACW_scanSector=Math.max(...sensorRows.filter(v=>v.values?.componentType==='ActiveRadarSensorComponent').map(v=>v.values.angleRangeHorizontal||360));
activeNode(n,range);parents.add(raw.parent);outs.push([name,n]);changes.push({class:name,radarRange:range});
}
// Patriot uses radar datalink only, never an invisible self-contained search radar.
for(const name of ['pook_MIM104_PAC3_Base','pook_MIM104_PAC2_Base']){
 const raw=vehicles[name];const n={parent:raw.parent,values:{reportRemoteTargets:1,receiveRemoteTargets:1,ACW_patriot:1},classes:{
  Components:{values:{},classes:{SensorsManagerComponent:{values:{},classes:{Components:{values:{},classes:{DataLinkSensorComponent:{parent:'SensorTemplateDataLink',values:{allowsMarking:1},classes:{AirTarget:{values:{minRange:34000,maxRange:34000,objectDistanceLimitCoef:-1,viewDistanceLimitCoef:-1}},GroundTarget:{values:{minRange:0,maxRange:0}}}},
   // a player at the launcher can acquire by himself out to 18 km; anything further still needs a radar on the link
   ACWLauncherRadar:{parent:'SensorTemplateActiveRadar',values:{componentType:'ActiveRadarSensorComponent',angleRangeHorizontal:360,angleRangeVertical:100,maxTrackableSpeed:1200,minTrackableATL:10,allowsMarking:1,typeRecognitionDistance:12000,animDirection:''},classes:{AirTarget:{values:{minRange:18000,maxRange:18000,objectDistanceLimitCoef:-1,viewDistanceLimitCoef:-1}},GroundTarget:{values:{minRange:0,maxRange:0}}}}}}}}}},
  // POOK's fired handler independently switches radar off after a missile flight.
  // Keep effects but use engine guidance; mission controller owns target assignment.
  Eventhandlers:{parent:'DefaultEventhandlers',values:{init:'',fired:'',incomingMissile:'',killed:''}}
 }};
 const oldSensors=raw.classes?.Components?.classes?.SensorsManagerComponent?.classes?.Components?.classes||{};
 n.classes.Components.classes.SensorsManagerComponent.classes.Components.deletes=Object.keys(oldSensors).filter(x=>x!=='DataLinkSensorComponent');
 const i=outs.findIndex(x=>x[0]===name);if(i>=0)outs.splice(i,1);outs.push([name,n]);parents.add(raw.parent);
}
const ammoOut=[],ammoParents=new Set();
for(const name of ['M_MIMPAC3_AA','M_MIMPAC2_AA','M_57E6_AA','SA8_M_9M33','M_9M38_AA','M_9M332_AA','pook_NASAMS_AIM120_SAM','zsuM4_Strela_AA']){
 const raw=ammo[name];if(!raw)continue;
 const patriot=/MIMPAC/.test(name);
 const n={parent:raw.parent,values:{missileLockMinTime:1,missileLockMaxTime:2.5},classes:{}};
 // +5% agility is a gameplay adjustment, not a claim about real missile G limits.
 if(raw.values.maneuvrability)n.values.maneuvrability=Math.round(raw.values.maneuvrability*1.05);
 if(name==='M_57E6_AA')n.values.maxSpeed=1300;
 // Countermeasure resistance (0..1) is game balance by seeker type; never lowered below the mod's own value.
 const cm={M_MIMPAC3_AA:0.97,M_MIMPAC2_AA:0.95,pook_NASAMS_AIM120_SAM:0.95,M_9M38_AA:0.92,M_57E6_AA:0.92,SA8_M_9M33:0.9,M_9M332_AA:0.9,zsuM4_Strela_AA:0.75}[name];
 n.values.cmImmunity=Math.max(Number(raw.values.cmImmunity??raw.values.cmimmunity)||0,cm);
 if(patriot){Object.assign(n.values,{manualControl:0,airLock:2,irLock:0,laserLock:0,weaponLockSystem:24,missileLockMaxDistance:34000,maxControlRange:34000,timeToLive:65,effectsMissile:"missile2"});
  n.classes.Components=structuredClone(raw.classes.Components);activeNode(n,34000);
 }
 ammoParents.add(raw.parent);ammoOut.push([name,n]);changes.push({ammo:name,values:n.values});
}
const declared=new Set(outs.map(([n])=>n)),declaredAmmo=new Set(ammoOut.map(([n])=>n));
function ordered(rows){const by=new Map(rows),done=new Set(),out=[];function visit(n){if(done.has(n))return;const v=by.get(n);if(by.has(v.parent))visit(v.parent);done.add(n);out.push([n,v]);}for(const [n]of rows)visit(n);return out;}
const config='class CfgPatches {class ACW_PookAirDefense {requiredVersion=2.18;requiredAddons[]={"pook_SAM_Base","pook_MIM104","A3_Data_F_Sams_Loadorder"};skipWhenMissingDependencies=1;units[]={};weapons[]={};};};class SensorTemplateDataLink;class SensorTemplateActiveRadar;class SensorTemplatePassiveRadar;class SensorTemplateAntiRadiation;class SensorTemplateIR;class SensorTemplateLaser;class SensorTemplateVisual;class SensorTemplateNV;class DefaultEventhandlers;class CfgVehicles {'+
 [...parents].filter(p=>p&&!declared.has(p)).map(p=>'class '+p+';').join('')+ordered(outs).map(([n,v])=>emit(n,v)).join('\n')+'};class CfgAmmo {'+
 [...ammoParents].filter(p=>!declaredAmmo.has(p)).map(p=>'class '+p+';').join('')+ammoOut.map(([n,v])=>emit(n,v)).join('\n')+'};class CfgWeapons {class MissileLauncher;class pook_MIMPAC3:MissileLauncher {maxRange=34000;midRange=17000;maxRangeProbab=0.8;weaponLockDelay=3;};class pook_MIMPAC2:pook_MIMPAC3 {maxRange=34000;};};';
require('./validate-mission').parseConfig(config.replace(/\bdelete\s+\w+;/g,""),{rejectDuplicateDeclarations:true});
const source=path.join(root,'addons/ACWPookAirDefense');fs.mkdirSync(source,{recursive:true});fs.writeFileSync(path.join(source,'config.cpp'),config);
const out=path.join(root,'dist/acw-air-upgrade');fs.mkdirSync(path.join(out,'addons'),{recursive:true});
fs.writeFileSync(path.join(out,'changes.json'),JSON.stringify({sourcePbo:pbo,changes,notes:'34km is scenario balance; unknown real-world values remain native. 57E6 speed reference: https://rostec.ru/en/directions/weapons/products-projects/the-pantsir-s1m-anti-aircraft-missile-and-gun-system-suitable-for-mounting-on-various-types-of-chass/'},null,2));
const run=cp.spawnSync('powershell.exe',['-NoProfile','-File',path.join(root,'tools/pack-pbo.ps1'),'-SourceDir',source,'-OutputDir',path.join(out,'addons'),'-OutputPbo','acw_pook_airdefense.pbo','-Prefix','ACWPookAirDefense'],{encoding:'utf8',windowsHide:true});if(run.status!==0)throw Error(run.stdout+run.stderr);
console.log(JSON.stringify({out,vehicles:outs.length,ammo:ammoOut.length}));
