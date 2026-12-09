'use strict';
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const root=path.resolve(__dirname,'..');
const folder=process.argv[2];if(!folder)throw Error('Private audit folder required');
fs.mkdirSync(folder,{recursive:true});
const d=JSON.parse(fs.readFileSync(path.join(root,'dist/operations/WarArchitect_BECTI_vt7_9f5519ac2bc9.vt7/operation.json'),'utf8'));
d.title='Private War Architect audit';d.campaignKey='c141c091-5831-4dbb-ae99-101900000001';d.bectiParameters.CTI_PERSISTANT=0;if(process.argv.includes('--mechanics-only'))d.bectiParameters.CTI_AI_TEAMS_ENABLED=0;
const name=(process.argv.find(a=>a.startsWith('--name='))?.slice(7))||(process.argv.includes('--final')?'WA_Final_Audit_20261019':process.argv.includes('--mechanics-only')?'WA_Mechanics_Only_20261019':process.argv.includes('--mechanics')?'WA_Audit_Retest_20261019':'WA_Audit_20261019');
const mission=path.join(folder,name+'.vt7');
const result=require('./build-becti-operation').build(d,mission);
const shell=path.join(process.env.USERPROFILE,'.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe');
const invoke=(exe,args)=>{const r=cp.spawnSync(exe,args,{encoding:'utf8',windowsHide:true,timeout:60000,maxBuffer:1024*1024});if(r.error||r.status!==0)throw Error(r.error?.message||r.stderr||r.stdout);};
for(const a of result.addonArtifacts||[]){if(!fs.existsSync(a.pbo))invoke(shell,['-NoProfile','-File',path.join(__dirname,'pack-pbo.ps1'),'-SourceDir',a.source,'-OutputDir',path.dirname(a.pbo),'-OutputPbo',path.basename(a.pbo),'-Prefix',a.prefix]);invoke(process.execPath,[path.join(__dirname,'verify-pbo.js'),a.pbo,a.source,a.prefix]);}

fs.copyFileSync(path.join(__dirname,'becti-assets/audit-probe.sqf'),path.join(mission,'warArchitect/auditProbe.sqf'));
if(!process.argv.includes('--mechanics-only'))fs.appendFileSync(path.join(mission,'init.sqf'),'\nif (isServer) then {[] execVM "warArchitect\\auditProbe.sqf";};\n');
if(process.argv.includes('--fast-build'))fs.appendFileSync(path.join(mission,'init.sqf'),'\n[] spawn {waitUntil {sleep 1;missionNamespace getVariable ["CTI_Init_Server",false]};CTI_BASE_WORKERS_BUILD_COEFFICIENT=8;diag_log "[WA AUDIT] TEST ONLY build coefficient=8";};\n');
if(process.argv.includes('--mechanics')){
 const extra=['campaignDropPlan','campaignDropFlight','campaignDeliveryGate','campaignDropSafe','campaignGraph','airArm'];
 for(const fn of extra)fs.copyFileSync(path.join(__dirname,fn==='airArm'?'operation-assets':'campaign-assets','fn_'+fn+'.sqf'),path.join(mission,'neroOps','fn_'+fn+'.sqf'));
 const description=path.join(mission,'description.ext');let text=fs.readFileSync(description,'utf8');
 text=text.replace('class campaignSensors {};',extra.map(fn=>'class '+fn+' {};').join('')+'class campaignSensors {};');
 text=text.replace('class CfgNeroOperation {','class CfgNeroOperation {class WEST {deliveryTransport="B_T_VTOL_01_infantry_F";deliveryFighter="B_Plane_Fighter_01_F";};');
 text=text.replace('physicalDrop=0;','physicalDrop=1;');fs.writeFileSync(description,text);
 for(const [src,dest] of [['audit-worker','auditWorker'],['audit-mobility','auditMobility'],['audit-armor','auditArmor']])fs.copyFileSync(path.join(__dirname,'becti-assets',src+'.sqf'),path.join(mission,'warArchitect',dest+'.sqf'));
 fs.copyFileSync(path.join(__dirname,'becti-assets/audit-mechanics.sqf'),path.join(mission,'warArchitect/auditMechanics.sqf'));
 fs.appendFileSync(path.join(mission,'init.sqf'),'\nif (isServer) then {[] execVM "warArchitect\\auditMechanics.sqf";};\n');
}
fs.writeFileSync(path.join(folder,'build.json'),JSON.stringify(result,null,2));
const originalMods=fs.readFileSync(path.join(process.env.LOCALAPPDATA,'Temp/WA-BECTI-combined-20261017/mods.txt'),'utf8').trim();
const mods=originalMods.slice(6,-1).split(';').filter(p=>!['strategic-candidates','air-defense-candidates','missile-profile-candidates'].some(k=>p.includes(k)));
mods.push(...result.addonArtifacts.map(a=>a.mod));fs.writeFileSync(path.join(folder,'mods.txt'),'-mod="'+mods.join(';')+'"');
fs.writeFileSync(path.join(folder,'server.cfg'),'hostname="WA private audit";password="private-audit";persistent=1;BattlEye=0;verifySignatures=0;steamQueryPort=24353;class Missions {class Audit {template="'+name+'.vt7";difficulty="Regular";};};');
console.log(JSON.stringify({mission,folder}));

