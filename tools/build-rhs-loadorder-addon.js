'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {indexEntries,readEntry}=require('./read-pbo-entry'),{decodeRap}=require('./read-world-config');
const root=path.resolve(__dirname,'..'),patchName='A3_Data_F_Oldman_Loadorder';

function pboProvides(directory,wanted){
 if(!directory||!fs.existsSync(directory))return false;
 const stack=[directory];
 while(stack.length){
  const current=stack.pop();
  for(const entry of fs.readdirSync(current,{withFileTypes:true})){
   const file=path.join(current,entry.name);
   if(entry.isDirectory()){stack.push(file);continue;}
   if(!entry.name.toLowerCase().endsWith('.pbo'))continue;
   try{
    for(const entry of indexEntries(file).filter(item=>/(^|[\\/])config\.(?:bin|cpp)$/i.test(item.name))){
     const raw=readEntry(file,entry.name),config=entry.name.toLowerCase().endsWith('.bin')?decodeRap(raw):require('./validate-mission').parseConfig(raw.toString('utf8'));
     const patches=Object.entries(config.classes).find(([name])=>name.toLowerCase()==='cfgpatches')?.[1].classes||{};
     if(Object.keys(patches).some(name=>name.toLowerCase()===wanted.toLowerCase()))return true;
    }
   }catch{}
  }
 }
 return false;
}

function prepare(modPaths=[]){
 const rhs=modPaths.find(p=>/RHSUSAF/i.test(path.basename(p))&&fs.existsSync(path.join(p,'addons')));
 if(!rhs)return null;
 const gameRoot=path.dirname(path.dirname(path.resolve(rhs)));
 const scanRoots=[
  path.join(gameRoot,'Addons'),
  path.join(gameRoot,'Expansion','Addons'),
  path.join(gameRoot,'Contact','Addons'),
  path.join(gameRoot,'Orange','Addons'),
  path.join(gameRoot,'Tacops','Addons'),
  ...modPaths.map(p=>path.join(p,'addons'))
 ];
 if(scanRoots.some(d=>pboProvides(d,patchName)))return null;
 // Supply a metadata-only compatibility patch only when no selected or native
 // addon provides it. Waiting for Old Man data preserves the stock dependency
 // order expected by RHSUSAF without changing RHS class definitions.
 const config='class CfgPatches {class '+patchName+' {requiredVersion=2.18;requiredAddons[]={"A3_Data_F_Oldman"};units[]={};weapons[]={};};};';
 const hash=crypto.createHash('sha256').update(config).digest('hex').slice(0,12);
 const mod=path.join(root,'dist/rhs-loadorder-candidates','@NeroAI_RHSLoadOrder_'+hash);
 const source=path.join(mod,'source');fs.mkdirSync(source,{recursive:true});
 const configFile=path.join(source,'config.cpp');fs.writeFileSync(configFile,config);
 return {source,mod,pbo:path.join(mod,'addons/NeroRHSLoadOrder.pbo'),prefix:'NeroRHSLoadOrder',hash,classes:1,config,provides:patchName};
}
module.exports={prepare,pboProvides,patchName};
