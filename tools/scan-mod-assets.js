"use strict";
/* Catalog of buyable infantry and vehicles for the Warlords editor, the setups and the operations.
 * 02.11.2026 rework:
 *  - every config of a PBO is read, not only the root config.bin (vanilla keeps its vehicles in
 *    armor_f_beta.pbo\APC_Tracked_01\config.bin …): the catalog used to have no vanilla vehicles at all;
 *  - CfgPatches / CfgVehicles / CfgFactionClasses are found regardless of case (60 mods write cfgVehicles);
 *  - unbinarized config.cpp is parsed (MBAF, Armée Française, Chinese Armed Forces 2025, F-35C …);
 *  - vanilla DLC folders (Expansion, Jets, Tank, Enoch …) are included;
 *  - a class belongs to the mod that gives it a model, not to a patch mod that renames it (ACE);
 *  - each vehicle gets a fine category from control-center/vehicle-class.js (IFV ≠ tank).
 * Output: dist/mod-assets.json (atomic write). */
const fs=require('node:fs'),path=require('node:path');
const {readEntry,indexEntries}=require('./read-pbo-entry'),{decodeRap}=require('./read-world-config'),{readConfigCpp}=require('./read-config-cpp');
const vehicleClass=require('../control-center/vehicle-class');
const root=path.resolve(__dirname,'..'),launch=JSON.parse(fs.readFileSync(path.join(__dirname,'warlords-launch.json'),'utf8').replace(/^﻿/,''));
const VANILLA_DIRS=['Addons','Expansion','Heli','Jets','Kart','Mark','Orange','Tank','Tacops','Enoch','Argo','AoW','Curator','Contact'];

const child=(node,name)=>{if(!node?.classes)return null;const want=name.toLowerCase();for(const [k,v] of Object.entries(node.classes))if(k.toLowerCase()===want)return v;return null;};

// All configs of one PBO: config.bin preferred over config.cpp in the same folder.
function configsOf(pbo){
 const entries=indexEntries(pbo).map(e=>e.name),byDir=new Map(),lower=new Map(entries.map(n=>[n.toLowerCase(),n]));
 for(const name of entries){const m=name.match(/^(.*?)(config\.(bin|cpp))$/i);if(!m)continue;const dir=m[1].toLowerCase(),old=byDir.get(dir);if(!old||/\.bin$/i.test(name))byDir.set(dir,name);}
 const out=[];
 for(const name of byDir.values()){
  if(/\.bin$/i.test(name))out.push(decodeRap(readEntry(pbo,name)));
  else out.push(readConfigCpp(name,entry=>{const real=lower.get(entry.toLowerCase());if(!real)throw Error('Entry missing');return readEntry(pbo,real);}));
 }
 return out;
}

