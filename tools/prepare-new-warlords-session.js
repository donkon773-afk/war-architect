'use strict';
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const root=path.resolve(__dirname,'..'),runtime=path.join(root,'control-center/data/runtime'),sessions=require('../control-center/mission-session'),reader=require('./read-pbo-entry');
const validName=name=>typeof name==='string'&&/^NeroAI_[A-Za-z0-9_]+\.[A-Za-z0-9_]+\.pbo$/.test(name);
function prepare(requestFile){
 const file=fs.realpathSync.native(requestFile);
 if(!file.toLowerCase().startsWith(fs.realpathSync.native(runtime).toLowerCase()+path.sep))throw Error('Заявка новой игры должна принадлежать этому центру.');
 const request=JSON.parse(fs.readFileSync(file,'utf8'));
 if(request.scenario!=='warlords'||!Array.isArray(request.missionFiles)||!request.missionFiles.length||request.missionFiles.some(n=>!validName(n)))throw Error('Некорректный список миссий новой игры.');
 const shell=[process.env.NEROAI_PWSH,'C:/Program Files/PowerShell/7/pwsh.exe',path.join(process.env.USERPROFILE||'','.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe')].find(p=>p&&fs.existsSync(p))||'powershell.exe';
 const missionFiles=[];
 for(const filename of request.missionFiles){
  const pbo=path.join(runtime,'missions',filename),world=filename.split('.').at(-2),baseName=filename.slice(0,-('.'+world+'.pbo').length);
  if(!fs.statSync(pbo).isFile()||fs.lstatSync(pbo).isSymbolicLink())throw Error('Некорректный пакет исходной миссии.');
  let design;try{design=JSON.parse(reader.readEntry(pbo,'design.json').toString('utf8'));}catch{design={version:1,type:'warlords',world,title:baseName};}
  const description=reader.readEntry(pbo,'description.ext').toString('utf8'),title=description.match(/\bbriefingName\s*=\s*"((?:[^"\r\n]|"")*)"\s*;/)?.[1].replaceAll('""','"')||design.title||baseName;
  const session=sessions.create(design,{kind:'map'}),folder=path.join(runtime,'new-games',session.metadata.id),source=path.join(folder,baseName+'.'+world);fs.mkdirSync(source,{recursive:true});
  for(const entry of reader.indexEntries(pbo)){
   const relative=entry.name.replaceAll('\\','/');if(!relative||relative.includes(':')||relative.split('/').some(p=>!p||p==='.'||p==='..')||entry.size>16777216)throw Error('Недопустимый файл в пакете миссии.');
   const target=path.resolve(source,relative);if(!target.toLowerCase().startsWith(path.resolve(source).toLowerCase()+path.sep))throw Error('Файл миссии вышел за свою папку.');
   fs.mkdirSync(path.dirname(target),{recursive:true});fs.writeFileSync(target,reader.readEntry(pbo,entry.name),{flag:'wx'});
  }
  const result=sessions.finish({output:source,name:baseName,world,title},session),outputName=result.name+'.'+world+'.pbo',output=path.join(runtime,'missions',outputName);
  cp.execFileSync(shell,['-NoProfile','-ExecutionPolicy','Bypass','-File',path.join(root,'tools/pack-pbo.ps1'),'-SourceDir',result.output,'-OutputDir',path.dirname(output),'-OutputPbo',outputName,'-Mission'],{windowsHide:true,timeout:30000,stdio:'pipe'});
  cp.execFileSync(process.execPath,[path.join(root,'tools/verify-pbo.js'),output,result.output,'--mission'],{windowsHide:true,timeout:20000,stdio:'pipe'});
  missionFiles.push(outputName);
 }
 return {newGame:true,missionFiles};
}
function archive(names){
 if(!names.length||names.some(n=>!validName(n)))throw Error('Некорректный список установленных новых миссий.');
 const folder='H:/SteamLibrary/steamapps/common/Arma 3/MPMissions';
 return require('../control-center/scenario-archive').cleanup({folder,keepFiles:names.map(n=>path.join(folder,n))});
}
if(require.main===module){try{console.log(JSON.stringify(process.argv[2]==='--archive'?archive(process.argv.slice(3)):prepare(process.argv[2])));}catch(error){console.error(error.message);process.exitCode=1;}}
module.exports={prepare};
