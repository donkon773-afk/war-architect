'use strict';
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process'),crypto=require('node:crypto'),os=require('node:os');
const root=path.resolve(__dirname,'..'),arma='H:/SteamLibrary/steamapps/common/Arma 3';
const shell=fs.existsSync('C:/Program Files/PowerShell/7/pwsh.exe')?'C:/Program Files/PowerShell/7/pwsh.exe':'powershell.exe';
const runDir=path.join(root,'docs/becti-integration-audit-20261024',new Date().toISOString().replace(/[:.]/g,'-'));
// Arma silently drops the tail of a -par line longer than ~4096 characters: the 155-mod audit of
// 2026-10-25 lost every mod after "@Left 4 Dead Content pack" (RHS, VCOM, Zeus Enhanced, NeroAI addons),
// which surfaced as UK3CB_Factions_* "requires addon rhs_*". The product launcher avoids this with short
// junction aliases (control-center/operations-launch.ps1); this reuses its @NAI root, marker and m<hash> names.
const MOD_LINE_LIMIT=4000,ALIAS_MARKER='.neroai-operation-mod-aliases',ALIAS_MARKER_VALUE='NeroAI-Control-Center operation mod aliases v1';
const modIdentity=p=>path.resolve(p).replace(/[\\/]+$/,'').toLowerCase();
function assertNoArmaProcesses(processes){
 const active=(Array.isArray(processes)?processes:processes?[processes]:[]).filter(p=>/^(arma3|arma3_x64|arma3server|arma3server_x64)$/i.test(String(p.ProcessName||p.Name||'')));
 if(active.length)throw Error('Refusing isolated audit while Arma is already running: '+active.map(p=>`${p.ProcessName||p.Name} (PID ${p.Id||p.ProcessId||'?'})`).join(', ')+'. Close Arma and rerun; the audit uses a private server and temporary MPMissions PBO.');
 return true;
}
function readArmaProcesses(){
 if(process.platform!=='win32')return [];
 const script="$names=@('arma3','arma3_x64','arma3server','arma3server_x64'); Get-Process -ErrorAction Stop | Where-Object { $names -contains $_.ProcessName } | Select-Object Id,ProcessName | ConvertTo-Json -Compress";
 const r=cp.spawnSync('powershell.exe',['-NoProfile','-NonInteractive','-Command',script],{encoding:'utf8',windowsHide:true,timeout:10000});
 if(r.error||r.status!==0)throw Error('Cannot verify that Arma is closed; refusing to write a mission PBO or start the audit server. '+(r.error?.message||r.stderr||'process check failed'));
 if(!r.stdout.trim())return [];
 try{return JSON.parse(r.stdout);}catch{throw Error('Could not parse the Arma process check result; refusing to start the audit.');}
}
function aliasRoot(armaRoot){
 for(const name of ['@NAI',...Array.from({length:98},(_,i)=>'@N'+(i+2))]){
  const dir=path.join(armaRoot,name),marker=path.join(dir,ALIAS_MARKER);
  if(!fs.existsSync(dir)){fs.mkdirSync(dir);fs.writeFileSync(marker,ALIAS_MARKER_VALUE);return dir;}
  try{if(fs.readFileSync(marker,'utf8')===ALIAS_MARKER_VALUE)return dir;}catch{}
 }
 throw Error('No free NeroAI mod alias folder in the Arma root.');
}
function modAlias(root,mod){
 const digest=crypto.createHash('sha256').update(modIdentity(mod)).digest('hex');
 for(const length of [10,16,24,32,64]){
  const alias=path.join(root,'m'+digest.slice(0,length));
  if(!fs.existsSync(alias)){fs.symlinkSync(path.resolve(mod),alias,'junction');return alias;}
  try{if(modIdentity(fs.realpathSync.native(alias))===modIdentity(fs.realpathSync.native(mod)))return alias;}catch{}
 }
 throw Error('Cannot create a short path for mod: '+mod);
}
function modParameterLine(mods,armaRoot){
 const direct='-mod='+mods.join(';');
 if(direct.length<=MOD_LINE_LIMIT)return direct+'\r\n';
 const root=aliasRoot(armaRoot),line='-mod="'+mods.map(m=>path.join(path.basename(root),path.basename(modAlias(root,m)))).join(';')+'"';
 if(line.length>MOD_LINE_LIMIT)throw Error('The -mod parameter is '+line.length+' characters even with short paths; Arma would truncate it above '+MOD_LINE_LIMIT+'.');
 return line+'\r\n';
}
function pack(source,pbo,prefix){const args=['-NoProfile','-File',path.join(root,'tools/pack-pbo.ps1'),'-SourceDir',source,'-OutputDir',path.dirname(pbo),'-OutputPbo',path.basename(pbo),...(prefix?['-Prefix',prefix]:['-Mission'])];const r=cp.spawnSync(shell,args,{windowsHide:true,encoding:'utf8',timeout:60000});if(r.status!==0)throw Error(r.stdout+r.stderr);}
function parseQaSummary(rptText){
 const line=rptText.split(/\r?\n/).filter(x=>x.includes('[WA QA COMPLETE]')).at(-1);if(!line)return null;
 const m=line.match(/\[WA QA COMPLETE\] pass=(\d+) fail=(\d+) failures=(\[[^\r\n]*\])/);if(!m)return {complete:false,line};
 let failures;try{failures=JSON.parse(m[3].replace(/""/g,'"'));}catch{return {complete:false,line,pass:Number(m[1]),fail:Number(m[2]),failures:[],parseError:true};}
 return {complete:true,pass:Number(m[1]),fail:Number(m[2]),failures};
}
function parseUiSummary(rptText){
 const line=rptText.split(/\r?\n/).filter(x=>x.includes('[WA UI COMPLETE]')).at(-1);if(!line)return null;
 const m=line.match(/\[WA UI COMPLETE\] pass=(\d+) fail=(\d+) failures=(\[[^\r\n]*\])/);if(!m)return {complete:false,line};
 let failures;try{failures=JSON.parse(m[3].replace(/""/g,'"'));}catch{return {complete:false,line,pass:Number(m[1]),fail:Number(m[2]),failures:[],parseError:true};}
 return {complete:true,pass:Number(m[1]),fail:Number(m[2]),failures};
}
function auditFailed({code,client,qa,ui}){return code!==0||(!client&&(!qa||!qa.complete||qa.fail!==0))||(client&&(!ui||!ui.complete||ui.fail!==0));}
async function main(){
 assertNoArmaProcesses(readArmaProcesses());
 fs.mkdirSync(runDir,{recursive:true});const designArg=process.argv.find(a=>a.startsWith('--design='));const design=designArg?JSON.parse(fs.readFileSync(path.resolve(designArg.slice(9)),'utf8')):require('../control-center/data/operations/6515b203-6239-4353-a127-e5b24c48f8af.json').design;const d=structuredClone(design);
 d.title='WA isolated BECTI acceptance';d.campaignKey=crypto.randomUUID();d.bectiParameters.CTI_AI_TEAMS_NB=2;d.bectiParameters.CTI_PERSISTANT=0;
 const vcomOnly=process.argv.includes('--vcom');
 if(vcomOnly){const vcom=d.extraMods.find(p=>/VCOM AI b0s edit/i.test(p));if(!vcom)throw Error('Saved BECTI setup does not identify installed VCOM AI b0s edit');d.extraMods=[vcom];}
 const probeRhs=process.argv.includes('--probe-rhs-config');
 if(probeRhs)d.devMode.realisticMissiles=false;
 else if(!process.argv.includes('--all-mods'))d.extraMods=[];
 const b=require('./build-becti-operation').build(d);const client=process.argv.includes('--client');require('./validate-becti-operation').validate(b.output);
 for(const a of b.addonArtifacts){if(!fs.existsSync(a.pbo))pack(a.source,a.pbo,a.prefix);}
 fs.copyFileSync(path.join(__dirname,'becti-assets/audit-integration.sqf'),path.join(b.output,'warArchitect/auditIntegration.sqf'));
 if(process.argv.includes('--missiles'))fs.copyFileSync(path.join(__dirname,'becti-assets/audit-missiles.sqf'),path.join(b.output,'warArchitect/auditMissiles.sqf'));
 if(process.argv.includes('--air-defense-mobility'))fs.copyFileSync(path.join(__dirname,'becti-assets/audit-air-defense.sqf'),path.join(b.output,'warArchitect/auditAirDefense.sqf'));
 if(process.argv.includes('--aw1'))fs.copyFileSync(path.join(__dirname,'becti-assets/audit-aw1.sqf'),path.join(b.output,'warArchitect/auditAW1.sqf'));
 if(process.argv.includes('--route'))fs.copyFileSync(path.join(__dirname,'becti-assets/audit-route.sqf'),path.join(b.output,'warArchitect/auditRoute.sqf'));
 if(client){fs.copyFileSync(path.join(__dirname,'becti-assets/audit-client.sqf'),path.join(b.output,'warArchitect/auditClient.sqf'));fs.appendFileSync(path.join(b.output,'init.sqf'),'\n[] execVM "warArchitect\\auditClient.sqf";\n');}
 if(!client){
  let integration=fs.readFileSync(path.join(__dirname,'becti-assets/audit-integration.sqf'),'utf8');
  if(process.argv.includes('--town-capture')){
   fs.copyFileSync(path.join(__dirname,'becti-assets/audit-town-capture.sqf'),path.join(b.output,'warArchitect/auditTownCapture.sqf'));
   const marker='diag_log format ["[WA QA COMPLETE]';
   if(!integration.includes(marker))throw Error('BECTI QA completion marker changed; cannot attach town capture fixture.');
   integration=integration.replace(marker,'[] execVM "warArchitect\\auditTownCapture.sqf";\nprivate _townCaptureWait=diag_tickTime+180;\nwaitUntil {sleep 0.5;missionNamespace getVariable ["WA_QA_townCaptureDone",false] || {diag_tickTime>_townCaptureWait}};\n["town capture and income fixture completed",missionNamespace getVariable ["WA_QA_townCaptureDone",false]] call WA_QA_check;\n'+marker);
  }
  if(process.argv.includes('--aw1'))integration=integration.replace('// Observe actual native driver movement','[] call compile preprocessFileLineNumbers "warArchitect\\auditAW1.sqf";\n// Observe actual native driver movement');
  const selected=process.argv.find(a=>a.startsWith('--missile-cases='));
  if(selected){const cases=selected.slice('--missile-cases='.length).split(',').map(s=>s.trim()).filter(Boolean);if(!cases.length)throw Error('Empty missile case selection');integration='missionNamespace setVariable ["WA_QA_missileCases",'+JSON.stringify(cases)+'];\n'+integration;}
  if(probeRhs)integration='private _guided=configFile >> "CfgWeapons" >> "rhs_weap_atacms_guided";private _guidedBase=configFile >> "CfgWeapons" >> "rhs_weap_mlrs_guided";private _himars=configFile >> "CfgVehicles" >> "rhsusf_himars_atacms_base";diag_log format ["[WA QA RHS CONFIG] shim=%1 main=%2 troops=%3 himarsPatch=%4 m142=%5 guided=%6 guidedParent=%7 guidedSources=%8 guidedBase=%9 guidedBaseSources=%10 himars=%11 himarsParent=%12 himarsSources=%13",isClass(configFile >> "CfgPatches" >> "A3_Data_F_Oldman_Loadorder"),isClass(configFile >> "CfgPatches" >> "rhsusf_main"),isClass(configFile >> "CfgPatches" >> "rhsusf_c_troops"),isClass(configFile >> "CfgPatches" >> "rhsusf_c_himars"),isClass(configFile >> "CfgVehicles" >> "rhsusf_M142_usarmy_WD"),isClass _guided,configName inheritsFrom _guided,configSourceAddonList _guided,isClass _guidedBase,configSourceAddonList _guidedBase,isClass _himars,configName inheritsFrom _himars,configSourceAddonList _himars];\n'+integration;
  fs.writeFileSync(path.join(b.output,'warArchitect/auditIntegration.sqf'),integration);
  fs.appendFileSync(path.join(b.output,'init.sqf'),'\nif (isServer) then {[] execVM "warArchitect\\auditIntegration.sqf";};\n');
 }
 const pbo=path.join(arma,'MPMissions',b.name+'.'+b.world+'.pbo');if(fs.existsSync(pbo))throw Error('Refusing to reuse an existing test mission PBO: '+pbo);pack(b.output,pbo);const testPboSha=crypto.createHash('sha256').update(fs.readFileSync(pbo)).digest('hex').toUpperCase();let missionPboRemoved=false;const cleanupTestPbo=()=>{if(fs.existsSync(pbo)&&crypto.createHash('sha256').update(fs.readFileSync(pbo)).digest('hex').toUpperCase()===testPboSha){fs.rmSync(pbo);missionPboRemoved=true;}};process.once('exit',cleanupTestPbo);
 const profile=path.join(runDir,'profile');fs.mkdirSync(profile,{recursive:true});
 const cfg=path.join(runDir,'server.cfg');fs.writeFileSync(cfg,`hostname="WA private acceptance";password="wa-private";loopback=1;maxPlayers=2;verifySignatures=0;persistent=1;battlEye=0;allowedFilePatching=1;class Missions {class Audit {template="${b.name}.${b.world}";difficulty="Regular";};};missionsToShutdown=1;`);
 const par=path.join(runDir,'mods.txt');fs.writeFileSync(par,modParameterLine(b.extraMods,arma));let clientTempDir;
 const log=fs.openSync(path.join(runDir,'process.log'),'w');const args=['-ip=127.0.0.1','-port=24362','-autoInit','-noSound','-name=WA_Audit','-profiles='+profile,'-config='+cfg,'-par='+par];
 if(client){clientTempDir=fs.mkdtempSync(path.join(os.tmpdir(),'wa-becti-autotest-'));const autotest=path.join(clientTempDir,'autotest.cfg');fs.writeFileSync(autotest,'class TestMissions {class BectiUI {campaign="";mission='+JSON.stringify(b.output.replaceAll('\\','/'))+';};};');args.splice(0,args.length,'-noSplash','-skipIntro','-noPause','-world=empty','-noSound','-window','-autotest='+autotest,'-profiles='+profile,'-name=WA_Audit','-par='+par);}
 const child=cp.spawn(path.join(arma,client?'arma3_x64.exe':'arma3server_x64.exe'),args,{cwd:arma,env:{...process.env,SteamAppId:"107410",SteamGameId:"107410"},windowsHide:!client,stdio:['ignore',log,log]});fs.closeSync(log);
 const state={pid:child.pid,runDir,profile,mission:pbo,mods:b.extraMods,startedAt:new Date().toISOString()};fs.writeFileSync(path.join(runDir,'state.json'),JSON.stringify(state,null,2));console.log(JSON.stringify({pid:state.pid,runDir,mods:state.mods.length,client}));
  const timer=setTimeout(()=>child.kill(),process.argv.includes('--aw1')?960000:720000);const code=await new Promise((resolve,reject)=>{child.once('error',reject);child.once('exit',resolve);});clearTimeout(timer);if(clientTempDir)fs.rmSync(clientTempDir,{recursive:true,force:true});cleanupTestPbo();process.removeListener('exit',cleanupTestPbo);
  const rpt=fs.readdirSync(profile).filter(n=>/\.rpt$/i.test(n)).map(n=>path.join(profile,n)).at(-1);let audit,qa,rptText='';if(rpt){rptText=fs.readFileSync(rpt,'utf8');audit=require('./audit-arma-session').audit(rpt);fs.writeFileSync(path.join(runDir,'session.json'),JSON.stringify(audit,null,2));if(!client)qa=parseQaSummary(rptText);}
  const ui=client&&rpt?parseUiSummary(rptText):undefined;
  const result={code,rpt,qa,ui,missionPboRemoved,finishedAt:new Date().toISOString()};fs.writeFileSync(path.join(runDir,'result.json'),JSON.stringify(result,null,2));console.log(JSON.stringify({code,rpt,qa,ui,missionPboRemoved,runDir}));
  if(auditFailed({code,client,qa,ui}))process.exitCode=1;
}
if(require.main===module)main().catch(e=>{console.error(e.stack);process.exitCode=1;});
 module.exports={parseQaSummary,parseUiSummary,auditFailed,modParameterLine,MOD_LINE_LIMIT,assertNoArmaProcesses,readArmaProcesses};
