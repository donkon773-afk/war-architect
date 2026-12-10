'use strict';
const fs=require('node:fs');
// mission.sqm addons[] takes CfgPatches class names. A terrain's CfgPatches class is rarely its CfgWorlds class
// (Altis -> A3_Map_Altis, seangola -> A3_Map_seangola), so read it from the PBO that declares the world.
// The world name is kept only when that PBO really declares a CfgPatches of that name or cannot be read.
const worldPatchCache=new Map();
function worldPatch(world){
 const key=String(world).toLowerCase();if(worldPatchCache.has(key))return worldPatchCache.get(key);
 let patch=world;
 try{
  const entry=require('../control-center/scenario-design').worlds().find(w=>String(w.world).toLowerCase()===key);
  if(entry?.sourcePbo&&fs.existsSync(entry.sourcePbo)){
   const names=Object.keys(require('./read-world-config').decodeRap(require('./read-pbo-entry').readEntry(entry.sourcePbo,'config.bin')).classes.CfgPatches?.classes||{});
   patch=names.find(n=>n.toLowerCase()===key)||names.find(n=>n.toLowerCase().includes(key))||names[0]||world;
  }
 }catch{patch=world;}
 worldPatchCache.set(key,patch);return patch;
}
module.exports={worldPatch};
