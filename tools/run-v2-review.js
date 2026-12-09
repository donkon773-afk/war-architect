'use strict';
// Isolated native SQF/UI review. Does not load cloud bridges, change user saves or replace production PBOs.
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const root=path.resolve(__dirname,'..');
const {packPbo}=require('C:/Users/Admin/Desktop/ИИ/JevLuna_Commander/tools/pbo');
const {resolveArmaRoot,missionInitArg,launchClient}=require('./start-australia2038');
const {assertNoArmaProcesses,readArmaProcesses,modParameterLine}=require('./run-becti-engine-audit');
const client=process.argv.includes('--client');
assertNoArmaProcesses(readArmaProcesses());
const arma=resolveArmaRoot();
const name=client?'Australia2038_ReviewUI_QA.australia':'Australia2038_ReviewNative_QA.australia';
const run=path.join(root,'dist/australia2038/qa-sessions','review-'+new Date().toISOString().replace(/[:.]/g,'-'));
const dir=path.join(run,name),profile=path.join(run,'profile');
fs.mkdirSync(profile,{recursive:true});fs.cpSync(path.join(root,'missions/Australia2038.australia'),dir,{recursive:true});
const params=path.join(dir,'config/parameters.hpp');
let s=fs.readFileSync(params,'utf8');
for(const [key,value] of [['A38_MACS',0],['A38_RadioLLM',0],['A38_LLM',0],['A38_Debug',1]])
 s=s.replace(new RegExp(`(class ${key}\\s*\\{[\\s\\S]*?default\\s*=\\s*)-?\\d+;`),`$1${value};`);
fs.writeFileSync(params,s);
// The candidate core is loaded for UI behavior only. No real INI/model traffic.
const desc=path.join(dir,'description.ext');
fs.writeFileSync(desc,fs.readFileSync(desc,'utf8').replace('class CfgJevLuna\n{','class CfgJevLuna\n{\n    enabled = 0;').replaceAll('Australia 2038: Fractured Nation V2','A38 RADIO AND CATALOG QA'));
if(client) fs.appendFileSync(path.join(dir,'initPlayerLocal.sqf'),'\n'+fs.readFileSync(path.join(root,process.argv.includes('--radio-only')?'tests/australia2038-radio-ui-review.sqf':'tests/australia2038-ui-review.sqf'),'utf8'));
else {
 fs.writeFileSync(path.join(dir,'initServer.sqf'),fs.readFileSync(path.join(root,'tests/australia2038-native-review.sqf')));
 fs.writeFileSync(path.join(dir,'initPlayerLocal.sqf'),'');fs.writeFileSync(path.join(dir,'initPlayerServer.sqf'),'');
}
const modIds = process.argv.includes('--full') ? require('./build-australia2038').PRESET_MODS.map(row=>row[0]) : ['450814997','583496184','3353444531'];
let mods=modIds.map(id=>path.join('H:/SteamLibrary/steamapps/workshop/content/107410',id));
if(process.argv.includes('--selected')) {
 const macs='C:/Users/Admin/Desktop/ИИ/JevLuna_Commander';
 const settings=JSON.parse(fs.readFileSync(path.join(macs,'control/settings.json'),'utf8'));
 mods=require(path.join(macs,'control/arma')).modList(settings).filter(p=>!/@JevLuna_/i.test(p));
}
if(process.argv.includes('--macs-ui')) {
 const macs='C:/Users/Admin/Desktop/ИИ/JevLuna_Commander';
 const qaCore=path.join(run,'fixture-core');fs.cpSync(path.join(macs,'addons/JLC_Core'),qaCore,{recursive:true});
 // CfgFunctions are compileFinal: inject spies into this isolated PBO, never attempt reassignment.
 fs.writeFileSync(path.join(qaCore,'functions/core/fn_send.sqf'),'A38_TEST_ENVELOPE = +_this; "qa-rp-1"');
 fs.writeFileSync(path.join(qaCore,'functions/rp/fn_rpExec.sqf'),'A38_TEST_EXEC = +_this;');
 const qaMod=path.join(run,'@JevLuna_Commander');fs.mkdirSync(path.join(qaMod,'addons'),{recursive:true});
 fs.copyFileSync(path.join(macs,'mod.cpp'),path.join(qaMod,'mod.cpp'));packPbo(qaCore,path.join(qaMod,'addons/JLC_Core.pbo'));
 mods.push(qaMod);
}
for(const folder of mods) if(!fs.existsSync(folder)) throw Error('Required test mod missing: '+folder);
const par=path.join(run,'mods.txt');fs.writeFileSync(par,modParameterLine(mods,arma));
const target=path.join(arma,client?'Missions':'MPMissions',name+'.pbo');
if(fs.existsSync(target))throw Error('Existing QA target must be reviewed before reuse: '+target);
packPbo(dir,path.join(run,name+'.pbo'),'',{mission:true});fs.copyFileSync(path.join(run,name+'.pbo'),target,fs.constants.COPYFILE_EXCL);
let pid;
if(client) {
 const r=launchClient(arma,['-noSplash','-skipIntro','-noPause','-window','-world=empty','-profiles='+profile,'-name=A38Review','-par='+par,missionInitArg(name,true)],true);pid=r.launcher.pid;
} else {
 const cfg=path.join(run,'server.cfg');fs.writeFileSync(cfg,`hostname="A38 isolated native review";loopback=1;maxPlayers=1;verifySignatures=0;persistent=1;battlEye=0;reportingIP="";upnp=0;class Missions {class Review {template="${name}";difficulty="Regular";};};`);
 const proc=cp.spawn(path.join(arma,'arma3server_x64.exe'),['-autoInit','-port=2482','-profiles='+profile,'-name=A38Review','-config='+cfg,'-par='+par],{cwd:arma,stdio:'ignore',windowsHide:true,detached:true});pid=proc.pid;proc.unref();
}
const manifest={run,dir,profile,target,pid,client,mods};fs.writeFileSync(path.join(run,'launch.json'),JSON.stringify(manifest,null,2));
fs.writeFileSync(path.join(root,'dist/australia2038/review-latest.json'),JSON.stringify(manifest,null,2));console.log(JSON.stringify(manifest));
