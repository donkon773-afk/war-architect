'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),cp=require('node:child_process'),{readEntry}=require('../tools/read-pbo-entry');
const root=path.resolve(__dirname,'..'),missions='H:/SteamLibrary/steamapps/common/Arma 3/MPMissions';
const hash=f=>crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
function running(){const ps=fs.existsSync('C:/Program Files/PowerShell/7/pwsh.exe')?'C:/Program Files/PowerShell/7/pwsh.exe':'powershell.exe';const r=cp.spawnSync(ps,['-NoProfile','-Command',"@(Get-Process -Name arma3,arma3_x64,arma3server,arma3server_x64,arma3launcher -ErrorAction SilentlyContinue).Count"],{encoding:'utf8',windowsHide:true,timeout:5000});if(r.error||r.status!==0||!/^\d+$/.test(r.stdout.trim()))throw Error('Не удалось проверить процессы Arma.');return +r.stdout.trim()>0;}
function family(file){
 if(!/^(?:NeroAI_|WarArchitect_BECTI_).*\.pbo$/i.test(path.basename(file)))return null;
 try{const run=JSON.parse(readEntry(file,'war-architect-session.json').toString('utf8'));if(run.version===1&&run.startMode==='new'&&/^[a-f0-9]{64}$/.test(run.source?.key))return 'library:'+run.source.key;}catch{}
 const sessions=require('./mission-session');
 for(const entry of ['operation.json','design.json'])try{
  const d=JSON.parse(readEntry(file,entry).toString('utf8'));if(d.version!==1||typeof d.world!=='string')continue;
  if(entry==='operation.json'&&['becti','frontlineCampaign','airBattle','assaultDefense'].includes(d.type))return 'library:'+sessions.sourceKey(d);
  if(entry==='design.json'&&['native','three'].includes(d.mode))return 'library:'+sessions.sourceKey(d,'map');
 }catch{}
 const m=path.basename(file).match(/^NeroAI_(?:WL_RHS_Zeus_|Warlords_)([A-Za-z0-9_]+)\.([A-Za-z0-9_]+)\.pbo$/i);
 return m?'library:'+sessions.sourceKey({type:'warlords',world:m[2]},'map'):null;
}
function inventory(folder=missions){return fs.readdirSync(folder).filter(n=>/^(?:NeroAI_|WarArchitect_BECTI_).*\.pbo$/i.test(n)).map(name=>{const file=path.join(folder,name);return {name,file,family:family(file),mtime:fs.statSync(file).mtimeMs,sha256:hash(file)};}).filter(r=>r.family);}
function cleanup({folder=missions,keepFiles=[],checkRunning=running,archiveRoot=path.join(root,'backups','scenarios')}={}){if(checkRunning())return {deferred:true,reason:'Arma запущена; старые пакеты сохранены до следующей установки.',archived:[]};const base=fs.realpathSync(folder),items=inventory(base),groups=new Map();for(const r of items){if(!groups.has(r.family))groups.set(r.family,[]);groups.get(r.family).push(r);}const selected=[];for(const rows of groups.values()){rows.sort((a,b)=>b.mtime-a.mtime);const pinned=rows.find(r=>keepFiles.some(f=>path.resolve(f).toLowerCase()===path.resolve(r.file).toLowerCase()));if(keepFiles.length&&!pinned)continue;const keep=pinned||rows[0];selected.push(...rows.filter(r=>r!==keep&&r.mtime<=keep.mtime));}
 const archive=path.resolve(archiveRoot,new Date().toISOString().replace(/[:.]/g,'-'));fs.mkdirSync(archive,{recursive:true});const destinationRoot=fs.realpathSync(archive);const result={createdAt:new Date().toISOString(),source:base,archive:destinationRoot,archived:[],kept:items.filter(r=>!selected.includes(r)).map(r=>({name:r.name,family:r.family,sha256:r.sha256}))};fs.writeFileSync(path.join(destinationRoot,'manifest.json'),JSON.stringify(result,null,2));
 for(const r of selected){const source=fs.realpathSync(r.file),target=path.resolve(destinationRoot,r.name);if(path.dirname(source).toLowerCase()!==base.toLowerCase()||path.dirname(target).toLowerCase()!==destinationRoot.toLowerCase()||fs.lstatSync(r.file).isSymbolicLink())throw Error('Путь сценария вышел за разрешённую папку.');if(checkRunning())throw Error('Arma запущена во время архивации; дальнейшее перемещение остановлено.');if(hash(source)!==r.sha256)throw Error('Сценарий изменился во время проверки.');fs.copyFileSync(source,target,fs.constants.COPYFILE_EXCL);if(hash(target)!==r.sha256||hash(source)!==r.sha256)throw Error('Архив не прошёл проверку.');fs.unlinkSync(source);result.archived.push({...r,archiveFile:target});fs.writeFileSync(path.join(destinationRoot,'manifest.json'),JSON.stringify(result,null,2));}
 return result;
}
module.exports={family,inventory,cleanup,running};
