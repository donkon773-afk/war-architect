'use strict';
// Install only the reviewed V2 and MACS core. Existing campaign saves are never touched.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'..');
const macs='C:/Users/Admin/Desktop/ИИ/JevLuna_Commander';
const arma='H:/SteamLibrary/steamapps/common/Arma 3';
const out=path.join(root,'dist/australia2038');
const {readPbo}=require(path.join(macs,'tools/pbo'));
const hash=file=>crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
const walk=dir=>fs.readdirSync(dir,{withFileTypes:true}).flatMap(e=>e.isDirectory()?walk(path.join(dir,e.name)):[path.join(dir,e.name)]);
function verify(file,source){
 const pbo=readPbo(file);
 if(!pbo.checksumOk)throw Error('Invalid PBO checksum: '+file);
 const files=walk(source).map(f=>path.relative(source,f).replaceAll('\\','/')).filter(f=>path.basename(f)!=='$PBOPREFIX$').sort();
 const entries=pbo.entries.map(e=>e.name.replaceAll('\\','/')).sort();
 if(JSON.stringify(files)!==JSON.stringify(entries))throw Error('PBO manifest differs from source: '+file);
 for(const entry of pbo.entries){
  const original=fs.readFileSync(path.join(source,entry.name));
  if(!entry.data.equals(original))throw Error('PBO content differs: '+entry.name);
 }
 return {file,files:entries.length,contentsMatchSource:true,sha256:hash(file)};
}
const mission=path.join(out,'Australia2038_V3.australia.pbo');
const core=path.join(out,'release/@JevLuna_Commander/addons/JLC_Core.pbo');
const verified=[verify(mission,path.join(root,'missions/Australia2038.australia')),verify(core,path.join(macs,'addons/JLC_Core'))];
if(process.argv.includes('--verify-only')){console.log(JSON.stringify({verified}));process.exit(0);}
const safety=require('./run-becti-engine-audit');
safety.assertNoArmaProcesses(safety.readArmaProcesses());
const backup=path.join(root,'backups','v2-install-'+new Date().toISOString().replace(/[:.]/g,'-'));
fs.mkdirSync(backup,{recursive:true});
const sources=[
 [mission,path.join(arma,'Missions/Australia2038_V3.australia.pbo')],
 [mission,path.join(arma,'MPMissions/Australia2038_V3.australia.pbo')],
 [mission,path.join(macs,'dist/missions/Australia2038_V3.australia.pbo')],
 [core,path.join(arma,'@JevLuna_Commander/addons/JLC_Core.pbo')],
 [core,path.join(macs,'dist/@JevLuna_Commander/addons/JLC_Core.pbo')]
];
const files=sources.map(([from,to],i)=>({from,to,sha256:hash(from),previousSha256:fs.existsSync(to)?hash(to):null,backup:path.join(backup,String(i)+'-'+path.basename(to))}));
for(const file of files)if(file.previousSha256)fs.copyFileSync(file.to,file.backup,fs.constants.COPYFILE_EXCL);
for(const relative of ['control/settings.json','bridge/config.json','overlord/config.json']){
 const source=path.join(macs,relative),target=path.join(backup,'config',relative);
 if(fs.existsSync(source)){fs.mkdirSync(path.dirname(target),{recursive:true});fs.copyFileSync(source,target);}
}
const changed=[];
try{
 for(const file of files){
  fs.mkdirSync(path.dirname(file.to),{recursive:true});
  const staged=file.to+'.v2-review-install.tmp';
  fs.copyFileSync(file.from,staged,fs.constants.COPYFILE_EXCL);
  if(hash(staged)!==file.sha256)throw Error('Staged copy mismatch: '+file.to);
  fs.renameSync(staged,file.to);changed.push(file);
  if(hash(file.to)!==file.sha256)throw Error('Installed copy mismatch: '+file.to);
 }
}catch(error){
 for(const file of changed.reverse()){
  if(file.previousSha256)fs.copyFileSync(file.backup,file.to);
  else fs.unlinkSync(file.to);
 }
 throw error;
}
const manifest={installedAt:new Date().toISOString(),backup,verified,files};
fs.writeFileSync(path.join(backup,'install.json'),JSON.stringify(manifest,null,2));
fs.writeFileSync(path.join(out,'release-install.json'),JSON.stringify(manifest,null,2));
console.log(JSON.stringify(manifest));
