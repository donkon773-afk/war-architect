'use strict';
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const ROOT=path.resolve(__dirname,'..'),OUT=path.join(ROOT,'dist/last-flight');
const {assertNoArmaProcesses,readArmaProcesses}=require('./run-becti-engine-audit');

async function main(){
 assertNoArmaProcesses(readArmaProcesses());
 const file=path.join(OUT,'manifest.json');
 if(!fs.existsSync(file))throw Error('Mission is not built. Run node tools/build-last-flight.js --install');
 const m=JSON.parse(fs.readFileSync(file,'utf8'));
 if(!fs.existsSync(path.join(m.armaRoot,'Missions',m.name+'.pbo')))throw Error('Mission is not installed in Arma 3 Missions');
 for(const mod of m.mods)if(!fs.existsSync(path.join(mod.path,'addons')))throw Error('A required mod is missing: '+mod.name);
 const run=path.join(OUT,'sessions',new Date().toISOString().replace(/[:.]/g,'-'));fs.mkdirSync(run,{recursive:true});
 const par=path.join(run,'mods.txt');fs.copyFileSync(path.join(OUT,'mods.txt'),par);
 const directorLog=fs.openSync(path.join(run,'director-process.log'),'w');
 const director=cp.spawn(process.execPath,[path.join(ROOT,'bridge/last-flight-director.js'),'--ini',m.iniFolder,'--log',path.join(run,'director.log')],{cwd:ROOT,windowsHide:true,stdio:['ignore','pipe',directorLog]});
 fs.closeSync(directorLog);
 let ready=false;
 const timeout=new Promise((_,reject)=>setTimeout(()=>{if(!ready)reject(Error('The LLM director did not start. See '+run));},10000));
 const started=new Promise((resolve,reject)=>{
  director.stdout.on('data',data=>{const line=data.toString();fs.appendFileSync(path.join(run,'director-process.log'),line);if(line.includes('director ready')){ready=true;resolve();}});
  director.once('error',reject);director.once('exit',code=>{if(!ready)reject(Error('LLM director exited with '+code));});
 });
 try{await Promise.race([started,timeout]);}catch(e){director.kill();throw e;}
 const args=['-noSplash','-skipIntro','-noPause','-world=empty','-par='+par];
 if(!process.argv.includes('--menu'))args.push('-init=playMission["","'+m.name+'"]');
 const game=cp.spawn(path.join(m.armaRoot,'arma3_x64.exe'),args,{cwd:m.armaRoot,env:{...process.env,SteamAppId:'107410',SteamGameId:'107410'},windowsHide:false,stdio:'ignore'});
 fs.writeFileSync(path.join(run,'session.json'),JSON.stringify({gamePid:game.pid,directorPid:director.pid,startedAt:new Date().toISOString(),mission:m.name},null,2));
 console.log('Darwin: Last Flight is starting. Leave this launcher open while playing.');
 console.log('For co-op use Play-Darwin-LastFlight-Menu.cmd, then Multiplayer / Host and select the mission.');
 console.log('Session logs: '+run);
 const cleanup=()=>{if(!director.killed)director.kill();};
 process.once('exit',cleanup);
 await new Promise((resolve,reject)=>{game.once('exit',resolve);game.once('error',reject);});
 cleanup();
}
if(require.main===module)main().catch(e=>{console.error(e.message);process.exitCode=1;});
module.exports={main};
