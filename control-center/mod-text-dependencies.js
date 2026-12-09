'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {indexEntries,readEntry}=require('../tools/read-pbo-entry'),{decodeRap}=require('../tools/read-world-config');
let cached,native;
const configEntries=file=>indexEntries(file).filter(e=>/(^|[\\/])config\.(cpp|bin)$/i.test(e.name));
function textPatches(text){
 text=text.replace(/\/\*[\s\S]*?\*\/|\/\/[^\r\n]*/g,'');
 const start=text.search(/\bclass\s+CfgPatches\s*\{/i);if(start<0)return {patches:[],requires:[]};
 const open=text.indexOf('{',start);let depth=1,i=open+1,quoted=false;
 for(;i<text.length&&depth;i++){if(text[i]==='"')quoted=!quoted;if(!quoted){if(text[i]==='{')depth++;if(text[i]==='}')depth--;}}
 const body=text.slice(open+1,i-1),patches=[...body.matchAll(/\bclass\s+(\w+)\s*(?::\s*\w+\s*)?\{/g)].map(m=>m[1]);
 const requires=[...body.matchAll(/requiredAddons\s*\[\]\s*=\s*\{([^}]*)\}/gi)].flatMap(m=>[...m[1].matchAll(/"([^"]+)"/g)].map(x=>x[1]));
 return {patches,requires};
}
function readPatches(file){
 const patches=[],requires=[];
 for(const e of configEntries(file)){
  if(/cpp$/i.test(e.name)){const extra=textPatches(readEntry(file,e.name).toString('utf8'));patches.push(...extra.patches);requires.push(...extra.requires);continue;}
  const config=decodeRap(readEntry(file,e.name)),table=Object.entries(config.classes).find(([k])=>k.toLowerCase()==='cfgpatches')?.[1];
  for(const [id,node]of Object.entries(table?.classes||{})){
   // decodeRap omits external forward declarations. An empty class body still
   // defines a legitimate legacy patch, e.g. CUP's HouseA compatibility alias.
   patches.push(id);const v=Object.fromEntries(Object.entries(node.values).map(([k,v])=>[k.toLowerCase(),v]));
   if(v.skipwhenmissingdependencies!==1)requires.push(...(v.requiredaddons||[]));
  }
 }
 return {patches:[...new Set(patches)],requires:[...new Set(requires)]};
}
function nativePatches(){
 if(native)return native;native=new Set();const arma=require('../tools/warlords-launch.json').armaRoot;
 for(const sub of ['Dta','Addons',...['Curator','Heli','Kart','Mark','Jets','Argo','Orange','Tacops','Tank','Enoch','AoW','Expansion'].map(n=>n+'/addons')]){
  const dir=path.join(arma,sub);if(!fs.existsSync(dir))continue;
  for(const n of fs.readdirSync(dir).filter(n=>/\.pbo$/i.test(n)))for(const p of readPatches(path.join(dir,n)).patches)native.add(p.toLowerCase());
 }
 return native;
}
function supplement(mods){
 if(!cached){
  const files=new Map(mods.map(m=>{const dir=path.join(m.path,'addons');return [m.path,fs.existsSync(dir)?fs.readdirSync(dir).filter(n=>/\.pbo$/i.test(n)).map(n=>path.join(dir,n)):[]];}));
  const fingerprint=crypto.createHash('sha256').update('patch-index-v3');
  for(const [mod,list]of files){fingerprint.update(mod);for(const f of list){const st=fs.statSync(f);fingerprint.update(f+'|'+st.size+'|'+st.mtimeMs);}}
  const signature=fingerprint.digest('hex'),cacheFile=path.resolve(__dirname,'../dist/mod-dependency-cache.json');
  try{const saved=JSON.parse(fs.readFileSync(cacheFile,'utf8'));if(saved.signature===signature)cached=new Map(saved.entries);}catch{}
  if(!cached){cached=new Map();for(const [mod,list]of files){const patches=[],requires=[];for(const f of list){const extra=readPatches(f);patches.push(...extra.patches);requires.push(...extra.requires);}cached.set(mod,{patches:[...new Set(patches)],requires:[...new Set(requires)]});}fs.writeFileSync(cacheFile,JSON.stringify({signature,entries:[...cached]}));}
 }
 return mods.map(m=>{const extra=cached.get(m.path);return extra?{...m,patches:[...new Set([...m.patches,...extra.patches])],requires:extra.requires}:m;});
}
module.exports={supplement,nativePatches,textPatches,readPatches};
