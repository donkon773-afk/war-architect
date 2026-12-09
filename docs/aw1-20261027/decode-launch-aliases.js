'use strict';
// Decode @NAI\m<sha256-prefix> junction aliases written by
// control-center/operations-launch.ps1 back to inventory mod names.
// Usage: node docs/aw1-20261027/decode-launch-aliases.js <operations-parameters-*.txt>...
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const inventory=require('../../control-center/warlords-editor').inventory();
// Same as Get-NormalizedModPath: GetFullPath, trim trailing '\', lower-case.
const normalized=value=>path.win32.resolve(value).replace(/\\+$/,'').toLowerCase();
const digest=value=>crypto.createHash('sha256').update(normalized(value),'utf8').digest('hex');
const names=new Map();
for(const mod of inventory.mods)for(const candidate of [mod.path,...(mod.aliases||[])]){
 const hex=digest(candidate);
 for(const length of [10,16,24,32,64])if(!names.has('m'+hex.slice(0,length)))names.set('m'+hex.slice(0,length),mod.name);
}
for(const file of process.argv.slice(2)){
 const line=fs.readFileSync(file,'utf8').split(/\r?\n/).find(l=>l.startsWith('-mod='))||'';
 const entries=line.slice(5).replace(/"/g,'').split(';').filter(Boolean);
 const decoded=entries.map(entry=>{const leaf=entry.split(/[\\/]/).pop();return names.get(leaf)||(/^@N(AI|\d+)[\\/]/.test(entry)?'?'+leaf:entry);});
 console.log(JSON.stringify({file:path.basename(file),mtime:fs.statSync(file).mtime.toISOString(),total:entries.length,unresolved:decoded.filter(n=>n.startsWith('?')).length,aiControllers:decoded.filter(n=>/vcom|battle|lambs|danger/i.test(n))}));
}
