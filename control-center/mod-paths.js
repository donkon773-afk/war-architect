'use strict';
const fs=require('node:fs'),path=require('node:path');

// Workshop junctions and their numeric Steam folders identify the same mod.
function identity(value){
 const absolute=path.resolve(value);let resolved=absolute;
 try{resolved=fs.realpathSync.native(absolute);}catch{}
 return path.resolve(resolved).replace(/[\\/]+$/,'').toLowerCase();
}

function launchPaths(paths,mods=[]){
 const aliases=new Map(),unique=new Map();
 for(const mod of mods){
  if(!mod.path)continue;
  try{if(!fs.statSync(mod.path).isDirectory())continue;}catch{continue;}
  const key=identity(mod.path);if(!aliases.has(key))aliases.set(key,path.resolve(mod.path));
 }
 for(const value of paths){
  if(!value)continue;
  const key=identity(value);
  // Keep the installed inventory spelling for launch parameters and addon
  // discovery; use the physical directory only for identity and deduplication.
  if(!unique.has(key))unique.set(key,aliases.get(key)||path.resolve(value));
 }
 return [...unique.values()];
}

module.exports={identity,launchPaths};