function scan(){
 const classes=new Map(),patches=new Map(),factionNames={},mods=[],errors=[];
 function absorb(config,mod,modPath,modRow){
  for(const [id,node] of Object.entries(child(config,'CfgPatches')?.classes||{})){patches.set(id,modPath);if(modRow){modRow.patches.push(id);modRow.requires.push(...(Array.isArray(node.values.requiredAddons)?node.values.requiredAddons:[]));}}
  for(const [id,node] of Object.entries(child(config,'CfgFactionClasses')?.classes||{}))if(node.values.displayName!==undefined)factionNames[id]=String(node.values.displayName);
  for(const [id,node] of Object.entries(child(config,'CfgVehicles')?.classes||{})){
   const key=id.toLowerCase(),old=classes.get(key),hasModel=Object.hasOwn(node.values,'model');
   // origin: the first definition, unless a later one brings the model (the real author after a patch mod)
   const own=!old||(hasModel&&!old.hasModel);
   classes.set(key,{id:old?.id||id,parent:node.parent||old?.parent||'',values:{...old?.values,...node.values},hasModel:hasModel||!!old?.hasModel,mod:own?mod:old.mod,modPath:own?modPath:old.modPath});
  }
 }
 const arma=launch.armaRoot;
 for(const dir of VANILLA_DIRS){
  const addons=dir==='Addons'?path.join(arma,'Addons'):path.join(arma,dir,'Addons');
  if(!fs.existsSync(addons))continue;
  for(const pbo of fs.readdirSync(addons).filter(f=>/\.pbo$/i.test(f)).sort()){
   try{for(const c of configsOf(path.join(addons,pbo)))absorb(c,'Arma 3','',null);}
   catch(e){errors.push({mod:'Arma 3',pbo,error:e.message});}
  }
 }
 for(const source of require('./arma3-mod-sources').discover(arma)){
  const {name,path:modPath,workshopId,aliases,aliasNames,addonDir,pboNames,encryptedPboCount}=source;
  const mod={name,path:modPath,workshopId,aliases,aliasNames,encryptedPboCount,patches:[],requires:[]};mods.push(mod);
  for(const pbo of pboNames){
   try{for(const c of configsOf(path.join(addonDir,pbo)))absorb(c,name,modPath,mod);}
   catch(e){if(!/Entry missing/.test(e.message))errors.push({mod:name,pbo,error:e.message});}
  }
 }
 function value(c,k,visited=new Set()){if(!c||visited.has(c.id.toLowerCase()))return undefined;visited.add(c.id.toLowerCase());return c.values[k]??value(classes.get(String(c.parent).toLowerCase()),k,visited);}
 function ancestors(c){const out=[],seen=new Set();let x=c;while(x&&!seen.has(x.id.toLowerCase())){seen.add(x.id.toLowerCase());out.push(x.id);x=classes.get(String(x.parent).toLowerCase());}return out;}
 const names=require('../control-center/asset-names');
 const assets=[];
 for(const c of classes.values()){
  const scope=value(c,'scope'),side=value(c,'side');
  if(scope!==2||![0,1,2].includes(side))continue;
  const label=String(value(c,'displayName')||c.id),anc=ancestors(c);
  const category=vehicleClass.classify({class:c.id,label:names.label({class:c.id,label}),ancestors:anc,simulation:value(c,'simulation'),editorSubcategory:value(c,'editorSubcategory'),transportSoldier:value(c,'transportSoldier'),artilleryScanner:value(c,'artilleryScanner'),isUav:value(c,'isUav')});
  if(!category)continue;
  const kind=vehicleClass.coarseKind(category,{ancestors:anc,simulation:value(c,'simulation')});
  if(!kind)continue;
  assets.push({class:c.id,label,kind,category,side,cls:kind==='INFANTRY'?undefined:{s:String(value(c,'simulation')||''),e:String(value(c,'editorSubcategory')||''),a:anc.slice(1,9),t:Number(value(c,'transportSoldier'))||0,r:Number(value(c,'artilleryScanner'))||0},faction:String(value(c,'faction')||''),cargo:Number(value(c,'transportSoldier'))||0,isUav:Number(value(c,'isUav'))===1,mod:c.mod,modPath:c.modPath});
 }
 const factions=[...new Set(assets.filter(a=>a.kind==='INFANTRY').map(a=>a.faction).filter(Boolean))].sort();
 const result={version:2,scannedAt:new Date().toISOString(),evidence:'installed_config_not_engine',assets:assets.sort((a,b)=>a.mod.localeCompare(b.mod)||a.class.localeCompare(b.class)),factions,factionNames,mods:mods.map(m=>({...m,patches:[...new Set(m.patches)],requires:[...new Set(m.requires)]})),errors};
 fs.mkdirSync(path.join(root,'dist'),{recursive:true});
 const file=path.join(root,'dist','mod-assets.json'),tmp=file+'.tmp';
 fs.writeFileSync(tmp,JSON.stringify(result,null,1));fs.renameSync(tmp,file);
 console.log(JSON.stringify({mods:mods.length,assets:assets.length,vehicles:assets.filter(a=>a.kind!=='INFANTRY').length,infantry:assets.filter(a=>a.kind==='INFANTRY').length,factions:factions.length,errors:errors.length}));return result;
}
if(require.main===module)scan();module.exports={scan};
