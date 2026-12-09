'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),cp=require('node:child_process'),{promisify}=require('node:util');
const run=promisify(cp.execFile),root=path.resolve(__dirname,'..');
const shell=[process.env.NEROAI_PWSH,'C:/Program Files/PowerShell/7/pwsh.exe',path.join(process.env.USERPROFILE||'','.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe')].find(p=>p&&fs.existsSync(p))||'powershell.exe';
const arma='H:/SteamLibrary/steamapps/common/Arma 3';
async function build(design){const modIdentity=require('./mod-paths').identity,selectedMods=require('./operation-mods').validate(design.extraMods||[],{operationType:design.type}).filter(p=>{try{return fs.statSync(p).isDirectory();}catch{return false;}});delete require.cache[require.resolve('../tools/build-operation')];const result=require('../tools/build-operation').build(design,undefined,{freshSession:true});require('../tools/validate-operation').validate(result.output);
 for(const addon of result.addonArtifacts||[]){await require('./build-addon-artifact').ensure(addon,{pack:a=>run(shell,['-NoProfile','-ExecutionPolicy','Bypass','-File',path.join(root,'tools/pack-pbo.ps1'),'-SourceDir',a.source,'-OutputDir',path.dirname(a.pbo),'-OutputPbo',path.basename(a.pbo),'-Prefix',a.prefix],{windowsHide:true,timeout:30000,maxBuffer:1024*1024}),verify:a=>run(process.execPath,[path.join(root,'tools/verify-pbo.js'),a.pbo,a.source,a.prefix],{windowsHide:true,timeout:20000,maxBuffer:1024*1024})});}
 const resolvedMods=new Set(result.extraMods.map(modIdentity));
 // MACS mods (@JevLuna_*) are built and copied by the simulator itself: on a fresh setup they appear only after its install.
 const isMacs=m=>/^@jevluna_/i.test(path.basename(m)),missing=m=>{try{return !fs.statSync(m).isDirectory();}catch{return true;}};
 if(result.extraMods.some(m=>isMacs(m)&&missing(m)))await require('./jevluna').install(run,shell);
 for(const mod of result.extraMods){let available=false;try{available=fs.statSync(mod).isDirectory();}catch{}if(!available)throw Error('Недоступен мод операции: '+mod);}
 for(const mod of selectedMods)if(!resolvedMods.has(modIdentity(mod)))throw Error('Выбранный мод не попал в итоговый список запуска: '+path.basename(mod)+'. Сборка остановлена, неполный список не будет установлен.');
 // mods left out of the list (removed from the PC, excluded from BECTI) are reported, not fatal
 const warnings=[...new Set(require('./operation-mods').lastWarnings||[])];
 const output=path.dirname(result.output),pbo=path.join(output,result.name+'.'+result.world+'.pbo');
 await run(shell,['-NoProfile','-ExecutionPolicy','Bypass','-File',path.join(root,'tools/pack-pbo.ps1'),'-SourceDir',result.output,'-OutputDir',output,'-OutputPbo',path.basename(pbo),'-Mission'],{windowsHide:true,timeout:30000,maxBuffer:1024*1024});
 const verified=await run(process.execPath,[path.join(root,'tools/verify-pbo.js'),pbo,result.output,'--mission'],{windowsHide:true,timeout:20000,maxBuffer:1024*1024});
 const sha256=crypto.createHash('sha256').update(fs.readFileSync(pbo)).digest('hex').toUpperCase();
 const requiredMods=require('./operation-required-mods').resolve(design);const artifact={...result,requiredModLoading:true,requiredMods,warnings,pbo,sha256,bytes:fs.statSync(pbo).size,sourceVerified:true,gameTested:false,verification:JSON.parse(verified.stdout)};
 fs.writeFileSync(path.join(result.output,'..',result.name+'.verification.json'),JSON.stringify(artifact,null,2));return artifact;
}
function install(artifact){const folder=path.join(arma,'MPMissions');if(!fs.existsSync(folder))throw Error('Папка MPMissions Arma не найдена.');const installed=path.join(folder,path.basename(artifact.pbo));
 if(fs.existsSync(installed)){const existing=crypto.createHash('sha256').update(fs.readFileSync(installed)).digest('hex').toUpperCase();if(existing!==artifact.sha256)throw Error('Уже существует другая сборка с этим именем. Активный файл не заменён. Измените название операции и соберите отдельный вариант.');}
 else fs.copyFileSync(artifact.pbo,installed,fs.constants.COPYFILE_EXCL);
 if(crypto.createHash('sha256').update(fs.readFileSync(installed)).digest('hex').toUpperCase()!==artifact.sha256)throw Error('Проверка установленного файла не прошла.');const cleanup=require("./scenario-archive").cleanup({keepFiles:[installed]});return {...artifact,installed,installationVerified:true,cleanup};
}
// NeroAI BECTI is opt-in per scenario; the launcher then starts bridge/becti-server.js before Arma.
function neroBectiEnabled(artifact){const design=JSON.parse(fs.readFileSync(path.join(artifact.output,'operation.json'),'utf8'));return design.type==='becti'&&design.devMode?.neroAIBecti===true&&design.devMode?.coordinatedAI===true;}
async function launch(artifact,dependencies={}){
 // A Jev-Luna operation carries its mod; its centre installs the mods and starts the bridges first.
 const jevLuna=(artifact.extraMods||[]).some(p=>path.basename(p).toLowerCase()==='@jevluna_commander');if(jevLuna)await (dependencies.prepareJevLuna||require('./jevluna').prepare)(run,shell);
 const requiredMods=(dependencies.verifyArtifact||require('./operation-required-mods').verifyArtifact)(artifact);const neroBecti=neroBectiEnabled(artifact);const request=path.join(root,'control-center/data/operations-launch.json');(dependencies.writeRequest||require('./durable').write)(dependencies.requestPath||request,{mods:artifact.extraMods,requiredModLoading:true,requiredMods:requiredMods.filter(r=>!r.generated).map(r=>({path:r.id,label:r.label,files:r.files})),world:artifact.world,title:artifact.title,neroBecti});
 const log=dependencies.logPath||path.join(__dirname,'logs','operations-launch.log');fs.mkdirSync(path.dirname(log),{recursive:true});
 await new Promise((resolve,reject)=>{const fd=fs.openSync(log,'w'),child=(dependencies.spawn||cp.spawn)(shell,['-NoProfile','-ExecutionPolicy','Bypass','-File',path.join(__dirname,'operations-launch.ps1'),'-RequestFile',dependencies.requestPath||request],{windowsHide:true,stdio:['ignore',fd,fd]});fs.closeSync(fd);const timeoutMs=dependencies.timeoutMs??95000;let timedOut=false;const timer=setTimeout(()=>{timedOut=true;const error=Error(`Запуск не подтвердился за ${Math.ceil(timeoutMs/1000)} секунд. Смотрите журнал операций.`);try{child.kill();}catch(killError){error.message+=` Процесс PowerShell не удалось остановить: ${killError.message}`;}reject(error);},timeoutMs);child.once('error',e=>{clearTimeout(timer);if(!timedOut)reject(e);});child.once('exit',code=>{clearTimeout(timer);if(timedOut)return;if(code===0)resolve();else reject(Error(fs.readFileSync(log,'utf8').slice(-2000)));});});
 return {launched:true,neroBecti,message:'Arma запущена. Создайте сервер на карте '+artifact.world+' и выберите «'+artifact.title+'».'+(jevLuna?' Ботами командует MACS: его мосты работают.':'')+(neroBecti?'\nNeroAI BECTI: мост запущен, журнал — control-center/logs/nero-becti-*.log.':'')+(artifact.warnings?.length?'\n'+artifact.warnings.join('\n'):'')};}
module.exports={build,install,launch,arma,neroBectiEnabled};
