'use strict';
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process'),crypto=require('node:crypto');
const {build,OUT}=require('./build-last-flight');
const {assertNoArmaProcesses,readArmaProcesses}=require('./run-becti-engine-audit');
const ROOT=path.resolve(__dirname,'..');
async function main(){
 assertNoArmaProcesses(readArmaProcesses());
 const b=build({qa:true});
 const dir=path.join(OUT,'engine',new Date().toISOString().replace(/[:.]/g,'-'));fs.mkdirSync(dir,{recursive:true});
 const profile=path.join(dir,'profile');fs.mkdirSync(profile,{recursive:true});
 const name='WA_Darwin_LastFlight_QA.australia';
 const pbo=path.join(b.armaRoot,'MPMissions',name+'.pbo');
 if(fs.existsSync(pbo))throw Error('QA mission name already present; refusing to overwrite');
 fs.copyFileSync(b.pbo,pbo);
 const hash=crypto.createHash('sha256').update(fs.readFileSync(pbo)).digest('hex');
 const cfg=path.join(dir,'server.cfg');
 fs.writeFileSync(cfg,`hostname="Last Flight private QA";password="${crypto.randomBytes(10).toString('hex')}";loopback=1;maxPlayers=8;verifySignatures=0;persistent=1;battlEye=0;class Missions {class LastFlight {template="${name}";difficulty="Regular";};};missionsToShutdown=1;`);
 const mods=path.join(dir,'mods.txt');fs.copyFileSync(path.join(OUT,'mods.txt'),mods);
 const output=fs.openSync(path.join(dir,'server-output.log'),'w');
 const directorOutput=fs.openSync(path.join(dir,'director-output.log'),'w');
 const director=cp.spawn(process.execPath,[path.join(ROOT,'bridge/last-flight-director.js'),'--ini',b.iniFolder,'--log',path.join(dir,'director.log')],{cwd:ROOT,windowsHide:true,stdio:['ignore',directorOutput,directorOutput]});fs.closeSync(directorOutput);
 const server=cp.spawn(path.join(b.armaRoot,'arma3server_x64.exe'),['-ip=127.0.0.1','-port=25436','-autoInit','-noSound','-name=LF_QA','-profiles='+profile,'-config='+cfg,'-par='+mods],{cwd:b.armaRoot,env:{...process.env,SteamAppId:'107410',SteamGameId:'107410'},windowsHide:true,stdio:['ignore',output,output]});fs.closeSync(output);
 fs.writeFileSync(path.join(dir,'state.json'),JSON.stringify({pid:server.pid,directorPid:director.pid,startedAt:new Date().toISOString(),profile,mission:pbo},null,2));
 console.log(JSON.stringify({runDir:dir,pid:server.pid,directorPid:director.pid}));
 const timer=setTimeout(()=>server.kill(),900000);
 let code;
 try{code=await new Promise((resolve,reject)=>{server.once('exit',resolve);server.once('error',reject);});}
 finally{
  clearTimeout(timer);director.kill();
  if(fs.existsSync(pbo)&&crypto.createHash('sha256').update(fs.readFileSync(pbo)).digest('hex')===hash)fs.unlinkSync(pbo);
 }
 const rpt=fs.readdirSync(profile).filter(n=>n.endsWith('.rpt')).map(n=>path.join(profile,n)).at(-1);
 const text=rpt?fs.readFileSync(rpt,'utf8'):'';
 const complete=text.match(/\[LF QA COMPLETE\] pass=(\d+) fail=(\d+)/);
 const errors=text.split(/\r?\n/).filter(x=>/Error in expression|Error position|Error Undefined|Script .*not found|\[LF FATAL\]/i.test(x));
 const result={code,rpt,complete:!!complete,pass:complete?Number(complete[1]):0,fail:complete?Number(complete[2]):0,scriptErrors:errors,finishedAt:new Date().toISOString()};
 fs.writeFileSync(path.join(dir,'result.json'),JSON.stringify(result,null,2));
 fs.writeFileSync(path.join(OUT,'latest-engine.json'),JSON.stringify({runDir:dir,...result},null,2));
 console.log(JSON.stringify(result));
 if(!complete||Number(complete[2])>0||errors.length)process.exitCode=1;
}
main().catch(e=>{console.error(e.stack);process.exitCode=1;});
