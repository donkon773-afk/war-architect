'use strict';
const fs=require('node:fs'),path=require('node:path'),editor=require('./warlords-editor');

function key(value){
 try{return path.resolve(value).replace(/[\\/]+$/,'').toLowerCase();}
 catch{return '';}
}
function nameKey(value){
 try{return path.basename(String(value).replace(/[\\/]+$/,'')).replace(/^@+/,'').trim().replace(/\s+/g,' ').toLowerCase();}
 catch{return '';}
}
function installedMods(){
 const seen=new Set();
 return editor.inventory().mods.filter(mod=>{
  try{
   if(!fs.statSync(mod.path).isDirectory())return false;
   const id=key(fs.realpathSync.native(mod.path));if(!id||seen.has(id))return false;seen.add(id);return true;
  }catch{return false;}
 });
}
function catalog(){return installedMods().map(m=>({id:m.path,label:m.name,patches:m.patches,workshopId:m.workshopId||null,...require('./operation-mod-conflicts').metadata(m)}));}
function validate(value=[], options={}){
 const mods=editor.inventory().mods,byPath=new Map(),byName=new Map();
 const addName=(value,mod)=>{const k=nameKey(value);if(!k)return;if(byName.has(k)&&byName.get(k)!==mod)byName.set(k,null);else if(!byName.has(k))byName.set(k,mod);};
 for(const mod of mods){
  for(const candidate of [mod.path,...(mod.aliases||[])]){
   byPath.set(key(candidate),mod);
   try{byPath.set(key(fs.realpathSync.native(candidate)),mod);}catch{}
   addName(candidate,mod);
  }
  addName(mod.name,mod);for(const alias of mod.aliasNames||[])addName(alias,mod);
 }
 const aliases=new Map([
  ['H:\\SteamLibrary\\steamapps\\workshop\\content\\107410\\3583496722','@VCOM AI b0s edit'],
  ['H:\\SteamLibrary\\steamapps\\workshop\\content\\107410\\721359761','@VCOM AI V3.4.0']
 ].map(([from,name])=>[key(from),byName.get(name.toLowerCase())]).filter(([,mod])=>mod));
 if(!Array.isArray(value))throw Error('Некорректный список дополнительных модов.');
 const selected=new Set(),warnings=[];
 for(const raw of value){
  if(typeof raw!=='string'||!raw.trim())throw Error('В списке дополнительных модов есть пустая запись.');
  // Older library entries may store the @folder name while Steam now exposes
  // the same installed item only at its numeric Workshop path.
  const canonical=aliases.get(key(raw))||byPath.get(key(raw))||byName.get(nameKey(raw));
  // 02.11.2026: a mod removed from the PC no longer stops the build; it leaves the list with a warning.
  if(!canonical){warnings.push('Мод «'+path.basename(raw.replace(/[\\/]+$/,''))+'» больше не установлен — исключён из сборки.');continue;}
  // Repeated paths, including a Workshop alias plus its local @mod folder,
  // collapse to one canonical directory instead of failing launch entirely.
  selected.add(canonical.path);
 }
 const conflictPolicy=require('./operation-mod-conflicts');
 if(options.operationType==='becti'){
  for(const mod of mods){
   if(!selected.has(mod.path))continue;
   const reason=conflictPolicy.metadata(mod).vcomBectiConflictReason;
   // 02.11.2026: excluded from the BECTI build instead of failing it (14 of 18 saved BECTI scenarios stopped here)
   if(reason){selected.delete(mod.path);warnings.push(`Мод «${mod.name||path.basename(mod.path)}» не подключён к BECTI: ${reason}`);}
  }
 }
 const conflicts=conflictPolicy.findConflicts([...selected],mods)
  .filter(conflict=>!(options.operationType==='becti'&&conflict.ids.every(id=>conflictPolicy.vcomBectiSoftConflictIds.has(id))));
 if(conflicts.length){const c=conflicts[0];throw Error(`Конфликт модов ${c.first} и ${c.second}: ${c.reason} Оставьте только один вариант.`);}
 const order=new Map(mods.map((m,i)=>[m.path,i]));
 const result=[...selected].sort((a,b)=>order.get(a)-order.get(b));
 result.warnings=warnings;module.exports.lastWarnings=warnings;
 return result;
}
module.exports={catalog,validate};
